#import "HMCLTheme.h"

@implementation HMCLTheme

+ (UIColor *)accentColor {
    // HMCL signature blue #1976D2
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

@end

@implementation HMCLMenuCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        // Rounded, inset highlight like HMCL's sidebar selection
        UIView *highlight = [[UIView alloc] init];
        highlight.backgroundColor = [HMCLTheme.accentColor colorWithAlphaComponent:0.14];
        highlight.layer.cornerRadius = 10;
        highlight.layer.cornerCurve = kCACornerCurveContinuous;
        highlight.translatesAutoresizingMaskIntoConstraints = NO;

        UIView *container = [[UIView alloc] init];
        container.backgroundColor = UIColor.clearColor;
        [container addSubview:highlight];
        [NSLayoutConstraint activateConstraints:@[
            [highlight.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:8],
            [highlight.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-8],
            [highlight.topAnchor constraintEqualToAnchor:container.topAnchor constant:2],
            [highlight.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-2],
        ]];
        self.selectedBackgroundView = container;
        self.multipleSelectionBackgroundView = container;
    }
    return self;
}

- (void)applySelectionColors:(BOOL)selected {
    self.textLabel.textColor = selected ? HMCLTheme.accentColor : UIColor.labelColor;
    self.imageView.tintColor = selected ? HMCLTheme.accentColor : UIColor.secondaryLabelColor;
}

- (void)setSelected:(BOOL)selected animated:(BOOL)animated {
    [super setSelected:selected animated:animated];
    [self applySelectionColors:selected];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    // Keep the accent colors stable while the row is being pressed
    if (self.isSelected) {
        [self applySelectionColors:YES];
    }
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self applySelectionColors:self.isSelected];
}

@end
