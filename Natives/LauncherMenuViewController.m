#import "authenticator/BaseAuthenticator.h"
#import "AccountListViewController.h"
#import "AFNetworking.h"
#import "ALTServerConnection.h"
#import "LauncherTheme.h"
#import "LauncherNavigationController.h"
#import "LauncherMenuViewController.h"
#import "LauncherNewsViewController.h"
#import "LauncherPreferences.h"
#import "LauncherPreferencesViewController.h"
#import "LauncherProfilesViewController.h"
#import "DownloadCenterViewController.h"
#import "AutoLoaderInstallViewController.h"
#import "ModManageViewController.h"
#import "PLProfiles.h"
#import "UIButton+AFNetworking.h"
#import "UIImageView+AFNetworking.h"
#import "UIKit+hook.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

#include <dlfcn.h>

@implementation LauncherMenuCustomItem

+ (LauncherMenuCustomItem *)title:(NSString *)title imageName:(NSString *)imageName action:(id)action {
    LauncherMenuCustomItem *item = [[LauncherMenuCustomItem alloc] init];
    item.title = title;
    item.imageName = imageName;
    item.action = action;
    return item;
}

+ (LauncherMenuCustomItem *)vcClass:(Class)class {
    id vc = [class new];
    LauncherMenuCustomItem *item = [[LauncherMenuCustomItem alloc] init];
    item.title = [vc title];
    item.imageName = [vc imageName];
    // View controllers are put into an array to keep its state
    item.vcArray = @[vc];
    return item;
}

+ (LauncherMenuCustomItem *)sectionHeader:(NSString *)title {
    LauncherMenuCustomItem *item = [[LauncherMenuCustomItem alloc] init];
    item.title = title;
    item.isSectionHeader = YES;
    return item;
}

@end

@interface LauncherMenuViewController()
@property(nonatomic) NSMutableArray<LauncherMenuCustomItem*> *options;
@property(nonatomic) UILabel *statusLabel;
@property(nonatomic) int lastSelectedIndex;
@property(nonatomic) NSInteger accountRowIndex;
@property(nonatomic) NSInteger instanceRowIndex;
@property(nonatomic) NSInteger profilesRowIndex;
@property(nonatomic) NSInteger downloadRowIndex;
@end

@implementation LauncherMenuViewController

#define contentNavigationController ((LauncherNavigationController *)self.splitViewController.viewControllers[1])

- (void)viewDidLoad {
    [super viewDidLoad];
    
    self.isInitialVc = YES;
    
    UIImageView *titleView = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"AppLogo"]];
    [titleView setContentMode:UIViewContentModeScaleAspectFit];
    self.navigationItem.titleView = titleView;
    [titleView sizeToFit];
    
    // Sidebar: navigation entries live in the left sidebar,
    // grouped into "Account", "Game" and "General" sections.
    NSMutableArray<LauncherMenuCustomItem *> *options = [NSMutableArray new];
    __weak LauncherMenuViewController *weakSelf = self;

    // Landing page (home) - no section header above the first entry
    [options addObject:[LauncherMenuCustomItem vcClass:LauncherNewsViewController.class]];

    // ---- Account
    [options addObject:[LauncherMenuCustomItem sectionHeader:localize(@"home.section.account", nil)]];
    self.accountRowIndex = options.count;
    [options addObject:[LauncherMenuCustomItem
                         title:localize(@"home.account.none.title", nil)
                     imageName:@"person.fill"
                        action:^{
        [weakSelf openAccountSelectorForRow:weakSelf.accountRowIndex];
    }]];

    // ---- Game
    [options addObject:[LauncherMenuCustomItem sectionHeader:localize(@"home.section.game", nil)]];
    self.instanceRowIndex = options.count;
    [options addObject:[LauncherMenuCustomItem
                         title:localize(@"home.current_instance.none.title", nil)
                     imageName:@"cube.fill"
                        action:^{
        if (PLProfiles.current.selectedProfile == nil) {
            [weakSelf selectSidebarRow:weakSelf.downloadRowIndex];
        } else {
            [weakSelf selectSidebarRow:weakSelf.profilesRowIndex];
        }
    }]];
    self.profilesRowIndex = options.count;
    [options addObject:[LauncherMenuCustomItem vcClass:LauncherProfilesViewController.class]];
    self.downloadRowIndex = options.count;
    [options addObject:[LauncherMenuCustomItem vcClass:DownloadCenterViewController.class]];
    [options addObject:[LauncherMenuCustomItem vcClass:ModManageViewController.class]];
    [options addObject:[LauncherMenuCustomItem vcClass:AutoLoaderInstallViewController.class]];

    // ---- General
    [options addObject:[LauncherMenuCustomItem sectionHeader:localize(@"home.section.general", nil)]];
    [options addObject:[LauncherMenuCustomItem vcClass:LauncherPreferencesViewController.class]];
    if (realUIIdiom != UIUserInterfaceIdiomTV) {
        [options addObject:(id)[LauncherMenuCustomItem
                                     title:localize(@"launcher.menu.custom_controls", nil)
                                     imageName:@"MenuCustomControls" action:^{
            [contentNavigationController performSelector:@selector(enterCustomControls)];
        }]];
    }
    [options addObject:
     (id)[LauncherMenuCustomItem
          title:localize(@"launcher.menu.execute_jar", nil)
          imageName:@"MenuInstallJar" action:^{
        [contentNavigationController performSelector:@selector(enterModInstaller)];
    }]];
    // TODO: Finish log-uploading service integration
    [options addObject:
     (id)[LauncherMenuCustomItem
          title:localize(@"login.menu.sendlogs", nil)
          imageName:@"square.and.arrow.up" action:^{
        NSString *latestlogPath = [NSString stringWithFormat:@"file://%s/latestlog.old.txt", getenv("AME_HOME")];
        NSLog(@"Path is %@", latestlogPath);
        UIActivityViewController *activityVC;
        if (realUIIdiom != UIUserInterfaceIdiomTV) {
            activityVC = [[UIActivityViewController alloc]
                          initWithActivityItems:@[[NSURL URLWithString:latestlogPath]]
                          applicationActivities:nil];
        } else {
            dlopen("/System/Library/PrivateFrameworks/SharingUI.framework/SharingUI", RTLD_GLOBAL);
            activityVC =
            [[NSClassFromString(@"SFAirDropSharingViewControllerTV") alloc]
             performSelector:@selector(initWithSharingItems:)
             withObject:@[[NSURL URLWithString:latestlogPath]]];
        }
        activityVC.popoverPresentationController.sourceView = titleView;
        activityVC.popoverPresentationController.sourceRect = titleView.bounds;
        [self presentViewController:activityVC animated:YES completion:nil];
    }]];
    
    NSDateFormatter *dateFormatter = [[NSDateFormatter alloc] init];
    dateFormatter.dateFormat = @"MM-dd";
    NSString* date = [dateFormatter stringFromDate:NSDate.date];
    if([date isEqualToString:@"06-29"] || [date isEqualToString:@"06-30"] || [date isEqualToString:@"07-01"]) {
        [options addObject:(id)[LauncherMenuCustomItem
                                     title:@"Technoblade never dies!"
                                     imageName:@"" action:^{
            openLink(self, [NSURL URLWithString:@"https://youtu.be/DPMluEVUqS0"]);
        }]];
    }
    self.options = options;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(profilesSelectionChanged:)
                                                 name:@"PLProfilesSelectionChanged"
                                               object:nil];
    
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    // Sidebar: subtle contrast against the content pane
    self.tableView.backgroundColor = UIColor.secondarySystemBackgroundColor;
    
    self.navigationController.toolbarHidden = NO;
    UIActivityIndicatorViewStyle indicatorStyle = UIActivityIndicatorViewStyleMedium;
    UIActivityIndicatorView *toolbarIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:indicatorStyle];
    [toolbarIndicator startAnimating];
    self.toolbarItems = @[
        [[UIBarButtonItem alloc] initWithCustomView:toolbarIndicator],
        [[UIBarButtonItem alloc] init]
    ];
    self.toolbarItems[1].tintColor = UIColor.labelColor;
    
    // Setup the account button
    self.accountBtnItem = [self drawAccountButton];
    
    [self updateAccountInfo];
    
    // the home page is the landing page
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:0 inSection:0];
    [self.tableView selectRowAtIndexPath:indexPath animated:YES scrollPosition:UITableViewScrollPositionNone];
    [self tableView:self.tableView didSelectRowAtIndexPath:indexPath];
    self.lastSelectedIndex = 0;
    
    if (getEntitlementValue(@"get-task-allow")) {
        [self displayProgress:localize(@"login.jit.checking", nil)];
        if (isJITEnabled(false)) {
            [self displayProgress:localize(@"login.jit.enabled", nil)];
            [self displayProgress:nil];
        } else if (@available(iOS 17.0, *)) {
            // enabling JIT for 17.0+ is done when we actually launch the game
        } else {
            [self enableJITWithAltKit];
        }
    } else if (!NSProcessInfo.processInfo.macCatalystApp && !getenv("SIMULATOR_DEVICE_NAME")) {
        [self displayProgress:localize(@"login.jit.fail", nil)];
        [self displayProgress:nil];
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:localize(@"login.jit.fail.title", nil)
            message:localize(@"login.jit.fail.description_unsupported", nil)
            preferredStyle:UIAlertControllerStyleAlert];
        UIAlertAction* okAction = [UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDefault handler:^(id action){
            exit(-1);
        }];
        [alert addAction:okAction];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
    [self restoreHighlightedSelection];
}

- (UIBarButtonItem *)drawAccountButton {
    if (!self.accountBtnItem) {
        self.accountButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.accountButton addTarget:self action:@selector(selectAccount:) forControlEvents:UIControlEventPrimaryActionTriggered];
        self.accountButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;

        self.accountButton.titleEdgeInsets = UIEdgeInsetsMake(0, 4, 0, -4);
        self.accountButton.imageView.contentMode = UIViewContentModeScaleAspectFit;
        self.accountButton.titleLabel.lineBreakMode = NSLineBreakByWordWrapping;
        self.accountBtnItem = [[UIBarButtonItem alloc] initWithCustomView:self.accountButton];
    }

    [self updateAccountInfo];
    
    return self.accountBtnItem;
}

- (void)restoreHighlightedSelection {
    // Restore the selected row when the view appears again
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:self.lastSelectedIndex inSection:0];
    [self.tableView selectRowAtIndexPath:indexPath animated:NO scrollPosition:UITableViewScrollPositionNone];
}

- (void)profilesSelectionChanged:(NSNotification *)notification {
    // Refresh the "current instance" row when the selected profile changes,
    // e.g. picked from the instance list, version download or loader install.
    __weak LauncherMenuViewController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf.tableView reloadData];
        [weakSelf restoreHighlightedSelection];
    });
}

- (void)selectSidebarRow:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)self.options.count) {
        return;
    }
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:row inSection:0];
    [self.tableView selectRowAtIndexPath:indexPath animated:NO scrollPosition:UITableViewScrollPositionNone];
    [self tableView:self.tableView didSelectRowAtIndexPath:indexPath];
}

- (void)openAccountSelectorForRow:(NSInteger)row {
    UITableViewCell *sourceCell = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:row inSection:0]];
    __weak LauncherMenuViewController *weakSelf = self;
    AccountListViewController *vc = [[AccountListViewController alloc] init];
    vc.whenDelete = ^void(NSString *name) {
        if ([name isEqualToString:getPrefObject(@"internal.selected_account")]) {
            BaseAuthenticator.current = nil;
            setPrefObject(@"internal.selected_account", @"");
            [weakSelf updateAccountInfo];
        }
    };
    vc.whenItemSelected = ^void() {
        setPrefObject(@"internal.selected_account", BaseAuthenticator.current.authData[@"username"]);
        [weakSelf updateAccountInfo];
    };
    vc.modalPresentationStyle = UIModalPresentationPopover;
    vc.preferredContentSize = CGSizeMake(350, 250);
    UIPopoverPresentationController *popoverController = vc.popoverPresentationController;
    popoverController.sourceView = sourceCell ?: self.view;
    popoverController.sourceRect = sourceCell ? sourceCell.bounds : self.view.bounds;
    popoverController.permittedArrowDirections = UIPopoverArrowDirectionAny;
    popoverController.delegate = vc;
    [self presentViewController:vc animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.options.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    LauncherMenuCustomItem *item = self.options[indexPath.row];
    if (item.isSectionHeader) {
        return 32;
    }
    if (indexPath.row == self.accountRowIndex || indexPath.row == self.instanceRowIndex) {
        return 54;
    }
    return 46;
}

- (NSIndexPath *)tableView:(UITableView *)tableView willSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    LauncherMenuCustomItem *item = self.options[indexPath.row];
    return item.isSectionHeader ? nil : indexPath;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    LauncherMenuCustomItem *item = self.options[indexPath.row];
    if (item.isSectionHeader) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"sectionHeader"];
        if (cell == nil) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"sectionHeader"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundColor = UIColor.clearColor;
            cell.textLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
            cell.textLabel.textColor = UIColor.secondaryLabelColor;
        }
        cell.textLabel.text = item.title;
        return cell;
    }

    BOOL isDynamicRow = (indexPath.row == self.accountRowIndex || indexPath.row == self.instanceRowIndex);
    NSString *identifier = isDynamicRow ? @"dynamicCell" : @"cell";
    LauncherMenuCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (cell == nil) {
        cell = [[LauncherMenuCell alloc] initWithStyle:(isDynamicRow ? UITableViewCellStyleSubtitle : UITableViewCellStyleDefault)
                                   reuseIdentifier:identifier];
        if (isDynamicRow) {
            cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
            cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
            cell.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingTail;
            cell.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        }
    }

    cell.detailTextLabel.text = nil;
    cell.textLabel.text = item.title;
    if (indexPath.row == self.accountRowIndex) {
        // Same content as the home page "account" card, now in the sidebar
        NSDictionary *account = BaseAuthenticator.current.authData;
        if (account != nil) {
            NSString *username = account[@"username"] ?: @"";
            BOOL isDemo = [username hasPrefix:@"Demo."];
            if (isDemo) {
                username = [username substringFromIndex:5];
            }
            id subtitle;
            if (isDemo) {
                subtitle = localize(@"login.option.demo", nil);
            } else if (account[@"xboxGamertag"] == nil) {
                subtitle = localize(@"login.option.local", nil);
            } else {
                subtitle = account[@"xboxGamertag"];
            }
            cell.textLabel.text = username;
            cell.detailTextLabel.text = [subtitle isKindOfClass:NSString.class] ? subtitle : @"";
        } else {
            cell.textLabel.text = localize(@"home.account.none.title", nil);
            cell.detailTextLabel.text = localize(@"home.account.none.subtitle", nil);
        }
    } else if (indexPath.row == self.instanceRowIndex) {
        // "Current instance" card, showing the active profile's name and version
        NSDictionary *profile = PLProfiles.current.selectedProfile;
        if (profile != nil) {
            cell.textLabel.text = profile[@"name"] ?: profile[@"lastVersionId"] ?: @"";
            cell.detailTextLabel.text = [NSString stringWithFormat:localize(@"home.current_instance.subtitle", nil), profile[@"lastVersionId"] ?: @""];
        } else {
            cell.textLabel.text = localize(@"home.current_instance.none.title", nil);
            cell.detailTextLabel.text = localize(@"home.current_instance.none.subtitle", nil);
        }
    }
    
    NSString *accountPicURL = nil;
    if (indexPath.row == self.accountRowIndex) {
        NSString *pic = BaseAuthenticator.current.authData[@"profilePicURL"];
        if ([pic isKindOfClass:NSString.class] && pic.length > 0) {
            accountPicURL = [pic stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"];
        }
    }
    [cell.imageView cancelImageDownloadTask];
    UIImage *origImage = [UIImage systemImageNamed:item.imageName];
    if (accountPicURL != nil) {
        // Prefer the account's own avatar (Xbox gamerpic or MC head fallback).
        cell.imageView.layer.magnificationFilter = kCAFilterLinear;
        cell.imageView.layer.minificationFilter = kCAFilterLinear;
        [cell.imageView setImageWithURL:[NSURL URLWithString:accountPicURL] placeholderImage:[UIImage imageNamed:@"DefaultAccount"]];
    } else if (origImage) {
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 40)];
        UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext*_Nonnull myContext) {
            CGFloat scaleFactor = 40/origImage.size.height;
            [origImage drawInRect:CGRectMake(20 - origImage.size.width*scaleFactor/2, 0, origImage.size.width*scaleFactor, 40)];
        }];
        cell.imageView.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    } else {
        cell.imageView.layer.magnificationFilter = kCAFilterNearest;
        cell.imageView.layer.minificationFilter = kCAFilterNearest;
        cell.imageView.image = [UIImage imageNamed:item.imageName];
        cell.imageView.image = [cell.imageView.image _imageWithSize:CGSizeMake(40, 40)];
    }
    // Keep the accent color in sync with the selected row right after reloadData;
    // relying on the table's selection state alone only tints the row on the next tap.
    BOOL isCurrentRow = (indexPath.row == self.lastSelectedIndex);
    cell.textLabel.textColor = isCurrentRow ? LauncherTheme.accentColor : UIColor.labelColor;
    cell.imageView.tintColor = isCurrentRow ? LauncherTheme.accentColor : UIColor.secondaryLabelColor;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    LauncherMenuCustomItem *selected = self.options[indexPath.row];
    if (selected.isSectionHeader) {
        return;
    }
    
    if (selected.action != nil) {
        [self restoreHighlightedSelection];
        ((LauncherMenuCustomItem *)selected).action();
    } else {
        if(self.isInitialVc) {
            self.isInitialVc = NO;
        } else {
            self.options[self.lastSelectedIndex].vcArray = contentNavigationController.viewControllers;
            [contentNavigationController setViewControllers:selected.vcArray animated:NO];
            self.lastSelectedIndex = indexPath.row;
        }
        // The home page has no account button: the account entry
        // lives in the sidebar now, so keep the home pane clean.
        if ([selected.vcArray[0] isKindOfClass:LauncherNewsViewController.class]) {
            selected.vcArray[0].navigationItem.rightBarButtonItem = nil;
        } else {
            selected.vcArray[0].navigationItem.rightBarButtonItem = self.accountBtnItem;
        }
        selected.vcArray[0].navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
        selected.vcArray[0].navigationItem.leftItemsSupplementBackButton = true;
        [self.tableView reloadData];
        [self restoreHighlightedSelection];
    }
}

- (void)selectAccount:(UIButton *)sender {
    AccountListViewController *vc = [[AccountListViewController alloc] init];
    vc.whenDelete = ^void(NSString* name) {
        if ([name isEqualToString:getPrefObject(@"internal.selected_account")]) {
            BaseAuthenticator.current = nil;
            setPrefObject(@"internal.selected_account", @"");
            [self updateAccountInfo];
        }
    };
    vc.whenItemSelected = ^void() {
        setPrefObject(@"internal.selected_account", BaseAuthenticator.current.authData[@"username"]);
        [self updateAccountInfo];
        if (sender != self.accountButton) {
            // Called from the play button, so call back to continue
            [sender sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];
        }
    };
    vc.modalPresentationStyle = UIModalPresentationPopover;
    vc.preferredContentSize = CGSizeMake(350, 250);

    UIPopoverPresentationController *popoverController = vc.popoverPresentationController;
    popoverController.sourceView = sender;
    popoverController.sourceRect = sender.bounds;
    popoverController.permittedArrowDirections = UIPopoverArrowDirectionAny;
    popoverController.delegate = vc;
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)updateAccountInfo {
    NSDictionary *selected = BaseAuthenticator.current.authData;
    CGSize size = CGSizeMake(contentNavigationController.view.frame.size.width, contentNavigationController.view.frame.size.height);
    
    if (selected == nil) {
        if((size.width / 3) > 200) {
            [self.accountButton setAttributedTitle:[[NSAttributedString alloc] initWithString:localize(@"login.option.select", nil)] forState:UIControlStateNormal];
        } else {
            [self.accountButton setAttributedTitle:(NSAttributedString *)@"" forState:UIControlStateNormal];
        }
        [self.accountButton setImage:[UIImage imageNamed:@"DefaultAccount"] forState:UIControlStateNormal];
        [self.accountButton sizeToFit];
        [self.tableView reloadData];
        return;
    }

    // Remove the prefix "Demo." if there is
    BOOL isDemo = [selected[@"username"] hasPrefix:@"Demo."];
    NSMutableAttributedString *title = [[NSMutableAttributedString alloc] initWithString:[selected[@"username"] substringFromIndex:(isDemo?5:0)]];

    // Check if we're switching between demo and full mode
    BOOL shouldUpdateProfiles = (getenv("DEMO_LOCK")!=NULL) != isDemo;

    // Reset states
    unsetenv("DEMO_LOCK");
    setenv("GAME_DIR", [NSString stringWithFormat:@"%s/Library/Application Support/minecraft", getenv("AME_HOME")].UTF8String, 1);

    id subtitle;
    if (isDemo) {
        subtitle = localize(@"login.option.demo", nil);
        setenv("DEMO_LOCK", "1", 1);
        setenv("GAME_DIR", [NSString stringWithFormat:@"%s/.demo", getenv("AME_HOME")].UTF8String, 1);
    } else if (selected[@"xboxGamertag"] == nil) {
        subtitle = localize(@"login.option.local", nil);
    } else {
        // Display the Xbox gamertag for online accounts
        subtitle = selected[@"xboxGamertag"];
    }

    subtitle = [[NSAttributedString alloc] initWithString:subtitle attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:12]}];
    [title appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:nil]];
    [title appendAttributedString:subtitle];
    
    if((size.width / 3) > 200) {
        [self.accountButton setAttributedTitle:title forState:UIControlStateNormal];
    } else {
        [self.accountButton setAttributedTitle:(NSAttributedString *)@"" forState:UIControlStateNormal];
    }
    
    // TODO: Add caching mechanism for profile pictures
    NSURL *url = [NSURL URLWithString:[selected[@"profilePicURL"] stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"]];
    UIImage *placeholder = [UIImage imageNamed:@"DefaultAccount"];
    [self.accountButton setImageForState:UIControlStateNormal withURL:url placeholderImage:placeholder];
    [self.accountButton.imageView setImageWithURL:url placeholderImage:placeholder];
    [self.accountButton sizeToFit];

    // Update profiles and local version list if needed
    if (shouldUpdateProfiles) {
        [contentNavigationController fetchLocalVersionList];
        [contentNavigationController performSelector:@selector(reloadProfileList)];
    }

    // Update tableView whenever we have
    UITableViewController *tableVC = contentNavigationController.viewControllers.lastObject;
    if ([tableVC isKindOfClass:UITableViewController.class]) {
        [tableVC.tableView reloadData];
    }
    // Keep the sidebar "Account" row in sync with the current account
    [self.tableView reloadData];
}

- (void)displayProgress:(NSString *)status {
    if (status == nil) {
        [(UIActivityIndicatorView *)self.toolbarItems[0].customView stopAnimating];
    } else {
        self.toolbarItems[1].title = status;
    }
}

- (void)enableJITWithAltKit {
    [ALTServerManager.sharedManager startDiscovering];
    [ALTServerManager.sharedManager autoconnectWithCompletionHandler:^(ALTServerConnection *connection, NSError *error) {
        if (error) {
            NSLog(@"[AltKit] Could not auto-connect to server. %@", error.localizedRecoverySuggestion);
            [self displayProgress:localize(@"login.jit.fail", nil)];
            [self displayProgress:nil];
        }
        [connection enableUnsignedCodeExecutionWithCompletionHandler:^(BOOL success, NSError *error) {
            if (success) {
                NSLog(@"[AltKit] Successfully enabled JIT compilation!");
                [ALTServerManager.sharedManager stopDiscovering];
                [self displayProgress:localize(@"login.jit.enabled", nil)];
                [self displayProgress:nil];
            } else {
                NSLog(@"[AltKit] Error enabling JIT: %@", error.localizedRecoverySuggestion);
                [self displayProgress:localize(@"login.jit.fail", nil)];
                [self displayProgress:nil];
            }
            [connection disconnect];
        }];
    }];
}

@end
