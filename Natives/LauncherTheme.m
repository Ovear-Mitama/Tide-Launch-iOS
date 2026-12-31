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

static NSCache *PLVersionIconCache(void) {
    static NSCache *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSCache alloc] init];
        cache.countLimit = 64;
    });
    return cache;
}

static UIBezierPath *PLPolygonPath(NSArray<NSValue *> *points) {
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSUInteger i = 0; i < points.count; i++) {
        CGPoint p = points[i].CGPointValue;
        if (i == 0) {
            [path moveToPoint:p];
        } else {
            [path addLineToPoint:p];
        }
    }
    [path closePath];
    return path;
}

static void PLFillPolygon(CGContextRef ctx, NSArray<NSValue *> *points, UIColor *color) {
    UIBezierPath *path = PLPolygonPath(points);
    [color setFill];
    [path fill];
}

static NSArray<NSValue *> *PLPoints(CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2, CGFloat x3, CGFloat y3, CGFloat x4, CGFloat y4) {
    return @[
        [NSValue valueWithCGPoint:CGPointMake(x1, y1)],
        [NSValue valueWithCGPoint:CGPointMake(x2, y2)],
        [NSValue valueWithCGPoint:CGPointMake(x3, y3)],
        [NSValue valueWithCGPoint:CGPointMake(x4, y4)],
    ];
}

+ (void)pl_drawGrassBlock:(CGContextRef)ctx {
    // Isometric cube (64x64): top rhombus, left face, right face.
    NSArray<NSValue *> *top = PLPoints(32, 5, 59, 17, 32, 29, 5, 17);
    NSArray<NSValue *> *leftGrass = PLPoints(5, 17, 32, 29, 32, 36, 5, 24);
    NSArray<NSValue *> *leftDirt = PLPoints(5, 24, 32, 36, 32, 59, 5, 47);
    NSArray<NSValue *> *rightGrass = PLPoints(32, 29, 59, 17, 59, 24, 32, 36);
    NSArray<NSValue *> *rightDirt = PLPoints(32, 36, 59, 24, 59, 47, 32, 59);

    // Top face with a pixel mosaic clipped to the rhombus.
    PLFillPolygon(ctx, top, [UIColor colorWithRed:0.49 green:0.76 blue:0.30 alpha:1.0]);
    CGContextSaveGState(ctx);
    [PLPolygonPath(top) addClip];
    for (int i = 0; i < 46; i++) {
        CGFloat px = 4 + (CGFloat)((i * 13 + 5) % 55);
        CGFloat py = 4 + (CGFloat)((i * 7 + 3) % 26);
        UIColor *tone = (i % 3 == 0)
            ? [UIColor colorWithRed:0.42 green:0.69 blue:0.25 alpha:1.0]
            : [UIColor colorWithRed:0.60 green:0.85 blue:0.38 alpha:1.0];
        [tone setFill];
        CGContextFillRect(ctx, CGRectMake(px, py, 5, 4));
    }
    CGContextRestoreGState(ctx);

    // Left (lit) face.
    PLFillPolygon(ctx, leftGrass, [UIColor colorWithRed:0.40 green:0.66 blue:0.24 alpha:1.0]);
    PLFillPolygon(ctx, leftDirt, [UIColor colorWithRed:0.61 green:0.42 blue:0.27 alpha:1.0]);
    CGContextSaveGState(ctx);
    [PLPolygonPath(leftDirt) addClip];
    for (int i = 0; i < 24; i++) {
        CGFloat px = 5 + (CGFloat)((i * 9 + 2) % 27);
        CGFloat py = 26 + (CGFloat)((i * 11 + 4) % 32);
        UIColor *tone = (i % 2 == 0)
            ? [UIColor colorWithRed:0.53 green:0.36 blue:0.22 alpha:1.0]
            : [UIColor colorWithRed:0.69 green:0.49 blue:0.32 alpha:1.0];
        [tone setFill];
        CGContextFillRect(ctx, CGRectMake(px, py, 5, 4));
    }
    CGContextRestoreGState(ctx);

    // Right (shaded) face.
    PLFillPolygon(ctx, rightGrass, [UIColor colorWithRed:0.31 green:0.55 blue:0.19 alpha:1.0]);
    PLFillPolygon(ctx, rightDirt, [UIColor colorWithRed:0.48 green:0.32 blue:0.20 alpha:1.0]);
    CGContextSaveGState(ctx);
    [PLPolygonPath(rightDirt) addClip];
    for (int i = 0; i < 20; i++) {
        CGFloat px = 32 + (CGFloat)((i * 11 + 3) % 27);
        CGFloat py = 26 + (CGFloat)((i * 7 + 2) % 32);
        UIColor *tone = (i % 2 == 0)
            ? [UIColor colorWithRed:0.42 green:0.28 blue:0.17 alpha:1.0]
            : [UIColor colorWithRed:0.55 green:0.37 blue:0.23 alpha:1.0];
        [tone setFill];
        CGContextFillRect(ctx, CGRectMake(px, py, 5, 4));
    }
    CGContextRestoreGState(ctx);
}

+ (void)pl_drawLoaderBadge:(NSString *)key inContext:(CGContextRef)ctx {
    UIColor *bg = nil;
    UIColor *fg = UIColor.whiteColor;
    NSString *label = @"";
    if ([key isEqualToString:@"fabric"]) {
        bg = [UIColor colorWithRed:0.85 green:0.73 blue:0.56 alpha:1.0];
        fg = [UIColor colorWithRed:0.25 green:0.17 blue:0.10 alpha:1.0];
        label = @"Fa";
    } else if ([key isEqualToString:@"quilt"]) {
        bg = [UIColor colorWithRed:0.55 green:0.42 blue:0.82 alpha:1.0];
        label = @"Q";
    } else if ([key isEqualToString:@"forge"]) {
        bg = [UIColor colorWithRed:0.21 green:0.25 blue:0.33 alpha:1.0];
        label = @"Fo";
    } else if ([key isEqualToString:@"neoforge"]) {
        bg = [UIColor colorWithRed:0.95 green:0.42 blue:0.11 alpha:1.0];
        label = @"NF";
    } else if ([key isEqualToString:@"optifine"]) {
        bg = [UIColor colorWithRed:0.80 green:0.20 blue:0.18 alpha:1.0];
        label = @"OF";
    } else {
        bg = [UIColor colorWithRed:0.44 green:0.47 blue:0.53 alpha:1.0];
        label = @"MC";
    }
    UIBezierPath *rounded = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(6, 6, 52, 52) cornerRadius:14];
    [bg setFill];
    [rounded fill];
    // Soft gloss on the top half.
    [[UIColor colorWithWhite:1.0 alpha:0.14] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(10, 8, 44, 22) cornerRadius:11] fill];
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.alignment = NSTextAlignmentCenter;
    CGFloat fontSize = label.length >= 2 ? 25 : 31;
    NSDictionary *attrs = @{
        NSFontAttributeName: [UIFont systemFontOfSize:fontSize weight:UIFontWeightHeavy],
        NSForegroundColorAttributeName: fg,
        NSParagraphStyleAttributeName: style,
    };
    CGSize textSize = [label sizeWithAttributes:attrs];
    [label drawInRect:CGRectMake(6, 33 - textSize.height / 2.0, 52, textSize.height) withAttributes:attrs];
}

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
    NSSet<NSString *> *allowed = [NSSet setWithObjects:@"vanilla", @"fabric", @"quilt", @"forge", @"neoforge", @"optifine", nil];
    NSString *key = iconKey.length > 0 ? iconKey : @"auto";
    if ([key isEqualToString:@"auto"]) {
        key = [self detectedIconKeyForVersionId:versionId];
    }
    if (![allowed containsObject:key]) {
        key = @"vanilla";
    }
    NSString *cacheKey = [@"versionIcon." stringByAppendingString:key];
    UIImage *cached = [PLVersionIconCache() objectForKey:cacheKey];
    if (cached) {
        return cached;
    }
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(64, 64) format:format];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *rendererContext) {
        if ([key isEqualToString:@"vanilla"]) {
            [self pl_drawGrassBlock:rendererContext.CGContext];
        } else {
            [self pl_drawLoaderBadge:key inContext:rendererContext.CGContext];
        }
    }];
    [PLVersionIconCache() setObject:image forKey:cacheKey];
    return image;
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
