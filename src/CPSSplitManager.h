#pragma once

#import "CPSCommon.h"
#import "CPSSplitRootWindow.h"
#import "CPSPaneController.h"

@interface CPSSplitManager : NSObject <CPSSplitRootWindowDelegate, CPSPaneControllerDelegate>

+ (instancetype)sharedInstance;

- (void)startObservingSystemEvents;
- (void)handleCarPlayConnectionChanged;
- (void)toggleDebugMainScreenOverlay;

- (BOOL)isBundleIDHostedOnCarPlay:(NSString *)bundleID;
- (NSSet<NSString *> *)activeHostedBundleIDs;
- (BOOL)hasAnyHostedApp;

- (void)releaseBundleIDBackToPhone:(NSString *)bundleID;
- (void)exitSplitWorkspace;

@end
