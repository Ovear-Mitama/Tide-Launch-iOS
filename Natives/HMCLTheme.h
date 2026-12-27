#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// HMCL-inspired launcher theme: signature blue accent, rounded sidebar
// highlights and a bold, prominent launch button.
@interface HMCLTheme : NSObject

// HMCL signature blue (#1976D2)
@property(class, nonatomic, readonly) UIColor *accentColor;
// Darker variant for pressed states (#1565C0)
@property(class, nonatomic, readonly) UIColor *accentColorPressed;

// Applies the theme to UIKit appearance proxies. Call once before building UI.
+ (void)applyGlobalAppearance;

@end

// Sidebar cell with an HMCL-style rounded, inset selection highlight.
@interface HMCLMenuCell : UITableViewCell
@end

NS_ASSUME_NONNULL_END
