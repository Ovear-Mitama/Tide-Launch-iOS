#import "LauncherTheme.h"

@implementation LauncherTheme

+ (UIColor *)accentColor {
    // Signature blue #1976D2
    return [UIColor colorWithRed:25/255.0 green:118/255.0 blue:210/255.0 alpha:1.0];
}

+ (UIColor *)accentColorPressed {
    // #1565C0
    return [UIColor colorWithRed:21/255.0 green:101/255.0 blue:192/255.0 alpha:1.0];
}

+ (void)applyGlobalAppearance {
    UIColor *accent = self.accentColor;

    UIWindow.appearance.tintColor = accent;
    UIBarButtonItem.appearance.tintColor = accent;
    UIToolbar.appearance.tintColor = accent;
    UISwitch.appearance.onTintColor = accent;
    UIProgressView.appearance.progressTintColor = accent;
    UISegmentedControl.appearance.selectedSegmentTintColor = accent;

    UINavigationBar *navBar = UINavigationBar.appearance;
    navBar.tintColor = accent;
    NSDictionary *titleAttributes = @{
        NSFontAttributeName: [UIFont boldSystemFontOfSize:17],
        NSForegroundColorAttributeName: UIColor.labelColor
    };
    navBar.titleTextAttributes = titleAttributes;
    if (@available(iOS 15.0, *)) {
        UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
        [appearance configureWithDefaultBackground];
        appearance.titleTextAttributes = titleAttributes;
        navBar.standardAppearance = appearance;
        navBar.scrollEdgeAppearance = appearance;
        navBar.compactAppearance = appearance;
    }
}

#pragma mark - Version icons

+ (NSString *)detectedIconKeyForVersionId:(NSString *)versionId {
    NSString *lower = versionId.lowercaseString ?: @"";
    if ([lower containsString:@"neoforge"]) return @"neoforge";
    if ([lower containsString:@"optifine"] || [lower containsString:@"optifabric"]) return @"optifine";
    if ([lower containsString:@"quilt"]) return @"quilt";
    if ([lower containsString:@"fabric"]) return @"fabric";
    if ([lower containsString:@"forge"]) return @"forge";
    return @"vanilla";
}

+ (UIImage *)versionIconForVersionId:(NSString *)versionId iconKey:(NSString *)iconKey {
    NSDictionary<NSString *, NSString *> *assets = @{
        @"vanilla": @"MinecraftGrassBlock",
        @"fabric": @"LoaderFabric",
        @"quilt": @"LoaderQuilt",
        @"forge": @"LoaderForge",
        @"neoforge": @"LoaderNeoForge",
        @"optifine": @"LoaderOptiFine",
    };
    NSString *key = iconKey.length > 0 ? iconKey : @"auto";
    if ([key isEqualToString:@"auto"]) {
        key = [self detectedIconKeyForVersionId:versionId];
    }
    NSString *assetName = assets[key] ?: assets[@"vanilla"];
    return [UIImage imageNamed:assetName] ?: [UIImage imageNamed:@"DefaultProfile"];
}

+ (NSURL *)threeDHeadURLForAuthData:(NSDictionary *)authData size:(NSInteger)size {
    NSString *profileId = authData[@"profileId"];
    if (![profileId isKindOfClass:NSString.class] || profileId.length == 0) {
        return nil;
    }
    if (size <= 0) size = 160;
    return [NSURL URLWithString:[NSString stringWithFormat:@"https://mc-heads.net/head/%@/%ld", profileId, (long)size]];
}

@end

@implementation LauncherMenuCell
{
    UIView *_activeHighlightView;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        // Rounded, inset highlight for the sidebar selection
        UIView *highlight = [[UIView alloc] init];
        highlight.backgroundColor = [LauncherTheme.accentColor colorWithAlphaComponent:0.14];
        highlight.layer.cornerRadius = 10;
        highlight.layer.cornerCurve = kCACornerCurveContinuous;
        highlight.translatesAutoresizingMaskIntoConstraints = NO;
        highlight.userInteractionEnabled = NO;

        [self.contentView insertSubview:highlight atIndex:0];
        [NSLayoutConstraint activateConstraints:@[
            [highlight.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:8],
            [highlight.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-8],
            [highlight.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:2],
            [highlight.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-2],
        ]];
        _activeHighlightView = highlight;
        [self applyActiveRowAppearance];
    }
    return self;
}

- (void)applyActiveRowAppearance {
    _activeHighlightView.hidden = !_activeRow;
    self.textLabel.textColor = _activeRow ? LauncherTheme.accentColor : UIColor.labelColor;
    self.imageView.tintColor = _activeRow ? LauncherTheme.accentColor : UIColor.secondaryLabelColor;
}

- (void)setActiveRow:(BOOL)activeRow {
    _activeRow = activeRow;
    [self applyActiveRowAppearance];
}

// The sidebar controller drives the appearance via `activeRow`; UIKit's own
// selection/highlight bookkeeping (which runs asynchronously around taps and
// reloads) must not overwrite the accent colors.
- (void)setSelected:(BOOL)selected animated:(BOOL)animated {
    [super setSelected:selected animated:animated];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _activeRow = NO;
    [self applyActiveRowAppearance];
}

@end
