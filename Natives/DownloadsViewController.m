#import "DownloadsViewController.h"
#import "DownloadProgressViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherTheme.h"
#import "MinecraftResourceDownloadTask.h"
#import "utils.h"

static NSString *const PLDownloadHistoryKey = @"pl.download.history";
static void *PLActiveProgressContext = &PLActiveProgressContext;

void PLDownloadHistoryAdd(NSString *name, NSString *detail) {
    if (![name isKindOfClass:NSString.class]) name = @"";
    if (![detail isKindOfClass:NSString.class]) detail = @"";
    NSMutableArray *history = [[NSUserDefaults.standardUserDefaults arrayForKey:PLDownloadHistoryKey] mutableCopy];
    if (history == nil) history = [NSMutableArray new];
    [history insertObject:@{
        @"name": name,
        @"detail": detail,
        @"time": @((long)[NSDate.date timeIntervalSince1970])
    } atIndex:0];
    while (history.count > 100) {
        [history removeLastObject];
    }
    [NSUserDefaults.standardUserDefaults setObject:history forKey:PLDownloadHistoryKey];
}

static NSString *PLFormatDownloadBytes(int64_t bytes) {
    if (bytes < 0) bytes = 0;
    NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
    formatter.countStyle = NSByteCountFormatterCountStyleFile;
    formatter.allowedUnits = NSByteCountFormatterUseBytes | NSByteCountFormatterUseKB | NSByteCountFormatterUseMB | NSByteCountFormatterUseGB;
    return [formatter stringFromByteCount:bytes];
}

#pragma mark - Active download cell

@interface PLActiveDownloadCell : UITableViewCell
@property(nonatomic, readonly) UILabel *nameLabel;
@property(nonatomic, readonly) UILabel *statusLabel;
@property(nonatomic, readonly) UIProgressView *progressView;
@property(nonatomic, readonly) UIButton *cancelButton;
@property(nonatomic, readonly) UIImageView *chevronView;
- (void)setExpanded:(BOOL)expanded;
@end

@implementation PLActiveDownloadCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleDefault;
        self.accessoryType = UITableViewCellAccessoryNone;

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;

        _statusLabel = [[UILabel alloc] init];
        _statusLabel.font = [UIFont systemFontOfSize:12];
        _statusLabel.textColor = UIColor.secondaryLabelColor;

        _progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
        _progressView.progressTintColor = LauncherTheme.accentColor;

        _cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _cancelButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        [_cancelButton setTitle:localize(@"Cancel", nil) forState:UIControlStateNormal];
        _cancelButton.contentEdgeInsets = UIEdgeInsetsMake(6, 12, 6, 12);
        _cancelButton.layer.cornerRadius = 8;
        _cancelButton.layer.cornerCurve = kCACornerCurveContinuous;
        _cancelButton.backgroundColor = [LauncherTheme.accentColor colorWithAlphaComponent:0.12];

        _chevronView = [[UIImageView alloc] init];
        _chevronView.contentMode = UIViewContentModeCenter;
        _chevronView.tintColor = UIColor.secondaryLabelColor;

        for (UIView *view in @[_nameLabel, _statusLabel, _progressView, _cancelButton, _chevronView]) {
            view.translatesAutoresizingMaskIntoConstraints = NO;
            [self.contentView addSubview:view];
        }
        UILayoutGuide *margins = self.contentView.layoutMarginsGuide;
        [NSLayoutConstraint activateConstraints:@[
            [_nameLabel.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
            [_nameLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12],
            [_nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_chevronView.leadingAnchor constant:-6],
            [_cancelButton.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
            [_cancelButton.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_cancelButton.heightAnchor constraintGreaterThanOrEqualToConstant:32],
            [_chevronView.trailingAnchor constraintEqualToAnchor:_cancelButton.leadingAnchor constant:-8],
            [_chevronView.leadingAnchor constraintEqualToAnchor:_cancelButton.leadingAnchor constant:-28],
            [_chevronView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_chevronView.heightAnchor constraintEqualToConstant:24],
            [_statusLabel.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
            [_statusLabel.topAnchor constraintEqualToAnchor:_nameLabel.bottomAnchor constant:2],
            [_statusLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_chevronView.leadingAnchor constant:-6],
            [_progressView.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
            [_progressView.trailingAnchor constraintEqualToAnchor:_chevronView.leadingAnchor constant:-6],
            [_progressView.topAnchor constraintEqualToAnchor:_statusLabel.bottomAnchor constant:6],
            [_progressView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-12],
        ]];
    }
    return self;
}

- (void)setExpanded:(BOOL)expanded {
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold];
    self.chevronView.image = [UIImage systemImageNamed:(expanded ? @"chevron.up" : @"chevron.down") withConfiguration:config];
}

@end

#pragma mark - Per-file row

@interface PLDownloadFileCell : UITableViewCell
@property(nonatomic, readonly) UILabel *nameLabel;
@property(nonatomic, readonly) UILabel *detailLabel;
@property(nonatomic, readonly) UIProgressView *progressView;
@end

@implementation PLDownloadFileCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;

        _detailLabel = [[UILabel alloc] init];
        _detailLabel.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
        _detailLabel.textColor = UIColor.secondaryLabelColor;
        _detailLabel.textAlignment = NSTextAlignmentRight;
        [_detailLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_detailLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

        _progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
        _progressView.progressTintColor = [LauncherTheme.accentColor colorWithAlphaComponent:0.8];
        _progressView.trackTintColor = [UIColor tertiarySystemFillColor];

        for (UIView *view in @[_nameLabel, _detailLabel, _progressView]) {
            view.translatesAutoresizingMaskIntoConstraints = NO;
            [self.contentView addSubview:view];
        }
        UILayoutGuide *margins = self.contentView.layoutMarginsGuide;
        [NSLayoutConstraint activateConstraints:@[
            [_nameLabel.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor constant:8],
            [_nameLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:8],
            [_detailLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:_nameLabel.trailingAnchor constant:8],
            [_detailLabel.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
            [_detailLabel.centerYAnchor constraintEqualToAnchor:_nameLabel.centerYAnchor],
            [_progressView.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
            [_progressView.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
            [_progressView.topAnchor constraintEqualToAnchor:_nameLabel.bottomAnchor constant:6],
            [_progressView.heightAnchor constraintEqualToConstant:4],
            [_progressView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8],
        ]];
    }
    return self;
}

@end

#pragma mark - Downloads list

@interface DownloadsViewController ()
@property(nonatomic) NSMutableArray *history;
// Strong on purpose: we KVO-observe its progress while the view is visible.
@property(nonatomic, strong) MinecraftResourceDownloadTask *observedTask;
@property(nonatomic) BOOL activeExpanded;
@end

@implementation DownloadsViewController

- (id)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.title = localize(@"download.list.title", nil);
    }
    return self;
}

- (NSString *)imageName {
    return @"arrow.down.circle";
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = self.splitViewController.displayModeButtonItem;
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
    self.navigationItem.leftItemsSupplementBackButton = true;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60;
    [self reloadHistory];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(downloadTaskChanged:)
                                                 name:PLDownloadTaskDidChangeNotification
                                               object:nil];
    [self reloadHistory];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:PLDownloadTaskDidChangeNotification object:nil];
    [self detachActiveTaskObserver];
}

#pragma mark Active task tracking

- (MinecraftResourceDownloadTask *)currentActiveTask {
    MinecraftResourceDownloadTask *task = [MinecraftResourceDownloadTask activeDownloadTask];
    if (task == nil) return nil;
    if (task.progress.cancelled || task.progress.finished) return nil;
    return task;
}

- (void)detachActiveTaskObserver {
    if (self.observedTask) {
        @try {
            [self.observedTask.progress removeObserver:self forKeyPath:@"fractionCompleted" context:PLActiveProgressContext];
        } @catch (id exception) {}
        self.observedTask = nil;
    }
}

- (void)downloadTaskChanged:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshActiveDownload];
    });
}

- (void)refreshActiveDownload {
    MinecraftResourceDownloadTask *task = [self currentActiveTask];
    if (task != self.observedTask) {
        [self detachActiveTaskObserver];
        self.activeExpanded = NO;
        if (task) {
            self.observedTask = task;
            [task.progress addObserver:self forKeyPath:@"fractionCompleted" options:0 context:PLActiveProgressContext];
        }
        [self updateBackgroundView];
        [self.tableView reloadData];
        return;
    }
    if (task == nil) return;
    [self configureActiveCellIfVisible];
}

- (void)configureFileCell:(PLDownloadFileCell *)cell atRow:(NSInteger)row {
    MinecraftResourceDownloadTask *task = self.observedTask;
    NSInteger index = row - 1;
    if (task == nil || index < 0 || index >= task.fileList.count || index >= task.progressList.count) {
        cell.nameLabel.text = @"";
        cell.detailLabel.text = @"";
        cell.progressView.progress = 0;
        return;
    }
    NSString *file = task.fileList[index];
    NSProgress *progress = task.progressList[index];
    cell.nameLabel.text = [file isKindOfClass:NSString.class] ? file.lastPathComponent : @"";
    double fraction = MIN(1.0, MAX(0.0, progress.fractionCompleted));
    int64_t total = progress.totalUnitCount;
    int64_t completed = (int64_t)(total * fraction);
    if (progress.finished) {
        cell.detailLabel.text = localize(@"download.progress.done", nil);
    } else if (total > 0) {
        cell.detailLabel.text = [NSString stringWithFormat:@"%.0f%% · %@ / %@", fraction * 100.0, PLFormatDownloadBytes(completed), PLFormatDownloadBytes(total)];
    } else {
        cell.detailLabel.text = progress.localizedAdditionalDescription ?: @"";
    }
    cell.progressView.progress = (float)(progress.finished ? 1.0 : fraction);
}

- (void)configureActiveCellIfVisible {
    NSInteger rows = [self.tableView numberOfRowsInSection:0];
    for (NSInteger row = 0; row < rows; row++) {
        NSIndexPath *indexPath = [NSIndexPath indexPathForRow:row inSection:0];
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
        if (row == 0 && [cell isKindOfClass:PLActiveDownloadCell.class]) {
            [self configureActiveCell:(PLActiveDownloadCell *)cell];
        } else if (row > 0 && [cell isKindOfClass:PLDownloadFileCell.class]) {
            [self configureFileCell:(PLDownloadFileCell *)cell atRow:row];
        }
    }
}

- (void)refreshActiveRows {
    if (self.observedTask == nil) return;
    NSInteger expected = [self tableView:self.tableView numberOfRowsInSection:0];
    if ([self.tableView numberOfRowsInSection:0] != expected) {
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
        return;
    }
    [self configureActiveCellIfVisible];
}

- (void)configureActiveCell:(PLActiveDownloadCell *)cell {
    MinecraftResourceDownloadTask *task = self.observedTask;
    NSProgress *progress = task.progress;
    cell.nameLabel.text = task.displayName.length ? task.displayName : localize(@"download.list.title", nil);
    double fraction = MIN(1.0, MAX(0.0, progress.fractionCompleted));
    int64_t total = progress.totalUnitCount;
    int64_t completed = (int64_t)(total * fraction);
    cell.statusLabel.text = [NSString stringWithFormat:@"%.0f%% · %@ / %@", fraction * 100.0, PLFormatDownloadBytes(completed), PLFormatDownloadBytes(total)];
    cell.progressView.progress = (float)fraction;
    [cell.cancelButton removeTarget:nil action:NULL forControlEvents:UIControlEventAllEvents];
    [cell.cancelButton addTarget:self action:@selector(cancelActiveDownload) forControlEvents:UIControlEventTouchUpInside];
    [cell setExpanded:self.activeExpanded];
}

- (void)cancelActiveDownload {
    MinecraftResourceDownloadTask *task = self.observedTask;
    if (task == nil) return;
    [task cancelDownload];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context {
    if (context != PLActiveProgressContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.observedTask == nil) return;
        NSProgress *progress = self.observedTask.progress;
        if (progress.finished || progress.cancelled) {
            [self refreshActiveDownload]; // detaches the observer and reloads
        } else {
            [self refreshActiveRows];
        }
    });
}

#pragma mark History & table

- (void)reloadHistory {
    NSArray *stored = [NSUserDefaults.standardUserDefaults arrayForKey:PLDownloadHistoryKey];
    self.history = [stored isKindOfClass:NSArray.class] ? [stored mutableCopy] : [NSMutableArray new];
    [self refreshActiveDownload];
    [self updateBackgroundView];
}

- (void)updateBackgroundView {
    if (self.observedTask == nil && self.history.count == 0) {
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 120)];
        label.text = localize(@"download.list.empty", nil);
        label.textAlignment = NSTextAlignmentCenter;
        label.textColor = UIColor.secondaryLabelColor;
        label.font = [UIFont systemFontOfSize:15];
        self.tableView.backgroundView = label;
    } else {
        self.tableView.backgroundView = nil;
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) {
        if (self.observedTask == nil) return 0;
        if (!self.activeExpanded) return 1;
        return 1 + MIN(self.observedTask.fileList.count, self.observedTask.progressList.count);
    }
    return self.history.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return self.observedTask ? localize(@"download.list.active", nil) : nil;
    return self.history.count ? localize(@"download.list.recent", nil) : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return nil;
    return self.history.count ? localize(@"download.list.footer", nil) : nil;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.section == 1) {
        [self.history removeObjectAtIndex:indexPath.row];
        [NSUserDefaults.standardUserDefaults setObject:self.history forKey:PLDownloadHistoryKey];
        [self reloadHistory];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 0 || self.observedTask == nil) return;
    if (indexPath.row == 0) {
        self.activeExpanded = !self.activeExpanded;
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationAutomatic];
        return;
    }
    // Show the per-file progress of the running download.
    DownloadProgressViewController *vc = [[DownloadProgressViewController alloc] initWithTask:self.observedTask];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            PLActiveDownloadCell *cell = [tableView dequeueReusableCellWithIdentifier:@"active"];
            if (!cell) {
                cell = [[PLActiveDownloadCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"active"];
            }
            [self configureActiveCell:cell];
            return cell;
        }
        PLDownloadFileCell *cell = [tableView dequeueReusableCellWithIdentifier:@"fileRow"];
        if (!cell) {
            cell = [[PLDownloadFileCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"fileRow"];
        }
        [self configureFileCell:cell atRow:indexPath.row];
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"history"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"history"];
        cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        cell.detailTextLabel.numberOfLines = 0;
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    NSDictionary *entry = self.history[indexPath.row];
    cell.textLabel.text = [entry[@"name"] isKindOfClass:NSString.class] ? entry[@"name"] : @"";
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"MM-dd HH:mm";
    NSString *time = [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:[entry[@"time"] longValue]]] ?: @"";
    NSString *detail = [entry[@"detail"] isKindOfClass:NSString.class] ? entry[@"detail"] : @"";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", time, detail];
    cell.imageView.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
    cell.imageView.tintColor = LauncherTheme.accentColor;
    return cell;
}

@end
