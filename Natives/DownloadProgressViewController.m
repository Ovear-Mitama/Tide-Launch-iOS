#import <dlfcn.h>
#import <objc/runtime.h>
#import "DownloadProgressViewController.h"
#import "LauncherTheme.h"
#import "WFWorkflowProgressView.h"
#import "utils.h"

static void *CellProgressObserverContext = &CellProgressObserverContext;
static void *TotalProgressObserverContext = &TotalProgressObserverContext;

@interface DownloadProgressViewController ()
@property NSInteger fileListCount;
@property(nonatomic) BOOL observingTextProgress;
@property(nonatomic, strong) UILabel *percentLabel;
@property(nonatomic, strong) UILabel *amountLabel;
@property(nonatomic, strong) UILabel *speedLabel;
@property(nonatomic, strong) UIView *progressTrack;
@property(nonatomic, strong) UIView *progressFill;
@property(nonatomic, strong) UIButton *cancelButton;
@end

@implementation DownloadProgressViewController

- (instancetype)initWithTask:(MinecraftResourceDownloadTask *)task {
    self = [super init];
    self.task = task;
    return self;
}

- (void)loadView {
    [super loadView];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(actionClose)];
    self.tableView.allowsSelection = NO;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(taskDidChange:) name:PLDownloadTaskDidChangeNotification object:nil];

    [self buildHeaderView];

    // Load WFWorkflowProgressView
    dlopen("/System/Library/PrivateFrameworks/WorkflowUIServices.framework/WorkflowUIServices", RTLD_GLOBAL);
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Summary header

- (void)buildHeaderView {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, MAX(self.tableView.bounds.size.width, 280), 172)];
    header.backgroundColor = UIColor.clearColor;

    self.percentLabel = [[UILabel alloc] init];
    self.percentLabel.font = [UIFont monospacedDigitSystemFontOfSize:34 weight:UIFontWeightBold];
    self.percentLabel.textColor = UIColor.labelColor;
    self.percentLabel.text = @"0%";

    self.amountLabel = [[UILabel alloc] init];
    self.amountLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    self.amountLabel.textColor = UIColor.secondaryLabelColor;
    self.amountLabel.text = localize(@"download.progress.preparing", nil);
    self.amountLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;

    self.speedLabel = [[UILabel alloc] init];
    self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    self.speedLabel.textColor = UIColor.secondaryLabelColor;
    self.speedLabel.text = @"";

    self.progressTrack = [[UIView alloc] init];
    self.progressTrack.backgroundColor = UIColor.tertiarySystemFillColor;
    self.progressTrack.layer.cornerRadius = 4;
    self.progressTrack.clipsToBounds = YES;

    self.progressFill = [[UIView alloc] init];
    self.progressFill.backgroundColor = LauncherTheme.accentColor;
    self.progressFill.layer.cornerRadius = 4;
    [self.progressTrack addSubview:self.progressFill];

    self.cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.cancelButton setTitle:localize(@"Cancel", nil) forState:UIControlStateNormal];
    self.cancelButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [self.cancelButton setTitleColor:UIColor.systemRedColor forState:UIControlStateNormal];
    self.cancelButton.backgroundColor = [UIColor.systemRedColor colorWithAlphaComponent:0.12];
    self.cancelButton.layer.cornerRadius = 12;
    self.cancelButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.cancelButton addTarget:self action:@selector(actionCancel) forControlEvents:UIControlEventTouchUpInside];

    [header addSubview:self.percentLabel];
    [header addSubview:self.amountLabel];
    [header addSubview:self.speedLabel];
    [header addSubview:self.progressTrack];
    [header addSubview:self.cancelButton];
    self.tableView.tableHeaderView = header;
    [self layoutHeaderView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutHeaderView];
}

- (void)layoutHeaderView {
    UIView *header = self.tableView.tableHeaderView;
    if (header == nil) return;
    CGFloat width = self.tableView.bounds.size.width;
    if (width <= 0) width = 320;
    if (fabs(header.frame.size.width - width) > 0.5) {
        CGRect frame = header.frame;
        frame.size = CGSizeMake(width, 172);
        header.frame = frame;
        self.tableView.tableHeaderView = header;
    }
    CGFloat pad = 18;
    self.percentLabel.frame = CGRectMake(pad, 10, width - pad * 2, 40);
    self.amountLabel.frame = CGRectMake(pad, 52, width - pad * 2, 18);
    self.speedLabel.frame = CGRectMake(pad, 72, width - pad * 2, 18);
    self.progressTrack.frame = CGRectMake(pad, 100, width - pad * 2, 8);
    [self layoutProgressFill];
    self.cancelButton.frame = CGRectMake(pad, 122, width - pad * 2, 40);
}

- (void)layoutProgressFill {
    CGFloat fraction = 0;
    if (self.task.progress.totalUnitCount > 0) {
        fraction = MIN(1.0, MAX(0.0, self.task.progress.fractionCompleted));
    }
    CGFloat width = self.progressTrack.bounds.size.width * fraction;
    self.progressFill.frame = CGRectMake(0, 0, width, self.progressTrack.bounds.size.height);
}

- (NSString *)formattedRemainingTime:(NSTimeInterval)seconds {
    NSInteger total = (NSInteger)ceil(seconds);
    if (total < 0) total = 0;
    if (total >= 3600) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)(total / 3600), (long)((total % 3600) / 60), (long)(total % 60)];
    }
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (void)refreshSummary {
    if (self.task == nil) return;
    NSProgress *progress = self.task.progress;
    double fraction = progress.totalUnitCount > 0 ? MIN(1.0, MAX(0.0, progress.fractionCompleted)) : 0;
    int percent = (int)llround(fraction * 100);
    self.percentLabel.text = [NSString stringWithFormat:@"%d%%", percent];
    self.title = [NSString stringWithFormat:@"%d%%", percent];

    NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
    formatter.countStyle = NSByteCountFormatterCountStyleFile;
    formatter.allowedUnits = NSByteCountFormatterUseKB | NSByteCountFormatterUseMB | NSByteCountFormatterUseGB;
    formatter.adaptive = YES;
    formatter.zeroPadsFractionDigits = NO;

    long long total = progress.totalUnitCount;
    long long completed = (long long)(total * fraction);
    if (total > 0) {
        self.amountLabel.text = [NSString stringWithFormat:@"%@ / %@", [formatter stringFromByteCount:completed], [formatter stringFromByteCount:total]];
    } else {
        self.amountLabel.text = localize(@"download.progress.preparing", nil);
    }

    NSProgress *textProgress = self.task.textProgress;
    NSNumber *throughput = textProgress.throughput;
    NSNumber *eta = textProgress.estimatedTimeRemaining;
    NSString *speedText = @"";
    if ([throughput isKindOfClass:NSNumber.class] && throughput.doubleValue > 0) {
        speedText = [NSString stringWithFormat:localize(@"download.progress.speed", nil), [formatter stringFromByteCount:(long long)throughput.doubleValue]];
    }
    NSString *etaText = @"";
    if ([eta isKindOfClass:NSNumber.class] && eta.doubleValue > 0 && eta.doubleValue < 60 * 60 * 24 * 7) {
        etaText = [NSString stringWithFormat:localize(@"download.progress.eta", nil), [self formattedRemainingTime:eta.doubleValue]];
    }
    if (speedText.length > 0 && etaText.length > 0) {
        self.speedLabel.text = [NSString stringWithFormat:@"%@  ·  %@", speedText, etaText];
    } else {
        self.speedLabel.text = speedText.length > 0 ? speedText : etaText;
    }

    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        [self layoutProgressFill];
    } completion:nil];
}

- (void)actionCancel {
    self.cancelButton.enabled = NO;
    [self.cancelButton setTitle:localize(@"download.progress.cancelling", nil) forState:UIControlStateNormal];
    [self.task cancelDownload];
}

#pragma mark - Lifecycle

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self refreshSummary];
    if (self.observingTextProgress) return;
    self.observingTextProgress = YES;
    [self.task.textProgress addObserver:self
            forKeyPath:@"fractionCompleted"
            options:NSKeyValueObservingOptionInitial
            context:TotalProgressObserverContext];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (!self.observingTextProgress) return;
    self.observingTextProgress = NO;
    @try {
        [self.task.textProgress removeObserver:self forKeyPath:@"fractionCompleted" context:TotalProgressObserverContext];
    } @catch (id anException) {}
}

// The number of rows the task can currently display. fileList/progressList are
// only mutated on the main thread, but stay defensive about mismatched counts.
- (NSInteger)rowCount {
    return MIN(self.task.fileList.count, self.task.progressList.count);
}

// The task registers every queued file on the main thread and posts this
// notification, so the table follows fileList/progressList even when the
// fractionCompleted KVO fires before the arrays have been updated.
- (void)taskDidChange:(NSNotification *)notification {
    if (notification.object != self.task) return;
    void (^refresh)(void) = ^{
        NSInteger count = [self rowCount];
        if (self.fileListCount != count) {
            self.fileListCount = count;
            [self.tableView reloadData];
        }
    };
    if (NSThread.isMainThread) refresh(); else dispatch_async(dispatch_get_main_queue(), refresh);
}

- (void)actionClose {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    NSProgress *progress = object;
    if (context == CellProgressObserverContext) {
        UITableViewCell *cell = objc_getAssociatedObject(progress, @"cell");
        if (!cell) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cell.detailTextLabel.text.length == 0) {
                cell.detailTextLabel.text = progress.localizedAdditionalDescription;
            }
            WFWorkflowProgressView *progressView = (id)cell.accessoryView;
            progressView.fractionCompleted = progress.fractionCompleted;
            if (progress.finished) {
                [progressView transitionCompletedLayerToVisible:YES animated:NO haptic:NO];
            }
        });
    } else if (context == TotalProgressObserverContext) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshSummary];
            NSInteger count = [self rowCount];
            if (self.fileListCount != count) {
                self.fileListCount = count;
                [self.tableView reloadData];
            }
        });
    } else {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return [self rowCount];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];

    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
        cell.textLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        cell.detailTextLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
        cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
        WFWorkflowProgressView *progressView = [[NSClassFromString(@"WFWorkflowProgressView") alloc] initWithFrame:CGRectMake(0, 0, 30, 30)];
        progressView.resolvedTintColor = self.view.tintColor;
        progressView.stopSize = 0;
        cell.accessoryView = progressView;
    }

    // Unset the last cell displaying the progress
    NSProgress *lastProgress = objc_getAssociatedObject(cell, @"progress");
    if (lastProgress) {
        objc_setAssociatedObject(lastProgress, @"cell", nil, OBJC_ASSOCIATION_ASSIGN);
        @try {
            [lastProgress removeObserver:self forKeyPath:@"fractionCompleted"];
        } @catch(id anException) {}
    }

    if (indexPath.row < 0 || indexPath.row >= [self rowCount]) {
        // Defensive: never index past the arrays even if UIKit still holds a
        // stale row count from an earlier reload.
        cell.textLabel.text = @"";
        cell.detailTextLabel.text = @"";
        WFWorkflowProgressView *progressView = (id)cell.accessoryView;
        [progressView reset];
        return cell;
    }

    NSProgress *progress = self.task.progressList[indexPath.row];
    objc_setAssociatedObject(cell, @"progress", progress, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(progress, @"cell", cell, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [progress addObserver:self
        forKeyPath:@"fractionCompleted"
        options:NSKeyValueObservingOptionInitial
        context:CellProgressObserverContext];

    WFWorkflowProgressView *progressView = (id)cell.accessoryView;
    if (lastProgress.finished) {
        [progressView reset];
    }
    progressView.fractionCompleted = progress.fractionCompleted;
    [progressView transitionCompletedLayerToVisible:progress.finished animated:NO haptic:NO];
    [progressView transitionRunningLayerToVisible:!progress.finished animated:NO];

    NSString *name = self.task.fileList[indexPath.row];
    cell.textLabel.text = name.lastPathComponent.length > 0 ? name.lastPathComponent : name;
    long long size = progress.totalUnitCount;
    if (progress.finished) {
        cell.detailTextLabel.text = localize(@"download.progress.done", nil);
    } else if (size > 0) {
        NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
        formatter.countStyle = NSByteCountFormatterCountStyleFile;
        long long done = (long long)(size * progress.fractionCompleted);
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ / %@", [formatter stringFromByteCount:done], [formatter stringFromByteCount:size]];
    } else {
        cell.detailTextLabel.text = progress.localizedAdditionalDescription;
    }
    return cell;
}

@end
