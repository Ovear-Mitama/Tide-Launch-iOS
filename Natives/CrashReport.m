#import "CrashReport.h"
#import "ios_uikit_bridge.h"
#import "LauncherPreferences.h"
#import "PLProfiles.h"
#import "utils.h"

static NSString *lastReportPath;

static BOOL PLCrashReportIsRecordStart(NSString *line) {
    if (line.length == 0 || [line characterAtIndex:0] != '[') return NO;
    NSRange close = [line rangeOfString:@"]"];
    return close.location != NSNotFound && close.location <= 30;
}

static BOOL PLCrashReportLineIsImportant(NSString *line) {
    static NSArray<NSString *> *tokens;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        tokens = @[
            @"NoClassDefFoundError", @"ClassNotFoundException", @"NoSuchMethodError", @"NoSuchFieldError",
            @"AbstractMethodError", @"LinkageError", @"ExceptionInInitializerError", @"OutOfMemoryError",
            @"UnsatisfiedLinkError", @"UnsupportedClassVersionError", @"Unsupported major.minor version",
            @"MixinApplyError", @"MixinTransformerError", @"InvalidInjectionException",
            @"ModLoadingException", @"ModResolutionException", @"Incompatible mod set",
            @"Could not reserve enough space", @"unable to create new native thread",
            @"Caused by:", @"Exception:", @"Exception ", @"Error:", @"Error ",
            @"A fatal error has been detected", @"SIGSEGV", @"SIGBUS", @"EXC_BAD_ACCESS",
            @"EGL_BAD_", @"glGetError", @"GLFW error", @"type=ERROR", @"Failed to create GL context",
            @"Could not create GL context", @"exit(-1) called", @"Game crashed!"
        ];
    });
    for (NSString *token in tokens) {
        if ([line rangeOfString:token].location != NSNotFound) return YES;
    }
    return NO;
}

// "[04:37:17] [Render thread/ERROR]: ..." -> "..."
static NSString *PLCrashReportStripLogPrefix(NSString *line) {
    if (line.length == 0 || [line characterAtIndex:0] != '[') return line;
    NSRange end = [line rangeOfString:@"]: "];
    if (end.location == NSNotFound || end.location > 90) return line;
    return [line substringFromIndex:end.location + 3];
}

// A real Java throwable header such as "java.lang.RuntimeException: ..." or
// "Caused by: java.lang.NoClassDefFoundError: ...". Optional-class probes
// logged as WARN ("Error loading class: ... (java.lang.ClassNotFoundException)") are not headers.
static BOOL PLCrashReportLineIsThrowableHeader(NSString *line) {
    if ([line rangeOfString:@"/WARN]"].location != NSNotFound) return NO;
    NSString *text = PLCrashReportStripLogPrefix(line);
    if ([text hasPrefix:@"Caused by:"]) return YES;
    static NSRegularExpression *headerRegex;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        headerRegex = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:[a-zA-Z_$][\\w$]*\\.)+[A-Za-z_$][\\w$]*(?:Exception|Error|Throwable)(?::|\\s*$)"
            options:0 error:nil];
    });
    NSRange range = [headerRegex firstMatchInString:text options:0 range:NSMakeRange(0, text.length)].range;
    return range.location != NSNotFound;
}

@implementation CrashReport

+ (NSString *)textByRemovingNoiseLines:(NSString *)text {
    if ([text rangeOfString:@"Error loading class"].location == NSNotFound) return text;
    NSMutableArray<NSString *> *kept = [NSMutableArray new];
    for (NSString *line in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        if ([line rangeOfString:@"Error loading class"].location != NSNotFound) continue;
        [kept addObject:line];
    }
    return [kept componentsJoinedByString:@"\n"];
}

+ (NSArray<NSDictionary<NSString *, id> *> *)keyErrorBlocksInLines:(NSArray<NSString *> *)lines {
    // The embedded Minecraft crash report holds the real fatal exception; logging
    // hiccups printed earlier (e.g. log4j ConfigurationException) are not the crash.
    NSUInteger crashStart = NSNotFound;
    for (NSUInteger i = 0; i < lines.count; i++) {
        if ([lines[i] rangeOfString:@"---- Minecraft Crash Report"].location != NSNotFound) {
            crashStart = i;
            break;
        }
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *throwables = [NSMutableArray new];
    NSUInteger scanStart = crashStart != NSNotFound ? crashStart : 0;
    for (NSUInteger i = scanStart; i < lines.count && throwables.count < 6; i++) {
        if (!PLCrashReportLineIsThrowableHeader(lines[i])) continue;
        NSUInteger end = i + 1;
        while (end < lines.count && end < i + 36 && !PLCrashReportIsRecordStart(lines[end])) {
            end++;
        }
        NSMutableArray<NSString *> *blockLines = [NSMutableArray new];
        for (NSUInteger j = i; j < end; j++) [blockLines addObject:lines[j]];
        [throwables addObject:@{@"line": @(i + 1), @"lines": blockLines}];
        i = end - 1;
    }
    if (throwables.count > 0) return throwables;
    if (crashStart != NSNotFound) return [self keyErrorBlocksInLines:[lines subarrayWithRange:NSMakeRange(0, crashStart)]];

    NSMutableArray<NSDictionary<NSString *, id> *> *blocks = [NSMutableArray new];
    NSInteger coveredUntil = -1;
    for (NSUInteger i = 0; i < lines.count && blocks.count < 8; i++) {
        if ((NSInteger)i <= coveredUntil) continue;
        if (!PLCrashReportLineIsImportant(lines[i])) continue;
        NSUInteger end = i + 1;
        while (end < lines.count && end < i + 28 && !PLCrashReportIsRecordStart(lines[end])) {
            end++;
        }
        NSMutableArray<NSString *> *blockLines = [NSMutableArray new];
        for (NSUInteger j = i; j < end; j++) [blockLines addObject:lines[j]];
        [blocks addObject:@{@"line": @(i + 1), @"lines": blockLines}];
        coveredUntil = (NSInteger)end - 1;
    }
    return blocks;
}

+ (NSString *)firstKeyErrorLineFromLog:(NSString *)log {
    NSArray<NSString *> *lines = [log ?: @"" componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    NSUInteger crashStart = 0;
    for (NSUInteger i = 0; i < lines.count; i++) {
        if ([lines[i] rangeOfString:@"---- Minecraft Crash Report"].location != NSNotFound) {
            crashStart = i;
            break;
        }
    }
    for (NSUInteger i = crashStart; i < lines.count; i++) {
        if (PLCrashReportLineIsThrowableHeader(lines[i])) return lines[i];
    }
    for (NSUInteger i = 0; i < crashStart; i++) {
        if (PLCrashReportLineIsThrowableHeader(lines[i])) return lines[i];
    }
    for (NSString *line in lines) {
        if (PLCrashReportLineIsImportant(line)) return line;
    }
    return nil;
}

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
    NSString *strongText = [self textByRemovingNoiseLines:text];
    BOOL (^hasStrong)(NSString *) = ^BOOL(NSString *needle) {
        return [strongText rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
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
    if (has(@"GLFW error") || has(@"Failed to create GL context") || has(@"Could not create GL context") || has(@"EGL_BAD_") || has(@"eglInitialize") || has(@"Failed to initialize GL") || has(@"OpenGL context") || has(@"GL_FRAMEBUFFER_INCOMPLETE") || has(@"GL_FRAMEBUFFER_UNSUPPORTED") || has(@"GL_INVALID_FRAMEBUFFER_OPERATION") || has(@"OpenGL debug message: id=1282")) {
        return result(@"graphics");
    }
    if (has(@"SIGSEGV") || has(@"SIGBUS") || has(@"EXC_BAD_ACCESS") || has(@"EXCEPTION_ACCESS_VIOLATION") || has(@"fatal signal 11") || has(@"fatal signal 10") || has(@"Segmentation fault")) {
        return result(@"native_crash");
    }
    if (hasStrong(@"NoClassDefFoundError") || hasStrong(@"ClassNotFoundException") || hasStrong(@"NoSuchMethodError") || hasStrong(@"NoSuchFieldError") || hasStrong(@"AbstractMethodError") || hasStrong(@"LinkageError")) {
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
    NSArray<NSString *> *lines = [log ?: @"" componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    NSUInteger total = lines.count;

    // Put the first Java exceptions (and their Caused by chain) at the top: the
    // actual missing class is what matters, not the mod list at the end.
    [report appendFormat:@"\n[%@]\n", localize(@"crash.report.key_errors", nil)];
    NSArray<NSDictionary<NSString *, id> *> *blocks = [self keyErrorBlocksInLines:lines];
    if (blocks.count == 0) {
        [report appendFormat:@"%@\n", localize(@"crash.report.key_errors.none", nil)];
    }
    for (NSDictionary<NSString *, id> *block in blocks) {
        [report appendFormat:@"--- %@ ---\n", [NSString stringWithFormat:localize(@"crash.report.key_errors.line", nil), [block[@"line"] unsignedLongValue]]];
        for (NSString *line in block[@"lines"]) {
            [report appendString:line];
            [report appendString:@"\n"];
        }
    }

    const NSUInteger headCount = 120;
    const NSUInteger tailCount = 400;
    [report appendFormat:@"\n[%@]\n", localize(@"crash.report.log", nil)];
    if (total <= headCount + tailCount) {
        for (NSString *line in lines) {
            [report appendString:line];
            [report appendString:@"\n"];
        }
        return report;
    }
    [report appendFormat:@"%@\n", [NSString stringWithFormat:localize(@"crash.report.log.summary", nil),
        (unsigned long)total, (unsigned long)headCount, (unsigned long)tailCount]];
    for (NSUInteger i = 0; i < headCount; i++) {
        [report appendString:lines[i]];
        [report appendString:@"\n"];
    }
    [report appendFormat:@"\n%@\n", [NSString stringWithFormat:localize(@"crash.report.log.omitted", nil),
        (unsigned long)(total - headCount - tailCount)]];
    for (NSUInteger i = total - tailCount; i < total; i++) {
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
    NSString *firstError = [self firstKeyErrorLineFromLog:log];
    if (firstError.length) {
        if (firstError.length > 220) firstError = [[firstError substringToIndex:220] stringByAppendingString:@"…"];
        [message appendFormat:@"\n%@\n%@", localize(@"crash.report.key_errors", nil), firstError];
    }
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
