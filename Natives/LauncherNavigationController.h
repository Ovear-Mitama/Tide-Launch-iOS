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
- (void)enterCustomControls;
- (void)performInstallOrShowDetails:(id)sender;
- (void)playGame:(id)sender;
- (void)showDownloadProgress:(id)sender;

// Download center: install without launching.
- (void)installGameVersion:(NSDictionary *)version;
- (void)installModrinthFile:(NSDictionary *)file toFolder:(NSString *)folder;
- (void)installModpackPackage:(NSString *)packagePath;
// Makes sure a profile exists for an installed version and selects it.
- (void)ensureProfileForInstalledVersion:(NSString *)versionId;

// Invoked after an install-only download finishes successfully (e.g. to chain a loader install).
@property(nonatomic, copy) void (^installCompletion)(void);
@property(nonatomic, copy) NSString *installOnlyTitle;

@end
