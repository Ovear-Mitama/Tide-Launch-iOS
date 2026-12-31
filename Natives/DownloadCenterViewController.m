#import "DownloadCenterViewController.h"
#import "GameVersionDownloadViewController.h"
#import "ModrinthBrowseViewController.h"
#import "VersionManageViewController.h"
#import "ModManageViewController.h"
#import "AutoLoaderInstallViewController.h"
#import "DownloadsViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherMenuViewController.h"
#import "LauncherTheme.h"
#import "utils.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface DownloadCenterViewController () <UIDocumentPickerDelegate>
@property(nonatomic) NSArray<NSArray<NSDictionary *> *> *sections;
@property(nonatomic) NSArray<NSString *> *sectionTitles;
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
    self.sections = @[
        @[
            @{@"icon": @"cube.box",
              @"title": localize(@"download.center.game", nil),
              @"detail": localize(@"download.center.game.detail", nil),
              @"vc": [GameVersionDownloadViewController class]},
            @{@"icon": @"gearshape.2",
              @"title": localize(@"download.center.autoloader", nil),
              @"detail": localize(@"download.center.autoloader.detail", nil),
              @"vc": [AutoLoaderInstallViewController class]},
            @{@"icon": @"square.stack.3d.down.right",
              @"title": localize(@"download.center.manage", nil),
              @"detail": localize(@"download.center.manage.detail", nil),
              @"vc": [VersionManageViewController class]},
            @{@"icon": @"puzzlepiece.extension",
              @"title": localize(@"download.center.mods", nil),
              @"detail": localize(@"download.center.mods.detail", nil),
              @"vc": [ModManageViewController class]},
        ],
        @[
            @{@"icon": @"shippingbox",
              @"title": localize(@"download.center.type.modpack", nil),
              @"detail": localize(@"download.center.type.modpack.detail", nil),
              @"projectType": @"modpack"},
            @{@"icon": @"photo.on.rectangle.angled",
              @"title": localize(@"download.center.type.resourcepack", nil),
              @"detail": localize(@"download.center.type.resourcepack.detail", nil),
              @"projectType": @"resourcepack"},
            @{@"icon": @"camera.filters",
              @"title": localize(@"download.center.type.shader", nil),
              @"detail": localize(@"download.center.type.shader.detail", nil),
              @"projectType": @"shader"},
            @{@"icon": @"puzzlepiece",
              @"title": localize(@"download.center.type.mod", nil),
              @"detail": localize(@"download.center.type.mod.detail", nil),
              @"projectType": @"mod"},
            @{@"icon": @"square.and.arrow.down",
              @"title": localize(@"download.center.import", nil),
              @"detail": localize(@"download.center.import.detail", nil),
              @"action": @"importModpack"},
        ],
        @[
            @{@"icon": @"arrow.down.circle",
              @"title": localize(@"download.center.downloadlist", nil),
              @"detail": localize(@"download.center.downloadlist.detail", nil),
              @"vc": [DownloadsViewController class]},
        ],
    ];
    self.sectionTitles = @[
        localize(@"download.center.section.game", nil),
        localize(@"download.center.section.resources", nil),
        localize(@"download.section.downloadlist", nil),
    ];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 70;

    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
    self.navigationItem.leftItemsSupplementBackButton = true;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sectionTitles[section];
}

// Rounded square icon tile, similar to the download categories of desktop launchers.
- (UIImage *)tileImageForSymbol:(NSString *)symbol {
    CGSize size = CGSizeMake(40, 40);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:11];
        [[LauncherTheme.accentColor colorWithAlphaComponent:0.14] setFill];
        [path fill];
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium];
        UIImage *symbolImage = [[UIImage systemImageNamed:symbol withConfiguration:config] imageWithTintColor:LauncherTheme.accentColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        CGSize symbolSize = symbolImage.size;
        [symbolImage drawInRect:CGRectMake((size.width - symbolSize.width) / 2.0, (size.height - symbolSize.height) / 2.0, symbolSize.width, symbolSize.height)];
    }];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"entry"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"entry"];
    }
    NSDictionary *entry = self.sections[indexPath.section][indexPath.row];
    cell.textLabel.text = entry[@"title"];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    cell.detailTextLabel.text = entry[@"detail"];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.numberOfLines = 0;
    cell.imageView.image = [self tileImageForSymbol:entry[@"icon"]];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *entry = self.sections[indexPath.section][indexPath.row];
    if (entry[@"projectType"] != nil) {
        ModrinthBrowseViewController *vc = [[ModrinthBrowseViewController alloc] initWithProjectType:entry[@"projectType"]];
        [self.navigationController pushViewController:vc animated:YES];
        return;
    }
    if (entry[@"action"] != nil) {
        if ([entry[@"action"] isEqualToString:@"importModpack"]) {
            [self presentImportPicker];
        }
        return;
    }
    Class vcClass = entry[@"vc"];
    UIViewController *vc = [[vcClass alloc] init];
    [self.navigationController pushViewController:vc animated:YES];
}

#pragma mark - Import local modpack (.mrpack)

- (void)presentImportPicker {
    UIDocumentPickerViewController *picker;
    if (@available(iOS 14.0, *)) {
        UTType *mrpackType = [UTType typeWithFilenameExtension:@"mrpack"];
        picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[mrpackType ?: UTTypeData] asCopy:YES];
    } else {
        picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"] inMode:UIDocumentPickerModeImport];
    }
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (url == nil) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSString *path = url.path;
    [self dismissViewControllerAnimated:YES completion:^{
        LauncherNavigationController *nav = (LauncherNavigationController *)self.navigationController;
        if ([nav isKindOfClass:LauncherNavigationController.class]) {
            [nav installModpackPackage:path];
        }
        if (scoped) [url stopAccessingSecurityScopedResource];
    }];
}

@end
