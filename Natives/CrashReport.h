#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Analyses the game log, builds a human readable crash report and exports it.
@interface CrashReport : NSObject

// Returns @{@"title": ..., @"cause": ..., @"suggestion": ...}
+ (NSDictionary<NSString *, NSString *> *)analyzeLog:(NSString *)log exitCode:(int)code;
+ (NSString *)buildReportTextWithExitCode:(int)code log:(NSString *)log analysis:(NSDictionary *)analysis;
// Writes AME_HOME/crash-reports/crash-<timestamp>.txt and returns its path (or nil).
+ (NSString *)writeReportWithExitCode:(int)code log:(NSString *)log;
// Shows the "crash analysis" alert with an Export error report action.
+ (void)presentCrashReportWithExitCode:(int)code;
// Presents the system share sheet for the last generated crash report and latestlog.txt.
+ (void)exportLastReport;

@end
