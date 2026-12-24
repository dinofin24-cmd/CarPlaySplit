#import "CPSSplitManager.h"
#import "CPSPreferences.h"
#import "CPSDisplayHelper.h"

@interface CPSSplitManager ()
@property (nonatomic, strong) CPSSplitRootWindow *rootWindow;
@property (nonatomic, strong) NSMutableSet<NSString *> *hostedBundleIDs;
@property (nonatomic, assign) BOOL started;
@end

static void CPSDarwinPrefsCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[CPSPreferences sharedInstance] reload];
        [[CPSSplitManager sharedInstance] handleCarPlayConnectionChanged];
    });
}

static void CPSDarwinDebugToggleCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[CPSSplitManager sharedInstance] toggleDebugMainScreenOverlay];
    });
}

@implementation CPSSplitManager

+ (instancetype)sharedInstance {
    static CPSSplitManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[CPSSplitManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _hostedBundleIDs = [NSMutableSet set];
    }
    return self;
}

- (void)startObservingSystemEvents {
    if (self.started) return;
    self.started = YES;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleCarPlayConnectionChanged)
                                                 name:@"CarPlayIsConnectedDidChange"
                                               object:nil];

    CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(darwin, (__bridge const void *)self, CPSDarwinPrefsCallback,
                                    CFSTR(kCPSDarwinPrefsChanged), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(darwin, (__bridge const void *)self, CPSDarwinDebugToggleCallback,
                                    CFSTR(kCPSDarwinDebugToggle), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

    CPSLog("CPSSplitManager started observing CarPlay & Darwin notifications");

    // Check immediately in case CarPlay is already attached or debug mode is enabled
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self handleCarPlayConnectionChanged];
    });
}

- (void)handleCarPlayConnectionChanged {
    CPSPreferences *prefs = [CPSPreferences sharedInstance];
    if (!prefs.enabled) {
        [self destroyWindowIfNeeded];
        return;
    }

    BOOL connected = [CPSDisplayHelper isCarPlayConnected];
    if (connected) {
        if (!self.rootWindow || self.rootWindow.isDebugMainScreen) {
            [self destroyWindowIfNeeded];
            id dispCfg = [CPSDisplayHelper carPlayDisplayConfiguration];
            self.rootWindow = [[CPSSplitRootWindow alloc] initWithDisplayConfiguration:dispCfg debugOnMainScreen:NO];
            self.rootWindow.delegate = self;
            self.rootWindow.leftPane.delegate = self;
            self.rootWindow.rightPane.delegate = self;
            self.rootWindow.splitRatio = prefs.defaultSplitRatio;
            [self.rootWindow show];
            CPSLog("Attached CPSSplitRootWindow to live CarPlay display");
        }
    } else if (prefs.debugOnMainScreen) {
        if (!self.rootWindow) {
            self.rootWindow = [[CPSSplitRootWindow alloc] initWithDisplayConfiguration:nil debugOnMainScreen:YES];
            self.rootWindow.delegate = self;
            self.rootWindow.leftPane.delegate = self;
            self.rootWindow.rightPane.delegate = self;
            self.rootWindow.splitRatio = prefs.defaultSplitRatio;
            [self.rootWindow show];
            CPSLog("Attached DEBUG CPSSplitRootWindow on main iPhone screen");
        }
    } else {
        [self destroyWindowIfNeeded];
    }
}

- (void)toggleDebugMainScreenOverlay {
    CPSPreferences *prefs = [CPSPreferences sharedInstance];
    prefs.debugOnMainScreen = !prefs.debugOnMainScreen;
    [prefs save];

    if (prefs.debugOnMainScreen) {
        [self destroyWindowIfNeeded];
        self.rootWindow = [[CPSSplitRootWindow alloc] initWithDisplayConfiguration:nil debugOnMainScreen:YES];
        self.rootWindow.delegate = self;
        self.rootWindow.leftPane.delegate = self;
        self.rootWindow.rightPane.delegate = self;
        self.rootWindow.splitRatio = prefs.defaultSplitRatio;
        [self.rootWindow show];
    } else {
        [self destroyWindowIfNeeded];
    }
}

- (void)destroyWindowIfNeeded {
    if (!self.rootWindow) return;
    CPSLog("Destroying CPSSplitRootWindow and restoring hosted apps");
    [self.rootWindow hideAndDestroy];
    self.rootWindow = nil;
    @synchronized (self.hostedBundleIDs) {
        [self.hostedBundleIDs removeAllObjects];
    }
    [self syncSharedActiveState];
}

#pragma mark - State Queries & Shared State

- (BOOL)isBundleIDHostedOnCarPlay:(NSString *)bundleID {
    if (!bundleID.length) return NO;
    @synchronized (self.hostedBundleIDs) {
        return [self.hostedBundleIDs containsObject:bundleID];
    }
}

- (NSSet<NSString *> *)activeHostedBundleIDs {
    @synchronized (self.hostedBundleIDs) {
        return [self.hostedBundleIDs copy];
    }
}

- (BOOL)hasAnyHostedApp {
    @synchronized (self.hostedBundleIDs) {
        return self.hostedBundleIDs.count > 0;
    }
}

- (void)rebuildHostedSet {
    @synchronized (self.hostedBundleIDs) {
        [self.hostedBundleIDs removeAllObjects];
        if (self.rootWindow.leftPane.bundleIdentifier.length && !self.rootWindow.leftPane.view.hidden) {
            [self.hostedBundleIDs addObject:self.rootWindow.leftPane.bundleIdentifier];
        }
        if (self.rootWindow.rightPane.bundleIdentifier.length && !self.rootWindow.rightPane.view.hidden) {
            [self.hostedBundleIDs addObject:self.rootWindow.rightPane.bundleIdentifier];
        }
    }
    [self syncSharedActiveState];
}

- (void)syncSharedActiveState {
    NSArray<NSString *> *activeList = [[self activeHostedBundleIDs] allObjects];
    BOOL hybridActive = (self.rootWindow && self.rootWindow.layoutMode == CPSLayoutModeHybridLeftNative);
    CGFloat ratio = self.rootWindow ? self.rootWindow.splitRatio : 0.50;

    NSDictionary *state = @{
        @"activeBundleIDs": activeList ?: @[],
        @"hybridActive": @(hybridActive),
        @"splitRatio": @(ratio),
        @"audioMixing": @([CPSPreferences sharedInstance].enableAudioMixing)
    };
    [CPSPreferences writeActiveState:state];
    CPSPostDarwinNotification(kCPSDarwinHybridChanged);
}

#pragma mark - Actions

- (void)releaseBundleIDBackToPhone:(NSString *)bundleID {
    if (!bundleID.length || !self.rootWindow) return;

    if ([self.rootWindow.leftPane.bundleIdentifier isEqualToString:bundleID]) {
        [self paneControllerDidRequestClose:self.rootWindow.leftPane];
    } else if ([self.rootWindow.rightPane.bundleIdentifier isEqualToString:bundleID]) {
        [self paneControllerDidRequestClose:self.rootWindow.rightPane];
    }
}

- (void)exitSplitWorkspace {
    if (!self.rootWindow) return;
    [self.rootWindow.leftPane teardown];
    [self.rootWindow.rightPane teardown];
    self.rootWindow.layoutMode = CPSLayoutModeOff;
    [self.rootWindow relayoutAnimated:YES];
    [self rebuildHostedSet];
}

#pragma mark - CPSSplitRootWindowDelegate

- (void)splitRootWindow:(CPSSplitRootWindow *)window didChangeSplitRatio:(CGFloat)ratio {
    [CPSPreferences sharedInstance].defaultSplitRatio = ratio;
    [[CPSPreferences sharedInstance] save];
    [self syncSharedActiveState];
}

- (void)splitRootWindowDidRequestSwapPanes:(CPSSplitRootWindow *)window {
    if (window.layoutMode != CPSLayoutModeDualSplit) return;

    NSString *leftID = [window.leftPane.bundleIdentifier copy];
    NSString *leftName = [window.leftPane.displayName copy];
    NSString *rightID = [window.rightPane.bundleIdentifier copy];
    NSString *rightName = [window.rightPane.displayName copy];

    [window.leftPane teardown];
    [window.rightPane teardown];

    if (rightID.length) {
        [window.leftPane loadApplicationWithBundleID:rightID displayName:rightName];
    }
    if (leftID.length) {
        [window.rightPane loadApplicationWithBundleID:leftID displayName:leftName];
    }
    [self rebuildHostedSet];
}

- (void)splitRootWindow:(CPSSplitRootWindow *)window
      didSelectBundleID:(NSString *)bundleID
            displayName:(NSString *)displayName
                 target:(CPSPickerTarget)target {
    if (!bundleID.length) return;

    // Prevent hosting the exact same bundleID in both panes simultaneously
    if (target == CPSPickerTargetLeft && [window.rightPane.bundleIdentifier isEqualToString:bundleID]) {
        [window.rightPane teardown];
    } else if ((target == CPSPickerTargetRight || target == CPSPickerTargetHybridRight) &&
               [window.leftPane.bundleIdentifier isEqualToString:bundleID]) {
        [window.leftPane teardown];
    }

    switch (target) {
        case CPSPickerTargetFull:
            [window.rightPane teardown];
            window.layoutMode = CPSLayoutModeSingle;
            [window relayoutAnimated:YES];
            [window.leftPane loadApplicationWithBundleID:bundleID displayName:displayName];
            break;

        case CPSPickerTargetHybridRight:
            [window.leftPane teardown];
            window.layoutMode = CPSLayoutModeHybridLeftNative;
            [window relayoutAnimated:YES];
            [window.rightPane loadApplicationWithBundleID:bundleID displayName:displayName];
            break;

        case CPSPickerTargetLeft:
            window.layoutMode = window.rightPane.bundleIdentifier.length
                ? CPSLayoutModeDualSplit
                : CPSLayoutModeDualSplit;
            [window relayoutAnimated:YES];
            [window.leftPane loadApplicationWithBundleID:bundleID displayName:displayName];
            break;

        case CPSPickerTargetRight:
            window.layoutMode = window.leftPane.bundleIdentifier.length
                ? CPSLayoutModeDualSplit
                : CPSLayoutModeHybridLeftNative;
            [window relayoutAnimated:YES];
            [window.rightPane loadApplicationWithBundleID:bundleID displayName:displayName];
            break;
    }

    // Ensure render pipeline stays active even if iPhone screen is off
    if (orig_BKSDisplayServicesSetScreenBlanked) {
        orig_BKSDisplayServicesSetScreenBlanked(0);
    }

    [self rebuildHostedSet];
}

- (void)splitRootWindowDidRequestExitSplit:(CPSSplitRootWindow *)window {
    [self exitSplitWorkspace];
}

#pragma mark - CPSPaneControllerDelegate

- (void)paneControllerDidRequestClose:(CPSPaneController *)pane {
    [pane teardown];

    BOOL leftHasApp = (self.rootWindow.leftPane.bundleIdentifier.length > 0);
    BOOL rightHasApp = (self.rootWindow.rightPane.bundleIdentifier.length > 0);

    if (!leftHasApp && !rightHasApp) {
        self.rootWindow.layoutMode = CPSLayoutModeOff;
    } else if (leftHasApp && !rightHasApp) {
        self.rootWindow.layoutMode = CPSLayoutModeSingle;
    } else if (!leftHasApp && rightHasApp) {
        self.rootWindow.layoutMode = CPSLayoutModeHybridLeftNative;
    }

    [self.rootWindow relayoutAnimated:YES];
    [self rebuildHostedSet];
}

- (void)paneControllerDidRequestSwitchApp:(CPSPaneController *)pane {
    CPSPickerTarget target = (pane.side == CPSPaneSideLeft)
        ? ((self.rootWindow.layoutMode == CPSLayoutModeSingle) ? CPSPickerTargetFull : CPSPickerTargetLeft)
        : ((self.rootWindow.layoutMode == CPSLayoutModeHybridLeftNative) ? CPSPickerTargetHybridRight : CPSPickerTargetRight);
    [self.rootWindow presentAppPickerForTarget:target];
}

- (void)paneControllerDidReceiveFocus:(CPSPaneController *)pane {
    CPSLog("Focus switched to pane %ld (%{public}@)", (long)pane.side, pane.bundleIdentifier ?: @"none");
}

@end
