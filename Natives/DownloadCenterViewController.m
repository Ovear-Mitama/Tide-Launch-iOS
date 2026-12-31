#import "DownloadCenterViewController.h"
#import "GameVersionDownloadViewController.h"
#import "ModrinthBrowseViewController.h"
#import "VersionManageViewController.h"
#import "ModManageViewController.h"
#import "AutoLoaderInstallViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherTheme.h"
#import "utils.h"

@interface DownloadCenterViewController ()
@property(nonatomic) NSArray<NSDictionary *> *entries;
@end

@implementation DownloadCenterViewController

- (id)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = localize(@"download.center.title", nil);
    return self;
}

- (NSString *)imageName {
    return @"arrow.down.circle";
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.entries = @[
        @{@"icon": @"cube.box",
          @"title": localize(@"download.center.game", nil),
          @"detail": localize(@"download.center.game.detail", nil),
          @"vc": [GameVersionDownloadViewController class]},
        @{@"icon": @"shippingbox",
          @"title": localize(@"download.center.modrinth", nil),
          @"detail": localize(@"download.center.modrinth.detail", nil),
          @"vc": [ModrinthBrowseViewController class]},
        @{@"icon": @"square.stack.3d.down.right",
          @"title": localize(@"download.center.manage", nil),
          @"detail": localize(@"download.center.manage.detail", nil),
          @"vc": [VersionManageViewController class]},
        @{@"icon": @"puzzlepiece.extension",
          @"title": localize(@"download.center.mods", nil),
          @"detail": localize(@"download.center.mods.detail", nil),
          @"vc": [ModManageViewController class]},
        @{@"icon": @"gearshape.2",
          @"title": localize(@"download.center.autoloader", nil),
          @"detail": localize(@"download.center.autoloader.detail", nil),
          @"vc": [AutoLoaderInstallViewController class]},
    ];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64;

    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
    self.navigationItem.leftItemsSupplementBackButton = true;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.entries.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"entry"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"entry"];
    }
    NSDictionary *entry = self.entries[indexPath.row];
    cell.textLabel.text = entry[@"title"];
    cell.detailTextLabel.text = entry[@"detail"];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.imageView.image = [UIImage systemImageNamed:entry[@"icon"]];
    cell.imageView.tintColor = LauncherTheme.accentColor;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    Class vcClass = self.entries[indexPath.row][@"vc"];
    UIViewController *vc = [[vcClass alloc] init];
    [self.navigationController pushViewController:vc animated:YES];
}

@end