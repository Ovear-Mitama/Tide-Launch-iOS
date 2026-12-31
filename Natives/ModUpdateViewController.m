#import "ModUpdateViewController.h"
#import "installer/modpack/ModrinthAPI.h"
#import "AFNetworking.h"
#import "UIKit+AFNetworking.h"
#import "LauncherNavigationController.h"
#import "LauncherMenuViewController.h"
#import "LauncherTheme.h"
#import "PLProfiles.h"
#import "ios_uikit_bridge.h"
#import "utils.h"
#import <CommonCrypto/CommonDigest.h>

typedef NS_ENUM(NSInteger, PLModUpdateStatus) {
    PLModUpdateStatusChecking = 0,
    PLModUpdateStatusUpdate,
    PLModUpdateStatusUpToDate,
    PLModUpdateStatusUnmatched,
    PLModUpdateStatusIncompatible,
    PLModUpdateStatusError,
};

static NSString *PLModUpdateSHA1(NSString *path) {
    NSInputStream *stream = [NSInputStream inputStreamWithFileAtPath:path];
    if (stream == nil) return nil;
    [stream open];
    CC_SHA1_CTX ctx;
    CC_SHA1_Init(&ctx);
    uint8_t buffer[64 * 1024];
    uint64_t total = 0;
    while (stream.streamStatus != NSStreamStatusAtEnd && stream.streamStatus != NSStreamStatusError) {
        NSInteger count = [stream read:buffer maxLength:sizeof(buffer)];
        if (count <= 0) break;
        CC_SHA1_Update(&ctx, buffer, (CC_LONG)count);
        total += count;
    }
    BOOL failed = (stream.streamStatus == NSStreamStatusError);
    [stream close];
    if (failed || total == 0) return nil;
    uint8_t digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1_Final(digest, &ctx);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA1_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

static BOOL PLModUpdateIsNotFound(NSError *error) {
    if (error == nil) return YES;
    NSHTTPURLResponse *response = error.userInfo[AFNetworkingOperationFailingURLResponseErrorKey];
    if ([response isKindOfClass:NSHTTPURLResponse.class]) return response.statusCode == 404;
    return error.code == 404;
}

static NSString *PLModUpdateDisplayName(NSString *file) {
    NSString *name = file;
    if ([name hasSuffix:@".disabled"]) name = [name stringByDeletingPathExtension];
    if ([name hasSuffix:@".jar"]) name = [name stringByDeletingPathExtension];
    return name;
}

@interface PLModUpdateCell : UITableViewCell
@property(nonatomic, strong) UIImageView *iconView;
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic, strong) UILabel *detailLabel;
@end

@implementation PLModUpdateCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.iconView = [[UIImageView alloc] init];
        self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
        self.iconView.contentMode = UIViewContentModeScaleAspectFill;
        self.iconView.clipsToBounds = YES;
        self.iconView.layer.cornerRadius = 6;
        self.iconView.backgroundColor = [UIColor tertiarySystemFillColor];

        self.titleLabel = [[UILabel alloc] init];
        self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        self.detailLabel = [[UILabel alloc] init];
        self.detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.detailLabel.font = [UIFont systemFontOfSize:13];
        self.detailLabel.numberOfLines = 2;

        [self.contentView addSubview:self.iconView];
        [self.contentView addSubview:self.titleLabel];
        [self.contentView addSubview:self.detailLabel];
        UILayoutGuide *margins = self.contentView.layoutMarginsGuide;
        [NSLayoutConstraint activateConstraints:@[
            [self.iconView.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
            [self.iconView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [self.iconView.widthAnchor constraintEqualToConstant:44],
            [self.iconView.heightAnchor constraintEqualToConstant:44],
            [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.iconView.trailingAnchor constant:12],
            [self.titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:11],
            [self.titleLabel.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
            [self.detailLabel.leadingAnchor constraintEqualToAnchor:self.titleLabel.leadingAnchor],
            [self.detailLabel.trailingAnchor constraintEqualToAnchor:self.titleLabel.trailingAnchor],
            [self.detailLabel.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:3],
            [self.detailLabel.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-11],
        ]];
    }
    return self;
}

@end

@interface ModUpdateViewController ()
@property(nonatomic, copy) NSArray<NSDictionary *> *modFiles;
@property(nonatomic) NSMutableArray<NSMutableDictionary *> *results;
@property(nonatomic, copy) NSString *gameVersion;
@property(nonatomic, copy) NSString *loader;
@property(nonatomic) BOOL checking;
@end

@implementation ModUpdateViewController

- (instancetype)initWithModFiles:(NSArray<NSDictionary *> *)modFiles {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.modFiles = modFiles;
        self.title = localize(@"download.mods.updates.title", nil);
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.leftItemsSupplementBackButton = YES;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 72;
    [self beginCheck];
}

- (UIBarButtonItem *)refreshItem {
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.clockwise"]
        style:UIBarButtonItemStylePlain target:self action:@selector(checkAgain)];
    item.accessibilityLabel = localize(@"download.mods.updates.retry", nil);
    return item;
}

- (void)checkAgain {
    if (self.checking) return;
    [self beginCheck];
}

- (void)setChecking:(BOOL)checking {
    _checking = checking;
    self.navigationItem.rightBarButtonItem.enabled = !checking;
    if (checking) {
        UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        spinner.color = LauncherTheme.accentColor;
        spinner.translatesAutoresizingMaskIntoConstraints = NO;
        [spinner startAnimating];
        UILabel *label = [[UILabel alloc] init];
        label.text = localize(@"download.mods.updates.checking", nil);
        label.font = [UIFont systemFontOfSize:15];
        label.textColor = UIColor.secondaryLabelColor;
        label.textAlignment = NSTextAlignmentCenter;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 160)];
        [container addSubview:spinner];
        [container addSubview:label];
        [NSLayoutConstraint activateConstraints:@[
            [spinner.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
            [spinner.centerYAnchor constraintEqualToAnchor:container.centerYAnchor constant:-14],
            [label.topAnchor constraintEqualToAnchor:spinner.bottomAnchor constant:10],
            [label.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:20],
            [label.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-20],
        ]];
        self.tableView.backgroundView = container;
    } else {
        self.tableView.backgroundView = nil;
    }
}

#pragma mark - Instance info

- (NSString *)currentGameVersion {
    NSString *versionId = PLProfiles.current.selectedProfile[@"lastVersionId"] ?: @"";
    NSString *versionsDir = [NSString stringWithFormat:@"%s/versions", getenv("GAME_DIR")];
    for (int depth = 0; depth < 4 && versionId.length > 0; depth++) {
        NSString *jsonPath = [versionsDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@/%@.json", versionId, versionId]];
        NSData *data = [NSData dataWithContentsOfFile:jsonPath];
        if (data.length == 0) break;
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:NSDictionary.class]) break;
        NSString *inherits = [json[@"inheritsFrom"] isKindOfClass:NSString.class] ? json[@"inheritsFrom"] : nil;
        if (inherits.length > 0) {
            versionId = inherits;
            continue;
        }
        NSString *jsonId = [json[@"id"] isKindOfClass:NSString.class] ? json[@"id"] : nil;
        if (jsonId.length > 0) return jsonId;
        break;
    }
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"\\d+\\.\\d+(\\.\\d+)?" options:0 error:nil];
    NSTextCheckingResult *match = [regex firstMatchInString:versionId options:0 range:NSMakeRange(0, versionId.length)];
    return match ? [versionId substringWithRange:match.range] : versionId;
}

- (NSString *)currentLoader {
    NSString *versionId = [PLProfiles.current.selectedProfile[@"lastVersionId"] ?: @"" lowercaseString];
    if ([versionId containsString:@"neoforge"]) return @"neoforge";
    if ([versionId containsString:@"forge"]) return @"forge";
    if ([versionId containsString:@"quilt"]) return @"quilt";
    if ([versionId containsString:@"fabric"]) return @"fabric";
    return nil;
}

- (BOOL)version:(NSDictionary *)version matchesGameVersion:(NSString *)gameVersion loader:(NSString *)loader {
    NSArray *games = [version[@"game_versions"] isKindOfClass:NSArray.class] ? version[@"game_versions"] : @[];
    if (gameVersion.length > 0 && ![games containsObject:gameVersion]) return NO;
    if (loader.length > 0) {
        NSArray *loaders = [version[@"loaders"] isKindOfClass:NSArray.class] ? version[@"loaders"] : @[];
        if (![loaders containsObject:loader]) return NO;
    }
    return YES;
}

#pragma mark - Checking

- (void)beginCheck {
    self.checking = YES;
    self.results = [NSMutableArray new];
    for (NSDictionary *mod in self.modFiles) {
        [self.results addObject:@{
            @"file": mod[@"file"] ?: @"",
            @"path": mod[@"path"] ?: @"",
            @"enabled": mod[@"enabled"] ?: @(YES),
            @"status": @(PLModUpdateStatusChecking),
        }.mutableCopy];
    }
    self.navigationItem.rightBarButtonItem = [self refreshItem];
    self.navigationItem.rightBarButtonItem.enabled = NO;
    [self.tableView reloadData];

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSString *gameVersion = [self currentGameVersion];
        NSString *loader = [self currentLoader];
        ModrinthAPI *api = [ModrinthAPI new];
        for (NSMutableDictionary *result in self.results) {
            NSString *sha1 = PLModUpdateSHA1(result[@"path"]);
            if (sha1.length == 0) {
                result[@"status"] = @(PLModUpdateStatusError);
                result[@"error"] = localize(@"download.mods.updates.error_unreadable", nil);
                continue;
            }
            api.lastError = nil;
            NSDictionary *version = [api versionFileForHash:sha1];
            if (![version isKindOfClass:NSDictionary.class]) {
                NSError *error = api.lastError;
                if (error != nil && !PLModUpdateIsNotFound(error)) {
                    result[@"status"] = @(PLModUpdateStatusError);
                    result[@"error"] = error.localizedDescription ?: @"";
                } else {
                    result[@"status"] = @(PLModUpdateStatusUnmatched);
                }
                continue;
            }
            NSString *projectId = [version[@"project_id"] isKindOfClass:NSString.class] ? version[@"project_id"] : nil;
            if (projectId.length == 0) {
                result[@"status"] = @(PLModUpdateStatusUnmatched);
                continue;
            }
            result[@"projectId"] = projectId;
            result[@"currentVersion"] = [version[@"version_number"] isKindOfClass:NSString.class] ? version[@"version_number"] : (version[@"name"] ?: @"");
            result[@"currentVersionId"] = [version[@"id"] isKindOfClass:NSString.class] ? version[@"id"] : @"";

            NSDictionary *project = [api projectForId:projectId];
            if ([project isKindOfClass:NSDictionary.class]) {
                if ([project[@"title"] isKindOfClass:NSString.class]) result[@"projectTitle"] = project[@"title"];
                if ([project[@"icon_url"] isKindOfClass:NSString.class]) result[@"projectIcon"] = project[@"icon_url"];
                if ([project[@"slug"] isKindOfClass:NSString.class]) result[@"projectSlug"] = project[@"slug"];
            }
            NSArray *versions = [api versionsForProjectId:projectId];
            NSDictionary *latest = nil;
            if ([versions isKindOfClass:NSArray.class]) {
                NSArray *sorted = [versions sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                    NSString *da = [a[@"date_published"] isKindOfClass:NSString.class] ? a[@"date_published"] : @"";
                    NSString *db = [b[@"date_published"] isKindOfClass:NSString.class] ? b[@"date_published"] : @"";
                    return [db compare:da];
                }];
                for (NSDictionary *candidate in sorted) {
                    if (![candidate isKindOfClass:NSDictionary.class]) continue;
                    if ([self version:candidate matchesGameVersion:gameVersion loader:loader]) {
                        latest = candidate;
                        break;
                    }
                }
            }
            if (latest == nil) {
                result[@"status"] = @(PLModUpdateStatusIncompatible);
                continue;
            }
            result[@"latestVersion"] = [latest[@"version_number"] isKindOfClass:NSString.class] ? latest[@"version_number"] : (latest[@"name"] ?: @"");
            result[@"latestVersionId"] = [latest[@"id"] isKindOfClass:NSString.class] ? latest[@"id"] : @"";
            NSDictionary *file = nil;
            for (NSDictionary *f in latest[@"files"]) {
                if ([f isKindOfClass:NSDictionary.class] && [f[@"primary"] boolValue]) {
                    file = f;
                    break;
                }
            }
            if (file == nil && [latest[@"files"] isKindOfClass:NSArray.class]) file = [latest[@"files"] firstObject];
            id urlValue = [file isKindOfClass:NSDictionary.class] ? file[@"url"] : nil;
            if (![urlValue isKindOfClass:NSString.class] || [urlValue length] == 0) {
                result[@"status"] = @(PLModUpdateStatusIncompatible);
                continue;
            }
            id shaValue = file[@"hashes"][@"sha1"];
            NSString *filename = [file[@"filename"] isKindOfClass:NSString.class] ? file[@"filename"] : result[@"file"];
            result[@"latestFile"] = @{
                @"url": urlValue,
                @"sha1": [shaValue isKindOfClass:NSString.class] ? shaValue : @"",
                @"size": file[@"size"] ?: @(0),
                @"filename": filename,
            };
            NSString *latestId = [result[@"latestVersionId"] isKindOfClass:NSString.class] ? result[@"latestVersionId"] : @"";
            if (latestId.length > 0 && [latestId isEqualToString:result[@"currentVersionId"]]) {
                result[@"status"] = @(PLModUpdateStatusUpToDate);
            } else {
                result[@"status"] = @(PLModUpdateStatusUpdate);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.checking = NO;
            [self.tableView reloadData];
        });
    });
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.checking ? 0 : self.results.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (self.checking || self.results.count == 0) return nil;
    NSInteger updates = 0, uptodate = 0, unmatched = 0;
    for (NSDictionary *r in self.results) {
        NSInteger status = [r[@"status"] integerValue];
        if (status == PLModUpdateStatusUpdate) updates++;
        else if (status == PLModUpdateStatusUpToDate) uptodate++;
        else if (status == PLModUpdateStatusUnmatched) unmatched++;
    }
    return [NSString stringWithFormat:localize(@"download.mods.updates.summary", nil), @(updates), @(uptodate), @(unmatched)];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (self.checking || self.results.count == 0) return nil;
    return localize(@"download.mods.updates.hint", nil);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    PLModUpdateCell *cell = [tableView dequeueReusableCellWithIdentifier:@"modUpdateCell"];
    if (!cell) {
        cell = [[PLModUpdateCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"modUpdateCell"];
    }
    NSDictionary *r = self.results[indexPath.row];
    NSInteger status = [r[@"status"] integerValue];
    NSString *file = r[@"file"];
    NSString *projectTitle = [r[@"projectTitle"] isKindOfClass:NSString.class] ? r[@"projectTitle"] : nil;
    cell.titleLabel.text = projectTitle.length ? projectTitle : PLModUpdateDisplayName(file);

    NSString *iconUrl = [r[@"projectIcon"] isKindOfClass:NSString.class] ? r[@"projectIcon"] : nil;
    UIImage *placeholder = [UIImage systemImageNamed:@"puzzlepiece.extension.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightMedium]];
    cell.iconView.tintColor = status == PLModUpdateStatusUpdate ? LauncherTheme.accentColor : UIColor.secondaryLabelColor;
    if (iconUrl.length > 0) {
        [cell.iconView setImageWithURL:[NSURL URLWithString:iconUrl] placeholderImage:placeholder];
    } else {
        [cell.iconView cancelImageDownloadTask];
        cell.iconView.image = placeholder;
    }

    NSString *current = r[@"currentVersion"] ?: @"";
    NSString *latest = r[@"latestVersion"] ?: @"";
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    switch (status) {
        case PLModUpdateStatusUpdate:
            cell.detailLabel.text = [NSString stringWithFormat:localize(@"download.mods.updates.available", nil), current, latest];
            cell.detailLabel.textColor = LauncherTheme.accentColor;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            break;
        case PLModUpdateStatusUpToDate:
            cell.detailLabel.text = [NSString stringWithFormat:localize(@"download.mods.updates.latest", nil), current];
            cell.detailLabel.textColor = UIColor.secondaryLabelColor;
            break;
        case PLModUpdateStatusUnmatched:
            cell.detailLabel.text = localize(@"download.mods.updates.unmatched", nil);
            cell.detailLabel.textColor = UIColor.secondaryLabelColor;
            break;
        case PLModUpdateStatusIncompatible:
            cell.detailLabel.text = [NSString stringWithFormat:localize(@"download.mods.updates.incompatible", nil), current];
            cell.detailLabel.textColor = [UIColor systemOrangeColor];
            break;
        case PLModUpdateStatusError:
            cell.detailLabel.text = [NSString stringWithFormat:localize(@"download.mods.updates.error", nil), r[@"error"] ?: @""];
            cell.detailLabel.textColor = [UIColor systemOrangeColor];
            break;
        default:
            cell.detailLabel.text = localize(@"download.mods.updates.checking", nil);
            cell.detailLabel.textColor = UIColor.secondaryLabelColor;
            break;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.checking) return;
    NSMutableDictionary *result = self.results[indexPath.row];
    if ([result[@"status"] integerValue] != PLModUpdateStatusUpdate) return;
    NSString *title = PLModUpdateDisplayName(result[@"file"]);
    if ([result[@"projectTitle"] isKindOfClass:NSString.class] && [(NSString *)result[@"projectTitle"] length] > 0) title = result[@"projectTitle"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:localize(@"download.mods.updates.confirm_title", nil)
        message:[NSString stringWithFormat:localize(@"download.mods.updates.confirm", nil), title]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:localize(@"download.mods.updates.update_button", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf installUpdateForResult:result];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)installUpdateForResult:(NSMutableDictionary *)result {
    LauncherNavigationController *nav = (LauncherNavigationController *)self.navigationController;
    if (![nav isKindOfClass:LauncherNavigationController.class]) return;
    if ([nav valueForKey:@"task"] != nil) {
        showDialog(localize(@"download.mods.updates.title", nil), localize(@"download.mods.updates.busy", nil));
        return;
    }
    NSDictionary *file = result[@"latestFile"];
    if (![file isKindOfClass:NSDictionary.class] || ![file[@"filename"] length]) return;
    NSString *oldPath = result[@"path"];
    NSString *modsDir = [oldPath stringByDeletingLastPathComponent];
    NSString *newFilename = file[@"filename"];
    BOOL wasDisabled = ![result[@"enabled"] boolValue];
    __weak typeof(self) weakSelf = self;
    nav.installCompletion = ^{
        NSString *newPath = [modsDir stringByAppendingPathComponent:newFilename];
        if (![oldPath isEqualToString:newPath] && [NSFileManager.defaultManager fileExistsAtPath:oldPath]) {
            [NSFileManager.defaultManager removeItemAtPath:oldPath error:nil];
        }
        if (wasDisabled && [NSFileManager.defaultManager fileExistsAtPath:newPath]) {
            [NSFileManager.defaultManager moveItemAtPath:newPath toPath:[newPath stringByAppendingString:@".disabled"] error:nil];
        }
        result[@"status"] = @(PLModUpdateStatusUpToDate);
        result[@"currentVersion"] = result[@"latestVersion"];
        result[@"currentVersionId"] = result[@"latestVersionId"];
        result[@"file"] = wasDisabled ? [newFilename stringByAppendingString:@".disabled"] : newFilename;
        result[@"path"] = wasDisabled ? [newPath stringByAppendingString:@".disabled"] : newPath;
        result[@"enabled"] = @(!wasDisabled);
        [weakSelf.tableView reloadData];
        showDialog(localize(@"download.mods.updates.title", nil),
            [NSString stringWithFormat:localize(@"download.mods.updates.updated", nil), result[@"projectTitle"] ?: newFilename]);
    };
    [nav installModrinthFile:file toFolder:@"mods"];
}

@end
