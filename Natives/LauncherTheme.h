#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Launcher theme: signature blue accent, rounded sidebar
// highlights and a bold, prominent launch button.
@interface LauncherTheme : NSObject

// Signature blue (#1976D2)
@property(class, nonatomic, readonly) UIColor *accentColor;
// Darker variant for pressed states (#1565C0)
@property(class, nonatomic, readonly) UIColor *accentColorPressed;

// Applies the theme to UIKit appearance proxies. Call once before building UI.
+ (void)applyGlobalAppearance;

@end

// Sidebar cell with a rounded, inset selection highlight.
@interface LauncherMenuCell : UITableViewCell
@end

NS_ASSUME_NONNULL_END
