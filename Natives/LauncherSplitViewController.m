#import "LauncherSplitViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherNewsViewController.h"
#import "LauncherProfilesViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "LauncherTheme.h"
#import "utils.h"

extern NSMutableDictionary *prefDict;

@interface LauncherSplitViewController ()<UISplitViewControllerDelegate>{
}
@property(nonatomic, strong) UIButton *sidebarToggleButton;
@end

@implementation LauncherSplitViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    if ([getPrefObject(@"control.control_safe_area") length] == 0) {
        setPrefObject(@"control.control_safe_area", NSStringFromUIEdgeInsets(getDefaultSafeArea()));
    }

    self.delegate = self;

    UINavigationController *masterVc = [[UINavigationController alloc] initWithRootViewController:[[LauncherMenuViewController alloc] init]];
    // The sidebar shows a user header instead of a navigation bar.
    masterVc.navigationBarHidden = YES;
    // the launcher home page is the initial page
    LauncherNavigationController *detailVc = [[LauncherNavigationController alloc] initWithRootViewController:[[LauncherNewsViewController alloc] init]];
    detailVc.toolbarHidden = NO;

    self.viewControllers = @[masterVc, detailVc];
    self.maximumPrimaryColumnWidth = self.view.bounds.size.width * 0.95;

    // Floating sidebar toggle (bottom-left). It replaces the native
    // display-mode bar button that used to live in the navigation bar.
    UIButton *toggle = [UIButton buttonWithType:UIButtonTypeSystem];
    toggle.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    UIImage *toggleIcon = [UIImage systemImageNamed:@"sidebar.left" withConfiguration:cfg] ?: [UIImage systemImageNamed:@"line.horizontal.3" withConfiguration:cfg];
    [toggle setImage:toggleIcon forState:UIControlStateNormal];
    toggle.tintColor = LauncherTheme.accentColor;
    toggle.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.18 alpha:0.97] : [UIColor colorWithWhite:1 alpha:0.97];
    }];
    toggle.layer.cornerRadius = 21;
    toggle.layer.cornerCurve = kCACornerCurveContinuous;
    toggle.layer.shadowColor = UIColor.blackColor.CGColor;
    toggle.layer.shadowOpacity = 0.20;
    toggle.layer.shadowRadius = 9;
    toggle.layer.shadowOffset = CGSizeMake(0, 3);
    toggle.accessibilityLabel = localize(@"home.sidebar.toggle", nil);
    [toggle addTarget:self action:@selector(actionToggleSidebar) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:toggle];
    self.sidebarToggleButton = toggle;
    [NSLayoutConstraint activateConstraints:@[
        [toggle.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:14],
        [toggle.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-14],
        [toggle.widthAnchor constraintEqualToConstant:42],
        [toggle.heightAnchor constraintEqualToConstant:42],
    ]];

    [self changeDisplayModeForSize:self.view.bounds.size];
    [self refreshChrome];
}

#pragma mark - Sidebar visibility

- (BOOL)isSidebarShown {
    if (self.isCollapsed) return YES;
    UISplitViewControllerDisplayMode mode = self.displayMode;
    return mode == UISplitViewControllerDisplayModeOneBesideSecondary
        || mode == UISplitViewControllerDisplayModeOneOverSecondary
        || mode == UISplitViewControllerDisplayModeAllVisible;
}

- (void)toggleSidebar {
    if (self.isCollapsed) return;
    if ([self isSidebarShown]) {
        [self hideColumn:UISplitViewControllerColumnPrimary];
    } else {
        [self showColumn:UISplitViewControllerColumnPrimary];
    }
    [self refreshChrome];
    __weak LauncherSplitViewController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshChrome];
    });
}

- (void)hideSidebar {
    if (self.isCollapsed) return;
    if ([self isSidebarShown]) {
        [self hideColumn:UISplitViewControllerColumnPrimary];
    }
    [self refreshChrome];
    __weak LauncherSplitViewController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshChrome];
    });
}

- (void)actionToggleSidebar {
    [self toggleSidebar];
}

- (void)refreshChrome {
    UINavigationController *primaryNav = self.viewControllers.count > 0 ? self.viewControllers[0] : nil;
    UINavigationController *detailNav = self.viewControllers.count > 1 ? self.viewControllers[1] : nil;
    if ([primaryNav isKindOfClass:UINavigationController.class]) {
        primaryNav.navigationBarHidden = YES;
    }
    if (![detailNav isKindOfClass:UINavigationController.class]) return;
    UIViewController *root = detailNav.viewControllers.firstObject;
    if (root == nil) return;

    BOOL sidebarShown = [self isSidebarShown];
    UIBarButtonItem *accountItem = nil;
    if ([primaryNav isKindOfClass:UINavigationController.class]) {
        UIViewController *menuVc = primaryNav.viewControllers.firstObject;
        if ([menuVc isKindOfClass:LauncherMenuViewController.class]) {
            LauncherMenuViewController *menu = (LauncherMenuViewController *)menuVc;
            accountItem = menu.accountBtnItem;
            menu.sidebarCollapseButtonHidden = !sidebarShown || self.isCollapsed;
        }
    }

    // The user badge sits in the top-left corner of the detail pane, but only
    // while the sidebar is not occupying that corner.
    if (sidebarShown || self.isCollapsed) {
        if (root.navigationItem.leftBarButtonItem != nil) {
            root.navigationItem.leftBarButtonItem = nil;
        }
    } else if (accountItem != nil && root.navigationItem.leftBarButtonItem != accountItem) {
        root.navigationItem.leftBarButtonItem = accountItem;
        root.navigationItem.leftItemsSupplementBackButton = YES;
    }

    BOOL hideToggle = self.isCollapsed || sidebarShown;
    self.sidebarToggleButton.hidden = hideToggle;
    self.sidebarToggleButton.alpha = hideToggle ? 0 : 1;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self refreshChrome];
}

- (void)splitViewController:(UISplitViewController *)svc willChangeToDisplayMode:(UISplitViewControllerDisplayMode)displayMode {
    __weak LauncherSplitViewController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf refreshChrome];
    });
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator
{
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [self changeDisplayModeForSize:size];
}

- (void)changeDisplayModeForSize:(CGSize)size {
    BOOL isPortrait = size.height > size.width;
    self.preferredSplitBehavior = isPortrait ?
        UISplitViewControllerSplitBehaviorOverlay :
        UISplitViewControllerSplitBehaviorTile;
    if (isPortrait || getPrefBool(@"general.hidden_sidebar")) {
        // Portrait: the content uses the full width; the sidebar is shown on
        // demand as an overlay from the floating toggle button.
        self.preferredDisplayMode = UISplitViewControllerDisplayModeSecondaryOnly;
    } else {
        self.preferredDisplayMode = UISplitViewControllerDisplayModeOneBesideSecondary;
    }
    __weak LauncherSplitViewController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf refreshChrome];
    });
}

- (void)dismissViewController {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
