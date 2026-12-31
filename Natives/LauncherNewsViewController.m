#import <QuartzCore/QuartzCore.h>
#import "LauncherTheme.h"
#import "LauncherMenuViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherNewsViewController.h"
#import "LauncherPreferences.h"
#import "PLProfiles.h"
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

    // ---- Bottom: current instance caption + big launch button
    self.instanceLabel = [UILabel new];
    self.instanceLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.instanceLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.instanceLabel.textColor = [UIColor colorWithWhite:1 alpha:0.85];
    self.instanceLabel.textAlignment = NSTextAlignmentCenter;
    self.instanceLabel.numberOfLines = 2;
    [self.view addSubview:self.instanceLabel];

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.playButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.playButton setTitle:localize(@"Play", nil) forState:UIControlStateNormal];
    [self.playButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.playButton.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    self.playButton.backgroundColor = UIColor.clearColor;
    [self.playButton addTarget:self action:@selector(actionPlay:) forControlEvents:UIControlEventTouchUpInside];

    // Split launch button: the left part starts the game, the right chevron
    // opens a menu to switch the current instance (like the launcher home
    // page of mainstream desktop launchers).
    self.versionButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.versionButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.versionButton setImage:[UIImage systemImageNamed:@"chevron.down"] forState:UIControlStateNormal];
    self.versionButton.tintColor = UIColor.whiteColor;
    self.versionButton.showsMenuAsPrimaryAction = YES;
    self.versionButton.accessibilityLabel = localize(@"home.current_instance.title", nil);

    UIView *playContainer = [UIView new];
    playContainer.translatesAutoresizingMaskIntoConstraints = NO;
    playContainer.backgroundColor = LauncherTheme.accentColor;
    playContainer.layer.cornerRadius = 14;
    playContainer.layer.cornerCurve = kCACornerCurveContinuous;
    playContainer.clipsToBounds = YES;
    [self.view addSubview:playContainer];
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
        [playContainer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [playContainer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [playContainer.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10],
        [playContainer.heightAnchor constraintEqualToConstant:52],
        [self.playButton.leadingAnchor constraintEqualToAnchor:playContainer.leadingAnchor],
        [self.playButton.topAnchor constraintEqualToAnchor:playContainer.topAnchor],
        [self.playButton.bottomAnchor constraintEqualToAnchor:playContainer.bottomAnchor],
        [self.playButton.trailingAnchor constraintEqualToAnchor:self.versionButton.leadingAnchor],
        [self.versionButton.trailingAnchor constraintEqualToAnchor:playContainer.trailingAnchor],
        [self.versionButton.topAnchor constraintEqualToAnchor:playContainer.topAnchor],
        [self.versionButton.bottomAnchor constraintEqualToAnchor:playContainer.bottomAnchor],
        [self.versionButton.widthAnchor constraintEqualToConstant:52],
        [playSeparator.trailingAnchor constraintEqualToAnchor:self.versionButton.leadingAnchor],
        [playSeparator.topAnchor constraintEqualToAnchor:playContainer.topAnchor],
        [playSeparator.bottomAnchor constraintEqualToAnchor:playContainer.bottomAnchor],
        [playSeparator.widthAnchor constraintEqualToConstant:1],
        [self.instanceLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [self.instanceLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [self.instanceLabel.bottomAnchor constraintEqualToAnchor:playContainer.topAnchor constant:-8],
    ]];

    [self refreshHome];

    if(!isJailbroken && getPrefBool(@"warnings.limited_ram_warn") && (roundf(NSProcessInfo.processInfo.physicalMemory / 0x1000000) < 3900)) {
        // "This device has a limited amount of memory available."
        [self showWarningAlert:@"limited_ram" hasPreference:YES exitWhenCompleted:NO];
    }

    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.leftItemsSupplementBackButton = true;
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

#pragma mark - Actions

- (void)refreshHome {
    [PLProfiles updateCurrent];
    NSDictionary *profile = PLProfiles.current.selectedProfile;
    if (profile != nil) {
        NSString *name = profile[@"name"] ?: profile[@"lastVersionId"] ?: @"";
        NSString *versionId = profile[@"lastVersionId"] ?: @"";
        self.instanceLabel.text = [NSString stringWithFormat:@"%@ · %@", name, versionId];
    } else {
        self.instanceLabel.text = localize(@"home.current_instance.none.title", nil);
    }
    self.versionButton.menu = [self buildVersionMenu];
}

- (UIMenu *)buildVersionMenu {
    NSMutableArray<UIMenuElement *> *items = [NSMutableArray array];
    NSDictionary *profiles = PLProfiles.current.profiles;
    NSArray<NSString *> *names = [profiles.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    NSString *selected = PLProfiles.current.selectedProfileName;
    for (NSString *name in names) {
        NSDictionary *profile = profiles[name];
        NSString *versionId = profile[@"lastVersionId"] ?: @"";
        NSString *title = [NSString stringWithFormat:@"%@ · %@", name, versionId];
        __weak LauncherNewsViewController *weakSelf = self;
        UIAction *action = [UIAction actionWithTitle:title
                                               image:[UIImage systemImageNamed:@"cube"]
                                          identifier:nil
                                             handler:^(__kindof UIAction *theAction) {
            LauncherNewsViewController *strongSelf = weakSelf;
            if (strongSelf == nil) return;
            [PLProfiles.current setSelectedProfileName:name];
            LauncherNavigationController *nav = (LauncherNavigationController *)strongSelf.navigationController;
            [nav reloadProfileList];
            [strongSelf refreshHome];
            [[NSNotificationCenter defaultCenter] postNotificationName:@"PLProfilesSelectionChanged" object:nil];
        }];
        if ([name isEqualToString:selected]) {
            action.state = UIMenuElementStateOn;
        }
        [items addObject:action];
    }
    if (items.count == 0) {
        UIAction *empty = [UIAction actionWithTitle:localize(@"home.current_instance.none.title", nil)
                                               image:nil
                                          identifier:nil
                                             handler:^(__kindof UIAction *theAction) {}];
        empty.attributes = UIMenuElementAttributesDisabled;
        return [UIMenu menuWithTitle:@"" children:@[empty]];
    }
    return [UIMenu menuWithTitle:@"" children:items];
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
