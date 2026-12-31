#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString * const PLDownloadSourceKey;

@interface DownloadMirror : NSObject

+ (NSString *)source;
+ (NSString *)mirrorURLStringForURLString:(NSString *)urlString;
+ (NSArray<NSString *> *)candidateURLStringsForURLString:(NSString *)urlString;

@end
