#import "SurfaceViewController.h"

#include "jni.h"
#include <assert.h>
#include <dlfcn.h>

#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/types.h>

#include "EGL/egl.h"
#include "EGL/eglext.h"
#include "GL/osmesa.h"

#include "glfw_keycodes.h"
#include "ctxbridges/bridge_tbl.h"
#include "ctxbridges/osmesa_internal.h"
#include "utils.h"

#include <stdatomic.h>
#include <stdint.h>
#include <time.h>
#include <pthread.h>
#include <unistd.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <mach/mach.h>
#include <mach/thread_act.h>
#include <ptrauth.h>

static uint64_t PLWatchdogNowMs(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000ull + (uint64_t)ts.tv_nsec / 1000000ull;
}

static _Atomic uint64_t gPLSwapCount = 0;
static _Atomic int gPLMainPending = 0;
static _Atomic int gPLMainLatencyMs = -1;
static _Atomic int gPLRenderThreadValid = 0;
static pthread_t gPLRenderThread;

// Append straight to latestlog.txt through a raw fd so a stuck stdout pipe cannot silence us.
static void pl_watchdog_write(const char *line) {
    size_t len = strlen(line);
    const char *home = getenv("AME_HOME");
    if (home != NULL && home[0] != '\0') {
        char path[1024];
        snprintf(path, sizeof(path), "%s/latestlog.txt", home);
        int fd = open(path, O_WRONLY | O_APPEND);
        if (fd >= 0) {
            write(fd, line, len);
            close(fd);
            return;
        }
    }
    write(STDERR_FILENO, line, len);
}

static void pl_sample_render_thread(int sample);

static void *pl_watchdog_thread(void *arg) {
    (void)arg;
    char line[256];
    uint64_t startMs = PLWatchdogNowMs();
    uint64_t lastChangeMs = startMs;
    uint64_t prevSwaps = UINT64_MAX;
    int tick = 0;
    uint64_t lastSampleMs = 0;
    int samples = 0;
    snprintf(line, sizeof(line), "[TideWatchdog] armed\n");
    pl_watchdog_write(line);
    for (;;) {
        usleep(2000 * 1000);
        tick++;
        uint64_t now = PLWatchdogNowMs();
        uint64_t swaps = atomic_load(&gPLSwapCount);
        if (swaps != prevSwaps) {
            prevSwaps = swaps;
            lastChangeMs = now;
        }
        atomic_fetch_add(&gPLMainPending, 1);
        uint64_t t0 = now;
        dispatch_async(dispatch_get_main_queue(), ^{
            atomic_store(&gPLMainLatencyMs, (int)(PLWatchdogNowMs() - t0));
            atomic_fetch_sub(&gPLMainPending, 1);
        });
        uint64_t noSwapSec = (now - lastChangeMs) / 1000;
        uint64_t upSec = (now - startMs) / 1000;
        // No swap for a while: sample the render thread stack (frame pointers) to see where it is stuck.
        if (noSwapSec >= 4 && atomic_load(&gPLRenderThreadValid) && samples < 8 &&
            (lastSampleMs == 0 || now - lastSampleMs >= 8000)) {
            lastSampleMs = now;
            samples++;
            pl_sample_render_thread(samples);
        }
        if (tick <= 4 || noSwapSec >= 4 || (upSec <= 60 && tick % 8 == 0) || tick % 40 == 0) {
            snprintf(line, sizeof(line), "[TideWatchdog] t=%llus swaps=%llu noSwapFor=%llus mainPending=%d mainLatency=%dms\n",
                (unsigned long long)upSec, (unsigned long long)swaps,
                (unsigned long long)noSwapSec, atomic_load(&gPLMainPending), atomic_load(&gPLMainLatencyMs));
            pl_watchdog_write(line);
        }
    }
    return NULL;
}

static uintptr_t pl_strip_pac(uintptr_t p) {
#if __has_feature(ptrauth_calls)
    return p == 0 ? 0 : (uintptr_t)ptrauth_strip((void *)p, ptrauth_key_return_address);
#else
    return p & 0x00007fffffffffffULL;
#endif
}

static void pl_watchdog_symbol(const char *tag, uintptr_t addr) {
    char buf[400];
    char sym[240];
    Dl_info di;
    if (dladdr((void *)addr, &di) != 0 && di.dli_fname != NULL) {
        const char *base = strrchr(di.dli_fname, '/');
        base = base ? base + 1 : di.dli_fname;
        unsigned long off = (unsigned long)(addr - (uintptr_t)di.dli_fbase);
        if (di.dli_sname != NULL) {
            snprintf(sym, sizeof(sym), "%s+0x%lx (%s)", di.dli_sname, off, base);
        } else {
            snprintf(sym, sizeof(sym), "%s+0x%lx", base, off);
        }
    } else {
        snprintf(sym, sizeof(sym), "0x%lx", (unsigned long)addr);
    }
    snprintf(buf, sizeof(buf), "[TideWatchdog] %s 0x%lx %s\n", tag, (unsigned long)addr, sym);
    pl_watchdog_write(buf);
}

// Read the render thread's registers from the watchdog thread; no signal is sent, so a thread that
// blocks signals or sleeps inside the kernel (mach_msg / semaphore_wait) can still be inspected.
static void pl_sample_render_thread(int sample) {
    char buf[400];
    mach_port_t port = pthread_mach_thread_np(gPLRenderThread);
    if (port == MACH_PORT_NULL) {
        snprintf(buf, sizeof(buf), "[TideWatchdog] RENDER SAMPLE %d: no mach port\n", sample);
        pl_watchdog_write(buf);
        return;
    }
    arm_thread_state64_t state;
    mach_msg_type_number_t count = ARM_THREAD_STATE64_COUNT;
    kern_return_t kr = thread_get_state(port, ARM_THREAD_STATE64, (thread_state_t)&state, &count);
    if (kr != KERN_SUCCESS) {
        snprintf(buf, sizeof(buf), "[TideWatchdog] RENDER SAMPLE %d failed kr=%d\n", sample, kr);
        pl_watchdog_write(buf);
        return;
    }
    uintptr_t pc = pl_strip_pac((uintptr_t)state.__pc);
    uintptr_t lr = pl_strip_pac((uintptr_t)state.__lr);
    uintptr_t fp = (uintptr_t)state.__fp;
    uintptr_t sp = (uintptr_t)state.__sp;
    snprintf(buf, sizeof(buf), "[TideWatchdog] RENDER SAMPLE %d pc=0x%lx lr=0x%lx sp=0x%lx fp=0x%lx\n",
        sample, (unsigned long)pc, (unsigned long)lr, (unsigned long)sp, (unsigned long)fp);
    pl_watchdog_write(buf);
    pl_watchdog_symbol("  pc", pc);
    if (lr != 0) pl_watchdog_symbol("  lr", lr);
    for (int i = 0; i < 48 && fp != 0; i++) {
        if ((fp & 7) != 0) break;
        uintptr_t *frame = (uintptr_t *)fp;
        uintptr_t next = frame[0];
        uintptr_t ret = pl_strip_pac(frame[1]);
        char tag[24];
        snprintf(tag, sizeof(tag), "  #%02d", i);
        pl_watchdog_symbol(tag, ret);
        if (next <= fp || next - fp > (1u << 20)) break;
        fp = next;
    }
    pl_watchdog_write("[TideWatchdog] RENDER SAMPLE END\n");
}

static void pl_watchdog_start_once(void) {
    pthread_t th;
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    pthread_create(&th, &attr, pl_watchdog_thread, NULL);
    pthread_attr_destroy(&attr);
}

static void pl_startWatchdog(void) {
    static pthread_once_t once = PTHREAD_ONCE_INIT;
    pthread_once(&once, pl_watchdog_start_once);
}

// ---- Temporary diagnostics (test branch only): confirm that ANGLE reads our feature override,
// and record which storage mode ANGLE picks for the large atlas textures it uploads.
#include <objc/runtime.h>
#include <objc/message.h>
#include "external/fishhook/fishhook.h"

static char *(*pl_real_getenv)(const char *);
static __thread int pl_in_env_log = 0;

static char *pl_logged_getenv(const char *name) {
    char *value = pl_real_getenv != NULL ? pl_real_getenv(name) : NULL;
    if (!pl_in_env_log && name != NULL && strncmp(name, "ANGLE", 5) == 0) {
        pl_in_env_log = 1;
        char buf[512];
        snprintf(buf, sizeof(buf), "[TideDiag] getenv(%s) = %s\n", name, value != NULL ? value : "(null)");
        pl_watchdog_write(buf);
        pl_in_env_log = 0;
    }
    return value;
}

static void *pl_msg_send_fn(void) {
    static void *fn = NULL;
    if (fn == NULL) fn = dlsym(RTLD_DEFAULT, "objc_msgSend");
    return fn;
}

static void *pl_orig_new_texture = NULL;
static _Atomic int pl_texture_log_count = 0;

static void *pl_new_texture_spy(void *self, SEL _cmd, void *descriptor) {
    int n = atomic_fetch_add(&pl_texture_log_count, 1);
    NSUInteger (*sendUInt)(void *, SEL) = (NSUInteger (*)(void *, SEL))pl_msg_send_fn();
    if (descriptor != NULL && sendUInt != NULL && n < 120) {
        NSUInteger w = sendUInt(descriptor, sel_registerName("width"));
        NSUInteger h = sendUInt(descriptor, sel_registerName("height"));
        if ((w >= 1024 && h >= 128) || n < 3) {
            NSUInteger sm = sendUInt(descriptor, sel_registerName("storageMode"));
            NSUInteger pf = sendUInt(descriptor, sel_registerName("pixelFormat"));
            NSUInteger mips = sendUInt(descriptor, sel_registerName("mipmapLevelCount"));
            char buf[256];
            snprintf(buf, sizeof(buf), "[TideDiag] newTexture %lux%lu mips=%lu storageMode=%lu pixelFormat=%lu\n",
                (unsigned long)w, (unsigned long)h, (unsigned long)mips, (unsigned long)sm, (unsigned long)pf);
            pl_watchdog_write(buf);
        }
    }
    return ((void *(*)(void *, SEL, void *))pl_orig_new_texture)(self, _cmd, descriptor);
}

struct pl_interpose_tuple { const void *replacement; const void *replacee; };

static void pl_install_diag(void) {
    static int installed = 0;
    if (installed) return;
    installed = 1;
    pl_real_getenv = (char *(*)(const char *))dlsym(RTLD_DEFAULT, "getenv");
    if (pl_real_getenv != NULL) {
        static struct rebinding rb;
        rb.name = "getenv";
        rb.replacement = (void *)pl_logged_getenv;
        rb.replaced = (void **)&pl_real_getenv;
        rebind_symbols(&rb, 1);
    }
    // libGLESv2 is built with chained fixups, which the bundled fishhook cannot rebind; the dyld
    // SPI still applies to images loaded after this point (the renderer dylibs are dlopen'ed later).
    static int interposed = 0;
    void (*dynInterpose)(const void *, const struct pl_interpose_tuple *, size_t) =
        (void (*)(const void *, const struct pl_interpose_tuple *, size_t))dlsym(RTLD_DEFAULT, "dyld_dynamic_interpose");
    Dl_info selfInfo;
    if (dynInterpose != NULL && pl_real_getenv != NULL && dladdr((void *)pl_install_diag, &selfInfo) != 0 && selfInfo.dli_fbase != NULL) {
        struct pl_interpose_tuple tuple;
        tuple.replacement = (const void *)pl_logged_getenv;
        tuple.replacee = (const void *)pl_real_getenv;
        dynInterpose((const void *)selfInfo.dli_fbase, &tuple, 1);
        interposed = 1;
    }

    void *(*createDevice)(void) = (void *(*)(void))dlsym(RTLD_DEFAULT, "MTLCreateSystemDefaultDevice");
    if (createDevice != NULL) {
        void *device = createDevice();
        if (device != NULL) {
            Class cls = object_getClass((__bridge id)device);
            Method m = class_getInstanceMethod(cls, sel_registerName("newTextureWithDescriptor:"));
            if (m != NULL) {
                pl_orig_new_texture = (void *)method_setImplementation(m, (IMP)pl_new_texture_spy);
            }
        }
    }
    char buf[160];
    snprintf(buf, sizeof(buf), "[TideDiag] diagnostics installed: getenv=%d interpose=%d textureSpy=%d\n",
        pl_real_getenv != NULL ? 1 : 0, interposed, pl_orig_new_texture != NULL ? 1 : 0);
    pl_watchdog_write(buf);
}

int clientAPI;

void JNI_LWJGL_changeRenderer(const char* value_c) {
    JNIEnv *env;
    (*runtimeJavaVMPtr)->GetEnv(runtimeJavaVMPtr, (void **)&env, JNI_VERSION_1_4);
    jstring key = (*env)->NewStringUTF(env, "org.lwjgl.opengl.libname");
    jstring value = (*env)->NewStringUTF(env, value_c);
    jclass clazz = (*env)->FindClass(env, "java/lang/System");
    jmethodID method = (*env)->GetStaticMethodID(env, clazz, "setProperty", "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;");
    (*env)->CallStaticObjectMethod(env, clazz, method, key, value);
}

void pojavTerminate() {
    CallbackBridge_nativeSetInputReady(NO);
    if (!br_terminate) return;
    br_terminate();
}

void* pojavGetCurrentContext() {
    return br_get_current();
}

int pojavInit(BOOL useStackQueue) {
    clientAPI = GLFW_OPENGL_API;
    isInputReady = 1;
    isUseStackQueueCall = useStackQueue;
    return JNI_TRUE;
}

int pojavInitOpenGL() {
    pl_install_diag();
    // iOS 17 halts in IOGPUResourceCreate under the per-upload staging buffers; upload straight from CPU
    setenv("ANGLE_FEATURE_OVERRIDES_DISABLED", "alwaysPreferStagedTextureUploads", 1);
    {
        const char *ov = getenv("ANGLE_FEATURE_OVERRIDES_DISABLED");
        char rb[256];
        snprintf(rb, sizeof(rb), "[TideDiag] override readback: ANGLE_FEATURE_OVERRIDES_DISABLED=%s\n", ov != NULL ? ov : "(null)");
        pl_watchdog_write(rb);
    }

    NSString *renderer = NSProcessInfo.processInfo.environment[@"RENDERER"];
    BOOL isAuto = [renderer isEqualToString:@"auto"];
    if (isAuto) {
        // Auto now prefers ANGLE (same as Air): MobileGlues fails on some 1.21.1 modpacks' framebuffers
        renderer = @ RENDERER_NAME_MTL_ANGLE;
        setenv("RENDERER", renderer.UTF8String, 1);
        set_gl_bridge_tbl();
    } else if ([renderer isEqualToString:@ RENDERER_NAME_GL4ES]) {
        setenv("RENDERER", renderer.UTF8String, 1);
        set_gl_bridge_tbl();
    } else if ([renderer isEqualToString:@ RENDERER_NAME_MOBILEGLUES]) {
        renderer = @ RENDERER_NAME_MOBILEGLUES;
        setenv("RENDERER", renderer.UTF8String, 1);
        set_gl_bridge_tbl();
    } else if ([renderer isEqualToString:@ RENDERER_NAME_MTL_ANGLE]) {
        set_gl_bridge_tbl();
    } else if ([renderer hasPrefix:@"libOSMesa"]) {
        setenv("GALLIUM_DRIVER","zink",1);
        set_osm_bridge_tbl();
    }
    JNI_LWJGL_changeRenderer(renderer.UTF8String);
    // Preload renderer library
    dlopen([NSString stringWithFormat:@"@rpath/%@", renderer].UTF8String, RTLD_GLOBAL);

    return !br_init();
    //return 0;
}

void pojavSetWindowHint(int hint, int value) {
    if (hint == GLFW_CLIENT_API) {
        clientAPI = value;
    } else if (strcmp(getenv("RENDERER"), "auto")==0 && hint == GLFW_CONTEXT_VERSION_MAJOR) {
        switch (value) {
            case 1:
            case 2:
                setenv("RENDERER", RENDERER_NAME_GL4ES, 1);
                JNI_LWJGL_changeRenderer(RENDERER_NAME_GL4ES);
                break;
            // case 4: use Zink?
            default:
                setenv("RENDERER", RENDERER_NAME_MTL_ANGLE, 1);
                JNI_LWJGL_changeRenderer(RENDERER_NAME_MTL_ANGLE);
                break;
        }
    }
}

void pojavSwapBuffers() {
    gPLRenderThread = pthread_self();
    atomic_store(&gPLRenderThreadValid, 1);
    atomic_fetch_add(&gPLSwapCount, 1);
    br_swap_buffers();
    // Hide the launch log overlay once the game has rendered a few frames
    static int frameCount = 0;
    if (frameCount < 8) {
        frameCount++;
        if (frameCount == 8) {
            [PLLogOutputView onGameFrameRendered];
        }
    }
}

void pojavMakeCurrent(basic_render_window_t* window) {
    br_make_current(window);
}

void* pojavCreateContext(basic_render_window_t* contextSrc) {
    if (clientAPI == GLFW_NO_API) {
        // Game has selected Vulkan API to render
        return (__bridge void *)SurfaceViewController.surface.layer;
    }
    static BOOL inited = NO;
    if (!inited) {
        inited = YES;
        pojavInitOpenGL();
        pl_startWatchdog();
    }

    return br_init_context(contextSrc);
}

void pojavSwapInterval(int interval) {
    if (!br_swap_interval) return;
    br_swap_interval(interval);
}
