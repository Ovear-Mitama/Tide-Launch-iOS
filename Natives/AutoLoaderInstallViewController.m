#import "AFNetworking.h"
#import "AutoLoaderInstallViewController.h"
#import "LauncherNavigationController.h"
#import "DownloadMirror.h"
#import "PLProfiles.h"
#import "LauncherMenuViewController.h"
#import "LauncherTheme.h"
#import "ios_uikit_bridge.h"
#import "utils.h"
#import "installer/FabricUtils.h"

@interface AutoLoaderInstallViewController ()
@property(nonatomic) NSArray<NSDictionary *> *versions;
@property(nonatomic) UISegmentedControl *vendorSegment;
@property(nonatomic) UILabel *statusLabel;
@property(nonatomic) NSString *selectedVendor;
@end

@implementation AutoLoaderInstallViewController

- (id)init {
    self = [super initWithStyle:UITableViewStylePlain];
    self.title = localize(@"download.autoloader.title", nil);
    return self;
}

- (NSString *)imageName {
    return @"gearshape.2";
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.versions = @[];
    self.selectedVendor = @"Fabric";
    self.tableView.rowHeight = 56;
    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.leftItemsSupplementBackButton = true;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
        target:self action:@selector(reloadVersions)];

    CGFloat width = MAX(self.view.bounds.size.width, UIScreen.mainScreen.bounds.size.width);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 92)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    self.vendorSegment = [[UISegmentedControl alloc] initWithItems:@[@"Fabric", @"Quilt"]];
    self.vendorSegment.frame = CGRectMake(16, 12, width - 32, 36);
    self.vendorSegment.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.vendorSegment.selectedSegmentIndex = 0;
    [self.vendorSegment addTarget:self action:@selector(vendorChanged)
        forControlEvents:UIControlEventValueChanged];
    [header addSubview:self.vendorSegment];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 56, width - 32, 28)];
    self.statusLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.statusLabel.font = [UIFont systemFontOfSize:13];
    self.statusLabel.textColor = [UIColor secondaryLabelColor];
    self.statusLabel.numberOfLines = 1;
    [header addSubview:self.statusLabel];

    self.tableView.tableHeaderView = header;
    [self reloadVersions];
}

- (void)vendorChanged {
    self.selectedVendor = [self.vendorSegment
        titleForSegmentAtIndex:self.vendorSegment.selectedSegmentIndex];
}

- (void)reloadVersions {
    self.statusLabel.text = localize(@"download.autoloader.fetching", nil);
    self.navigationItem.rightBarButtonItem.enabled = NO;
    __weak typeof(self) weakSelf = self;
    NSArray<NSString *> *urls = [DownloadMirror candidateURLStringsForURLString:@"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"];
    __block void (^fetch)(NSUInteger) = nil;
    fetch = ^(NSUInteger index) {
        if (index >= urls.count) {
            weakSelf.statusLabel.text = nil;
            weakSelf.navigationItem.rightBarButtonItem.enabled = YES;
            showDialog(localize(@"Error", nil), localize(@"download.mirror.error", nil));
            return;
        }
        AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
        [manager GET:urls[index]
            parameters:nil headers:nil progress:nil
            success:^(NSURLSessionTask *task, NSDictionary *response) {
                if (![response isKindOfClass:NSDictionary.class] || ![response[@"versions"] isKindOfClass:NSArray.class]) {
                    fetch(index + 1);
                    return;
                }
                NSMutableArray *filtered = [NSMutableArray new];
                for (NSDictionary *v in response[@"versions"]) {
                    if ([v[@"type"] isEqualToString:@"release"]) {
                        [filtered addObject:v];
                    }
                }
                weakSelf.versions = filtered;
                weakSelf.statusLabel.text = nil;
                weakSelf.navigationItem.rightBarButtonItem.enabled = YES;
                [weakSelf.tableView reloadData];
            } failure:^(NSURLSessionTask *task, NSError *error) {
                fetch(index + 1);
            }];
    };
    fetch(0);
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.versions.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"versionCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
            reuseIdentifier:@"versionCell"];
    }
    NSDictionary *version = self.versions[indexPath.row];
    cell.textLabel.text = version[@"id"];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@",
        self.selectedVendor, version[@"releaseTime"] ?: @""];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.imageView.image = [UIImage systemImageNamed:@"gearshape.2"];
    cell.imageView.tintColor = LauncherTheme.accentColor;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *version = self.versions[indexPath.row];
    NSString *versionId = version[@"id"];
    NSString *vendor = self.selectedVendor;
    LauncherNavigationController *nav = (LauncherNavigationController *)self.navigationController;
    if (![nav isVersionInstalled:versionId]) {
        __weak typeof(self) weakSelf = self;
        nav.installCompletion = ^{
            [weakSelf installLoaderForVersion:versionId vendor:vendor];
        };
        [nav installGameVersion:version];
    } else {
        [self installLoaderForVersion:versionId vendor:vendor];
    }
}

- (void)installLoaderForVersion:(NSString *)gameVersion vendor:(NSString *)vendor {
    NSDictionary *endpoint = FabricUtils.endpoints[vendor];
    if (!endpoint) return;
    self.statusLabel.text = [NSString stringWithFormat:
        localize(@"download.autoloader.fetching_loader", nil), vendor];
    __weak typeof(self) weakSelf = self;
    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    [manager GET:endpoint[@"loader"] parameters:nil headers:nil progress:nil
        success:^(NSURLSessionTask *task, NSArray *response) {
            NSString *loaderVersion = nil;
            for (NSDictionary *item in response) {
                NSString *v = item[@"version"];
                if (![v isKindOfClass:[NSString class]]) continue;
                if (item[@"stable"] != nil && ![item[@"stable"] boolValue]) continue;
                if ([v containsString:@"beta"]) continue;
                loaderVersion = v;
                break;
            }
            if (!loaderVersion.length) {
                NSDictionary *first = response.firstObject;
                loaderVersion = first[@"version"];
            }
            if (!loaderVersion.length) {
                weakSelf.statusLabel.text = nil;
                showDialog(localize(@"Error", nil),
                    localize(@"download.autoloader.no_loader", nil));
                return;
            }
            [weakSelf downloadLoaderJsonForGame:gameVersion loader:loaderVersion
                vendor:vendor endpoint:endpoint];
        } failure:^(NSURLSessionTask *task, NSError *error) {
            weakSelf.statusLabel.text = nil;
            showDialog(localize(@"Error", nil), error.localizedDescription);
        }];
}

- (void)downloadLoaderJsonForGame:(NSString *)gameVersion loader:(NSString *)loaderVersion
    vendor:(NSString *)vendor endpoint:(NSDictionary *)endpoint {
    self.statusLabel.text = [NSString stringWithFormat:
        localize(@"download.autoloader.installing", nil), vendor, loaderVersion];
    __weak typeof(self) weakSelf = self;
    NSString *path = [NSString stringWithFormat:endpoint[@"json"], gameVersion, loaderVersion];
    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    [manager GET:path parameters:nil headers:nil progress:nil
        success:^(NSURLSessionTask *task, NSDictionary *response) {
            NSString *runId = response[@"id"];
            if (![runId isKindOfClass:[NSString class]] || runId.length == 0) {
                weakSelf.statusLabel.text = nil;
                showDialog(localize(@"Error", nil),
                    localize(@"download.autoloader.failed", nil));
                return;
            }
            NSString *dir = [NSString stringWithFormat:@"%s/versions/%@", getenv("GAME_DIR"), runId];
            [NSFileManager.defaultManager createDirectoryAtPath:dir
                withIntermediateDirectories:YES attributes:nil error:nil];
            NSString *jsonPath = [dir stringByAppendingPathComponent:
                [runId stringByAppendingString:@".json"]];
            NSError *error = saveJSONToFile(response, jsonPath);
            if (error) {
                weakSelf.statusLabel.text = nil;
                showDialog(localize(@"Error", nil), error.localizedDescription);
                return;
            }

            // Create and select a launcher profile for the freshly installed loader version
            NSMutableDictionary *profiles = PLProfiles.current.profiles;
            NSMutableDictionary *newProfile = [@{
                @"name": runId,
                @"lastVersionId": runId,
                @"icon": endpoint[@"icon"] ?: @""
            } mutableCopy];
            profiles[runId] = newProfile;
            PLProfiles.current.selectedProfileName = runId;

            LauncherNavigationController *nav = (LauncherNavigationController *)weakSelf.navigationController;
            [nav fetchLocalVersionList];
            [nav reloadProfileList];
            weakSelf.statusLabel.text = nil;
            showDialog(localize(@"download.autoloader.success.title", nil),
                [NSString stringWithFormat:localize(@"download.autoloader.success", nil), runId]);
        } failure:^(NSURLSessionTask *task, NSError *error) {
            weakSelf.statusLabel.text = nil;
            showDialog(localize(@"Error", nil), error.localizedDescription);
        }];
}

@end
