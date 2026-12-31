#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "authenticator/BaseAuthenticator.h"
#import "AFNetworking.h"
#import "ALTServerConnection.h"
#import "CustomControlsViewController.h"
#import "DownloadProgressViewController.h"
#import "DownloadMirror.h"
#import "DownloadsViewController.h"
#import "LauncherTheme.h"
#import "JavaGUIViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "MinecraftResourceDownloadTask.h"
#import "MinecraftResourceUtils.h"
#import "PickTextField.h"
#import "PLPickerView.h"
#import "PLProfiles.h"
#import "UIKit+AFNetworking.h"
#import "UIKit+hook.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

#import <objc/runtime.h>
#include <sys/time.h>

#define AUTORESIZE_MASKS UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin

static void *ProgressObserverContext = &ProgressObserverContext;

@interface PLDownloadRingButton : UIControl
@end

@implementation PLDownloadRingButton {
    UIImageView *_glyphView;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
            return traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ?
                [UIColor colorWithWhite:0.17 alpha:0.96] : [UIColor colorWithWhite:1.0 alpha:0.96];
        }];
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.24;
        self.layer.shadowRadius = 10;
        self.layer.shadowOffset = CGSizeMake(0, 4);
        self.accessibilityLabel = localize(@"download.list.active", nil);
        self.accessibilityTraits = UIAccessibilityTraitButton;

        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold];
        _glyphView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down" withConfiguration:cfg]];
        _glyphView.tintColor = LauncherTheme.accentColor;
        _glyphView.contentMode = UIViewContentModeCenter;
        [self addSubview:_glyphView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = CGRectGetWidth(self.bounds) / 2.0;
    _glyphView.frame = self.bounds;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.14 animations:^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.9, 0.9) : CGAffineTransformIdentity;
    }];
}

@end

// Slim horizontal progress line pinned to the bottom edge while a task is active.
@interface PLBottomProgressBar : UIView
- (void)setProgress:(CGFloat)progress animated:(BOOL)animated;
@end

@implementation PLBottomProgressBar {
    UIView *_fillView;
    CADisplayLink *_displayLink;
    CGFloat _displayedProgress;
    CGFloat _targetProgress;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [LauncherTheme.accentColor colorWithAlphaComponent:0.18];
        self.layer.cornerRadius = 2;
        self.layer.masksToBounds = YES;
        _fillView = [[UIView alloc] initWithFrame:CGRectZero];
        _fillView.backgroundColor = LauncherTheme.accentColor;
        _fillView.layer.cornerRadius = 2;
        [self addSubview:_fillView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _fillView.frame = CGRectMake(0, 0, CGRectGetWidth(self.bounds) * _displayedProgress, CGRectGetHeight(self.bounds));
}

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated {
    _targetProgress = MIN(1.0, MAX(0.0, progress));
    if (!animated) {
        [_displayLink invalidate];
        _displayLink = nil;
        _displayedProgress = _targetProgress;
        [self setNeedsLayout];
        return;
    }
    if (_displayLink == nil) {
        _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
        [_displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}

- (void)tick:(CADisplayLink *)link {
    CGFloat diff = _targetProgress - _displayedProgress;
    if (fabs(diff) < 0.002) {
        _displayedProgress = _targetProgress;
        [_displayLink invalidate];
        _displayLink = nil;
    } else {
        _displayedProgress += diff * 0.16;
    }
    [self setNeedsLayout];
}

- (void)dealloc {
    [_displayLink invalidate];
}

@end


@interface LauncherNavigationController () <UIDocumentPickerDelegate, UINavigationControllerDelegate, UIPickerViewDataSource, PLPickerViewDelegate, UIPopoverPresentationControllerDelegate> {
}

@property(nonatomic) MinecraftResourceDownloadTask* task;
@property(nonatomic) UINavigationController* progressVC;
@property(nonatomic) NSArray* globalToolbarItems;
@property(nonatomic) PLPickerView* versionPickerView;
@property(nonatomic) PickTextField* versionTextField;
@property(nonatomic) UIButton* buttonInstall;
@property(nonatomic) UIBarButtonItem* buttonInstallItem;
@property(nonatomic) int profileSelectedAt;
@property(nonatomic) BOOL installOnly;
@property(nonatomic) BOOL installOnlyNeedsBaseVersion;
@property(nonatomic) NSString *installOnlySuccessMessage;
@property(nonatomic) NSString *installOnlyVersionId;
@property(nonatomic, strong) PLDownloadRingButton *downloadRingButton;
@property(nonatomic, strong) PLBottomProgressBar *downloadProgressBar;

@end

@implementation LauncherNavigationController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.delegate = self;
    [self setNavigationBarHidden:(self.topViewController == self.viewControllers.firstObject) animated:NO];

    if ([self respondsToSelector:@selector(setNeedsUpdateOfScreenEdgesDeferringSystemGestures)]) {
        [self setNeedsUpdateOfScreenEdgesDeferringSystemGestures];
    }
    UIToolbar *targetToolbar = self.toolbar;
    BOOL hasLiquidGlass = _UISolariumEnabled && _UISolariumEnabled();
    
    if(hasLiquidGlass) {
        self.versionTextField = [[PickTextField alloc] initWithFrame:CGRectMake(0, 0, MIN(self.view.frame.size.width,self.view.frame.size.height)*0.8 - 40, 36)];
        self.progressViewMain = [[UIProgressView alloc] initWithFrame:CGRectMake(20, -5, self.versionTextField.frame.size.width-40, 0)];
    } else {
        self.versionTextField = [[PickTextField alloc] initWithFrame:CGRectMake(4, 4, self.toolbar.frame.size.width * 0.8 - 8, self.toolbar.frame.size.height - 8)];
        self.progressViewMain = [[UIProgressView alloc] initWithFrame:CGRectMake(0, 0, targetToolbar.frame.size.width, 0)];
    }
    [self.versionTextField addTarget:self.versionTextField action:@selector(resignFirstResponder) forControlEvents:UIControlEventEditingDidEndOnExit];
    self.versionTextField.autoresizingMask = AUTORESIZE_MASKS;
    self.versionTextField.placeholder = localize(@"launcher.version_placeholder", nil);
    self.versionTextField.leftView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 40, 40)];
    self.versionTextField.rightView = [[UIImageView alloc] initWithImage:[[UIImage imageNamed:@"SpinnerArrow"] _imageWithSize:CGSizeMake(30, 30)]];
    self.versionTextField.rightView.frame = CGRectMake(0, 0, self.versionTextField.frame.size.height * 0.9, self.versionTextField.frame.size.height * 0.9);
    self.versionTextField.leftViewMode = UITextFieldViewModeAlways;
    self.versionTextField.rightViewMode = UITextFieldViewModeAlways;
    self.versionTextField.textAlignment = NSTextAlignmentCenter;

    self.versionPickerView = [[PLPickerView alloc] init];
    self.versionPickerView.delegate = self;
    self.versionPickerView.dataSource = self;

    [self reloadProfileList];

    self.versionTextField.inputView = self.versionPickerView;
    [self.versionTextField setupDoneButtonWithTarget:self action:@selector(versionClosePicker)];

    UIView *textFieldContainer = nil;
    if(hasLiquidGlass) {
        textFieldContainer = [[UIView alloc] initWithFrame:self.versionTextField.frame];
        [textFieldContainer addSubview:self.progressViewMain];
        self.buttonInstallItem = [[UIBarButtonItem alloc] initWithTitle:localize(@"Play", nil)
                                                                  style:UIBarButtonItemStylePlain
                                                                 target:self
                                                                 action:@selector(playGame:)];
        self.buttonInstallItem.enabled = NO;
        self.buttonInstallItem.tintColor = UIColor.whiteColor;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.buttonInstallItem.buttonGlassView.backgroundColor = [LauncherTheme.accentColor colorWithAlphaComponent:0.85];
        });
        [textFieldContainer addSubview:self.versionTextField];
        UIBarButtonItem *textFieldItem = [[UIBarButtonItem alloc] initWithCustomView:textFieldContainer];
        self.globalToolbarItems = @[
            textFieldItem,
            self.buttonInstallItem,
        ];
    } else {
        self.buttonInstall = [UIButton buttonWithType:UIButtonTypeSystem];
        setButtonPointerInteraction(self.buttonInstall);
        [self.buttonInstall setTitle:localize(@"Play", nil) forState:UIControlStateNormal];
        self.buttonInstall.autoresizingMask = AUTORESIZE_MASKS;
        // Launch button: solid blue, rounded, bold white title
        self.buttonInstall.backgroundColor = LauncherTheme.accentColor;
        self.buttonInstall.layer.cornerRadius = 8;
        self.buttonInstall.titleLabel.font = [UIFont boldSystemFontOfSize:17];
        self.buttonInstall.frame = CGRectMake(self.toolbar.frame.size.width * 0.8, 4, self.toolbar.frame.size.width * 0.2, self.toolbar.frame.size.height - 8);
        self.buttonInstall.tintColor = UIColor.whiteColor;
        self.buttonInstall.enabled = NO;
        [self.buttonInstall addTarget:self action:@selector(playGame:) forControlEvents:UIControlEventPrimaryActionTriggered];
        [targetToolbar addSubview:self.progressViewMain];
        [targetToolbar addSubview:self.versionTextField];
        [targetToolbar addSubview:self.buttonInstall];
    }
    
    self.progressViewMain.autoresizingMask = AUTORESIZE_MASKS;
    self.progressViewMain.hidden = YES;
    self.progressText = [[UILabel alloc] initWithFrame:self.versionTextField.frame];
    self.progressText.adjustsFontSizeToFitWidth = YES;
    self.progressText.autoresizingMask = AUTORESIZE_MASKS;
    self.progressText.font = [self.progressText.font fontWithSize:16];
    self.progressText.textAlignment = NSTextAlignmentCenter;
    self.progressText.userInteractionEnabled = NO;
    
    if(hasLiquidGlass) {
        [textFieldContainer addSubview:self.progressText];
    } else {
        [targetToolbar addSubview:self.progressText];
    }

    [self setupDownloadRingButton];
    [self fetchRemoteVersionList];
    [NSNotificationCenter.defaultCenter addObserver:self
        selector:@selector(receiveNotification:) 
        name:@"InstallModpack"
        object:nil];

    if ([BaseAuthenticator.current isKindOfClass:MicrosoftAuthenticator.class]) {
        // Perform token refreshment on startup
        [self setInteractionEnabled:NO forDownloading:NO];
        id callback = ^(id status, BOOL success) {
            status = [status description];
            self.progressText.text = status;
            if (status == nil) {
                [self setInteractionEnabled:YES forDownloading:NO];
            } else if (!success) {
                showDialog(localize(@"Error", nil), status);
            }
        };
        [BaseAuthenticator.current refreshTokenWithCallback:callback];
    }
}

- (void)setViewControllers:(NSArray<UIViewController *> *)viewControllers animated:(BOOL)animated {
    [super setViewControllers:viewControllers animated:animated];
    if (!viewControllers.firstObject.toolbarItems && self.globalToolbarItems) {
        viewControllers.firstObject.toolbarItems = self.globalToolbarItems;
    }
}

- (BOOL)isVersionInstalled:(NSString *)versionId {
    NSString *localPath = [NSString stringWithFormat:@"%s/versions/%@", getenv("GAME_DIR"), versionId];
    BOOL isDirectory;
    [NSFileManager.defaultManager fileExistsAtPath:localPath isDirectory:&isDirectory];
    return isDirectory;
}

- (void)fetchLocalVersionList {
    if (!localVersionList) {
        localVersionList = [NSMutableArray new];
    }
    [localVersionList removeAllObjects];

    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *versionPath = [NSString stringWithFormat:@"%s/versions/", getenv("GAME_DIR")];
    NSArray *list = [fileManager contentsOfDirectoryAtPath:versionPath error:Nil];
    for (NSString *versionId in list) {
        if (![self isVersionInstalled:versionId]) continue;
        [localVersionList addObject:@{
            @"id": versionId,
            @"type": @"custom"
        }];
    }
}

- (void)fetchRemoteVersionList {
    [(id)(self.buttonInstall ?: self.buttonInstallItem) setEnabled:NO];
    remoteVersionList = @[
        @{@"id": @"latest-release", @"type": @"release"},
        @{@"id": @"latest-snapshot", @"type": @"snapshot"}
    ].mutableCopy;

    NSArray<NSString *> *urls = [DownloadMirror candidateURLStringsForURLString:@"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"];
    [self pl_fetchManifestFromURLs:urls index:0];
}

- (void)pl_fetchManifestFromURLs:(NSArray<NSString *> *)urls index:(NSUInteger)index {
    id button = self.buttonInstall ?: self.buttonInstallItem;
    if (index >= urls.count) {
        [button setEnabled:YES];
        return;
    }
    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    __weak typeof(self) weakSelf = self;
    [manager GET:urls[index] parameters:nil headers:nil progress:nil success:^(NSURLSessionTask *task, NSDictionary *responseObject) {
        if (![responseObject isKindOfClass:NSDictionary.class] || ![responseObject[@"versions"] isKindOfClass:NSArray.class]) {
            [weakSelf pl_fetchManifestFromURLs:urls index:index + 1];
            return;
        }
        [remoteVersionList addObjectsFromArray:responseObject[@"versions"]];
        NSDebugLog(@"[VersionList] Got %d versions", remoteVersionList.count);
        setPrefObject(@"internal.latest_version", responseObject[@"latest"]);
        [button setEnabled:YES];
    } failure:^(NSURLSessionTask *operation, NSError *error) {
        NSDebugLog(@"[VersionList] Warning: Unable to fetch version list from %@: %@", urls[index], error.localizedDescription);
        [weakSelf pl_fetchManifestFromURLs:urls index:index + 1];
    }];
}

// Invoked by: startup, instance change event
- (void)reloadProfileList {
    // Reload local version list
    [self fetchLocalVersionList];
    // Reload launcher_profiles.json
    [PLProfiles updateCurrent];
    [self syncProfilesWithInstalledVersions];
    [self.versionPickerView reloadAllComponents];
    // Reload selected profile info
    self.profileSelectedAt = [PLProfiles.current.profiles.allKeys indexOfObject:PLProfiles.current.selectedProfileName];
    if (self.profileSelectedAt == -1) {
        // This instance has no profiles?
        return;
    }
    [self.versionPickerView selectRow:self.profileSelectedAt inComponent:0 animated:NO];
    [self pickerView:self.versionPickerView didSelectRow:self.profileSelectedAt inComponent:0];
}

#pragma mark - Options
- (void)enterCustomControls {
    CustomControlsViewController *vc = [[CustomControlsViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.setDefaultCtrl = ^(NSString *name){
        setPrefObject(@"control.default_ctrl", name);
    };
    vc.getDefaultCtrl = ^{
        return getPrefObject(@"control.default_ctrl");
    };
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)enterModInstaller {
    UIDocumentPickerViewController *documentPicker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[[UTType typeWithMIMEType:@"application/java-archive"]]
        asCopy:YES];
    documentPicker.delegate = self;
    documentPicker.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:documentPicker animated:YES completion:nil];
}

- (void)enterModInstallerWithPath:(NSString *)path hitEnterAfterWindowShown:(BOOL)hitEnter {
    JavaGUIViewController *vc = [[JavaGUIViewController alloc] init];
    vc.filepath = path;
    vc.hitEnterAfterWindowShown = hitEnter;
    if (!vc.requiredJavaVersion) {
        return;
    }
    [self invokeAfterJITEnabled:^{
        vc.modalPresentationStyle = UIModalPresentationFullScreen;
        NSLog(@"[ModInstaller] launching %@", vc.filepath);
        [self presentViewController:vc animated:YES completion:nil];
    }];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentAtURL:(NSURL *)url {
    [self enterModInstallerWithPath:url.path hitEnterAfterWindowShown:NO];
}

- (void)setupDownloadRingButton {
    if (self.downloadRingButton) {
        return;
    }
    PLDownloadRingButton *ring = [[PLDownloadRingButton alloc] initWithFrame:CGRectMake(0, 0, 42, 42)];
    ring.translatesAutoresizingMaskIntoConstraints = NO;
    [ring addTarget:self action:@selector(showDownloadProgress:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:ring];
    [NSLayoutConstraint activateConstraints:@[
        [ring.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-12],
        [ring.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [ring.widthAnchor constraintEqualToConstant:42],
        [ring.heightAnchor constraintEqualToConstant:42],
    ]];
    ring.hidden = YES;
    self.downloadRingButton = ring;

    PLBottomProgressBar *bar = [[PLBottomProgressBar alloc] initWithFrame:CGRectZero];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.hidden = YES;
    [self.view addSubview:bar];
    [NSLayoutConstraint activateConstraints:@[
        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-14],
        [bar.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-8],
        [bar.heightAnchor constraintEqualToConstant:4],
    ]];
    self.downloadProgressBar = bar;
}

#pragma mark - Navigation bar visibility

// The launcher home page is chrome-free: the native navigation bar only shows
// up on pushed pages, where it carries the back button and title.
- (void)navigationController:(UINavigationController *)navigationController willShowViewController:(UIViewController *)viewController animated:(BOOL)animated {
    BOOL isHome = (viewController == navigationController.viewControllers.firstObject);
    [navigationController setNavigationBarHidden:isHome animated:animated];
}

- (void)setTask:(MinecraftResourceDownloadTask *)task {
    _task = task;
    if (task == nil) {
        self.downloadRingButton.hidden = YES;
        [self.downloadProgressBar setProgress:0 animated:NO];
        self.downloadProgressBar.hidden = YES;
        return;
    }
    self.downloadRingButton.hidden = NO;
    self.downloadProgressBar.hidden = NO;
    [self.downloadProgressBar setProgress:task.progress.fractionCompleted animated:NO];
    self.downloadRingButton.transform = CGAffineTransformMakeScale(0.55, 0.55);
    self.downloadRingButton.alpha = 0;
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.68 initialSpringVelocity:0.7 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.downloadRingButton.transform = CGAffineTransformIdentity;
        self.downloadRingButton.alpha = 1;
    } completion:nil];
}

- (void)setInteractionEnabled:(BOOL)enabled forDownloading:(BOOL)downloading {
    self.versionTextField.alpha = enabled ? 1 : 0.2;
    self.versionTextField.enabled = enabled;
    self.progressViewMain.hidden = enabled;
    self.progressText.text = nil;
    if (downloading) {
        if(self.buttonInstall) {
            [self.buttonInstall setTitle:localize(enabled ? @"Play" : @"Details", nil) forState:UIControlStateNormal];
            self.buttonInstall.enabled = YES;
        } else {
            self.buttonInstallItem.title = localize(enabled ? @"Play" : @"Details", nil);
            self.buttonInstallItem.enabled = YES;
        }
    } else {
        self.buttonInstall.enabled = enabled;
        self.buttonInstallItem.enabled = enabled;
    }
    UIApplication.sharedApplication.idleTimerDisabled = !enabled;
}

- (void)launchMinecraft:(UIButton *)sender {
    if (self.task) return;
    if (!self.versionTextField.hasText) {
        [self.versionTextField becomeFirstResponder];
        return;
    }

    if (BaseAuthenticator.current == nil) {
        // Present the account selector if none selected
        UIViewController *view = [(UINavigationController *)self.splitViewController.viewControllers[0]
        viewControllers][0];
        [view performSelector:@selector(selectAccount:) withObject:sender];
        return;
    }

    // A real launch must never be treated as an install-only (download center) task
    self.installOnly = NO;
    self.installOnlySuccessMessage = nil;
    self.installOnlyVersionId = nil;
    self.installCompletion = nil;
    [self setInteractionEnabled:NO forDownloading:YES];

    NSString *versionId = PLProfiles.current.profiles[self.versionTextField.text][@"lastVersionId"];
    NSDictionary *object = [remoteVersionList filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"(id == %@)", versionId]].firstObject;
    if (!object) {
        object = @{
            @"id": versionId,
            @"type": @"custom"
        };
    }

    self.task = [MinecraftResourceDownloadTask new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        __weak LauncherNavigationController *weakSelf = self;
        self.task.handleError = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf cleanupAfterDownload];
            });
        };
        [self.task downloadVersion:object];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progressViewMain.observedProgress = self.task.progress;
            [self.task.progress addObserver:self
                forKeyPath:@"fractionCompleted"
                options:NSKeyValueObservingOptionInitial
                context:ProgressObserverContext];
        });
    });
}

- (void)playGame:(id)sender {
    if (self.task) return;
    if ([sender isKindOfClass:UIBarButtonItem.class]) {
        sender = ((UIBarButtonItem *)sender).buttonGlassView;
    }
    [self launchMinecraft:sender];
}

- (void)showDownloadProgress:(id)sender {
    if (!self.task) return;
    BOOL usesBarButtonItem = [sender isKindOfClass:UIBarButtonItem.class];
    if (!self.progressVC) {
        UIViewController *vc = [[DownloadProgressViewController alloc] initWithTask:self.task];
        self.progressVC = [[UINavigationController alloc] initWithRootViewController:vc];
        self.progressVC.modalPresentationStyle = UIModalPresentationPopover;
    } else if (self.progressVC.popoverPresentationController._isDismissing) {
        // FIXME: stock bug? it crashes when users dismisses and presents this vc too fast
        // "UIPopoverPresentationController () should have a non-nil sourceView or barButtonItem set before the presentation occurs."
        return;
    }

    if (usesBarButtonItem) {
        self.progressVC.popoverPresentationController.barButtonItem = sender;
    } else {
        self.progressVC.popoverPresentationController.sourceView = sender;
    }
    [self presentViewController:self.progressVC animated:YES completion:nil];
}

- (void)performInstallOrShowDetails:(id)sender {
    if (self.task) {
        [self showDownloadProgress:sender];
    } else {
        [self playGame:sender];
    }
}

// Restores the launcher after a download failed or was cancelled. Must run on
// the main thread.
- (void)cleanupAfterDownload {
    if (self.progressVC) {
        if (self.progressVC.presentingViewController) {
            [self.progressVC dismissViewControllerAnimated:NO completion:nil];
        }
        self.progressVC = nil;
    }
    self.progressViewMain.observedProgress = nil;
    self.progressText.text = nil;
    self.installOnly = NO;
    self.installOnlyNeedsBaseVersion = NO;
    self.installOnlySuccessMessage = nil;
    self.installOnlyVersionId = nil;
    self.installOnlyTitle = nil;
    self.installCompletion = nil;
    self.task = nil;
    [self setInteractionEnabled:YES forDownloading:YES];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context != ProgressObserverContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }

    // Calculate download speed and ETA
    static CGFloat lastMsTime;
    static NSUInteger lastSecTime, lastCompletedUnitCount;
    NSProgress *progress = self.task.textProgress;
    struct timeval tv;
    gettimeofday(&tv, NULL); 
    NSInteger completedUnitCount = self.task.progress.totalUnitCount * self.task.progress.fractionCompleted;
    progress.completedUnitCount = completedUnitCount;
    if (lastSecTime < tv.tv_sec) {
        CGFloat currentTime = tv.tv_sec + tv.tv_usec / 1000000.0;
        CGFloat elapsed = currentTime - lastMsTime;
        NSInteger throughput = elapsed > 0.05 ? (NSInteger)((completedUnitCount - lastCompletedUnitCount) / elapsed) : 0;
        if (throughput > 0) {
            progress.throughput = @(throughput);
            progress.estimatedTimeRemaining = @((progress.totalUnitCount - completedUnitCount) / throughput);
        }
        lastCompletedUnitCount = completedUnitCount;
        lastSecTime = tv.tv_sec;
        lastMsTime = currentTime;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        self.progressText.text = progress.localizedAdditionalDescription;
        if (self.task != nil) {
            [self.downloadProgressBar setProgress:self.task.progress.fractionCompleted animated:YES];
        }

        if (!progress.finished) return;
        if (self.progressVC) {
            UIViewController *vc = self.progressVC;
            self.progressVC = nil;
            if (vc.presentingViewController) [vc dismissViewControllerAnimated:NO completion:nil];
        }

        self.progressViewMain.observedProgress = nil;
        if (self.installOnly) {
            // Download center: install only, do not launch the game.
            self.installOnly = NO;
            NSString *installedVersionId = self.installOnlyVersionId;
            self.installOnlyVersionId = nil;
            if (installedVersionId.length) {
                [self ensureProfileForInstalledVersion:installedVersionId];
            }
            [self reloadProfileList];
            if (self.installOnlyNeedsBaseVersion) {
                self.installOnlyNeedsBaseVersion = NO;
                // Installing a modpack also has to bring in the vanilla version it runs on.
                id lastVersion = PLProfiles.current.selectedProfile[@"lastVersionId"];
                NSString *requiredVersion = [lastVersion isKindOfClass:NSString.class] ? lastVersion : installedVersionId;
                NSString *baseVersion = [self pl_baseVersionToInstallFor:requiredVersion];
                if (baseVersion.length) {
                    self.task = nil;
                    [self setInteractionEnabled:YES forDownloading:YES];
                    [self pl_startBaseVersionInstall:baseVersion];
                    return;
                }
            }
            NSString *message = self.installOnlySuccessMessage ?: localize(@"download.install.success", nil);
            self.installOnlySuccessMessage = nil;
            PLDownloadHistoryAdd(self.installOnlyTitle ?: installedVersionId ?: @"", message);
            self.installOnlyTitle = nil;
            void (^completion)(void) = self.installCompletion;
            self.installCompletion = nil;
            if (completion) {
                completion();
            } else {
                showDialog(localize(@"download.install.success.title", nil), message);
            }
        } else if (self.task.metadata) {
            __block NSDictionary *metadata = self.task.metadata;
            [self invokeAfterJITEnabled:^{
                UIKit_launchMinecraftSurfaceVC(self.view.window, metadata);
            }];
        } else {
            [self reloadProfileList];
        }
        self.task = nil;
        [self setInteractionEnabled:YES forDownloading:YES];
    });
}

- (void)receiveNotification:(NSNotification *)notification {
    if (![notification.name isEqualToString:@"InstallModpack"]) {
        return;
    }
    if (self.task) return; // a download is already in progress
    NSDictionary *userInfo = notification.userInfo;
    NSDictionary *detail = userInfo[@"detail"];
    self.installOnly = YES;
    self.installOnlyNeedsBaseVersion = YES;
    self.installOnlyVersionId = nil;
    self.installOnlyTitle = [detail[@"title"] isKindOfClass:NSString.class] ? detail[@"title"] : @"Modpack";
    self.installOnlySuccessMessage = localize(@"download.modpack.success", nil);
    [self setInteractionEnabled:NO forDownloading:YES];
    self.task = [MinecraftResourceDownloadTask new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        __weak LauncherNavigationController *weakSelf = self;
        self.task.handleError = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf cleanupAfterDownload];
            });
        };
        [self.task downloadModpackFromAPI:notification.object detail:detail atIndex:[userInfo[@"index"] unsignedLongValue]];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progressViewMain.observedProgress = self.task.progress;
            [self.task.progress addObserver:self
                forKeyPath:@"fractionCompleted"
                options:NSKeyValueObservingOptionInitial
                context:ProgressObserverContext];
        });
    });
}

#pragma mark - Download center (install only, no launch)

- (void)installGameVersion:(NSDictionary *)version {
    if (self.task) return; // a download is already in progress
    self.installOnly = YES;
    self.installOnlyVersionId = version[@"id"];
    self.installOnlyTitle = version[@"id"];
    self.installOnlySuccessMessage = [NSString stringWithFormat:localize(@"download.install.version.success", nil), version[@"id"]];
    [self setInteractionEnabled:NO forDownloading:YES];
    self.task = [MinecraftResourceDownloadTask new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        __weak LauncherNavigationController *weakSelf = self;
        self.task.handleError = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf cleanupAfterDownload];
            });
        };
        [self.task downloadVersion:version];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progressViewMain.observedProgress = self.task.progress;
            [self.task.progress addObserver:self
                forKeyPath:@"fractionCompleted"
                options:NSKeyValueObservingOptionInitial
                context:ProgressObserverContext];
        });
    });
}

- (void)installModrinthFile:(NSDictionary *)file toFolder:(NSString *)folder {
    if (self.task) return;
    NSString *filename = file[@"filename"];
    if (![filename length]) return;
    self.installOnly = YES;
    self.installOnlyTitle = filename;
    self.installOnlySuccessMessage = [NSString stringWithFormat:localize(@"download.install.file.success", nil), filename];
    // Install into the active instance's game directory so isolated versions keep their own mods
    NSString *destDir = [[PLProfiles resolvedGameDirForCurrentProfile] stringByAppendingPathComponent:folder];
    [NSFileManager.defaultManager createDirectoryAtPath:destDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *destPath = [destDir stringByAppendingPathComponent:filename];
    NSString *url = file[@"url"];
    NSString *sha = file[@"sha1"];
    NSUInteger size = [file[@"size"] unsignedLongLongValue];
    [self setInteractionEnabled:NO forDownloading:YES];
    self.task = [MinecraftResourceDownloadTask new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        __weak LauncherNavigationController *weakSelf = self;
        self.task.handleError = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf cleanupAfterDownload];
            });
        };
        [self.task downloadSingleFile:url size:size sha:sha name:filename toPath:destPath];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progressViewMain.observedProgress = self.task.progress;
            [self.task.progress addObserver:self
                forKeyPath:@"fractionCompleted"
                options:NSKeyValueObservingOptionInitial
                context:ProgressObserverContext];
        });
    });
}

#pragma mark - Profile synchronization for installed versions

- (void)installModpackPackage:(NSString *)packagePath {
    if (self.task) return;
    self.installOnly = YES;
    self.installOnlyNeedsBaseVersion = YES;
    self.installOnlyVersionId = nil;
    self.installOnlyTitle = packagePath.lastPathComponent;
    self.installOnlySuccessMessage = localize(@"download.import.success", nil);
    [self setInteractionEnabled:NO forDownloading:YES];
    self.task = [MinecraftResourceDownloadTask new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        __weak LauncherNavigationController *weakSelf = self;
        self.task.handleError = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf cleanupAfterDownload];
            });
        };
        [self.task downloadModpackFromPackage:packagePath];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progressViewMain.observedProgress = self.task.progress;
            [self.task.progress addObserver:self
                forKeyPath:@"fractionCompleted"
                options:NSKeyValueObservingOptionInitial
                context:ProgressObserverContext];
        });
    });
}

// Every runnable version directory gets a profile, so downloading a version from the
// download center immediately makes it selectable in the version / profile picker.
- (void)syncProfilesWithInstalledVersions {
    NSMutableDictionary *profiles = PLProfiles.current.profiles;
    if (![profiles isKindOfClass:NSMutableDictionary.class]) return;
    NSString *versionsDir = [NSString stringWithFormat:@"%s/versions", getenv("GAME_DIR")];
    BOOL changed = NO;
    for (NSDictionary *version in localVersionList) {
        NSString *versionId = version[@"id"];
        if (![versionId isKindOfClass:NSString.class] || !versionId.length) continue;
        // Loader versions (Fabric/Quilt/Forge...) declare inheritsFrom; their installer creates the profile
        NSString *jsonPath = [versionsDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@/%@.json", versionId, versionId]];
        NSData *jsonData = [NSData dataWithContentsOfFile:jsonPath];
        if (jsonData.length > 0) {
            id json = [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:nil];
            if ([json isKindOfClass:NSDictionary.class] && json[@"inheritsFrom"] != nil) continue;
        }
        BOOL hasProfile = NO;
        for (NSString *key in profiles.allKeys) {
            NSDictionary *profile = profiles[key];
            if ([profile isKindOfClass:NSDictionary.class] && [profile[@"lastVersionId"] isEqualToString:versionId]) {
                hasProfile = YES;
                break;
            }
        }
        if (hasProfile) continue;
        NSString *name = versionId;
        NSInteger suffix = 2;
        while (profiles[name] != nil) {
            name = [NSString stringWithFormat:@"%@ (%ld)", versionId, (long)suffix++];
        }
        profiles[name] = [@{@"name": name, @"lastVersionId": versionId, @"icon": @""} mutableCopy];
        changed = YES;
    }
    if (changed) {
        [PLProfiles.current save];
    }
}

- (void)ensureProfileForInstalledVersion:(NSString *)versionId {
    if (!versionId.length) return;
    NSMutableDictionary *profiles = PLProfiles.current.profiles;
    if (![profiles isKindOfClass:NSMutableDictionary.class]) return;
    NSString *selected = nil;
    for (NSString *key in profiles.allKeys) {
        NSDictionary *profile = profiles[key];
        if ([profile isKindOfClass:NSDictionary.class] && [profile[@"lastVersionId"] isEqualToString:versionId]) {
            selected = key;
            break;
        }
    }
    if (!selected) {
        NSString *name = versionId;
        NSInteger suffix = 2;
        while (profiles[name] != nil) {
            name = [NSString stringWithFormat:@"%@ (%ld)", versionId, (long)suffix++];
        }
        profiles[name] = [@{@"name": name, @"lastVersionId": versionId, @"icon": @""} mutableCopy];
        [PLProfiles.current save];
        selected = name;
    }
    PLProfiles.current.selectedProfileName = selected;
}

// Returns the vanilla base version a freshly installed modpack/loader version
// depends on when that base is not installed yet.
- (NSString *)pl_baseVersionToInstallFor:(NSString *)versionId {
    if (![versionId isKindOfClass:NSString.class] || versionId.length == 0) return nil;
    NSString *versionsDir = [NSString stringWithFormat:@"%s/versions", getenv("GAME_DIR")];
    NSString *jsonPath = [versionsDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@/%@.json", versionId, versionId]];
    id json = parseJSONFromFile(jsonPath);
    NSString *base = versionId;
    if ([json isKindOfClass:NSDictionary.class] && json[@"NSErrorObject"] == nil) {
        NSString *inherits = json[@"inheritsFrom"];
        if (![inherits isKindOfClass:NSString.class] || inherits.length == 0) return nil;
        base = inherits;
    } else {
        // Forge modpacks only carry a "<mc>-forge-<ver>" id and no profile json yet.
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"^(\\d+\\.\\d+(?:\\.\\d+)?)-(?:forge|neoforge)-" options:0 error:nil];
        NSTextCheckingResult *match = [regex firstMatchInString:versionId options:0 range:NSMakeRange(0, versionId.length)];
        if (match == nil) return nil;
        base = [versionId substringWithRange:[match rangeAtIndex:1]];
    }
    NSString *baseJson = [versionsDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@/%@.json", base, base]];
    if ([NSFileManager.defaultManager fileExistsAtPath:baseJson]) return nil;
    return base;
}

// Blocking lookup of a version manifest entry (called on a background queue).
- (NSDictionary *)pl_remoteVersionEntryForId:(NSString *)versionId {
    NSDictionary *found = (id)[MinecraftResourceUtils findVersion:versionId inList:remoteVersionList];
    if ([found isKindOfClass:NSDictionary.class] && found[@"url"] != nil) return found;
    NSArray<NSString *> *urls = [DownloadMirror candidateURLStringsForURLString:@"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"];
    for (NSString *url in urls) {
        NSURLResponse *response = nil;
        NSError *error = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:url] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15] returningResponse:&response error:&error];
        if (data == nil) continue;
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:NSDictionary.class]) continue;
        for (NSDictionary *v in json[@"versions"]) {
            if ([v isKindOfClass:NSDictionary.class] && [v[@"id"] isEqualToString:versionId]) {
                if (remoteVersionList == nil) remoteVersionList = [NSMutableArray new];
                NSMutableDictionary *entry = [v mutableCopy];
                if (entry[@"size"] == nil) entry[@"size"] = @0;
                [remoteVersionList addObject:entry];
                return entry;
            }
        }
    }
    return nil;
}

- (void)pl_startBaseVersionInstall:(NSString *)baseVersion {
    __weak LauncherNavigationController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSDictionary *entry = [weakSelf pl_remoteVersionEntryForId:baseVersion];
        dispatch_async(dispatch_get_main_queue(), ^{
            LauncherNavigationController *strongSelf = weakSelf;
            if (!strongSelf) return;
            if (entry == nil) {
                NSString *message = strongSelf.installOnlySuccessMessage ?: localize(@"download.install.success", nil);
                NSString *title = strongSelf.installOnlyTitle;
                strongSelf.installOnlyTitle = nil;
                strongSelf.installOnlySuccessMessage = nil;
                PLDownloadHistoryAdd(title ?: baseVersion, message);
                showDialog(localize(@"download.install.success.title", nil), message);
                [strongSelf setInteractionEnabled:YES forDownloading:YES];
                return;
            }
            strongSelf.installOnly = YES;
            strongSelf.installOnlyVersionId = nil;
            [strongSelf setInteractionEnabled:NO forDownloading:YES];
            strongSelf.task = [MinecraftResourceDownloadTask new];
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                LauncherNavigationController *innerSelf = weakSelf;
                if (!innerSelf) return;
                innerSelf.task.handleError = ^{
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [weakSelf cleanupAfterDownload];
                    });
                };
                [innerSelf.task downloadVersion:entry];
                dispatch_async(dispatch_get_main_queue(), ^{
                    LauncherNavigationController *uiSelf = weakSelf;
                    if (!uiSelf) return;
                    uiSelf.progressViewMain.observedProgress = uiSelf.task.progress;
                    [uiSelf.task.progress addObserver:uiSelf
                        forKeyPath:@"fractionCompleted"
                        options:NSKeyValueObservingOptionInitial
                        context:ProgressObserverContext];
                });
            });
        });
    });
}

- (void)invokeAfterJITEnabled:(void(^)(void))handler {
    BOOL hasTrollStoreJIT = getEntitlementValue(@"jb.pmap_cs.custom_trust");
    BOOL isLiveContainer = getenv("LC_HOME_PATH") != NULL;

    if (isJITEnabled(false)) {
        [ALTServerManager.sharedManager stopDiscovering];
        handler();
        return;
    } else if (hasTrollStoreJIT) {
        NSURL *jitURL = [NSURL URLWithString:[NSString stringWithFormat:@"apple-magnifier://enable-jit?bundle-id=%@", NSBundle.mainBundle.bundleIdentifier]];
        [UIApplication.sharedApplication openURL:jitURL options:@{} completionHandler:nil];
        // Do not return, wait for TrollStore to enable JIT and jump back
    } else if (getPrefBool(@"debug.debug_skip_wait_jit")) {
        NSLog(@"Debug option skipped waiting for JIT. Java might not work.");
        handler();
        return;
    } else if (@available(iOS 17.4, *)) {
        NSString *scriptDataString = @"";
        if(DeviceHasJITFlags(JIT_FLAG_FORCE_MIRRORED | JIT_FLAG_HAS_TXM)) {
            NSData *scriptData = [NSData dataWithContentsOfFile:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
            scriptDataString = [@"&script-data=" stringByAppendingString:[scriptData base64EncodedStringWithOptions:0]];
        }
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:[NSString stringWithFormat:@"stikjit://enable-jit?bundle-id=%@&pid=%d%@", NSBundle.mainBundle.bundleIdentifier, getpid(), scriptDataString]] options:@{} completionHandler:nil];
    } else {
        // Assuming 16.7-17.3.1. SideStore still lacks this URL scheme at the time of writing, so it only jumps to SideStore.
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:[NSString stringWithFormat:@"sidestore://sidejit-enable?pid=%d", getpid()]] options:@{} completionHandler:nil];
    }

    self.progressText.text = localize(@"launcher.wait_jit.title", nil);

    UIAlertController* alert = [UIAlertController alertControllerWithTitle:localize(@"launcher.wait_jit.title", nil)
        message:hasTrollStoreJIT ? localize(@"launcher.wait_jit_trollstore.message", nil) : localize(@"launcher.wait_jit.message", nil)
        preferredStyle:UIAlertControllerStyleAlert];
/* TODO:
    UIAlertAction *cancel = [UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:^{
        
    }];
    [alert addAction:cancel];
*/
    [self presentViewController:alert animated:YES completion:nil];

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        while (!isJITEnabled(false)) {
            // Perform check for every 200ms
            usleep(1000*200);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [alert dismissViewControllerAnimated:YES completion:handler];
        });
    });
}

#pragma mark - UIPopoverPresentationControllerDelegate
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller traitCollection:(UITraitCollection *)traitCollection {
    return UIModalPresentationNone;
}

#pragma mark - UIPickerView stuff
- (void)pickerView:(PLPickerView *)pickerView didSelectRow:(NSInteger)row inComponent:(NSInteger)component {
    self.profileSelectedAt = row;
    //((UIImageView *)self.versionTextField.leftView).image = [pickerView imageAtRow:row column:component];
    ((UIImageView *)self.versionTextField.leftView).image = [pickerView imageAtRow:row column:component];
    self.versionTextField.text = [self pickerView:pickerView titleForRow:row forComponent:component];
    PLProfiles.current.selectedProfileName = self.versionTextField.text;
}

- (NSInteger)numberOfComponentsInPickerView:(UIPickerView *)pickerView {
    return 1;
}

- (NSInteger)pickerView:(UIPickerView *)pickerView numberOfRowsInComponent:(NSInteger)component {
    return PLProfiles.current.profiles.count;
}

- (NSString *)pickerView:(UIPickerView *)pickerView titleForRow:(NSInteger)row forComponent:(NSInteger)component {
    return PLProfiles.current.profiles.allValues[row][@"name"];
}

- (void)pickerView:(UIPickerView *)pickerView enumerateImageView:(UIImageView *)imageView forRow:(NSInteger)row forComponent:(NSInteger)component {
    UIImage *fallbackImage = [[UIImage imageNamed:@"DefaultProfile"] _imageWithSize:CGSizeMake(40, 40)];
    NSString *urlString = PLProfiles.current.profiles.allValues[row][@"icon"];
    [imageView setImageWithURL:[NSURL URLWithString:urlString] placeholderImage:fallbackImage];
}

- (void)versionClosePicker {
    [self.versionTextField endEditing:YES];
    [self pickerView:self.versionPickerView didSelectRow:[self.versionPickerView selectedRowInComponent:0] inComponent:0];
}

#pragma mark - View controller UI mode

- (BOOL)prefersHomeIndicatorAutoHidden {
    return YES;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [sidebarViewController updateAccountInfo];
    if (self.globalToolbarItems) {
        if (!self.viewControllers.firstObject.toolbarItems) {
            self.viewControllers.firstObject.toolbarItems = self.globalToolbarItems;
        }
        // resize textFieldContainer to fit, need dispatch queue or it freezes for some reason...
        dispatch_async(dispatch_get_main_queue(), ^{
            self.versionTextField.superview.frame = CGRectMake(0, 0, MIN(self.view.frame.size.width,self.view.frame.size.height)*0.8 - 40, 36);
        });
    }
}

@end
