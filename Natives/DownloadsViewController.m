#import "DownloadsViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherTheme.h"
#import "utils.h"

static NSString *const PLDownloadHistoryKey = @"pl.download.history";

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

@interface DownloadsViewController ()
@property(nonatomic) NSMutableArray *history;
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

- (void)reloadHistory {
    NSArray *stored = [NSUserDefaults.standardUserDefaults arrayForKey:PLDownloadHistoryKey];
    self.history = [stored isKindOfClass:NSArray.class] ? [stored mutableCopy] : [NSMutableArray new];
    if (self.history.count == 0) {
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 120)];
        label.text = localize(@"download.list.empty", nil);
        label.textAlignment = NSTextAlignmentCenter;
        label.textColor = UIColor.secondaryLabelColor;
        label.font = [UIFont systemFontOfSize:15];
        self.tableView.backgroundView = label;
    } else {
        self.tableView.backgroundView = nil;
    }
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.history.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.history.count ? localize(@"download.list.recent", nil) : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.history.count ? localize(@"download.list.footer", nil) : nil;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [self.history removeObjectAtIndex:indexPath.row];
        [NSUserDefaults.standardUserDefaults setObject:self.history forKey:PLDownloadHistoryKey];
        [self reloadHistory];
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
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
