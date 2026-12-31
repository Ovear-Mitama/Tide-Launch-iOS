#import "DownloadMirror.h"
#import "LauncherPreferences.h"

NSString * const PLDownloadSourceKey = @"download.source";

@implementation DownloadMirror

+ (NSString *)source {
    id source = getPrefObject(PLDownloadSourceKey);
    if (![source isKindOfClass:NSString.class] || [source length] == 0) return @"auto";
    return source;
}

+ (NSString *)mirrorURLStringForURLString:(NSString *)urlString {
    if (![urlString isKindOfClass:NSString.class]) return nil;
    static NSArray<NSArray<NSString *> *> *rules;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        rules = @[
            @[@"https://launchermeta.mojang.com", @"https://bmclapi2.bangbang93.com"],
            @[@"https://launcher.mojang.com", @"https://bmclapi2.bangbang93.com"],
            @[@"https://piston-meta.mojang.com", @"https://bmclapi2.bangbang93.com"],
            @[@"https://piston-data.mojang.com", @"https://bmclapi2.bangbang93.com"],
            @[@"https://resources.download.minecraft.net", @"https://bmclapi2.bangbang93.com/assets"],
            @[@"https://libraries.minecraft.net", @"https://bmclapi2.bangbang93.com/maven"],
            @[@"https://maven.minecraftforge.net", @"https://bmclapi2.bangbang93.com/maven"],
            @[@"https://files.minecraftforge.net/maven", @"https://bmclapi2.bangbang93.com/maven"],
            @[@"https://maven.neoforged.net/releases", @"https://bmclapi2.bangbang93.com/maven"],
            @[@"https://maven.fabricmc.net", @"https://bmclapi2.bangbang93.com/maven"],
            @[@"https://meta.fabricmc.net", @"https://bmclapi2.bangbang93.com/fabric-meta"],
            @[@"https://maven.quiltmc.org/repository/release", @"https://bmclapi2.bangbang93.com/maven"],
            @[@"https://meta.quiltmc.org", @"https://bmclapi2.bangbang93.com/quilt-meta"],
        ];
    });
    for (NSArray<NSString *> *rule in rules) {
        if ([urlString hasPrefix:rule[0]]) {
            return [rule[1] stringByAppendingString:[urlString substringFromIndex:rule[0].length]];
        }
    }
    return nil;
}

+ (NSArray<NSString *> *)candidateURLStringsForURLString:(NSString *)urlString {
    if (![urlString isKindOfClass:NSString.class] || urlString.length == 0) return @[];
    NSString *mirror = [self mirrorURLStringForURLString:urlString];
    if (mirror == nil) return @[urlString];
    NSString *source = self.source;
    if ([source isEqualToString:@"official"]) return @[urlString];
    if ([source isEqualToString:@"mirror"]) return @[mirror];
    // Auto: try the local-friendly mirror first and fall back to the official host.
    return @[mirror, urlString];
}

@end
