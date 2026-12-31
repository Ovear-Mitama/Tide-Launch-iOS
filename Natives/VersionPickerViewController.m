#import "VersionPickerViewController.h"
#import "LauncherTheme.h"
#import "PLProfiles.h"
#import "utils.h"

@interface PLVersionPickerCell : UITableViewCell
@property(nonatomic, strong) UIImageView *iconView;
@property(nonatomic, strong) UILabel *nameLabel;
@property(nonatomic, strong) UILabel *detailLabel;
@property(nonatomic, strong) UIButton *iconButton;
@property(nonatomic, strong) UIImageView *checkView;
@property(nonatomic, assign) BOOL currentProfile;
- (void)configureWithName:(NSString *)name detail:(NSString *)detail icon:(UIImage *)icon current:(BOOL)current;
@end

@implementation PLVersionPickerCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.layer.cornerRadius = 12;
        _iconView.layer.cornerCurve = kCACornerCurveContinuous;
        _iconView.clipsToBounds = YES;
        [self.contentView addSubview:_iconView];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        _nameLabel.textColor = UIColor.labelColor;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_nameLabel];

        _detailLabel = [[UILabel alloc] init];
        _detailLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        _detailLabel.textColor = UIColor.secondaryLabelColor;
        _detailLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [self.contentView addSubview:_detailLabel];

        _iconButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _iconButton.tintColor = LauncherTheme.accentColor;
        _iconButton.backgroundColor = [LauncherTheme.accentColor colorWithAlphaComponent:0.10];
        _iconButton.layer.cornerRadius = 16;
        _iconButton.layer.cornerCurve = kCACornerCurveContinuous;
        _iconButton.imageView.contentMode = UIViewContentModeScaleAspectFit;
        _iconButton.accessibilityLabel = localize(@"home.version_picker.change_icon", nil);
        [_iconButton setImage:[UIImage systemImageNamed:@"paintpalette.fill"] forState:UIControlStateNormal];
        [self.contentView addSubview:_iconButton];

        _checkView = [[UIImageView alloc] init];
        _checkView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_checkView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    CGFloat height = self.contentView.bounds.size.height;
    _iconView.frame = CGRectMake(16, (height - 46) * 0.5, 46, 46);
    CGFloat textX = CGRectGetMaxX(_iconView.frame) + 12;
    CGFloat textWidth = MAX(40.0, width - textX - 100.0);
    _nameLabel.frame = CGRectMake(textX, height * 0.5 - 20, textWidth, 21);
    _detailLabel.frame = CGRectMake(textX, height * 0.5 + 1, textWidth, 17);
    _iconButton.frame = CGRectMake(width - 82, (height - 32) * 0.5, 32, 32);
    _checkView.frame = CGRectMake(width - 42, (height - 24) * 0.5, 24, 24);
}

- (void)configureWithName:(NSString *)name detail:(NSString *)detail icon:(UIImage *)icon current:(BOOL)current {
    self.currentProfile = current;
    self.iconView.image = icon;
    self.nameLabel.text = name;
    self.detailLabel.text = detail;
    self.nameLabel.textColor = current ? LauncherTheme.accentColor : UIColor.labelColor;
    self.detailLabel.textColor = current ? [LauncherTheme.accentColor colorWithAlphaComponent:0.78] : UIColor.secondaryLabelColor;
    if (current) {
        self.checkView.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
        self.checkView.tintColor = LauncherTheme.accentColor;
    } else {
        self.checkView.image = [UIImage systemImageNamed:@"circle"];
        self.checkView.tintColor = UIColor.tertiaryLabelColor;
    }
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", name, detail];
    self.accessibilityTraits = current ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
}

@end

@interface VersionPickerViewController () <UITableViewDataSource, UITableViewDelegate>
@property(nonatomic, copy) NSString *selectedName;
@property(nonatomic, strong) NSMutableArray<NSString *> *names;
@property(nonatomic, strong) NSDictionary<NSString *, NSMutableDictionary *> *profiles;
@property(nonatomic, strong) UIView *dimView;
@property(nonatomic, strong) UIView *cardView;
@property(nonatomic, strong) UITableView *tableView;
@property(nonatomic, strong) UILabel *headerLabel;
@property(nonatomic, strong) NSLayoutConstraint *cardHeightConstraint;
@property(nonatomic, assign) CGFloat cardHeight;
@property(nonatomic, assign) BOOL didAnimateIn;
@property(nonatomic, assign) BOOL isDismissing;
@end

@implementation VersionPickerViewController

- (instancetype)initWithSelectedProfileName:(NSString *)selectedName {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _selectedName = [selectedName copy] ?: @"";
        _names = [NSMutableArray array];
        _profiles = @{};
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (void)reloadProfiles {
    [PLProfiles updateCurrent];
    PLProfiles *profiles = PLProfiles.current;
    NSDictionary *allProfiles = profiles.profiles ?: @{};
    self.profiles = allProfiles;
    if (profiles.selectedProfileName.length > 0) {
        self.selectedName = profiles.selectedProfileName;
    }
    self.names = [[allProfiles.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)] mutableCopy];
    NSInteger visible = (NSInteger)MAX(1.0, MIN((CGFloat)self.names.count, 5.0));
    self.cardHeight = 56.0 + (CGFloat)visible * 62.0 + 10.0;
    self.cardHeightConstraint.constant = self.cardHeight;
    [self.tableView reloadData];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;

    self.dimView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.dimView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.45];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.dimView.alpha = 0.0;
    [self.view addSubview:self.dimView];
    [self.dimView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(actionDismiss)]];

    UIView *card = [[UIView alloc] init];
    card.backgroundColor = UIColor.systemBackgroundColor;
    card.layer.cornerRadius = 26;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.shadowColor = UIColor.blackColor.CGColor;
    card.layer.shadowOpacity = 0.24;
    card.layer.shadowRadius = 26;
    card.layer.shadowOffset = CGSizeMake(0, 10);
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:card];
    self.cardView = card;

    self.headerLabel = [[UILabel alloc] init];
    self.headerLabel.text = localize(@"home.version_picker.title", nil);
    self.headerLabel.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    self.headerLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:self.headerLabel];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    close.tintColor = UIColor.tertiaryLabelColor;
    close.translatesAutoresizingMaskIntoConstraints = NO;
    close.accessibilityLabel = localize(@"Close", nil);
    [close addTarget:self action:@selector(actionDismiss) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:close];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight = 62;
    self.tableView.alwaysBounceVertical = NO;
    self.tableView.showsVerticalScrollIndicator = YES;
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.tableView registerClass:PLVersionPickerCell.class forCellReuseIdentifier:@"versionCell"];
    [card addSubview:self.tableView];

    [self reloadProfiles];

    self.cardHeightConstraint = [card.heightAnchor constraintEqualToConstant:self.cardHeight];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [card.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [card.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [card.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],
        self.cardHeightConstraint,
        [self.headerLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:22],
        [self.headerLabel.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [self.headerLabel.heightAnchor constraintEqualToConstant:26],
        [close.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [close.centerYAnchor constraintEqualToAnchor:self.headerLabel.centerYAnchor],
        [close.widthAnchor constraintEqualToConstant:32],
        [close.heightAnchor constraintEqualToConstant:32],
        [self.tableView.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [self.tableView.topAnchor constraintEqualToAnchor:self.headerLabel.bottomAnchor constant:6],
        [self.tableView.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-6],
    ]];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.didAnimateIn) {
        return;
    }
    self.didAnimateIn = YES;
    self.cardView.transform = CGAffineTransformMakeTranslation(0, self.view.bounds.size.height);
    self.cardView.alpha = 0.5;
    [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.dimView.alpha = 1.0;
    } completion:nil];
    [UIView animateWithDuration:0.44 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.5 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        self.cardView.transform = CGAffineTransformIdentity;
        self.cardView.alpha = 1.0;
    } completion:nil];
}

- (void)actionDismiss {
    if (self.isDismissing) {
        return;
    }
    self.isDismissing = YES;
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.cardView.transform = CGAffineTransformMakeTranslation(0, self.view.bounds.size.height);
        self.cardView.alpha = 0.0;
    } completion:^(BOOL finished) {
        [self dismissViewControllerAnimated:NO completion:nil];
    }];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.names.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    PLVersionPickerCell *cell = [tableView dequeueReusableCellWithIdentifier:@"versionCell" forIndexPath:indexPath];
    if (indexPath.row >= (NSInteger)self.names.count) {
        return cell;
    }
    NSString *name = self.names[indexPath.row];
    NSDictionary *profile = self.profiles[name] ?: @{};
    NSString *versionId = [profile[@"lastVersionId"] isKindOfClass:NSString.class] ? profile[@"lastVersionId"] : @"";
    NSString *iconKey = [profile[@"icon"] isKindOfClass:NSString.class] ? profile[@"icon"] : nil;
    UIImage *icon = [LauncherTheme versionIconForVersionId:versionId iconKey:iconKey];
    NSString *detail = versionId.length > 0 ? versionId : localize(@"home.version_picker.no_version", nil);
    [cell configureWithName:name detail:detail icon:icon current:[name isEqualToString:self.selectedName]];
    cell.iconButton.tag = indexPath.row;
    [cell.iconButton removeTarget:self action:@selector(changeIconTapped:) forControlEvents:UIControlEventTouchUpInside];
    [cell.iconButton addTarget:self action:@selector(changeIconTapped:) forControlEvents:UIControlEventTouchUpInside];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.names.count) {
        return;
    }
    NSString *name = self.names[indexPath.row];
    if (![name isEqualToString:self.selectedName]) {
        self.selectedName = name;
        [PLProfiles.current setSelectedProfileName:name];
        if (self.onSelectionChanged) {
            self.onSelectionChanged(name);
        }
    }
    [self actionDismiss];
}

#pragma mark - Icon changes

- (void)changeIconTapped:(UIButton *)sender {
    NSInteger row = sender.tag;
    if (row < 0 || row >= (NSInteger)self.names.count) {
        return;
    }
    NSString *name = self.names[row];
    NSDictionary *profile = self.profiles[name];
    if (!profile) {
        return;
    }
    NSString *storedKey = [profile[@"icon"] isKindOfClass:NSString.class] ? profile[@"icon"] : @"auto";
    NSString *versionId = [profile[@"lastVersionId"] isKindOfClass:NSString.class] ? profile[@"lastVersionId"] : @"";
    NSArray<NSArray<NSString *> *> *choices = @[
        @[@"auto", localize(@"home.version_icon.auto", nil)],
        @[@"vanilla", localize(@"home.version_icon.vanilla", nil)],
        @[@"fabric", localize(@"home.version_icon.fabric", nil)],
        @[@"quilt", localize(@"home.version_icon.quilt", nil)],
        @[@"forge", localize(@"home.version_icon.forge", nil)],
        @[@"neoforge", localize(@"home.version_icon.neoforge", nil)],
        @[@"optifine", localize(@"home.version_icon.optifine", nil)],
    ];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:localize(@"home.version_icon.title", nil) message:name preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSArray<NSString *> *choice in choices) {
        NSString *key = choice[0];
        NSString *title = choice[1];
        if ([storedKey isEqualToString:key]) {
            title = [title stringByAppendingString:@"  ✓"];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf applyIconKey:key toProfileNamed:name];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = sender;
        sheet.popoverPresentationController.sourceRect = sender.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)applyIconKey:(NSString *)key toProfileNamed:(NSString *)name {
    NSMutableDictionary *profile = self.profiles[name];
    if (!profile) {
        return;
    }
    if ([key isEqualToString:@"auto"]) {
        [profile removeObjectForKey:@"icon"];
    } else {
        profile[@"icon"] = key;
    }
    [PLProfiles.current save];
    [self.tableView reloadData];
}

@end
