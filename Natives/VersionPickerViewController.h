#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A self-drawn version switcher presented as a bottom card (no UIMenu and no
// native popover). Shows every profile with a Minecraft-style icon, the
// version id and lets the user customize the icon.
@interface VersionPickerViewController : UIViewController

// Called after a different profile has been selected and saved.
@property(nonatomic, copy, nullable) void (^onSelectionChanged)(NSString *profileName);

- (instancetype)initWithSelectedProfileName:(nullable NSString *)selectedName;

@end

NS_ASSUME_NONNULL_END
