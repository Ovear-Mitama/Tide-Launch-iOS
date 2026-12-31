#import <UIKit/UIKit.h>

@interface LauncherSplitViewController : UISplitViewController

// YES when the sidebar is currently on screen (beside or over the content).
- (BOOL)isSidebarShown;
// Show or hide the sidebar.
- (void)toggleSidebar;
- (void)hideSidebar;
// Refresh the custom chrome: the account badge in the detail pane's top-left
// corner (only while the sidebar is hidden) and the floating sidebar toggle.
- (void)refreshChrome;

@end
