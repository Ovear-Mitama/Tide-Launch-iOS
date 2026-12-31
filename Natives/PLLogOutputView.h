#import <UIKit/UIKit.h>

@interface PLLogOutputView : UIView
@property(nonatomic) UINavigationController *navController;
- (void)actionStartStopLogOutput;
- (void)actionToggleLogOutput;
+ (void)appendToLog:(NSString *)line;
+ (BOOL)handleExitCode:(int)code;
// Shows the live log overlay on screen while the game is launching.
+ (void)showLaunchLog;
// Called when the game has rendered its first frames: hides the launch log overlay.
+ (void)onGameFrameRendered;
@end
