#import <Foundation/Foundation.h>
#import "ModpackAPI.h"

@interface ModrinthAPI : ModpackAPI

- (nullable NSDictionary *)versionFileForHash:(NSString *)sha1;
- (nullable NSDictionary *)projectForId:(NSString *)projectId;
- (nullable NSArray *)versionsForProjectId:(NSString *)projectId;

@end
