#import <UIKit/UIKit.h>

NSMutableArray<NSDictionary *> *localVersionList, *remoteVersionList;

@interface LauncherNavigationController : UINavigationController

@property(nonatomic) UIProgressView *progressViewMain, *progressViewSub;
@property(nonatomic) UILabel* progressText;

- (void)enterModInstallerWithPath:(NSString *)path hitEnterAfterWindowShown:(BOOL)hitEnter;
- (void)fetchLocalVersionList;
- (void)fetchRemoteVersionList;
- (void)setInteractionEnabled:(BOOL)enable forDownloading:(BOOL)downloading;
- (BOOL)isVersionInstalled:(NSString *)versionId;
- (void)reloadProfileList;

// Download center: install without launching.
- (void)installGameVersion:(NSDictionary *)version;
- (void)installModrinthFile:(NSDictionary *)file toFolder:(NSString *)folder;

// Invoked after an install-only download finishes successfully (e.g. to chain a loader install).
@property(nonatomic, copy) void (^installCompletion)(void);

@end
