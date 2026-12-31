#import <UIKit/UIKit.h>

@class ModpackAPI;

FOUNDATION_EXPORT NSNotificationName const PLDownloadTaskDidChangeNotification;

@interface MinecraftResourceDownloadTask : NSObject
@property NSProgress *progress, *textProgress;
@property NSMutableArray *fileList, *progressList;
@property NSMutableDictionary* metadata;
// Human readable name shown in the download list (version id, file name...)
@property(nonatomic, copy) NSString *displayName;
@property(nonatomic, copy) void(^handleError)(void);

// The download the launcher is currently running (nil when idle).
+ (instancetype)activeDownloadTask;

- (NSURLSessionDownloadTask *)createDownloadTask:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha altName:(NSString *)altName toPath:(NSString *)path;
- (void)finishDownloadWithErrorString:(NSString *)error;

- (void)downloadVersion:(NSDictionary *)version;
- (void)downloadModpackFromAPI:(ModpackAPI *)api detail:(NSDictionary *)modDetail atIndex:(NSUInteger)selectedVersion;
- (void)downloadModpackFromPackage:(NSString *)packagePath;
- (void)downloadSingleFile:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha name:(NSString *)name toPath:(NSString *)path;
// Drops the placeholder byte once every file of the download has registered
// its size. Without this the aggregate progress never reaches 100%.
- (void)finishPreparingDownload;
// Cancels the running download and invokes handleError on the main thread so
// the launcher can restore its UI.
- (void)cancelDownload;

@end
