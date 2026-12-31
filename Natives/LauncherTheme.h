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

// Version icons: the vanilla grass block (original textures) or the logo of
// the installed mod loader. `iconKey` is one of "auto", "vanilla", "fabric",
// "quilt", "forge", "neoforge", "optifine"; "auto" (or nil) picks the loader
// from the version id.
+ (UIImage *)versionIconForVersionId:(nullable NSString *)versionId iconKey:(nullable NSString *)iconKey;
// Isometric 3D head render for online accounts (nil when there is no profile id).
+ (nullable NSURL *)threeDHeadURLForAuthData:(nullable NSDictionary *)authData size:(NSInteger)size;
// Normalized icon key ("vanilla", "fabric", "quilt", "forge", "neoforge",
// "optifine") detected from a version id such as "26.4.1-Fabric 0.17.2".
+ (NSString *)detectedIconKeyForVersionId:(nullable NSString *)versionId;

@end

// Sidebar cell with a rounded, inset highlight for the active row.
// The highlight is driven explicitly through `activeRow` instead of the table's
// selection state so the accent colors show up on the very first tap.
@interface LauncherMenuCell : UITableViewCell
@property (nonatomic, assign, getter=isActiveRow) BOOL activeRow;
@end

NS_ASSUME_NONNULL_END
