#import "VersionManageViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherMenuViewController.h"
#import "LauncherTheme.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface VersionManageViewController ()
@property(nonatomic) NSMutableArray<NSDictionary *> *versions;
@end

@implementation VersionManageViewController

- (id)init {
    self = [super initWithStyle:UITableViewStylePlain];
    self.title = localize(@"download.manage.title", nil);
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.versions = [NSMutableArray new];
    self.tableView.rowHeight = 56;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
        target:self action:@selector(reload)];
    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.leftItemsSupplementBackButton = true;
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)reload {
    LauncherNavigationController *nav = (LauncherNavigationController *)self.navigationController;
    [nav fetchLocalVersionList];
    self.versions = [localVersionList mutableCopy] ?: [NSMutableArray new];
    [self.tableView reloadData];
    if (self.versions.count == 0) {
        UILabel *empty = [[UILabel alloc] init];
        empty.text = localize(@"download.manage.empty", nil);
        empty.textColor = [UIColor secondaryLabelColor];
        empty.textAlignment = NSTextAlignmentCenter;
        empty.numberOfLines = 0;
        empty.font = [UIFont systemFontOfSize:15];
        self.tableView.backgroundView = empty;
    } else {
        self.tableView.backgroundView = nil;
    }
}

- (NSString *)pathForVersion:(NSString *)versionId {
    return [NSString stringWithFormat:@"%s/versions/%@", getenv("GAME_DIR"), versionId];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.versions.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"local"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"local"];
    }
    NSDictionary *v = self.versions[indexPath.row];
    cell.textLabel.text = v[@"id"];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = localize(@"download.manage.tap_rename", nil);
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.imageView.image = [UIImage systemImageNamed:@"cube"];
    cell.imageView.tintColor = LauncherTheme.accentColor;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *v = self.versions[indexPath.row];
    NSString *oldId = v[@"id"];
    UIAlertController *rename = [UIAlertController
        alertControllerWithTitle:localize(@"download.manage.rename.title", nil)
        message:localize(@"download.manage.rename.message", nil)
        preferredStyle:UIAlertControllerStyleAlert];
    [rename addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = oldId;
        tf.placeholder = localize(@"download.manage.rename.placeholder", nil);
    }];
    __weak typeof(self) weakSelf = self;
    [rename addAction:[UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *newId = rename.textFields.firstObject.text;
        if (![newId length] || [newId isEqualToString:oldId]) return;
        NSString *oldPath = [weakSelf pathForVersion:oldId];
        NSString *newPath = [weakSelf pathForVersion:newId];
        if ([NSFileManager.defaultManager fileExistsAtPath:newPath]) {
            showDialog(localize(@"Error", nil), localize(@"download.manage.rename.exists", nil));
            return;
        }
        NSError *error = nil;
        [NSFileManager.defaultManager moveItemAtPath:oldPath toPath:newPath error:&error];
        if (error) {
            showDialog(localize(@"Error", nil), error.localizedDescription);
        }
        [weakSelf reload];
    }]];
    [rename addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:rename animated:YES completion:nil];
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewCellEditingStyleDelete;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    NSDictionary *v = self.versions[indexPath.row];
    NSString *versionId = v[@"id"];
    UIAlertController *confirm = [UIAlertController
        alertControllerWithTitle:localize(@"download.manage.delete.title", nil)
        message:[NSString stringWithFormat:localize(@"download.manage.delete", nil), versionId]
        preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:localize(@"Delete", nil) style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        NSString *path = [self pathForVersion:versionId];
        NSError *error = nil;
        [NSFileManager.defaultManager removeItemAtPath:path error:&error];
        if (error) {
            showDialog(localize(@"Error", nil), error.localizedDescription);
        }
        [self reload];
    }]];
    [confirm addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:confirm animated:YES completion:nil];
}

@end