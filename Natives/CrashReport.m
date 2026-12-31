#import "CrashReport.h"
#import "ios_uikit_bridge.h"
#import "LauncherPreferences.h"
#import "PLProfiles.h"
#import "utils.h"

static NSString *lastReportPath;

@implementation CrashReport

+ (NSDictionary<NSString *, NSString *> *)analyzeLog:(NSString *)log exitCode:(int)code {
    NSString *text = log ?: @"";
    BOOL (^has)(NSString *) = ^BOOL(NSString *needle) {
        return [text rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
    };
    NSDictionary *(^result)(NSString *) = ^NSDictionary *(NSString *causeKey) {
        return @{
            @"title": localize([NSString stringWithFormat:@"crash.cause.%@.title", causeKey], nil),
            @"cause": localize([NSString stringWithFormat:@"crash.cause.%@.cause", causeKey], nil),
            @"suggestion": localize([NSString stringWithFormat:@"crash.cause.%@.suggestion", causeKey], nil)
        };
    };

    if (has(@"OutOfMemoryError") || has(@"Could not reserve enough space") || has(@"unable to create new native thread") || has(@"Failed to allocate") || has(@"Out of memory")) {
        return result(@"out_of_memory");
    }
    if (has(@"ModLoadingException") || has(@"ModResolutionException") || has(@"Incompatible mod set") || has(@"Missing or unsupported mandatory dependencies") || has(@"Mod load rejected") || (has(@"FabricLoader") && has(@"Loading failed"))) {
        return result(@"mod_loading");
    }
    if (has(@"MixinApplyError") || has(@"MixinTransformerError") || has(@"InvalidInjectionException") || has(@"InjectionError") || has(@"Mixin apply failed")) {
        return result(@"mixin");
    }
    if (has(@"UnsupportedClassVersionError") || has(@"Unsupported major.minor version")) {
        return result(@"java_version");
    }
    if (has(@"UnsatisfiedLinkError") || has(@"dlopen failed") || has(@"Library not loaded") || has(@"Can't load library") || has(@"failed to load native library")) {
        return result(@"native_library");
    }
    if (has(@"GLFW error") || has(@"Failed to create GL context") || has(@"Could not create GL context") || has(@"EGL_BAD_") || has(@"eglInitialize") || has(@"Failed to initialize GL") || has(@"OpenGL context")) {
        return result(@"graphics");
    }
    if (has(@"SIGSEGV") || has(@"SIGBUS") || has(@"EXC_BAD_ACCESS") || has(@"EXCEPTION_ACCESS_VIOLATION") || has(@"fatal signal 11") || has(@"fatal signal 10") || has(@"Segmentation fault")) {
        return result(@"native_crash");
    }
    if (has(@"NoClassDefFoundError") || has(@"ClassNotFoundException") || has(@"NoSuchMethodError") || has(@"NoSuchFieldError") || has(@"AbstractMethodError") || has(@"LinkageError")) {
        return result(@"class_missing");
    }
    if (has(@"ConnectException") || has(@"UnknownHostException") || has(@"SocketTimeoutException") || has(@"Failed to download") || has(@"AuthenticationException")) {
        return result(@"network");
    }
    return result(@"unknown");
}

+ (NSString *)environmentText {
    UIDevice *device = UIDevice.currentDevice;
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    NSMutableString *env = [NSMutableString new];
    [env appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.device", nil),
        device.model, device.systemVersion]];
    [env appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.app", nil),
        info[@"CFBundleShortVersionString"] ?: @"?", info[@"CFBundleVersion"] ?: @"?"]];
    NSString *profileName = PLProfiles.current.selectedProfileName ?: @"?";
    NSString *versionId = PLProfiles.current.selectedProfile[@"lastVersionId"] ?: @"?";
    [env appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.profile", nil),
        profileName, versionId]];
    [env appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.renderer", nil),
        getPrefObject(@"video.renderer") ?: @"?"]];
    [env appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.graphics_api", nil),
        getPrefObject(@"video.graphics_api") ?: @"auto"]];
    [env appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.memory", nil),
        getPrefObject(@"java.allocated_memory") ?: @"?"]];
    [env appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.resolution", nil),
        getPrefObject(@"video.resolution") ?: @"?"]];
    return env;
}

+ (NSString *)buildReportTextWithExitCode:(int)code log:(NSString *)log analysis:(NSDictionary *)analysis {
    NSDateFormatter *fmt = [NSDateFormatter new];
    fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    NSMutableString *report = [NSMutableString new];
    [report appendString:@"===== Tide Launcher crash report =====\n"];
    [report appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.generated", nil),
        [fmt stringFromDate:NSDate.date]]];
    [report appendFormat:@"%@\n\n", [NSString stringWithFormat:localize(@"crash.report.exit_code", nil), code]];
    [report appendString:[self environmentText]];
    [report appendFormat:@"\n[%@]\n", localize(@"crash.report.analysis", nil)];
    [report appendFormat:@"%@: %@\n", localize(@"crash.title", nil), analysis[@"title"]];
    [report appendFormat:@"%@\n%@\n\n", analysis[@"cause"], analysis[@"suggestion"]];
    [report appendFormat:@"\n[%@]\n", localize(@"crash.report.log", nil)];

    NSArray<NSString *> *lines = [log ?: @"" componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    NSUInteger start = lines.count > 400 ? lines.count - 400 : 0;
    for (NSUInteger i = start; i < lines.count; i++) {
        [report appendString:lines[i]];
        [report appendString:@"\n"];
    }
    return report;
}

+ (NSString *)writeReportWithExitCode:(int)code log:(NSString *)log {
    @try {
        NSDictionary *analysis = [self analyzeLog:log exitCode:code];
        NSString *text = [self buildReportTextWithExitCode:code log:log analysis:analysis];
        NSString *dir = [NSString stringWithFormat:@"%s/crash-reports", getenv("AME_HOME")];
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSDateFormatter *fmt = [NSDateFormatter new];
        fmt.dateFormat = @"yyyyMMdd-HHmmss";
        NSString *path = [dir stringByAppendingPathComponent:
            [NSString stringWithFormat:@"crash-%@.txt", [fmt stringFromDate:NSDate.date]]];
        NSError *error = nil;
        BOOL ok = [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&error];
        if (!ok) {
            NSLog(@"[CrashReport] Failed to write report: %@", error);
            return nil;
        }
        lastReportPath = path;
        return path;
    } @catch (NSException *e) {
        NSLog(@"[CrashReport] Error while writing report: %@", e);
        return nil;
    }
}

+ (void)presentCrashReportWithExitCode:(int)code {
    NSString *logPath = [NSString stringWithFormat:@"%s/latestlog.txt", getenv("AME_HOME")];
    NSString *log = [NSString stringWithContentsOfFile:logPath encoding:NSUTF8StringEncoding error:nil] ?: @"";
    NSDictionary *analysis = [self analyzeLog:log exitCode:code];
    NSString *reportPath = [self writeReportWithExitCode:code log:log];

    NSMutableString *message = [NSMutableString new];
    [message appendFormat:@"%@\n%@\n\n%@", analysis[@"cause"], analysis[@"suggestion"],
        [NSString stringWithFormat:localize(@"crash.report.exit_code", nil), code]];
    if (reportPath.length) {
        [message appendFormat:@"\n\n%@", [NSString stringWithFormat:localize(@"crash.report.saved", nil), reportPath]];
    }

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:@"%@ · %@", localize(@"crash.title", nil), analysis[@"title"]]
        message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:localize(@"crash.export", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [self exportLastReport];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleCancel handler:nil]];

    UIViewController *top = currentVC();
    if (top == nil) {
        return;
    }
    if (top.presentedViewController != nil) {
        [top dismissViewControllerAnimated:NO completion:^{
            [top presentViewController:alert animated:YES completion:nil];
        }];
    } else {
        [top presentViewController:alert animated:YES completion:nil];
    }
}

+ (void)exportLastReport {
    NSURL *reportURL = lastReportPath.length ? [NSURL fileURLWithPath:lastReportPath] : nil;
    NSURL *logURL = [NSURL fileURLWithPath:[NSString stringWithFormat:@"%s/latestlog.txt", getenv("AME_HOME")]];
    NSMutableArray *items = [NSMutableArray new];
    if (reportURL && [NSFileManager.defaultManager fileExistsAtPath:reportURL.path]) {
        [items addObject:reportURL];
    }
    if ([NSFileManager.defaultManager fileExistsAtPath:logURL.path]) {
        [items addObject:logURL];
    }
    if (items.count == 0) {
        showDialog(localize(@"Error", nil), localize(@"crash.export.failed", nil));
        return;
    }
    UIViewController *top = currentVC();
    if (top.presentedViewController != nil) {
        [top dismissViewControllerAnimated:NO completion:^{
            [self presentShareSheetWithItems:items from:top];
        }];
    } else {
        [self presentShareSheetWithItems:items from:top];
    }
}

+ (void)presentShareSheetWithItems:(NSArray *)items from:(UIViewController *)vc {
    UIActivityViewController *activityVC = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    activityVC.popoverPresentationController.sourceView = vc.view;
    activityVC.popoverPresentationController.sourceRect = CGRectMake(vc.view.bounds.size.width / 2, vc.view.bounds.size.height - 60, 1, 1);
    [vc presentViewController:activityVC animated:YES completion:nil];
}

@end
