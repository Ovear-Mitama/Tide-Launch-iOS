#import "ModManageViewController.h"
#import "ModUpdateViewController.h"
#import "PLProfiles.h"
#import "LauncherTheme.h"
#import "ios_uikit_bridge.h"
#import "utils.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface ModManageViewController () <UIDocumentPickerDelegate>
@property(nonatomic) NSMutableArray<NSString *> *enabledMods;
@property(nonatomic) NSMutableArray<NSString *> *disabledMods;
@end

@implementation ModManageViewController

- (id)init {
    self = [super initWithStyle:UITableViewStylePlain];
    self.title = localize(@"download.mods.title", nil);
    return self;
}

- (NSString *)imageName {
    return @"puzzlepiece.extension";
}

- (NSString *)modsDir {
    NSString *dir = [[PLProfiles resolvedGameDirForCurrentProfile] stringByAppendingPathComponent:@"mods"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.enabledMods = [NSMutableArray new];
    self.disabledMods = [NSMutableArray new];
    self.tableView.rowHeight = 60;
    UIBarButtonItem *addItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
        target:self action:@selector(importMod)];
    UIBarButtonItem *checkItem = [[UIBarButtonItem alloc]
        initWithTitle:localize(@"download.mods.check_updates", nil)
        style:UIBarButtonItemStylePlain target:self action:@selector(checkUpdates)];
    self.navigationItem.rightBarButtonItems = @[addItem, checkItem];
    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.leftItemsSupplementBackButton = true;
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)reload {
    [self.enabledMods removeAllObjects];
    [self.disabledMods removeAllObjects];

    NSArray<NSString *> *files = [NSFileManager.defaultManager
        contentsOfDirectoryAtPath:[self modsDir] error:nil];
    files = [files sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    for (NSString *file in files) {
        if ([file hasSuffix:@".jar"]) {
            [self.enabledMods addObject:file];
        } else if ([file hasSuffix:@".jar.disabled"]) {
            [self.disabledMods addObject:file];
        }
    }
    [self.tableView reloadData];

    if (self.enabledMods.count + self.disabledMods.count == 0) {
        UILabel *empty = [[UILabel alloc] init];
        empty.text = localize(@"download.mods.empty", nil);
        empty.textColor = [UIColor secondaryLabelColor];
        empty.textAlignment = NSTextAlignmentCenter;
        empty.numberOfLines = 0;
        empty.font = [UIFont systemFontOfSize:15];
        self.tableView.backgroundView = empty;
    } else {
        self.tableView.backgroundView = nil;
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? self.enabledMods.count : self.disabledMods.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) {
        NSString *versionId = PLProfiles.current.selectedProfile[@"lastVersionId"] ?: @"";
        return [NSString stringWithFormat:localize(@"download.mods.instance", nil), versionId];
    }
    return localize(@"download.mods.disabled", nil);
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return localize(@"download.mods.hint", nil);
    }
    return nil;
}

- (NSString *)displayNameForFile:(NSString *)file {
    NSString *name = file;
    if ([name hasSuffix:@".disabled"]) {
        name = [name stringByDeletingPathExtension];
    }
    if ([name hasSuffix:@".jar"]) {
        name = [name stringByDeletingPathExtension];
    }
    return name;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"modCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
        UISwitch *sw = [[UISwitch alloc] init];
        sw.onTintColor = LauncherTheme.accentColor;
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    BOOL enabled = (indexPath.section == 0);
    NSString *file = enabled ? self.enabledMods[indexPath.row] : self.disabledMods[indexPath.row];
    cell.textLabel.text = [self displayNameForFile:file];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = localize(enabled ? @"download.mods.enabled" : @"download.mods.disabled.state", nil);
    cell.detailTextLabel.textColor = enabled ? [UIColor secondaryLabelColor] : [UIColor systemOrangeColor];
    cell.imageView.image = [UIImage systemImageNamed:@"puzzlepiece.extension.fill"];
    cell.imageView.tintColor = enabled ? LauncherTheme.accentColor : [UIColor secondaryLabelColor];
    UISwitch *sw = (UISwitch *)cell.accessoryView;
    sw.on = enabled;
    sw.tag = indexPath.section * 100000 + indexPath.row;
    return cell;
}

- (void)switchChanged:(UISwitch *)sender {
    NSInteger section = sender.tag / 100000;
    NSInteger row = sender.tag % 100000;
    NSString *dir = [self modsDir];
    NSString *fileName = section == 0 ? self.enabledMods[row] : self.disabledMods[row];
    NSString *newName = section == 0
        ? [fileName stringByAppendingString:@".disabled"]
        : [fileName stringByDeletingPathExtension];
    NSError *error = nil;
    [NSFileManager.defaultManager
        moveItemAtPath:[dir stringByAppendingPathComponent:fileName]
        toPath:[dir stringByAppendingPathComponent:newName]
        error:&error];
    if (error) {
        showDialog(localize(@"Error", nil), error.localizedDescription);
    }
    [self reload];
}

- (void)checkUpdates {
    NSString *dir = [self modsDir];
    NSMutableArray<NSDictionary *> *modFiles = [NSMutableArray new];
    for (NSInteger section = 0; section < 2; section++) {
        NSArray<NSString *> *list = section == 0 ? self.enabledMods : self.disabledMods;
        for (NSString *file in list) {
            [modFiles addObject:@{
                @"file": file,
                @"path": [dir stringByAppendingPathComponent:file],
                @"enabled": @(section == 0),
            }];
        }
    }
    if (modFiles.count == 0) {
        showDialog(localize(@"download.mods.updates.title", nil), localize(@"download.mods.updates.empty", nil));
        return;
    }
    ModUpdateViewController *vc = [[ModUpdateViewController alloc] initWithModFiles:modFiles];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)importMod {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeData] asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSString *dir = [self modsDir];
    NSInteger imported = 0;
    for (NSURL *url in urls) {
        NSString *destination = [dir stringByAppendingPathComponent:url.lastPathComponent];
        if ([NSFileManager.defaultManager fileExistsAtPath:destination]) {
            [NSFileManager.defaultManager removeItemAtPath:destination error:nil];
        }
        NSError *error = nil;
        [NSFileManager.defaultManager copyItemAtURL:url toURL:[NSURL fileURLWithPath:destination] error:&error];
        if (error) {
            showDialog(localize(@"Error", nil), error.localizedDescription);
        } else {
            imported++;
        }
    }
    if (imported > 0) {
        showDialog(localize(@"download.mods.title", nil),
            [NSString stringWithFormat:localize(@"download.mods.imported", nil), @(imported)]);
    }
    [self reload];
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewCellEditingStyleDelete;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    NSString *file = indexPath.section == 0 ? self.enabledMods[indexPath.row] : self.disabledMods[indexPath.row];
    UIAlertController *confirm = [UIAlertController
        alertControllerWithTitle:localize(@"download.mods.delete.title", nil)
        message:[NSString stringWithFormat:localize(@"download.mods.delete", nil), file]
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [confirm addAction:[UIAlertAction actionWithTitle:localize(@"Delete", nil) style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        NSString *path = [[weakSelf modsDir] stringByAppendingPathComponent:file];
        NSError *error = nil;
        [NSFileManager.defaultManager removeItemAtPath:path error:&error];
        if (error) {
            showDialog(localize(@"Error", nil), error.localizedDescription);
        }
        [weakSelf reload];
    }]];
    [confirm addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:confirm animated:YES completion:nil];
}

@end
