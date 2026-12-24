#pragma once

#import "CPSCommon.h"

@interface CPSPreferences : NSObject

+ (instancetype)sharedInstance;

- (void)reload;
- (void)save;

@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) BOOL debugOnMainScreen;
@property (nonatomic, assign) CGFloat defaultSplitRatio;       // 0.30 .. 0.70 (default 0.50)
@property (nonatomic, assign) CPSLayoutMode defaultLayoutMode; // default HybridLeftNative
@property (nonatomic, assign) BOOL enableAudioMixing;          // default YES
@property (nonatomic, assign) BOOL preferNativeSceneResize;    // default YES
@property (nonatomic, assign) CGFloat defaultZoomScale;        // default 1.0
@property (nonatomic, strong) NSArray<NSString *> *excludedBundleIDs;

// Shared ephemeral state written by SpringBoard so CarPlayApp & User apps can read safely
+ (void)writeActiveState:(NSDictionary *)state;
+ (NSDictionary *)readActiveState;

@end
