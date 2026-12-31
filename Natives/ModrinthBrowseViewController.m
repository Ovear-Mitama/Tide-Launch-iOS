#import "ModrinthBrowseViewController.h"
#import "AFNetworking.h"
#import "UIKit+AFNetworking.h"
#import "LauncherNavigationController.h"
#import "LauncherMenuViewController.h"
#import "installer/modpack/ModrinthAPI.h"
#import "LauncherTheme.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface ModrinthBrowseViewController () <UISearchResultsUpdating>
@property(nonatomic) UISearchController *searchController;
@property(nonatomic) NSMutableArray *list;
@property(nonatomic) NSMutableDictionary *filters;
@property(nonatomic) ModrinthAPI *modrinth;
@property(nonatomic) UISegmentedControl *typeSegment;
@property(nonatomic) NSArray<NSString *> *projectTypes;
@property(nonatomic) NSInteger typeIndex;
@property(nonatomic, copy) NSString *initialProjectType;
@end

@interface PLModrinthBrowseCell : UITableViewCell
@property(nonatomic, strong) UIImageView *iconView;
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic, strong) UILabel *descLabel;
@end

@implementation PLModrinthBrowseCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.iconView = [[UIImageView alloc] init];
        self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
        self.iconView.contentMode = UIViewContentModeScaleAspectFill;
        self.iconView.clipsToBounds = YES;
        self.iconView.layer.cornerRadius = 5;
        self.iconView.backgroundColor = [UIColor tertiarySystemFillColor];

        self.titleLabel = [[UILabel alloc] init];
        self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        self.descLabel = [[UILabel alloc] init];
        self.descLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.descLabel.font = [UIFont systemFontOfSize:13];
        self.descLabel.textColor = UIColor.secondaryLabelColor;
        self.descLabel.numberOfLines = 2;

        [self.contentView addSubview:self.iconView];
        [self.contentView addSubview:self.titleLabel];
        [self.contentView addSubview:self.descLabel];
        UILayoutGuide *margins = self.contentView.layoutMarginsGuide;
        [NSLayoutConstraint activateConstraints:@[
            [self.iconView.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
            [self.iconView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [self.iconView.widthAnchor constraintEqualToConstant:56],
            [self.iconView.heightAnchor constraintEqualToConstant:56],
            [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.iconView.trailingAnchor constant:14],
            [self.titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:13],
            [self.titleLabel.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
            [self.descLabel.leadingAnchor constraintEqualToAnchor:self.titleLabel.leadingAnchor],
            [self.descLabel.trailingAnchor constraintEqualToAnchor:self.titleLabel.trailingAnchor],
            [self.descLabel.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:4],
            [self.descLabel.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-12],
        ]];
    }
    return self;
}

@end

@implementation ModrinthBrowseViewController

- (id)init {
    self = [super initWithStyle:UITableViewStylePlain];
    self.title = localize(@"download.modrinth.title", nil);
    return self;
}

- (id)initWithProjectType:(NSString *)projectType {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.initialProjectType = projectType;
        NSString *key = [@"download.modrinth.type." stringByAppendingString:projectType ?: @"mod"];
        self.title = localize(key, nil);
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.modrinth = [ModrinthAPI new];
    self.list = [NSMutableArray new];
    self.projectTypes = @[@"mod", @"modpack", @"resourcepack", @"shader"];
    NSInteger initialIndex = self.initialProjectType ? [self.projectTypes indexOfObject:self.initialProjectType] : 0;
    self.typeIndex = (initialIndex == NSNotFound) ? 0 : initialIndex;
    self.filters = @{
        @"projectType": self.projectTypes[self.typeIndex],
        @"name": @" "
    }.mutableCopy;

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = localize(@"download.modrinth.search", nil);
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    self.typeSegment = [[UISegmentedControl alloc] initWithItems:@[
        localize(@"download.modrinth.type.mod", nil),
        localize(@"download.modrinth.type.modpack", nil),
        localize(@"download.modrinth.type.resourcepack", nil),
        localize(@"download.modrinth.type.shader", nil)
    ]];
    self.typeSegment.selectedSegmentIndex = self.typeIndex;
    [self.typeSegment addTarget:self action:@selector(typeChanged:) forControlEvents:UIControlEventValueChanged];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 48)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.typeSegment.frame = CGRectInset(header.bounds, 16, 8);
    self.typeSegment.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:self.typeSegment];
    self.tableView.tableHeaderView = header;
    self.tableView.rowHeight = 82;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 86, 0, 0);

    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
    self.navigationItem.leftItemsSupplementBackButton = true;

    [self updateSearchResults];
}

- (void)typeChanged:(UISegmentedControl *)sender {
    self.typeIndex = sender.selectedSegmentIndex;
    self.filters[@"projectType"] = self.projectTypes[self.typeIndex];
    self.list = [NSMutableArray new];
    [self.tableView reloadData];
    [self loadSearchResultsWithPrevList:NO];
}

- (void)loadSearchResultsWithPrevList:(BOOL)prevList {
    NSString *name = self.searchController.searchBar.text;
    if (!prevList && [self.filters[@"name"] isEqualToString:name]) {
        return;
    }
    [self switchToLoadingState];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        self.filters[@"name"] = name;
        self.list = [self.modrinth searchModWithFilters:self.filters previousPageResult:prevList ? self.list : nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.list) {
                [self switchToReadyState];
                [self.tableView reloadData];
            } else {
                [self switchToReadyState];
                showDialog(localize(@"Error", nil), self.modrinth.lastError.localizedDescription);
            }
        });
    });
}

- (void)updateSearchResults {
    [self loadSearchResultsWithPrevList:NO];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updateSearchResults) object:nil];
    [self performSelector:@selector(updateSearchResults) withObject:nil afterDelay:0.5];
}

- (void)switchToLoadingState {
    UIActivityIndicatorView *indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:indicator];
    [indicator startAnimating];
}

- (void)switchToReadyState {
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.list.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    PLModrinthBrowseCell *cell = [tableView dequeueReusableCellWithIdentifier:@"modrinth"];
    if (!cell) {
        cell = [[PLModrinthBrowseCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"modrinth"];
    }
    NSDictionary *item = self.list[indexPath.row];
    cell.titleLabel.text = item[@"title"];
    cell.descLabel.text = item[@"description"];
    UIImage *fallback = [UIImage systemImageNamed:@"shippingbox" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
    NSString *imageUrl = [item[@"imageUrl"] isKindOfClass:NSString.class] ? item[@"imageUrl"] : nil;
    if (imageUrl.length > 0) {
        [cell.iconView setImageWithURL:[NSURL URLWithString:imageUrl] placeholderImage:fallback];
    } else {
        cell.iconView.image = fallback;
    }

    if (!self.modrinth.reachedLastPage && indexPath.row == self.list.count - 1) {
        [self loadSearchResultsWithPrevList:YES];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSMutableDictionary *item = self.list[indexPath.row];
    if ([item[@"versionDetailsLoaded"] boolValue]) {
        [self showVersionPickerForItem:item];
        return;
    }
    [self switchToLoadingState];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [self.modrinth loadDetailsOfMod:item];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self switchToReadyState];
            if ([item[@"versionDetailsLoaded"] boolValue]) {
                [self showVersionPickerForItem:item];
            } else {
                showDialog(localize(@"Error", nil), self.modrinth.lastError.localizedDescription);
            }
        });
    });
}

- (NSString *)folderForProjectType:(NSString *)projectType {
    if ([projectType isEqualToString:@"mod"]) return @"mods";
    if ([projectType isEqualToString:@"resourcepack"]) return @"resourcepacks";
    if ([projectType isEqualToString:@"shader"]) return @"shaderpacks";
    return nil;
}

- (void)showVersionPickerForItem:(NSMutableDictionary *)item {
    NSArray *names = item[@"versionNames"];
    if (![names count]) {
        showDialog(localize(@"Error", nil), localize(@"download.modrinth.noversion", nil));
        return;
    }
    UIAlertController *picker = [UIAlertController
        alertControllerWithTitle:item[@"title"]
        message:localize(@"download.modrinth.selectversion", nil)
        preferredStyle:UIAlertControllerStyleActionSheet];
    picker.popoverPresentationController.sourceView = self.view;
    picker.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 0, 0);

    NSString *projectType = item[@"projectType"];
    NSUInteger count = names.count;
    for (NSUInteger i = 0; i < count; i++) {
        NSString *name = names[i];
        NSString *mcVersion = item[@"mcVersionNames"][i];
        NSString *label = name;
        if (mcVersion && ![name hasSuffix:mcVersion]) {
            label = [NSString stringWithFormat:@"%@ - %@", name, mcVersion];
        }
        __weak typeof(self) weakSelf = self;
        [picker addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            if ([projectType isEqualToString:@"modpack"]) {
                [weakSelf.modrinth installModpackFromDetail:item atIndex:i];
            } else {
                NSString *folder = [weakSelf folderForProjectType:projectType];
                id urlVal = item[@"versionUrls"][i];
                id shaVal = item[@"versionHashes"][i];
                id sizeVal = item[@"versionSizes"][i];
                id nameVal = item[@"versionFilenames"][i];
                if (![urlVal isKindOfClass:[NSString class]] || ![urlVal length]) {
                    showDialog(localize(@"Error", nil), localize(@"download.modrinth.noversion", nil));
                    return;
                }
                NSDictionary *file = @{
                    @"url": urlVal,
                    @"sha1": [shaVal isKindOfClass:[NSString class]] ? shaVal : @"",
                    @"size": [sizeVal isKindOfClass:[NSNumber class]] ? sizeVal : @(0),
                    @"filename": [nameVal isKindOfClass:[NSString class]] ? nameVal : @""
                };
                LauncherNavigationController *nav = (LauncherNavigationController *)weakSelf.navigationController;
                [nav installModrinthFile:file toFolder:folder];
            }
        }]];
    }
    [picker addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:picker animated:YES completion:nil];
}

@end
