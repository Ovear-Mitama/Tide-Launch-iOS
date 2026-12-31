#include <CommonCrypto/CommonDigest.h>

#import <objc/runtime.h>

#import "installer/modpack/ModpackAPI.h"
#import "installer/modpack/ModrinthAPI.h"
#import "UnzipKit.h"
#import "DownloadMirror.h"
#import "AFNetworking.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "MinecraftResourceDownloadTask.h"
#import "MinecraftResourceUtils.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

// KVO context for pumping a file's progress from a retry download task.
static void *PLDownloadBytesContext = &PLDownloadBytesContext;
// Number of times a failed file download is retried before giving up.
static const NSInteger PLDownloadMaxRetry = 3;

NSNotificationName const PLDownloadTaskDidChangeNotification = @"PLDownloadTaskDidChangeNotification";
// Weak reference to the download currently driven by the launcher, exposed to
// the download list so it can show live progress and a cancel button.
static __weak MinecraftResourceDownloadTask *PLActiveDownloadTask = nil;

@interface MinecraftResourceDownloadTask ()
@property AFURLSessionManager* manager;
@property(nonatomic) BOOL terminated;
@end

@implementation MinecraftResourceDownloadTask

- (instancetype)init {
    self = [super init];
    PLActiveDownloadTask = self;
    // TODO: implement background download
    NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration defaultSessionConfiguration];
    configuration.timeoutIntervalForRequest = 86400;
    // Multi-threaded download: raise the per-host connection limit so many files
    // (assets/libraries) download concurrently. Configurable in Settings.
    NSInteger threads = getPrefInt(@"download.thread_count");
    if (threads < 1) threads = 64;
    configuration.HTTPMaximumConnectionsPerHost = threads;
    //backgroundSessionConfigurationWithIdentifier:@"net.kdt.pojavlauncher.downloadtask"];
    self.manager = [[AFURLSessionManager alloc] initWithSessionConfiguration:configuration];
    // Segmented range requests read raw bytes, not JSON.
    self.manager.responseSerializer = [AFHTTPResponseSerializer serializer];
    self.fileList = [NSMutableArray new];
    self.progressList = [NSMutableArray new];
    return self;
}

+ (instancetype)activeDownloadTask {
    return PLActiveDownloadTask;
}

// Add file to the queue
- (NSURLSessionDownloadTask *)createDownloadTask:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha altName:(NSString *)altName toPath:(NSString *)path success:(void (^)())success {
    BOOL fileExists = [NSFileManager.defaultManager fileExistsAtPath:path];
    // logSuccess?
    if (fileExists && [self checkSHA:sha forFile:path altName:altName]) {
        if (success) success();
        return nil;
    }

    NSString *name = altName ?: path.lastPathComponent;
    NSArray<NSString *> *urls = [DownloadMirror candidateURLStringsForURLString:url];
    if (urls.count == 0) urls = url.length ? @[url] : @[];

    // Everything a download attempt needs, so a failed attempt can be restarted
    // with a brand-new task while keeping the SAME per-file progress object.
    NSMutableDictionary *ctx = [NSMutableDictionary dictionary];
    ctx[@"urls"] = urls;
    ctx[@"urlIndex"] = @0;
    ctx[@"size"] = @(size);
    ctx[@"sha"] = sha ?: @"";
    ctx[@"name"] = name;
    ctx[@"altName"] = altName ?: @"";
    ctx[@"path"] = path;
    ctx[@"attempt"] = @0;
    ctx[@"registered"] = @NO;
    if (success) ctx[@"success"] = success;

    return [self pl_startAttempt:ctx];
}

// Registers a file's progress with the aggregate progress exactly once. The
// manager's downloadProgressForTask object is kept as the (stable) child so the
// per-file progress list and retry pumping stay consistent.
- (void)pl_registerProgress:(NSMutableDictionary *)ctx task:(NSURLSessionDownloadTask *)task size:(NSInteger)size {
    if ([ctx[@"registered"] boolValue]) return;
    ctx[@"registered"] = @YES;
    NSProgress *progress = [self.manager downloadProgressForTask:task];
    ctx[@"progress"] = progress;
    NSUInteger fileSize = size > 0 ? size : 1;
    progress.kind = NSProgressKindFile;
    if (size > 0) progress.totalUnitCount = fileSize;
    [self.progress addChild:progress withPendingUnitCount:fileSize];
    self.progress.totalUnitCount += fileSize;
    self.textProgress.totalUnitCount = self.progress.totalUnitCount;
    NSString *name = ctx[@"name"];
    // fileList/progressList back the progress table view. Downloads register
    // from many background queues, so the two arrays are only mutated on the
    // main thread: UIKit must never observe a half-updated list (which made it
    // request a row past the end of the array: NSRangeException).
    void (^append)(void) = ^{
        [self.progressList addObject:progress];
        [self.fileList addObject:name];
        [[NSNotificationCenter defaultCenter] postNotificationName:PLDownloadTaskDidChangeNotification object:self];
    };
    if (NSThread.isMainThread) append(); else dispatch_async(dispatch_get_main_queue(), append);
}

// Starts (or restarts) one download attempt. On a transient failure it retries up
// to PLDownloadMaxRetry times with a fresh task, pumping the original per-file
// progress from the new task's received-byte count so overall progress is stable.
- (NSURLSessionDownloadTask *)pl_startAttempt:(NSMutableDictionary *)ctx {
    NSInteger attempt = [ctx[@"attempt"] integerValue] + 1;
    ctx[@"attempt"] = @(attempt);
    NSString *name = ctx[@"name"];
    NSString *path = ctx[@"path"];
    NSString *sha = ctx[@"sha"];
    NSString *altName = [ctx[@"altName"] length] ? ctx[@"altName"] : nil;
    NSUInteger size = [ctx[@"size"] unsignedLongValue];
    NSArray<NSString *> *urls = ctx[@"urls"];
    NSUInteger urlIndex = [ctx[@"urlIndex"] unsignedIntegerValue];
    if (urlIndex >= urls.count) urlIndex = 0;
    NSString *sourceURL = urls.count ? urls[urlIndex] : nil;
    if (![ctx[@"forceSingle"] boolValue] && size >= (8 * 1024 * 1024) && sourceURL != nil &&
        [DownloadMirror mirrorURLStringForURLString:sourceURL] != nil) {
        // PCL2-style multi-threaded download: split a large file into ranged chunks.
        return [self pl_startSegmentedAttempt:ctx];
    }
    NSURLRequest *request = sourceURL ? [NSURLRequest requestWithURL:[NSURL URLWithString:sourceURL]] : nil;
    void (^success)(void) = ctx[@"success"];
    __weak typeof(self) weakSelf = self;
    __block NSURLSessionDownloadTask *task;
    task = [self.manager downloadTaskWithRequest:request progress:nil
    destination:^NSURL * _Nonnull(NSURL * _Nonnull targetPath, NSURLResponse * _Nonnull response) {
        NSLog(@"[MCDL] Downloading %@ (attempt %ld)", name, (long)attempt);
        typeof(self) strongSelf = weakSelf;
        if (strongSelf && !size) {
            [strongSelf pl_registerProgress:ctx task:task size:response.expectedContentLength];
        }
        [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        return [NSURL fileURLWithPath:path];
    } completionHandler:^(NSURLResponse * _Nonnull response, NSURL * _Nullable filePath, NSError * _Nullable error) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (attempt > 1) {
            @try { [task removeObserver:strongSelf forKeyPath:@"countOfBytesReceived" context:PLDownloadBytesContext]; } @catch (id e) {}
        }
        if (strongSelf.progress.cancelled) {
            // Ignore any further errors
        } else if (error != nil || ![strongSelf checkSHA:sha forFile:path altName:altName]) {
            // Rotate to the next mirror/official URL before giving up on this file.
            NSUInteger nextIndex = [ctx[@"urlIndex"] unsignedIntegerValue] + 1;
            BOOL switchedSource = nextIndex < [ctx[@"urls"] count];
            if (switchedSource) {
                ctx[@"urlIndex"] = @(nextIndex);
                ctx[@"attempt"] = @0;
                NSLog(@"[MCDL] Switching download source for %@ (source %lu)", name, (unsigned long)nextIndex);
            }
            if (switchedSource || attempt <= PLDownloadMaxRetry) {
                if (!switchedSource) NSLog(@"[MCDL] Retry %ld/%ld for %@", (long)attempt, (long)PLDownloadMaxRetry, name);
                NSURLSessionDownloadTask *retryTask = [strongSelf pl_startAttempt:ctx];
                if (retryTask) {
                    objc_setAssociatedObject(retryTask, @"pumpProgress", ctx[@"progress"], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [retryTask addObserver:strongSelf forKeyPath:@"countOfBytesReceived" options:0 context:PLDownloadBytesContext];
                    [retryTask resume];
                }
                return;
            }
            if (error != nil) {
                [strongSelf finishDownloadWithError:error file:name];
            } else {
                [strongSelf finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to verify file %@: SHA1 mismatch", path.lastPathComponent]];
            }
        } else {
            NSProgress *progress = ctx[@"progress"];
            progress.totalUnitCount = progress.completedUnitCount;
            if (success) success();
        }
    }];

    if (size && task) {
        [self pl_registerProgress:ctx task:task size:size];
    }
    return task;
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == PLDownloadBytesContext) {
        NSURLSessionDownloadTask *task = object;
        NSProgress *progress = objc_getAssociatedObject(task, @"pumpProgress");
        progress.completedUnitCount = task.countOfBytesReceived;
    } else {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

#pragma mark - Segmented download for large files

// Splits a large file into 4 ranged chunks downloaded concurrently, then merges
// them into the destination. On any error the next mirror/official URL is tried.
- (NSURLSessionDownloadTask *)pl_startSegmentedAttempt:(NSMutableDictionary *)ctx {
    NSArray<NSString *> *urls = ctx[@"urls"];
    NSUInteger urlIndex = [ctx[@"urlIndex"] unsignedIntegerValue];
    if (urlIndex >= urls.count) urlIndex = 0;
    NSString *sourceURL = urls.count ? urls[urlIndex] : nil;
    NSString *path = ctx[@"path"];
    NSString *name = ctx[@"name"];
    NSString *sha = ctx[@"sha"];
    NSUInteger size = [ctx[@"size"] unsignedLongValue];
    void (^success)(void) = ctx[@"success"];
    if (sourceURL == nil || size == 0) {
        ctx[@"forceSingle"] = @YES;
        return [self pl_startAttempt:ctx];
    }

    NSProgress *fileProgress = ctx[@"progress"];
    if (fileProgress == nil) {
        fileProgress = [NSProgress progressWithTotalUnitCount:size];
        fileProgress.kind = NSProgressKindFile;
        ctx[@"progress"] = fileProgress;
        ctx[@"registered"] = @YES;
        [self.progress addChild:fileProgress withPendingUnitCount:size];
        self.progress.totalUnitCount += size;
        self.textProgress.totalUnitCount = self.progress.totalUnitCount;
        void (^append)(void) = ^{
            [self.progressList addObject:fileProgress];
            [self.fileList addObject:name];
            [[NSNotificationCenter defaultCenter] postNotificationName:PLDownloadTaskDidChangeNotification object:self];
        };
        if (NSThread.isMainThread) append(); else dispatch_async(dispatch_get_main_queue(), append);
    }

    static const NSInteger PLSegmentCount = 4;
    NSUInteger chunk = (size + PLSegmentCount - 1) / PLSegmentCount;
    NSMutableArray<NSDictionary *> *segments = [NSMutableArray new];
    NSMutableArray<NSNumber *> *received = [NSMutableArray new];
    NSMutableArray<NSURLSessionDataTask *> *tasks = [NSMutableArray new];
    for (NSInteger i = 0; i < PLSegmentCount; i++) {
        NSUInteger start = chunk * i;
        if (start >= size) break;
        NSUInteger length = MIN(chunk, size - start);
        NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"plseg_%@_%ld.part", NSUUID.UUID.UUIDString, (long)i]];
        [segments addObject:@{@"start": @(start), @"length": @(length), @"tmp": tmp}];
        [received addObject:@0];
    }

    NSMutableDictionary *attempt = [NSMutableDictionary dictionary];
    attempt[@"failed"] = @NO;
    attempt[@"received"] = received;
    attempt[@"tasks"] = tasks;
    attempt[@"segments"] = segments;
    attempt[@"fileProgress"] = fileProgress;
    attempt[@"completed"] = @0;
    attempt[@"sha"] = sha ?: @"";
    attempt[@"altName"] = ctx[@"altName"] ?: @"";
    if (success) attempt[@"success"] = success;

    void (^failAttempt)(NSString *) = ^(NSString *reason) {
        if (self.progress.cancelled || self.terminated) return;
        @synchronized (attempt) {
            if ([attempt[@"failed"] boolValue]) return;
            attempt[@"failed"] = @YES;
        }
        for (NSURLSessionDataTask *t in tasks) [t cancel];
        for (NSDictionary *seg in segments) [NSFileManager.defaultManager removeItemAtPath:seg[@"tmp"] error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.progress.cancelled || self.terminated) return;
            [NSFileManager.defaultManager removeItemAtPath:path error:nil];
            NSUInteger nextIndex = urlIndex + 1;
            if (nextIndex < urls.count) {
                ctx[@"urlIndex"] = @(nextIndex);
                NSLog(@"[MCDL] Switching download source for %@ (source %lu) after: %@", name, (unsigned long)nextIndex, reason);
                [self pl_startSegmentedAttempt:ctx];
            } else {
                [self finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to download %@: %@", name, reason]];
            }
        });
    };

    [segments enumerateObjectsUsingBlock:^(NSDictionary *seg, NSUInteger idx, BOOL *stop) {
        NSUInteger start = [seg[@"start"] unsignedLongValue];
        NSUInteger length = [seg[@"length"] unsignedLongValue];
        NSString *tmp = seg[@"tmp"];
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:sourceURL]];
        req.timeoutInterval = 30;
        [req setValue:[NSString stringWithFormat:@"bytes=%lu-%lu", (unsigned long)start, (unsigned long)(start + length - 1)] forHTTPHeaderField:@"Range"];
        NSURLSessionDataTask *dataTask = [self.manager dataTaskWithRequest:req uploadProgress:nil downloadProgress:^(NSProgress * _Nonnull downloadProgress) {
            @synchronized (attempt) {
                if ([attempt[@"failed"] boolValue]) return;
                NSMutableArray<NSNumber *> *rec = attempt[@"received"];
                NSUInteger got = (NSUInteger)MAX((int64_t)0, downloadProgress.completedUnitCount);
                if (got > length) got = length;
                if (got > [rec[idx] unsignedLongValue]) {
                    rec[idx] = @(got);
                    NSUInteger total = 0;
                    for (NSNumber *n in rec) total += [n unsignedLongValue];
                    NSProgress *prog = attempt[@"fileProgress"];
                    if (total > prog.totalUnitCount) total = (NSUInteger)prog.totalUnitCount;
                    prog.completedUnitCount = total;
                }
            }
        } completionHandler:^(NSURLResponse * _Nonnull response, id _Nullable responseObject, NSError * _Nullable error) {
            if ([attempt[@"failed"] boolValue] || self.progress.cancelled || self.terminated) return;
            NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            NSData *data = [responseObject isKindOfClass:NSData.class] ? responseObject : nil;
            if (error != nil || status != 206 || data.length != length) {
                NSString *reason = error ? error.localizedDescription :
                    [NSString stringWithFormat:@"HTTP %ld, segment %lu/%lu", (long)status, (unsigned long)data.length, (unsigned long)length];
                failAttempt(reason);
                return;
            }
            if (![data writeToFile:tmp atomically:YES]) {
                failAttempt(@"Unable to write temporary file");
                return;
            }
            @synchronized (attempt) {
                if ([attempt[@"failed"] boolValue]) return;
                NSMutableArray<NSNumber *> *rec = attempt[@"received"];
                rec[idx] = @(length);
                NSUInteger total = 0;
                for (NSNumber *n in rec) total += [n unsignedLongValue];
                NSProgress *prog = attempt[@"fileProgress"];
                if (total > prog.totalUnitCount) total = (NSUInteger)prog.totalUnitCount;
                prog.completedUnitCount = total;
                NSInteger completed = [attempt[@"completed"] integerValue] + 1;
                attempt[@"completed"] = @(completed);
                if (completed < (NSInteger)segments.count) return;
            }
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
                [NSFileManager.defaultManager removeItemAtPath:path error:nil];
                if (![NSFileManager.defaultManager createFileAtPath:path contents:[NSData data] attributes:nil]) {
                    failAttempt(@"Unable to create destination file");
                    return;
                }
                NSFileHandle *out = [NSFileHandle fileHandleForWritingAtPath:path];
                for (NSDictionary *seg in segments) {
                    NSData *d = [NSData dataWithContentsOfFile:seg[@"tmp"]];
                    if (d == nil) { [out closeFile]; failAttempt(@"Missing segment file"); return; }
                    [out writeData:d];
                    [NSFileManager.defaultManager removeItemAtPath:seg[@"tmp"] error:nil];
                }
                [out closeFile];
                NSString *altName = [attempt[@"altName"] length] ? attempt[@"altName"] : nil;
                if (![self checkSHA:attempt[@"sha"] forFile:path altName:altName]) {
                    failAttempt([NSString stringWithFormat:@"Failed to verify file %@: SHA1 mismatch", path.lastPathComponent]);
                    return;
                }
                NSProgress *prog = attempt[@"fileProgress"];
                prog.completedUnitCount = prog.totalUnitCount;
                void (^cb)(void) = attempt[@"success"];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (cb) cb();
                });
            });
        }];
        [tasks addObject:dataTask];
    }];

    for (NSURLSessionDataTask *t in tasks) [t resume];
    return nil;
}

- (NSURLSessionDownloadTask *)createDownloadTask:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha altName:(NSString *)altName toPath:(NSString *)path {
    return [self createDownloadTask:url size:size sha:sha altName:altName toPath:path success:nil];
}

- (void)downloadVersionMetadata:(NSDictionary *)version success:(void (^)())success {
    // Download base json
    NSString *versionStr = version[@"id"];
    if ([versionStr isEqualToString:@"latest-release"]) {
        versionStr = getPrefObject(@"internal.latest_version.release");
    } else if ([versionStr isEqualToString:@"latest-snapshot"]) {
        versionStr = getPrefObject(@"internal.latest_version.snapshot");
    }

    NSString *path = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), versionStr];
    // Find it again to resolve latest-*
    version = (id)[MinecraftResourceUtils findVersion:versionStr inList:remoteVersionList];

    void(^completionBlock)(void) = ^{
        self.metadata = parseJSONFromFile(path);
        if (self.metadata[@"NSErrorObject"]) {
            [self finishDownloadWithErrorString:[self.metadata[@"NSErrorObject"] localizedDescription]];
            return;
        }
        if (self.metadata[@"inheritsFrom"]) {
            NSMutableDictionary *inheritsFromDict = parseJSONFromFile([NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), self.metadata[@"inheritsFrom"]]);
            if (inheritsFromDict) {
                [MinecraftResourceUtils processVersion:self.metadata inheritsFrom:inheritsFromDict];
                self.metadata = inheritsFromDict;
            }
        }
        [MinecraftResourceUtils tweakVersionJson:self.metadata];
        success();
    };

    if (!version) {
        // This is likely local version, check if json exists and has inheritsFrom
        NSMutableDictionary *json = parseJSONFromFile(path);
        if (json[@"NSErrorObject"]) {
            [self finishDownloadWithErrorString:[json[@"NSErrorObject"] localizedDescription]];
            return;
        } else if (json[@"inheritsFrom"]) {
            version = (id)[MinecraftResourceUtils findVersion:json[@"inheritsFrom"] inList:remoteVersionList];
            path = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), json[@"inheritsFrom"]];
        } else {
            completionBlock();
            return;
        }
    }

    versionStr = version[@"id"];
    NSString *url = version[@"url"];
    NSString *sha = url.stringByDeletingLastPathComponent.lastPathComponent;
    NSUInteger size = [version[@"size"] unsignedLongLongValue];

    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:nil toPath:path success:completionBlock];
    [task resume];
}

#pragma mark - Minecraft installation

- (void)downloadAssetMetadataWithSuccess:(void (^)())success {
    NSDictionary *assetIndex = self.metadata[@"assetIndex"];
    if (!assetIndex) {
        success();
        return;
    }
    NSString *name = [NSString stringWithFormat:@"assets/indexes/%@.json", assetIndex[@"id"]];
    NSString *path = [@(getenv("GAME_DIR")) stringByAppendingPathComponent:name];
    NSString *url = assetIndex[@"url"];
    NSString *sha = url.stringByDeletingLastPathComponent.lastPathComponent;
    NSUInteger size = [assetIndex[@"size"] unsignedLongLongValue];
    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:name toPath:path success:^{
        self.metadata[@"assetIndexObj"] = parseJSONFromFile(path);
        success();
    }];
    [task resume];
}

- (NSArray *)downloadClientLibraries {
    NSMutableArray *tasks = [NSMutableArray new];
    for (NSDictionary *library in self.metadata[@"libraries"]) {
        NSString *name = library[@"name"];

        NSMutableDictionary *artifact = library[@"downloads"][@"artifact"];
        if (artifact == nil && [name containsString:@":"]) {
            NSLog(@"[MCDL] Unknown artifact object for %@, attempting to generate one", name);
            artifact = [[NSMutableDictionary alloc] init];
            NSString *prefix = library[@"url"] == nil ? @"https://libraries.minecraft.net/" : [library[@"url"] stringByReplacingOccurrencesOfString:@"http://" withString:@"https://"];
            NSArray *libParts = [name componentsSeparatedByString:@":"];
            artifact[@"path"] = [NSString stringWithFormat:@"%1$@/%2$@/%3$@/%2$@-%3$@.jar", [libParts[0] stringByReplacingOccurrencesOfString:@"." withString:@"/"], libParts[1], libParts[2]];
            artifact[@"url"] = [NSString stringWithFormat:@"%@%@", prefix, artifact[@"path"]];
            artifact[@"sha1"] = library[@"checksums"][0];
        }

        NSString *path = [NSString stringWithFormat:@"%s/libraries/%@", getenv("GAME_DIR"), artifact[@"path"]];
        NSString *sha = artifact[@"sha1"];
        NSUInteger size = [artifact[@"size"] unsignedLongLongValue];
        NSString *url = artifact[@"url"];
        if ([library[@"skip"] boolValue]) {
            NSLog(@"[MDCL] Skipped library %@", name);
            continue;
        }

        NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:name toPath:path success:nil];
        if (task) {
            [tasks addObject:task];
        } else if (self.progress.cancelled) {
            return nil;
        }
    }
    return tasks;
}

- (NSArray *)downloadClientAssets {
    NSMutableArray *tasks = [NSMutableArray new];
    NSDictionary *assets = self.metadata[@"assetIndexObj"];
    if (!assets) {
        return @[];
    }
    for (NSString *name in assets[@"objects"]) {
        NSDictionary *object = assets[@"objects"][name];
        NSString *hash = object[@"hash"];
        NSString *pathname = [NSString stringWithFormat:@"%@/%@", [hash substringToIndex:2], hash];
        NSUInteger size = [object[@"size"] unsignedLongLongValue];

        NSString *path;
        if ([assets[@"map_to_resources"] boolValue]) {
            path = [NSString stringWithFormat:@"%s/resources/%@", getenv("GAME_DIR"), name];
        } else {
            path = [NSString stringWithFormat:@"%s/assets/objects/%@", getenv("GAME_DIR"), pathname];
        }

        /* Special case for 1.19+
         * Since 1.19-pre1, setting the window icon on macOS invokes ObjC.
         * However, if an IOException occurs, it won't try to set.
         * We skip downloading the icon file to workaround this. */
        if ([name hasSuffix:@"/minecraft.icns"]) {
            [NSFileManager.defaultManager removeItemAtPath:path error:nil];
            continue;
        }

        NSString *url = [NSString stringWithFormat:@"https://resources.download.minecraft.net/%@", pathname];
        NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:hash altName:name toPath:path success:nil];
        if (task) {
            [tasks addObject:task];
        } else if (self.progress.cancelled) {
            return nil;
        }
    }
    return tasks;
}

- (void)downloadVersion:(NSDictionary *)version {
    [self prepareForDownload];
    NSString *versionId = version[@"id"];
    if ([versionId isKindOfClass:NSString.class] && versionId.length && self.displayName.length == 0) {
        self.displayName = versionId;
    }
    [self downloadVersionMetadata:version success:^{
        [self downloadAssetMetadataWithSuccess:^{
            NSArray *libTasks = [self downloadClientLibraries];
            NSArray *assetTasks = [self downloadClientAssets];
            // Drop the 1 byte we set initially (and finish right away if empty)
            [self finishPreparingDownload];
            if (self.progress.finished) return;
            [libTasks makeObjectsPerformSelector:@selector(resume)];
            [assetTasks makeObjectsPerformSelector:@selector(resume)];
            [self.metadata removeObjectForKey:@"assetIndexObj"];
        }];
    }];
}

#pragma mark - Modpack installation

- (void)downloadModpackFromAPI:(ModpackAPI *)api detail:(NSDictionary *)modDetail atIndex:(NSUInteger)selectedVersion {
    [self prepareForDownload];

    NSString *url = modDetail[@"versionUrls"][selectedVersion];
    NSUInteger size = [modDetail[@"versionSizes"][selectedVersion] unsignedLongLongValue];
    id shaValue = modDetail[@"versionHashes"][selectedVersion];
    NSString *sha = [shaValue isKindOfClass:NSString.class] ? shaValue : nil;
    NSString *name = [[modDetail[@"title"] lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    name = [name stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    if (name.length == 0) name = @"modpack";
    self.displayName = [modDetail[@"title"] isKindOfClass:NSString.class] ? modDetail[@"title"] : name;
    NSString *packagePath = [NSTemporaryDirectory() stringByAppendingFormat:@"/%@.zip", name];

    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:nil toPath:packagePath success:^{
        NSString *path = [NSString stringWithFormat:@"%s/custom_gamedir/%@", getenv("GAME_DIR"), name];
        [api downloader:self submitDownloadTasksFromPackage:packagePath toPath:path];
    }];
    [task resume];
}

// Installs a modpack from a local archive (e.g. a .mrpack picked from Files).
- (void)downloadModpackFromPackage:(NSString *)packagePath {
    [self prepareForDownload];
    self.displayName = packagePath.lastPathComponent;
    NSError *error = nil;
    UZKArchive *archive = [[UZKArchive alloc] initWithPath:packagePath error:&error];
    NSData *indexData = error ? nil : [archive extractDataFromFile:@"modrinth.index.json" error:&error];
    if (error || indexData == nil) {
        [self finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to open modpack package: %@", error.localizedDescription ?: @"modrinth.index.json not found"]];
        return;
    }
    NSDictionary *indexDict = [NSJSONSerialization JSONObjectWithData:indexData options:kNilOptions error:&error];
    if (![indexDict isKindOfClass:NSDictionary.class]) {
        [self finishDownloadWithErrorString:@"Failed to parse modrinth.index.json"];
        return;
    }
    NSString *name = indexDict[@"name"];
    if (![name isKindOfClass:NSString.class] || name.length == 0) name = @"modpack";
    name = [[name lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    name = [name stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    name = [[name componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\?%*|\"<>:"]] componentsJoinedByString:@"_"];
    if (name.length == 0) name = @"modpack";
    self.displayName = name;

    // Work on a copy in a .mrpack-named temp path: the installer removes the package when done.
    NSString *tmpPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"import_%@.mrpack", name]];
    [NSFileManager.defaultManager removeItemAtPath:tmpPath error:nil];
    [NSFileManager.defaultManager copyItemAtPath:packagePath toPath:tmpPath error:&error];
    if (error) {
        [self finishDownloadWithErrorString:error.localizedDescription];
        return;
    }
    NSString *destPath = [NSString stringWithFormat:@"%s/custom_gamedir/%@", getenv("GAME_DIR"), name];
    ModrinthAPI *api = [ModrinthAPI new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [api downloader:self submitDownloadTasksFromPackage:tmpPath toPath:destPath];
    });
}

// Downloads a single file (e.g. a Modrinth mod / resource pack / shader) into a
// target path, with its own aggregate progress. Used by the download center.
- (void)downloadSingleFile:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha name:(NSString *)name toPath:(NSString *)path {
    [self prepareForDownload];
    self.displayName = name;
    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:name toPath:path success:nil];
    // Drop the 1 byte pushed by prepareForDownload.
    [self finishPreparingDownload];
    if (self.progress.finished) return; // Nothing to download (file already present)
    [task resume];
}

#pragma mark - Utilities

- (void)finishPreparingDownload {
    if (self.progress.totalUnitCount <= 0) return;
    self.progress.totalUnitCount--;
    self.textProgress.totalUnitCount = self.progress.totalUnitCount;
    if (self.progress.totalUnitCount == 0) {
        // We have nothing to download, invoke completion observer
        self.progress.totalUnitCount = 1;
        self.progress.completedUnitCount = 1;
        self.textProgress.totalUnitCount = 1;
        self.textProgress.completedUnitCount = 1;
    }
}

- (void)cancelDownload {
    if (self.terminated) return;
    self.terminated = YES;
    [self.progress cancel];
    [self.textProgress cancel];
    [self.manager invalidateSessionCancelingTasks:YES resetSession:NO];
    void (^handler)(void) = [self.handleError copy];
    if (handler) {
        dispatch_async(dispatch_get_main_queue(), handler);
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:PLDownloadTaskDidChangeNotification object:self];
}

- (void)prepareForDownload {
    // Create a fake progress which is used to update completedUnitCount properly
    // (completedUnitCount does not update unless subprogress completes)
    self.textProgress = [NSProgress new];
    self.textProgress.kind = NSProgressKindFile;
    self.textProgress.fileOperationKind = NSProgressFileOperationKindDownloading;
    self.textProgress.totalUnitCount = -1;

    self.progress = [NSProgress new];
    // Push 1 byte so it won't accidentally finish after downloading assets index
    self.progress.totalUnitCount = 1;
    void (^resetLists)(void) = ^{
        [self.fileList removeAllObjects];
        [self.progressList removeAllObjects];
        [[NSNotificationCenter defaultCenter] postNotificationName:PLDownloadTaskDidChangeNotification object:self];
    };
    // Same reason as in pl_registerProgress: only the main thread may touch the
    // arrays shown by the progress table view.
    if (NSThread.isMainThread) resetLists(); else dispatch_sync(dispatch_get_main_queue(), resetLists);
}

- (void)finishDownloadWithErrorString:(NSString *)error {
    if (self.terminated) return;
    self.terminated = YES;
    [self.progress cancel];
    [self.manager invalidateSessionCancelingTasks:YES resetSession:YES];
    void (^handler)(void) = [self.handleError copy];
    // Errors can surface on download queues; the dialog and the UI cleanup
    // must run on the main thread.
    dispatch_async(dispatch_get_main_queue(), ^{
        showDialog(localize(@"Error", nil), error);
        if (handler) handler();
    });
    [[NSNotificationCenter defaultCenter] postNotificationName:PLDownloadTaskDidChangeNotification object:self];
}

- (void)finishDownloadWithError:(NSError *)error file:(NSString *)file {
    NSString *errorStr = [NSString stringWithFormat:localize(@"launcher.mcl.error_download", NULL), file, error.localizedDescription];
    NSLog(@"[MCDL] Error: %@ %@", errorStr, NSThread.callStackSymbols);
    [self finishDownloadWithErrorString:errorStr];
}

// Check SHA of the file
- (BOOL)checkSHAIgnorePref:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName logSuccess:(BOOL)logSuccess {
    if (sha.length == 0) {
        // When sha = skip, only check for file existence
        BOOL existence = [NSFileManager.defaultManager fileExistsAtPath:path];
        if (existence) {
            NSLog(@"[MCDL] Warning: couldn't find SHA for %@, have to assume it's good.", path);
        }
        return existence;
    }

    NSData *data = [NSData dataWithContentsOfFile:path];
    if (data == nil) {
        NSLog(@"[MCDL] SHA1 checker: file doesn't exist: %@", altName ? altName : path.lastPathComponent);
        return NO;
    }

    unsigned char digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *localSHA = [NSMutableString stringWithCapacity:CC_SHA1_DIGEST_LENGTH * 2];
    for(int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [localSHA appendFormat:@"%02x", digest[i]];
    }

    BOOL check = [sha isEqualToString:localSHA];
    if (!check || (getPrefBool(@"general.debug_logging") && logSuccess)) {
        NSLog(@"[MCDL] SHA1 %@ for %@%@",
          (check ? @"passed" : @"failed"), 
          (altName ? altName : path.lastPathComponent),
          (check ? @"" : [NSString stringWithFormat:@" (expected: %@, got: %@)", sha, localSHA]));
    }
    return check;
}

- (BOOL)checkSHA:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName logSuccess:(BOOL)logSuccess {
    if (getPrefBool(@"general.check_sha")) {
        return [self checkSHAIgnorePref:sha forFile:path altName:altName logSuccess:logSuccess];
    } else {
        return [NSFileManager.defaultManager fileExistsAtPath:path];
    }
}

- (BOOL)checkSHA:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName {
    return [self checkSHA:sha forFile:path altName:altName logSuccess:altName==nil];
}

@end
