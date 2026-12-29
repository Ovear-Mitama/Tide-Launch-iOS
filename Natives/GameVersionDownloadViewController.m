#import "GameVersionDownloadViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherMenuViewController.h"
#import "LauncherTheme.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface GameVersionDownloadViewController () <UISearchResultsUpdating>
@property(nonatomic) NSArray<NSDictionary *> *allVersions;
@property(nonatomic) NSMutableArray<NSDictionary *> *filteredVersions;
@property(nonatomic) NSInteger typeFilter; // 0 all, 1 release, 2 snapshot
@property(nonatomic) UISegmentedControl *typeSegment;
@property(nonatomic) UISearchController *searchController;
@end

@implementation GameVersionDownloadViewController

- (id)init {
    self = [super initWithStyle:UITableViewStylePlain];
    self.title = localize(@"download.game.title", nil);
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.typeFilter = 0;
    self.filteredVersions = [NSMutableArray new];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = localize(@"download.game.search", nil);
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    self.typeSegment = [[UISegmentedControl alloc] initWithItems:@[
        localize(@"download.game.filter.all", nil),
        localize(@"download.game.filter.release", nil),
        localize(@"download.game.filter.snapshot", nil)
    ]];
    self.typeSegment.selectedSegmentIndex = 0;
    [self.typeSegment addTarget:self action:@selector(typeChanged:) forControlEvents:UIControlEventValueChanged];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 48)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.typeSegment.frame = CGRectInset(header.bounds, 16, 8);
    self.typeSegment.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:self.typeSegment];
    self.tableView.tableHeaderView = header;
    self.tableView.rowHeight = 56;

    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
    self.navigationItem.leftItemsSupplementBackButton = true;

    [self reloadVersions];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadVersions];
}

- (void)reloadVersions {
    LauncherNavigationController *nav = (LauncherNavigationController *)self.navigationController;
    if (remoteVersionList.count == 0) {
        [nav fetchRemoteVersionList];
    }
    NSMutableArray *versions = [NSMutableArray new];
    for (NSDictionary *v in remoteVersionList) {
        NSString *vid = v[@"id"];
        if (![vid length] || [vid hasPrefix:@"latest-"]) continue;
        [versions addObject:v];
    }
    self.allVersions = versions;
    [self applyFilter];
}

- (void)typeChanged:(UISegmentedControl *)sender {
    self.typeFilter = sender.selectedSegmentIndex;
    [self applyFilter];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self applyFilter];
}

- (void)applyFilter {
    NSString *query = self.searchController.searchBar.text.lowercaseString;
    NSMutableArray *result = [NSMutableArray new];
    for (NSDictionary *v in self.allVersions) {
        NSString *type = v[@"type"];
        if (self.typeFilter == 1 && ![type isEqualToString:@"release"]) continue;
        if (self.typeFilter == 2 && ![type isEqualToString:@"snapshot"]) continue;
        NSString *versionId = v[@"id"];
        if (query.length && ![[versionId lowercaseString] containsString:query]) continue;
        [result addObject:v];
    }
    self.filteredVersions = result;
    [self.tableView reloadData];
}

- (BOOL)isInstalled:(NSString *)versionId {
    NSString *path = [NSString stringWithFormat:@"%s/versions/%@", getenv("GAME_DIR"), versionId];
    return [NSFileManager.defaultManager fileExistsAtPath:path];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.filteredVersions.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"version"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"version"];
    }
    NSDictionary *v = self.filteredVersions[indexPath.row];
    BOOL installed = [self isInstalled:v[@"id"]];
    cell.textLabel.text = v[@"id"];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    NSString *type = v[@"type"];
    NSString *date = [v[@"releaseTime"] substringToIndex:MIN((NSUInteger)10, [v[@"releaseTime"] length])];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  ·  %@", type, date ?: @""];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.imageView.image = [UIImage systemImageNamed:installed ? @"checkmark.circle.fill" : @"arrow.down.circle"];
    cell.imageView.tintColor = installed ? [UIColor systemGreenColor] : LauncherTheme.accentColor;
    cell.accessoryType = installed ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *v = self.filteredVersions[indexPath.row];
    if ([self isInstalled:v[@"id"]]) {
        showDialog(localize(@"download.game.already.title", nil),
                   [NSString stringWithFormat:localize(@"download.game.already", nil), v[@"id"]]);
        return;
    }
    UIAlertController *confirm = [UIAlertController
        alertControllerWithTitle:localize(@"download.game.confirm.title", nil)
        message:[NSString stringWithFormat:localize(@"download.game.confirm", nil), v[@"id"]]
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [confirm addAction:[UIAlertAction actionWithTitle:localize(@"download.install", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        LauncherNavigationController *nav = (LauncherNavigationController *)weakSelf.navigationController;
        [nav installGameVersion:v];
    }]];
    [confirm addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:confirm animated:YES completion:nil];
}

@end