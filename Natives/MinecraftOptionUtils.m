#import "MinecraftOptionUtils.h"
#import "LauncherPreferences.h"
#import "environ.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface MinecraftOptionUtils ()
@property(nonatomic) NSMutableArray<NSString *> *lineList;
@end

@implementation MinecraftOptionUtils

+ (void)setupOptionsAtGameDir:(NSString *)gameDir {
    NSAssert(windowWidth > 0 && windowHeight > 0, @"called before setting windowWidth/windowHeight?");
    MinecraftOptionUtils *options = [MinecraftOptionUtils sharedInstance];
    options.optionsPath = [gameDir stringByAppendingPathComponent:@"options.txt"];
    // initial gui scale, also implicitly calls load
    [options updateMCGuiScale];
    [options setKey:@"fullscreen" value:@"false"];
    [options setKey:@"overrideWidth" value:@(windowWidth)];
    [options setKey:@"overrideHeight" value:@(windowHeight)];
    // Default settings for performance
    [options setDefaultForKey:@"mipmapLevels" value:@"0"];
    [options setDefaultForKey:@"particles" value:@"1"];
    [options setDefaultForKey:@"renderDistance" value:@"2"];
    [options setDefaultForKey:@"simulationDistance" value:@"5"];
    [options save];
}

// "preferredGraphicsBackend" was introduced in Minecraft 26.2 (the Vulkan update).
// Resolve the underlying vanilla version by following the version json's
// "inheritsFrom" chain (Fabric/Forge/Quilt ids), then compare major.minor.
static NSString *MCResolveBaseVersionId(NSString *versionId) {
    NSString *current = versionId;
    for (int depth = 0; depth < 8 && current.length; depth++) {
        NSString *jsonPath = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json",
            getenv("GAME_DIR"), current];
        NSDictionary *json = parseJSONFromFile(jsonPath);
        NSString *parent = json[@"inheritsFrom"];
        if (![parent isKindOfClass:NSString.class] || parent.length == 0) break;
        current = parent;
    }
    return current;
}

static BOOL MCVersionSupportsGraphicsAPI(NSString *versionId) {
    if (versionId.length == 0) return NO;
    // Match the first "major.minor" pair, e.g. "26.3", "26.2-snapshot-1", "1.21.2".
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"(\\d+)\\.(\\d+)"
                                                                           options:0 error:nil];
    NSTextCheckingResult *match = [regex firstMatchInString:versionId options:0
                                                      range:NSMakeRange(0, versionId.length)];
    if (!match) return NO;
    NSInteger major = [[versionId substringWithRange:[match rangeAtIndex:1]] integerValue];
    NSInteger minor = [[versionId substringWithRange:[match rangeAtIndex:2]] integerValue];
    return major > 26 || (major == 26 && minor >= 2);
}

+ (void)setupGraphicsAPIAtGameDir:(NSString *)gameDir versionId:(NSString *)versionId {
    NSString *graphicsAPI = getPrefObject(@"video.graphics_api");
    if (![graphicsAPI isKindOfClass:NSString.class] || graphicsAPI.length == 0) {
        graphicsAPI = @"auto";
    }
    if ([graphicsAPI isEqualToString:@"auto"]) {
        // Leave Minecraft's own default backend untouched.
        return;
    }

    // Resolve "latest-release"/"latest-snapshot" aliases from the cached manifest.
    if ([versionId hasPrefix:@"latest-"]) {
        NSDictionary *latest = getPrefObject(@"internal.latest_version");
        NSString *resolved = latest[[versionId substringFromIndex:@"latest-".length]];
        if ([resolved isKindOfClass:NSString.class] && resolved.length) {
            versionId = resolved;
        }
    }

    NSString *baseVersionId = MCResolveBaseVersionId(versionId);
    if (!MCVersionSupportsGraphicsAPI(baseVersionId)) {
        NSLog(@"[MinecraftOptionUtils] Graphics API '%@' requested, but version %@ (base %@) predates 26.2; keeping OpenGL",
            graphicsAPI, versionId, baseVersionId);
        if ([graphicsAPI isEqualToString:@"vulkan"]) {
            showDialog(localize(@"Warning", nil), localize(@"graphics_api.warn.unsupported", nil));
        }
        return;
    }

    MinecraftOptionUtils *options = [MinecraftOptionUtils sharedInstance];
    options.optionsPath = [gameDir stringByAppendingPathComponent:@"options.txt"];
    [options load];
    [options setKey:@"preferredGraphicsBackend" value:graphicsAPI];
    [options save];
    NSLog(@"[MinecraftOptionUtils] preferredGraphicsBackend set to %@ for version %@", graphicsAPI, baseVersionId);
}

+ (instancetype)sharedInstance {
    static MinecraftOptionUtils *sharedInstance = nil;
    static dispatch_once_t onceToken;

    dispatch_once(&onceToken, ^{
        sharedInstance = [[MinecraftOptionUtils alloc] init];
    });

    return sharedInstance;
}

- (void)load {
    NSAssert(self.optionsPath.length, @"optionsPath is not set");
    self.lineList = [NSMutableArray array];

    NSError *error = nil;
    NSString *contents = [NSString stringWithContentsOfFile:self.optionsPath
                                                   encoding:NSUTF8StringEncoding
                                                      error:&error];

    if (error != nil) {
        NSLog(@"Could not load options.txt: %@", error);
        return;
    }

    self.lineList = [contents componentsSeparatedByCharactersInSet:
                                  [NSCharacterSet newlineCharacterSet]];
}

- (void)ensureLoaded {
    NSAssert(self.lineList != nil, @"Unitialized MinecraftOptionUtils");
}

- (void)setKey:(NSString *)key value:(NSString *)value {
    [self ensureLoaded];

    NSString *prefix = [key stringByAppendingString:@":"];

    for (NSUInteger i = 0; i < self.lineList.count; i++) {
        NSString *line = self.lineList[i];

        if ([line hasPrefix:prefix]) {
            self.lineList[i] = [NSString stringWithFormat:@"%@:%@", key, value];
            return;
        }
    }

    [self.lineList addObject:[NSString stringWithFormat:@"%@:%@", key, value]];
}

- (void)setDefaultForKey:(NSString *)key value:(NSString *)value {
    if ([self getValueForKey:key] == nil) {
        [self.lineList addObject:[NSString stringWithFormat:@"%@:%@", key, value]];
    }
}

- (nullable NSString *)getValueForKey:(NSString *)key {
    [self ensureLoaded];

    NSString *prefix = [key stringByAppendingString:@":"];

    for (NSString *line in self.lineList) {
        if ([line hasPrefix:prefix]) {
            NSRange range = [line rangeOfString:@":"];

            if (range.location != NSNotFound) {
                return [line substringFromIndex:range.location + 1];
            }
        }
    }

    return nil;
}

- (void)removeValueForKey:(NSString *)key {
    [self ensureLoaded];

    NSString *prefix = [key stringByAppendingString:@":"];

    NSIndexSet *indexes = [self.lineList indexesOfObjectsPassingTest:^BOOL(NSString *line, NSUInteger idx, BOOL *stop) {
        return [line hasPrefix:prefix];
    }];

    if (indexes.count > 0) {
        [self.lineList removeObjectsAtIndexes:indexes];
    }
}

- (void)updateMCGuiScale {
    [self load];
    guiScale = [self getValueForKey:@"guiScale"].intValue;
    //guiScale = (str == null ? 0 :Integer.parseInt(str));

    int scale = MAX(MIN(windowWidth / 320, windowHeight / 240), 1);
    if(scale < guiScale || guiScale == 0){
        guiScale = scale;
    }
}

- (void)save {
    [self ensureLoaded];

    if (self.optionsPath.length == 0) {
        NSLog(@"Could not save options.txt: optionsPath is not set");
        return;
    }

    NSString *result = [self.lineList componentsJoinedByString:@"\n"];

    NSError *error = nil;
    BOOL success = [result writeToFile:self.optionsPath
                            atomically:YES
                              encoding:NSUTF8StringEncoding
                                 error:&error];

    if (!success) {
        NSLog(@"Could not save options.txt: %@", error);
    }

    self.lineList = nil;
}

@end
