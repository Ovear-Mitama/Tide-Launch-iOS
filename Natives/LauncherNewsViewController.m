#import <QuartzCore/QuartzCore.h>
#import "LauncherTheme.h"
#import "LauncherMenuViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherNewsViewController.h"
#import "LauncherPreferences.h"
#import "PLProfiles.h"
#import "VersionPickerViewController.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

// Landing page. All navigation entries (account, current instance,
// instance list, downloads, mods, settings, controls, changelog ...) live in
// the left sidebar; the home page only shows the launcher greeting and the
// big launch button, in the style of a modern launcher's home pane.
@interface LauncherNewsViewController ()
@property(nonatomic, strong) CAGradientLayer *backgroundGradient;
@property(nonatomic, strong) UILabel *instanceLabel;
@property(nonatomic, strong) UIButton *playButton;
@property(nonatomic, strong) UIButton *versionButton;
@property(nonatomic, strong) UIView *playContainerView;
@property(nonatomic, strong) UIStackView *centerStack;
@property(nonatomic) BOOL didAnimateAppear;
@end

@implementation LauncherNewsViewController

- (id)init {
    self = [super init];
    self.title = localize(@"News", nil);
    return self;
}

- (NSString *)imageName {
    return @"MenuNews";
}

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.backgroundGradient = [CAGradientLayer layer];
    self.backgroundGradient.colors = @[
        (id)[UIColor colorWithRed:0.09 green:0.22 blue:0.48 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.13 green:0.39 blue:0.78 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.30 green:0.60 blue:0.95 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.62 green:0.83 blue:0.99 alpha:1.0].CGColor
    ];
    self.backgroundGradient.startPoint = CGPointMake(0, 0);
    self.backgroundGradient.endPoint = CGPointMake(1, 1);
    [self.view.layer insertSublayer:self.backgroundGradient atIndex:0];

    // ---- Center: app logo + greeting
    UIImageView *logoView = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"AppLogo"]];
    logoView.translatesAutoresizingMaskIntoConstraints = NO;
    logoView.contentMode = UIViewContentModeScaleAspectFit;
    logoView.layer.cornerRadius = 20;
    logoView.layer.cornerCurve = kCACornerCurveContinuous;
    logoView.clipsToBounds = YES;

    UILabel *heroTitle = [UILabel new];
    heroTitle.text = localize(@"home.hero.title", nil);
    heroTitle.font = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy];
    heroTitle.textColor = UIColor.whiteColor;
    heroTitle.textAlignment = NSTextAlignmentCenter;

    UILabel *heroSubtitle = [UILabel new];
    heroSubtitle.text = localize(@"home.hero.subtitle", nil);
    heroSubtitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    heroSubtitle.textColor = [UIColor colorWithWhite:1 alpha:0.82];
    heroSubtitle.textAlignment = NSTextAlignmentCenter;
    heroSubtitle.numberOfLines = 0;

    UIStackView *centerStack = [[UIStackView alloc] initWithArrangedSubviews:@[logoView, heroTitle, heroSubtitle]];
    centerStack.translatesAutoresizingMaskIntoConstraints = NO;
    centerStack.axis = UILayoutConstraintAxisVertical;
    centerStack.alignment = UIStackViewAlignmentCenter;
    centerStack.spacing = 8;
    [centerStack setCustomSpacing:18 afterView:logoView];
    [self.view addSubview:centerStack];

    // ---- Bottom-right: a compact launch pill (short bar) with the current
    // instance caption right above it.
    self.instanceLabel = [UILabel new];
    self.instanceLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.instanceLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.instanceLabel.textColor = [UIColor colorWithWhite:1 alpha:0.85];
    self.instanceLabel.textAlignment = NSTextAlignmentRight;
    self.instanceLabel.numberOfLines = 1;
    self.instanceLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self.view addSubview:self.instanceLabel];

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.playButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.playButton setTitle:localize(@"Play", nil) forState:UIControlStateNormal];
    [self.playButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.playButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    self.playButton.backgroundColor = UIColor.clearColor;
    self.playButton.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    self.playButton.imageView.contentMode = UIViewContentModeScaleAspectFit;
    self.playButton.imageEdgeInsets = UIEdgeInsetsMake(0, 0, 0, 4);
    self.playButton.titleEdgeInsets = UIEdgeInsetsMake(0, 4, 0, 0);
    [self.playButton addTarget:self action:@selector(actionPlay:) forControlEvents:UIControlEventTouchUpInside];
    [self.playButton addTarget:self action:@selector(actionPlayTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.playButton addTarget:self action:@selector(actionPlayTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    // Small chevron on the right opens the self-drawn version picker sheet.
    self.versionButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.versionButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *chevronConfig = [UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold];
    [self.versionButton setImage:[UIImage systemImageNamed:@"chevron.up" withConfiguration:chevronConfig] forState:UIControlStateNormal];
    self.versionButton.tintColor = UIColor.whiteColor;
    self.versionButton.accessibilityLabel = localize(@"home.current_instance.title", nil);
    [self.versionButton addTarget:self action:@selector(actionShowVersionPicker) forControlEvents:UIControlEventTouchUpInside];

    UIView *playContainer = [UIView new];
    playContainer.translatesAutoresizingMaskIntoConstraints = NO;
    playContainer.backgroundColor = LauncherTheme.accentColor;
    playContainer.layer.cornerRadius = 23;
    playContainer.layer.cornerCurve = kCACornerCurveContinuous;
    playContainer.layer.shadowColor = UIColor.blackColor.CGColor;
    playContainer.layer.shadowOpacity = 0.22;
    playContainer.layer.shadowRadius = 12;
    playContainer.layer.shadowOffset = CGSizeMake(0, 5);
    [self.view addSubview:playContainer];
    self.playContainerView = playContainer;
    [playContainer addSubview:self.playButton];
    [playContainer addSubview:self.versionButton];

    UIView *playSeparator = [UIView new];
    playSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    playSeparator.backgroundColor = [UIColor colorWithWhite:1 alpha:0.28];
    [playContainer addSubview:playSeparator];

    [NSLayoutConstraint activateConstraints:@[
        [centerStack.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [centerStack.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-36],
        [centerStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:24],
        [centerStack.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-24],
        [logoView.widthAnchor constraintEqualToConstant:88],
        [logoView.heightAnchor constraintEqualToConstant:88],
        [playContainer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [playContainer.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-14],
        [playContainer.heightAnchor constraintEqualToConstant:46],
        [self.playButton.leadingAnchor constraintEqualToAnchor:playContainer.leadingAnchor constant:18],
        [self.playButton.topAnchor constraintEqualToAnchor:playContainer.topAnchor],
        [self.playButton.bottomAnchor constraintEqualToAnchor:playContainer.bottomAnchor],
        [self.playButton.trailingAnchor constraintEqualToAnchor:playSeparator.leadingAnchor],
        [playSeparator.topAnchor constraintEqualToAnchor:playContainer.topAnchor constant:11],
        [playSeparator.bottomAnchor constraintEqualToAnchor:playContainer.bottomAnchor constant:-11],
        [playSeparator.widthAnchor constraintEqualToConstant:1],
        [self.versionButton.leadingAnchor constraintEqualToAnchor:playSeparator.trailingAnchor],
        [self.versionButton.trailingAnchor constraintEqualToAnchor:playContainer.trailingAnchor],
        [self.versionButton.topAnchor constraintEqualToAnchor:playContainer.topAnchor],
        [self.versionButton.bottomAnchor constraintEqualToAnchor:playContainer.bottomAnchor],
        [self.versionButton.widthAnchor constraintEqualToConstant:36],
        [self.instanceLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [self.instanceLabel.bottomAnchor constraintEqualToAnchor:playContainer.topAnchor constant:-8],
        [self.instanceLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:20],
    ]];
    self.centerStack = centerStack;

    [self refreshHome];

    if(!isJailbroken && getPrefBool(@"warnings.limited_ram_warn") && (roundf(NSProcessInfo.processInfo.physicalMemory / 0x1000000) < 3900)) {
        // "This device has a limited amount of memory available."
        [self showWarningAlert:@"limited_ram" hasPreference:YES exitWhenCompleted:NO];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.backgroundGradient.frame = self.view.bounds;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshHome];
    // The home page has its own big launch button; hide the shared bottom toolbar here.
    self.navigationController.toolbarHidden = YES;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    self.navigationController.toolbarHidden = NO;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.didAnimateAppear) return;
    self.didAnimateAppear = YES;
    // Gentle first-appearance motion: the hero logo rises and fades in while
    // the launch pill slides up from the bottom edge.
    self.centerStack.alpha = 0;
    self.centerStack.transform = CGAffineTransformMakeTranslation(0, 14);
    self.playContainerView.alpha = 0;
    self.playContainerView.transform = CGAffineTransformMakeTranslation(0, 22);
    [UIView animateWithDuration:0.5 delay:0.02 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.centerStack.alpha = 1;
        self.centerStack.transform = CGAffineTransformIdentity;
    } completion:nil];
    [UIView animateWithDuration:0.55 delay:0.08 usingSpringWithDamping:0.82 initialSpringVelocity:0.5 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.playContainerView.alpha = 1;
        self.playContainerView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

#pragma mark - Actions

- (void)refreshHome {
    [PLProfiles updateCurrent];
    NSDictionary *profile = PLProfiles.current.selectedProfile;
    NSString *versionId = nil;
    NSString *iconKey = nil;
    if (profile != nil) {
        NSString *name = profile[@"name"] ?: profile[@"lastVersionId"] ?: @"";
        versionId = [profile[@"lastVersionId"] isKindOfClass:NSString.class] ? profile[@"lastVersionId"] : @"";
        iconKey = [profile[@"icon"] isKindOfClass:NSString.class] ? profile[@"icon"] : nil;
        self.instanceLabel.text = versionId.length ? [NSString stringWithFormat:@"%@ · %@", name, versionId] : name;
    } else {
        self.instanceLabel.text = localize(@"home.current_instance.none.title", nil);
    }
    UIImage *icon = [LauncherTheme versionIconForVersionId:versionId iconKey:iconKey];
    [self.playButton setImage:icon forState:UIControlStateNormal];
}

- (void)actionShowVersionPicker {
    VersionPickerViewController *picker = [[VersionPickerViewController alloc] initWithSelectedProfileName:PLProfiles.current.selectedProfileName];
    __weak LauncherNewsViewController *weakSelf = self;
    picker.onSelectionChanged = ^(NSString *profileName) {
        LauncherNewsViewController *strongSelf = weakSelf;
        if (strongSelf == nil) return;
        LauncherNavigationController *nav = (LauncherNavigationController *)strongSelf.navigationController;
        if ([nav isKindOfClass:LauncherNavigationController.class]) {
            [nav reloadProfileList];
        }
        [strongSelf refreshHome];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"PLProfilesSelectionChanged" object:nil];
    };
    [self presentViewController:picker animated:NO completion:nil];
}

- (void)actionPlayTouchDown {
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        self.playContainerView.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:nil];
}

- (void)actionPlayTouchUp {
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        self.playContainerView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)actionPlay:(UIButton *)sender {
    LauncherNavigationController *nav = (LauncherNavigationController *)self.navigationController;
    [nav performInstallOrShowDetails:sender];
}

#pragma mark - Memory warning

-(void)showWarningAlert:(NSString *)key hasPreference:(BOOL)isPreferenced exitWhenCompleted:(BOOL)shouldExit {
    UIAlertController *warning = [UIAlertController
                                      alertControllerWithTitle:localize([NSString stringWithFormat:@"login.warn.title.%@", key], nil)
                                      message:localize([NSString stringWithFormat:@"login.warn.message.%@", key], nil)
                                      preferredStyle:UIAlertControllerStyleAlert];

    UIAlertAction *action;
    if(isPreferenced) {
        action = [UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDestructive handler:^(UIAlertAction * action) {
            setPrefBool([NSString stringWithFormat:@"warnings.%@_warn", key], NO);
        }];
    } else if(shouldExit) {
        action = [UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDestructive handler:^(UIAlertAction * action) {
            [UIApplication.sharedApplication performSelector:@selector(suspend)];
            usleep(100*1000);
            exit(0);
        }];
    } else {
        action = [UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleCancel handler:nil];
    }
    warning.popoverPresentationController.sourceView = self.view;
    warning.popoverPresentationController.sourceRect = self.view.bounds;
    [warning addAction:action];
    [self presentViewController:warning animated:YES completion:nil];
}

@end
