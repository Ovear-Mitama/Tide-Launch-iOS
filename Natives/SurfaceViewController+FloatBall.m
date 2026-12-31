#import "SurfaceViewController.h"
#import "utils.h"
#import "LauncherPreferences.h"

@interface QuickSettingsViewController : UIViewController
@property(nonatomic, weak) SurfaceViewController *surface;
@property(nonatomic) UILabel *resolutionValueLabel;
@property(nonatomic) UILabel *memoryValueLabel;
@end

@implementation QuickSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UIScrollView *scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:scrollView];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:scrollView.topAnchor constant:24],
        [stack.leadingAnchor constraintEqualToAnchor:scrollView.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:scrollView.trailingAnchor constant:-20],
        [stack.bottomAnchor constraintEqualToAnchor:scrollView.bottomAnchor constant:-24],
        [stack.widthAnchor constraintEqualToAnchor:scrollView.widthAnchor constant:-40]
    ]];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = localize(@"quick.title", nil);
    titleLabel.font = [UIFont boldSystemFontOfSize:20];
    [stack addArrangedSubview:titleLabel];

    // ---- Resolution ----
    int resolution = (int)roundf(getPrefFloat(@"video.resolution"));
    self.resolutionValueLabel = [[UILabel alloc] init];
    self.resolutionValueLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.resolutionValueLabel.text = [NSString stringWithFormat:@"%@: %d%%",
        localize(@"quick.resolution", nil), resolution];
    [stack addArrangedSubview:self.resolutionValueLabel];

    UISlider *slider = [[UISlider alloc] init];
    slider.minimumValue = 25.0;
    slider.maximumValue = 150.0;
    slider.value = (float)resolution;
    slider.continuous = YES;
    [slider addTarget:self action:@selector(resolutionChanged:)
        forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:slider];

    UIStackView *presets = [[UIStackView alloc] init];
    presets.axis = UILayoutConstraintAxisHorizontal;
    presets.spacing = 8;
    presets.distribution = UIStackViewDistributionFillEqually;
    NSArray *presetValues = @[@50, @75, @100, @125, @150];
    for (NSNumber *preset in presetValues) {
        UIButton *presetButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [presetButton setTitle:[NSString stringWithFormat:@"%@%%", preset] forState:UIControlStateNormal];
        presetButton.titleLabel.font = [UIFont systemFontOfSize:14];
        presetButton.backgroundColor = [UIColor secondarySystemBackgroundColor];
        presetButton.layer.cornerRadius = 8.0;
        presetButton.tag = preset.intValue;
        [presetButton addTarget:self action:@selector(presetTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [presets addArrangedSubview:presetButton];
    }
    [stack addArrangedSubview:presets];

    __weak typeof(self) weakSelf = self;

    // ---- Memory (applies on the next launch) ----
    long long totalMB = (long long)(NSProcessInfo.processInfo.physicalMemory / 1048576);
    int autoMemory = getPrefBool(@"java.auto_ram") ? (int)(totalMB * 0.25) : getPrefInt(@"java.allocated_memory");
    int minMemory = 256;
    int maxMemory = (int)MIN(8192LL, MAX(1024LL, totalMB * 3 / 4));
    int memory = MAX(minMemory, MIN(maxMemory, autoMemory));
    self.memoryValueLabel = [[UILabel alloc] init];
    self.memoryValueLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.memoryValueLabel.text = [NSString stringWithFormat:@"%@: %d MB",
        localize(@"quick.memory", nil), memory];
    [stack addArrangedSubview:self.memoryValueLabel];

    UISlider *memorySlider = [[UISlider alloc] init];
    memorySlider.minimumValue = (float)minMemory;
    memorySlider.maximumValue = (float)maxMemory;
    memorySlider.value = (float)memory;
    memorySlider.continuous = YES;
    [memorySlider addTarget:self action:@selector(memoryChanged:)
        forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:memorySlider];

    UILabel *memoryHint = [[UILabel alloc] init];
    memoryHint.font = [UIFont systemFontOfSize:12];
    memoryHint.textColor = UIColor.secondaryLabelColor;
    memoryHint.numberOfLines = 0;
    memoryHint.text = localize(@"quick.memory.hint", nil);
    [stack addArrangedSubview:memoryHint];

    [self addButtonToStack:stack title:localize(@"quick.controls", nil) handler:^{
        SurfaceViewController *s = weakSelf.surface;
        [weakSelf dismissViewControllerAnimated:YES completion:^{
            [s actionOpenCustomControls];
        }];
    }];
    [self addButtonToStack:stack title:localize(@"quick.preferences", nil) handler:^{
        SurfaceViewController *s = weakSelf.surface;
        [weakSelf dismissViewControllerAnimated:YES completion:^{
            [s actionOpenPreferences];
        }];
    }];
    [self addButtonToStack:stack title:localize(@"quick.log", nil) handler:^{
        SurfaceViewController *s = weakSelf.surface;
        [weakSelf dismissViewControllerAnimated:YES completion:^{
            [s.logOutputView actionToggleLogOutput];
        }];
    }];
    [self addButtonToStack:stack title:localize(@"quick.hide_ball", nil) handler:^{
        setPrefBool(@"general.floating_ball", NO);
        [weakSelf.surface.floatingBallView removeFromSuperview];
        weakSelf.surface.floatingBallView = nil;
        [weakSelf dismissViewControllerAnimated:YES completion:nil];
    }];
    [self addButtonToStack:stack title:localize(@"quick.force_close", nil) destructive:YES handler:^{
        SurfaceViewController *s = weakSelf.surface;
        [weakSelf dismissViewControllerAnimated:YES completion:^{
            [s actionForceClose];
        }];
    }];
    [self addButtonToStack:stack title:localize(@"quick.close", nil) handler:^{
        [weakSelf dismissViewControllerAnimated:YES completion:nil];
    }];

    if (@available(iOS 15.0, *)) {
        if (self.sheetPresentationController) {
            self.sheetPresentationController.detents = @[
                UISheetPresentationControllerDetent.mediumDetent,
                UISheetPresentationControllerDetent.largeDetent];
            self.sheetPresentationController.prefersGrabberVisible = YES;
        }
    }
}

- (UIButton *)addButtonToStack:(UIStackView *)stack title:(NSString *)title handler:(void (^)(void))handler {
    return [self addButtonToStack:stack title:title destructive:NO handler:handler];
}

- (UIButton *)addButtonToStack:(UIStackView *)stack title:(NSString *)title destructive:(BOOL)destructive handler:(void (^)(void))handler {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    button.backgroundColor = [UIColor secondarySystemBackgroundColor];
    button.layer.cornerRadius = 10.0;
    [button setTitleColor:destructive ? UIColor.systemRedColor : UIColor.systemBlueColor
        forState:UIControlStateNormal];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        handler();
    }] forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:button];
    return button;
}

- (void)applyResolution:(int)value {
    value = MAX(25, MIN(150, value));
    self.resolutionValueLabel.text = [NSString stringWithFormat:@"%@: %d%%",
        localize(@"quick.resolution", nil), value];
    setPrefFloat(@"video.resolution", (float)value);
    [self.surface updateSavedResolution];
}

- (void)resolutionChanged:(UISlider *)slider {
    int value = (int)roundf(slider.value);
    slider.value = (float)value;
    [self applyResolution:value];
}

- (void)presetTapped:(UIButton *)sender {
    [self applyResolution:(int)sender.tag];
}

- (void)applyMemory:(int)value {
    value = MAX(256, value);
    self.memoryValueLabel.text = [NSString stringWithFormat:@"%@: %d MB",
        localize(@"quick.memory", nil), value];
    setPrefInt(@"java.allocated_memory", value);
    setPrefBool(@"java.auto_ram", NO);
}

- (void)memoryChanged:(UISlider *)slider {
    int value = (int)roundf(slider.value / 64.0f) * 64;
    slider.value = (float)value;
    [self applyMemory:value];
}

@end

@implementation SurfaceViewController(FloatBall)

- (void)setupFloatingBall {
    if (self.floatingBallView) {
        [self.floatingBallView removeFromSuperview];
        self.floatingBallView = nil;
    }
    if (!getPrefBool(@"general.floating_ball")) {
        return;
    }

    CGFloat size = 52.0;
    CGFloat margin = 8.0;
    UIButton *ball = [UIButton buttonWithType:UIButtonTypeCustom];
    ball.frame = CGRectMake(self.view.bounds.size.width - size - margin,
        self.view.bounds.size.height * 0.42, size, size);
    ball.backgroundColor = [UIColor colorWithRed:0.10 green:0.46 blue:0.82 alpha:0.88];
    ball.tintColor = UIColor.whiteColor;
    ball.layer.cornerRadius = size / 2.0;
    ball.layer.masksToBounds = YES;
    ball.adjustsImageWhenHighlighted = NO;
    [ball setImage:[UIImage systemImageNamed:@"wrench.and.screwdriver.fill"]
        forState:UIControlStateNormal];
    ball.accessibilityLabel = localize(@"quick.title", nil);

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(floatingBallPanned:)];
    [ball addGestureRecognizer:pan];
    [ball addTarget:self action:@selector(floatingBallTapped)
        forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:ball];
    self.floatingBallView = ball;
}

- (void)floatingBallPanned:(UIPanGestureRecognizer *)pan {
    UIView *ball = pan.view;
    CGPoint translation = [pan translationInView:self.view];
    CGPoint center = ball.center;
    center.x += translation.x;
    center.y += translation.y;

    CGFloat half = ball.bounds.size.width / 2.0;
    CGFloat padding = 4.0;
    CGFloat minX = half + padding;
    CGFloat maxX = self.view.bounds.size.width - half - padding;
    CGFloat minY = self.view.safeAreaInsets.top + half + padding;
    CGFloat maxY = self.view.bounds.size.height - self.view.safeAreaInsets.bottom - half - padding;
    if (maxX < minX) maxX = minX;
    if (maxY < minY) maxY = minY;
    center.x = MIN(MAX(center.x, minX), maxX);
    center.y = MIN(MAX(center.y, minY), maxY);
    ball.center = center;

    if (pan.state == UIGestureRecognizerStateEnded ||
        pan.state == UIGestureRecognizerStateCancelled) {
        [pan setTranslation:CGPointZero inView:self.view];
    }
}

- (void)floatingBallTapped {
    [self showQuickSettings];
}

- (void)showQuickSettings {
    QuickSettingsViewController *vc = [[QuickSettingsViewController alloc] init];
    vc.surface = self;
    [self presentViewController:vc animated:YES completion:nil];
}

@end
