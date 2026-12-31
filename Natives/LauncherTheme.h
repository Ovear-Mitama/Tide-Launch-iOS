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

// Sidebar cell with a rounded, inset highlight for the active row.
// The highlight is driven explicitly through `activeRow` instead of the table's
// selection state so the accent colors show up on the very first tap.
@interface LauncherMenuCell : UITableViewCell
@property (nonatomic, assign, getter=isActiveRow) BOOL activeRow;
@end

NS_ASSUME_NONNULL_END
