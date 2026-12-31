#import <QuartzCore/QuartzCore.h>
#import "AccountListViewController.h"
#import "authenticator/BaseAuthenticator.h"
#import "DownloadCenterViewController.h"
#import "LauncherTheme.h"
#import "LauncherMenuViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherNewsViewController.h"
#import "LauncherPreferences.h"
#import "LauncherPreferencesViewController.h"
#import "LauncherProfilesViewController.h"
#import "ModManageViewController.h"
#import "PLProfiles.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

#pragma mark - Hero banner

@interface HomeHeroView : UIView
@end

@implementation HomeHeroView {
    CAGradientLayer *_gradient;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 18;
        self.layer.masksToBounds = YES;
        _gradient = [CAGradientLayer layer];
        _gradient.colors = @[
            (id)[UIColor colorWithRed:0.13 green:0.39 blue:0.78 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.30 green:0.60 blue:0.95 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.62 green:0.83 blue:0.99 alpha:1.0].CGColor
        ];
        _gradient.startPoint = CGPointMake(0, 0);
        _gradient.endPoint = CGPointMake(1, 1);
        [self.layer addSublayer:_gradient];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _gradient.frame = self.bounds;
}

@end

#pragma mark - Row control

@interface HomeRow : UIControl
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic, strong) UILabel *subtitleLabel;
@property(nonatomic, copy) void (^handler)(void);
@end

@implementation HomeRow

- (instancetype)init {
    self = [super init];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        self.layer.cornerRadius = 12;
        self.clipsToBounds = YES;
        [self addTarget:self action:@selector(handleTap) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}

- (void)handleTap {
    if (self.handler) {
        self.handler();
    }
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.backgroundColor = highlighted ? [UIColor colorWithWhite:0.5 alpha:0.15] : UIColor.secondarySystemGroupedBackgroundColor;
}

@end

#pragma mark - Home page (formerly the news page)

@interface LauncherNewsViewController ()
@property(nonatomic, strong) HomeRow *accountRow;
@property(nonatomic, strong) HomeRow *instanceRow;
@property(nonatomic, strong) UIButton *playButton;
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
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    [self buildInterface];
    [self refreshHome];

    if(!isJailbroken && getPrefBool(@"warnings.limited_ram_warn") && (roundf(NSProcessInfo.processInfo.physicalMemory / 0x1000000) < 3900)) {
        // "This device has a limited amount of memory available."
        [self showWarningAlert:@"limited_ram" hasPreference:YES exitWhenCompleted:NO];
    }

    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
    self.navigationItem.leftItemsSupplementBackButton = true;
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

#pragma mark - Interface

- (UILabel *)sectionLabel:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    label.textColor = UIColor.secondaryLabelColor;
    return label;
}

- (HomeRow *)rowWithTitle:(NSString *)title subtitle:(NSString *)subtitle symbol:(NSString *)symbol color:(UIColor *)color handler:(void (^)(void))handler {
    HomeRow *row = [HomeRow new];
    row.handler = handler;

    UIView *iconBox = [UIView new];
    iconBox.translatesAutoresizingMaskIntoConstraints = NO;
    iconBox.backgroundColor = color;
    iconBox.layer.cornerRadius = 9;
    [iconBox.widthAnchor constraintEqualToConstant:36].active = YES;
    [iconBox.heightAnchor constraintEqualToConstant:36].active = YES;

    UIImageView *iconView = [UIImageView new];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.image = [UIImage systemImageNamed:symbol];
    iconView.tintColor = UIColor.whiteColor;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconBox addSubview:iconView];
    [NSLayoutConstraint activateConstraints:@[
        [iconView.centerXAnchor constraintEqualToAnchor:iconBox.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBox.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:20],
        [iconView.heightAnchor constraintEqualToConstant:20],
    ]];

    row.titleLabel = [UILabel new];
    row.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    row.titleLabel.textColor = UIColor.labelColor;
    row.titleLabel.text = title;
    row.titleLabel.numberOfLines = 1;
    row.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    row.subtitleLabel = [UILabel new];
    row.subtitleLabel.font = [UIFont systemFontOfSize:12];
    row.subtitleLabel.textColor = UIColor.secondaryLabelColor;
    row.subtitleLabel.text = subtitle;
    row.subtitleLabel.numberOfLines = 1;
    row.subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    UIStackView *textStack = [[UIStackView alloc] initWithArrangedSubviews:@[row.titleLabel, row.subtitleLabel]];
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.alignment = UIStackViewAlignmentLeading;
    textStack.spacing = 2;
    [textStack setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [row.titleLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [row.subtitleLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    chevron.tintColor = UIColor.tertiaryLabelColor;
    chevron.contentMode = UIViewContentModeScaleAspectFit;
    [NSLayoutConstraint activateConstraints:@[
        [chevron.widthAnchor constraintEqualToConstant:12],
        [chevron.heightAnchor constraintEqualToConstant:12],
    ]];
    [chevron setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[iconBox, textStack, chevron]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 12;
    [row addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-14],
        [stack.topAnchor constraintEqualToAnchor:row.topAnchor constant:10],
        [stack.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-10],
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:60],
    ]];
    return row;
}

- (void)buildInterface {
    UIScrollView *scrollView = [UIScrollView new];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.alwaysBounceVertical = YES;
    scrollView.showsVerticalScrollIndicator = NO;
    [self.view addSubview:scrollView];

    UIStackView *stack = [UIStackView new];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8;
    [scrollView addSubview:stack];

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.playButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.playButton setTitle:localize(@"Play", nil) forState:UIControlStateNormal];
    [self.playButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.playButton.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    self.playButton.backgroundColor = LauncherTheme.accentColor;
    self.playButton.layer.cornerRadius = 14;
    [self.playButton addTarget:self action:@selector(actionPlay:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.playButton];

    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.playButton.topAnchor constant:-8],
        [stack.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor constant:14],
        [stack.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor constant:-16],
        [stack.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor constant:-16],
        [stack.widthAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.widthAnchor constant:-32],
        [self.playButton.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.playButton.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.playButton.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10],
        [self.playButton.heightAnchor constraintEqualToConstant:52],
    ]];

    __weak LauncherNewsViewController *weakSelf = self;

    // ---- Hero banner (greeting header)
    HomeHeroView *hero = [HomeHeroView new];
    [stack addArrangedSubview:hero];
    [hero.heightAnchor constraintEqualToConstant:156].active = YES;

    UILabel *heroTitle = [UILabel new];
    heroTitle.translatesAutoresizingMaskIntoConstraints = NO;
    heroTitle.text = localize(@"home.hero.title", nil);
    heroTitle.font = [UIFont systemFontOfSize:28 weight:UIFontWeightHeavy];
    heroTitle.textColor = UIColor.whiteColor;
    [hero addSubview:heroTitle];

    UILabel *heroSubtitle = [UILabel new];
    heroSubtitle.translatesAutoresizingMaskIntoConstraints = NO;
    heroSubtitle.text = localize(@"home.hero.subtitle", nil);
    heroSubtitle.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    heroSubtitle.textColor = [UIColor colorWithWhite:1 alpha:0.85];
    [hero addSubview:heroSubtitle];

    UIImageView *heroIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"cube.fill"]];
    heroIcon.translatesAutoresizingMaskIntoConstraints = NO;
    heroIcon.tintColor = [UIColor colorWithWhite:1 alpha:0.28];
    heroIcon.contentMode = UIViewContentModeScaleAspectFit;
    [hero addSubview:heroIcon];

    [NSLayoutConstraint activateConstraints:@[
        [heroTitle.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:20],
        [heroTitle.bottomAnchor constraintEqualToAnchor:hero.centerYAnchor constant:2],
        [heroTitle.trailingAnchor constraintLessThanOrEqualToAnchor:hero.trailingAnchor constant:-20],
        [heroSubtitle.leadingAnchor constraintEqualToAnchor:heroTitle.leadingAnchor],
        [heroSubtitle.topAnchor constraintEqualToAnchor:heroTitle.bottomAnchor constant:6],
        [heroSubtitle.trailingAnchor constraintLessThanOrEqualToAnchor:hero.trailingAnchor constant:-20],
        [heroIcon.trailingAnchor constraintEqualToAnchor:hero.trailingAnchor constant:-16],
        [heroIcon.centerYAnchor constraintEqualToAnchor:hero.centerYAnchor],
        [heroIcon.widthAnchor constraintEqualToConstant:96],
        [heroIcon.heightAnchor constraintEqualToConstant:96],
    ]];

    // ---- Account
    [stack addArrangedSubview:[self sectionLabel:localize(@"home.section.account", nil)]];
    self.accountRow = [self rowWithTitle:localize(@"home.account.none.title", nil)
                               subtitle:localize(@"home.account.none.subtitle", nil)
                                 symbol:@"person.fill"
                                  color:[UIColor colorWithRed:0.20 green:0.52 blue:0.94 alpha:1.0]
                                handler:^{
        [weakSelf openAccountSelectorFromView:weakSelf.accountRow];
    }];
    [stack addArrangedSubview:self.accountRow];
    [stack setCustomSpacing:14 afterView:self.accountRow];

    // ---- Game
    [stack addArrangedSubview:[self sectionLabel:localize(@"home.section.game", nil)]];
    self.instanceRow = [self rowWithTitle:localize(@"home.current_instance.none.title", nil)
                                subtitle:localize(@"home.current_instance.none.subtitle", nil)
                                  symbol:@"cube.fill"
                                   color:[UIColor colorWithRed:0.22 green:0.62 blue:0.34 alpha:1.0]
                                 handler:^{
        [weakSelf openCurrentInstance];
    }];
    [stack addArrangedSubview:self.instanceRow];

    [stack addArrangedSubview:[self rowWithTitle:localize(@"home.row.instances", nil)
                                       subtitle:nil
                                         symbol:@"list.bullet"
                                          color:[UIColor colorWithRed:0.36 green:0.42 blue:0.52 alpha:1.0]
                                        handler:^{
        [weakSelf pushViewController:[LauncherProfilesViewController new]];
    }]];
    [stack addArrangedSubview:[self rowWithTitle:localize(@"home.row.download", nil)
                                       subtitle:nil
                                         symbol:@"arrow.down.circle.fill"
                                          color:[UIColor colorWithRed:0.95 green:0.56 blue:0.16 alpha:1.0]
                                        handler:^{
        [weakSelf pushViewController:[DownloadCenterViewController new]];
    }]];
    [stack addArrangedSubview:[self rowWithTitle:localize(@"home.row.mods", nil)
                                       subtitle:nil
                                         symbol:@"puzzlepiece.extension.fill"
                                          color:[UIColor colorWithRed:0.55 green:0.36 blue:0.88 alpha:1.0]
                                        handler:^{
        [weakSelf pushViewController:[ModManageViewController new]];
    }]];

    // ---- General
    UILabel *generalLabel = [self sectionLabel:localize(@"home.section.general", nil)];
    [stack addArrangedSubview:generalLabel];
    [stack setCustomSpacing:14 afterView:generalLabel];

    [stack addArrangedSubview:[self rowWithTitle:localize(@"home.row.settings", nil)
                                       subtitle:nil
                                         symbol:@"gearshape.fill"
                                          color:[UIColor colorWithRed:0.30 green:0.36 blue:0.46 alpha:1.0]
                                        handler:^{
        [weakSelf pushViewController:[LauncherPreferencesViewController new]];
    }]];
    [stack addArrangedSubview:[self rowWithTitle:localize(@"home.row.controls", nil)
                                       subtitle:nil
                                         symbol:@"gamecontroller.fill"
                                          color:[UIColor colorWithRed:0.86 green:0.34 blue:0.42 alpha:1.0]
                                        handler:^{
        LauncherNavigationController *nav = (LauncherNavigationController *)weakSelf.navigationController;
        [nav enterCustomControls];
    }]];
    [stack addArrangedSubview:[self rowWithTitle:localize(@"home.row.changelog", nil)
                                       subtitle:nil
                                         symbol:@"doc.text.fill"
                                          color:[UIColor colorWithRed:0.24 green:0.68 blue:0.72 alpha:1.0]
                                        handler:^{
        openLink(weakSelf, [NSURL URLWithString:@"https://wiki.angelauramc.dev/patchnotes/changelogs/IOS.html"]);
    }]];
}

#pragma mark - Actions

- (void)refreshHome {
    NSDictionary *account = BaseAuthenticator.current.authData;
    if (account != nil) {
        NSString *username = account[@"username"] ?: @"";
        BOOL isDemo = [username hasPrefix:@"Demo."];
        if (isDemo) {
            username = [username substringFromIndex:5];
        }
        id subtitle;
        if (isDemo) {
            subtitle = localize(@"login.option.demo", nil);
        } else if (account[@"xboxGamertag"] == nil) {
            subtitle = localize(@"login.option.local", nil);
        } else {
            subtitle = account[@"xboxGamertag"];
        }
        self.accountRow.titleLabel.text = username;
        self.accountRow.subtitleLabel.text = [subtitle isKindOfClass:NSString.class] ? subtitle : @"";
    } else {
        self.accountRow.titleLabel.text = localize(@"home.account.none.title", nil);
        self.accountRow.subtitleLabel.text = localize(@"home.account.none.subtitle", nil);
    }
    self.accountRow.subtitleLabel.hidden = (self.accountRow.subtitleLabel.text.length == 0);

    NSDictionary *profile = PLProfiles.current.selectedProfile;
    if (profile != nil) {
        NSString *name = profile[@"name"] ?: profile[@"lastVersionId"] ?: @"";
        NSString *versionId = profile[@"lastVersionId"] ?: @"";
        self.instanceRow.titleLabel.text = name;
        self.instanceRow.subtitleLabel.text = [NSString stringWithFormat:localize(@"home.current_instance.subtitle", nil), versionId];
    } else {
        self.instanceRow.titleLabel.text = localize(@"home.current_instance.none.title", nil);
        self.instanceRow.subtitleLabel.text = localize(@"home.current_instance.none.subtitle", nil);
    }
    self.instanceRow.subtitleLabel.hidden = (self.instanceRow.subtitleLabel.text.length == 0);
}

- (void)actionPlay:(UIButton *)sender {
    LauncherNavigationController *nav = (LauncherNavigationController *)self.navigationController;
    [nav performInstallOrShowDetails:sender];
}

- (void)pushViewController:(UIViewController *)vc {
    // Pushed pages keep the shared bottom toolbar (version picker + Play button)
    if (!vc.toolbarItems) {
        vc.toolbarItems = self.toolbarItems;
    }
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)openCurrentInstance {
    NSDictionary *profile = PLProfiles.current.selectedProfile;
    if (profile != nil) {
        [self pushViewController:[LauncherProfilesViewController new]];
    } else {
        [self pushViewController:[DownloadCenterViewController new]];
    }
}

- (void)openAccountSelectorFromView:(UIView *)source {
    __weak LauncherNewsViewController *weakSelf = self;
    AccountListViewController *vc = [[AccountListViewController alloc] init];
    vc.whenDelete = ^void(NSString* name) {
        if ([name isEqualToString:getPrefObject(@"internal.selected_account")]) {
            BaseAuthenticator.current = nil;
            setPrefObject(@"internal.selected_account", @"");
            [sidebarViewController updateAccountInfo];
            [weakSelf refreshHome];
        }
    };
    vc.whenItemSelected = ^void() {
        setPrefObject(@"internal.selected_account", BaseAuthenticator.current.authData[@"username"]);
        [sidebarViewController updateAccountInfo];
        [weakSelf refreshHome];
    };
    vc.modalPresentationStyle = UIModalPresentationPopover;
    vc.preferredContentSize = CGSizeMake(350, 250);
    UIPopoverPresentationController *popoverController = vc.popoverPresentationController;
    popoverController.sourceView = source;
    popoverController.sourceRect = source.bounds;
    popoverController.permittedArrowDirections = UIPopoverArrowDirectionAny;
    popoverController.delegate = vc;
    [self presentViewController:vc animated:YES completion:nil];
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
