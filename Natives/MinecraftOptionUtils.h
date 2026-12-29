#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MinecraftOptionUtils : NSObject

@property(nonatomic) NSString *optionsPath;

+ (void)setupOptionsAtGameDir:(NSString *)gameDir;
// Applies the "video.graphics_api" preference (auto/opengl/vulkan) to options.txt.
// Minecraft 26.2+ understands "preferredGraphicsBackend"; older versions are left untouched.
+ (void)setupGraphicsAPIAtGameDir:(NSString *)gameDir versionId:(nullable NSString *)versionId;
+ (instancetype)sharedInstance;

- (void)loadFromPath:(NSString *)optionsPath;
- (void)setKey:(NSString *)key value:(NSString *)value;
- (void)setDefaultForKey:(NSString *)key value:(NSString *)value;
- (nullable NSString *)getValueForKey:(NSString *)key;
- (void)updateMCGuiScale;
- (void)save;

@end

NS_ASSUME_NONNULL_END
