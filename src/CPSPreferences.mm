#import "CPSPreferences.h"

@implementation CPSPreferences

+ (instancetype)sharedInstance {
    static CPSPreferences *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CPSPreferences alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self applyDefaults];
        [self reload];
    }
    return self;
}

- (void)applyDefaults {
    _enabled = YES;
    _debugOnMainScreen = NO;
    _defaultSplitRatio = 0.50;
    _defaultLayoutMode = CPSLayoutModeHybridLeftNative;
    _enableAudioMixing = YES;
    _preferNativeSceneResize = YES;
    _defaultZoomScale = 1.0;
    _excludedBundleIDs = @[
        @"com.netflix.Netflix",
        @"com.hulu.plus",
        @"com.amazon.aiv.AIVApp",
        @"com.disney.disneyplus"
    ];
}

- (void)reload {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kCPSPreferencesPath];
    if (!dict) {
        return;
    }

    if (dict[@"enabled"] != nil) {
        _enabled = [dict[@"enabled"] boolValue];
    }
    if (dict[@"debugOnMainScreen"] != nil) {
        _debugOnMainScreen = [dict[@"debugOnMainScreen"] boolValue];
    }
    if (dict[@"defaultSplitRatio"] != nil) {
        CGFloat ratio = [dict[@"defaultSplitRatio"] doubleValue];
        _defaultSplitRatio = MIN(MAX(ratio, 0.30), 0.70);
    }
    if (dict[@"defaultLayoutMode"] != nil) {
        _defaultLayoutMode = (CPSLayoutMode)[dict[@"defaultLayoutMode"] integerValue];
    }
    if (dict[@"enableAudioMixing"] != nil) {
        _enableAudioMixing = [dict[@"enableAudioMixing"] boolValue];
    }
    if (dict[@"preferNativeSceneResize"] != nil) {
        _preferNativeSceneResize = [dict[@"preferNativeSceneResize"] boolValue];
    }
    if (dict[@"defaultZoomScale"] != nil) {
        CGFloat zoom = [dict[@"defaultZoomScale"] doubleValue];
        _defaultZoomScale = MIN(MAX(zoom, 0.65), 1.50);
    }
    if ([dict[@"excludedBundleIDs"] isKindOfClass:[NSArray class]]) {
        _excludedBundleIDs = dict[@"excludedBundleIDs"];
    }
}

- (void)save {
    NSString *dir = [kCPSPreferencesPath stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    NSDictionary *dict = @{
        @"enabled": @(self.enabled),
        @"debugOnMainScreen": @(self.debugOnMainScreen),
        @"defaultSplitRatio": @(self.defaultSplitRatio),
        @"defaultLayoutMode": @(self.defaultLayoutMode),
        @"enableAudioMixing": @(self.enableAudioMixing),
        @"preferNativeSceneResize": @(self.preferNativeSceneResize),
        @"defaultZoomScale": @(self.defaultZoomScale),
        @"excludedBundleIDs": self.excludedBundleIDs ?: @[]
    };

    [dict writeToFile:kCPSPreferencesPath atomically:YES];
    CPSPostDarwinNotification(kCPSDarwinPrefsChanged);
}

+ (void)writeActiveState:(NSDictionary *)state {
    NSString *dir = [kCPSActiveStatePath stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [state writeToFile:kCPSActiveStatePath atomically:YES];
}

+ (NSDictionary *)readActiveState {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kCPSActiveStatePath];
    return dict ?: @{};
}

@end
