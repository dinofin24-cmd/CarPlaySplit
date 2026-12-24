#import "CPSSceneHost.h"

@interface CPSSceneHost ()
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, copy, readwrite) NSString *presenterIdentifier;
@property (nonatomic, strong, readwrite) UIView *hostedView;
@property (nonatomic, strong, readwrite) id scene;
@property (nonatomic, strong, readwrite) id sceneHandle;
@property (nonatomic, strong, readwrite) id scenePresenter;
@property (nonatomic, assign, readwrite) BOOL isActive;
@property (nonatomic, weak) UIView *containerView;
@property (nonatomic, assign) CGRect lastTargetFrame;
@property (nonatomic, assign) CGRect originalSceneFrame;
@property (nonatomic, assign) BOOL hasSavedOriginalFrame;
@end

@implementation CPSSceneHost

- (instancetype)initWithBundleIdentifier:(NSString *)bundleID
                     presenterIdentifier:(NSString *)presenterID {
    self = [super init];
    if (self) {
        _bundleIdentifier = [bundleID copy];
        _presenterIdentifier = [presenterID copy];
        _scalingMode = CPSScalingModeNativeResize;
        _orientation = UIInterfaceOrientationPortrait;
        _zoomScale = 1.0;
        _isActive = NO;
    }
    return self;
}

#pragma mark - App Launch & Scene Lookup

- (id)resolveSBApplication {
    Class appCtrlCls = NSClassFromString(@"SBApplicationController");
    id appCtrl = CPSSafeInvoke(appCtrlCls, @"sharedInstance");
    if (!appCtrl) return nil;
    return CPSSafeInvoke1(appCtrl, @"applicationWithBundleIdentifier:", self.bundleIdentifier);
}

- (id)findExistingFBSceneForBundleID:(NSString *)bundleID {
    Class sceneMgrCls = NSClassFromString(@"FBSceneManager");
    id sceneMgr = CPSSafeInvoke(sceneMgrCls, @"sharedInstance");
    if (!sceneMgr) return nil;

    NSSet *scenes = CPSSafeInvoke(sceneMgr, @"scenes");
    for (id candidate in scenes) {
        id client = CPSSafeInvoke(candidate, @"client");
        id process = CPSSafeInvoke(client, @"process");
        NSString *procBundle = CPSSafeInvoke(process, @"bundleIdentifier");
        if (procBundle && [procBundle isEqualToString:bundleID]) {
            return candidate;
        }
        // Secondary check by scene identifier string
        NSString *sceneID = CPSSafeInvoke(candidate, @"identifier");
        if (sceneID && [sceneID containsString:bundleID] && ![sceneID containsString:@"CarPlay"]) {
            return candidate;
        }
    }
    return nil;
}

- (void)ensureApplicationLaunchedWithCompletion:(void (^)(id foundScene))completion {
    // 1. Check if scene already exists in FBSceneManager
    id existing = [self findExistingFBSceneForBundleID:self.bundleIdentifier];
    if (existing) {
        if (completion) completion(existing);
        return;
    }

    // 2. Try creating/fetching scene handle via SBMainDisplaySceneManager
    id sbApp = [self resolveSBApplication];
    Class coordCls = NSClassFromString(@"SBSceneManagerCoordinator");
    id sceneMgr = CPSSafeInvoke(coordCls, @"mainDisplaySceneManager");
    if (sbApp && sceneMgr) {
        id displayIdentity = CPSSafeInvoke(sceneMgr, @"displayIdentity");
        SEL idSel = NSSelectorFromString(@"_sceneIdentityForApplication:createPrimaryIfRequired:");
        id sceneIdentity = nil;
        if ([sceneMgr respondsToSelector:idSel]) {
            sceneIdentity = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(sceneMgr, idSel, sbApp, YES);
        } else {
            sceneIdentity = CPSSafeInvoke1(sceneMgr, @"newSceneIdentityForApplication:", sbApp);
        }

        Class reqCls = NSClassFromString(@"SBApplicationSceneHandleRequest");
        if (sceneIdentity && displayIdentity && reqCls) {
            id req = CPSSafeInvoke3(reqCls, @"defaultRequestForApplication:sceneIdentity:displayIdentity:",
                                    sbApp, sceneIdentity, displayIdentity);
            if (req) {
                id handle = CPSSafeInvoke1(sceneMgr, @"fetchOrCreateApplicationSceneHandleForRequest:", req);
                self.sceneHandle = handle;
                id handleScene = CPSSafeInvoke(handle, @"sceneIfExists");
                if (handleScene) {
                    if (completion) completion(handleScene);
                    return;
                }
            }
        }
    }

    // 3. Cold-launch the app in background/foreground via FBSOpenApplicationService
    Class openSvcCls = NSClassFromString(@"FBSOpenApplicationService");
    id openSvc = CPSSafeInvoke(openSvcCls, @"serviceWithDefaultShellEndpoint");
    if (openSvc) {
        Class optsCls = NSClassFromString(@"FBSOpenApplicationOptions");
        NSDictionary *payload = @{ @"__ActivateSuspended": @NO };
        id opts = CPSSafeInvoke1(optsCls, @"optionsWithDictionary:", payload);
        SEL openSel = NSSelectorFromString(@"openApplication:withOptions:completion:");
        if ([openSvc respondsToSelector:openSel]) {
            CPSLog("Cold-launching %{public}@ via FBSOpenApplicationService", self.bundleIdentifier);
            void (^launchCB)(id, NSError *) = ^(id processHandle, NSError *err) {
                if (err) {
                    CPSError("Failed launching %{public}@: %{public}@", self.bundleIdentifier, err);
                }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    id launchedScene = [self findExistingFBSceneForBundleID:self.bundleIdentifier];
                    if (!launchedScene && self.sceneHandle) {
                        launchedScene = CPSSafeInvoke(self.sceneHandle, @"sceneIfExists");
                    }
                    if (completion) completion(launchedScene);
                });
            };
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(openSvc, openSel, self.bundleIdentifier, opts, launchCB);
            return;
        }
    }

    CPSError("Unable to launch or locate FBScene for %{public}@", self.bundleIdentifier);
    if (completion) completion(nil);
}

#pragma mark - Scene Settings Mutation (iOS 15–26 compatible)

- (void)applySettingsToScene:(id)scene
                 logicalSize:(CGSize)logicalSize
                 orientation:(UIInterfaceOrientation)orientation
                  foreground:(BOOL)foreground {
    if (!scene) return;

    CGRect newFrame = CGRectMake(0, 0, MAX(logicalSize.width, 160.0), MAX(logicalSize.height, 160.0));

    void (^mutateSettings)(id settings) = ^(id settings) {
        if (!settings) return;
        CPSSafeInvokeVoidRect(settings, @"setFrame:", newFrame);
        CPSSafeInvokeVoidBool(settings, @"setForeground:", foreground);
        CPSSafeInvokeVoidBool(settings, @"setOccluded:", NO);
        CPSSafeInvokeVoidInt(settings, @"setInterfaceOrientation:", (NSInteger)orientation);

        // Zero out iPhone notch/home indicator safe area when presenting inside a CarPlay pane
        SEL safeAreaSel = NSSelectorFromString(@"setSafeAreaInsetsPortrait:");
        if ([settings respondsToSelector:safeAreaSel]) {
            ((void (*)(id, SEL, UIEdgeInsets))objc_msgSend)(settings, safeAreaSel, UIEdgeInsetsZero);
        }
    };

    // Modern FrontBoard (iOS 17–26): -[FBScene performUpdate:]
    SEL performUpdateSel = NSSelectorFromString(@"performUpdate:");
    if ([scene respondsToSelector:performUpdateSel]) {
        void (^updateBlock)(id, id) = ^(id mutableSettings, id transitionContext) {
            mutateSettings(mutableSettings);
        };
        ((void (*)(id, SEL, id))objc_msgSend)(scene, performUpdateSel, updateBlock);
        return;
    }

    // Legacy FrontBoard (iOS 15–16): -[FBScene updateSettingsWithBlock:]
    SEL updateBlockSel = NSSelectorFromString(@"updateSettingsWithBlock:");
    if ([scene respondsToSelector:updateBlockSel]) {
        void (^updateBlock)(id) = ^(id mutableSettings) {
            mutateSettings(mutableSettings);
        };
        ((void (*)(id, SEL, id))objc_msgSend)(scene, updateBlockSel, updateBlock);
        return;
    }

    // Fallback: mutableSettings + updateSettings:withTransitionContext:completion:
    id mutableSettings = CPSSafeInvoke(scene, @"mutableSettings");
    if (mutableSettings) {
        mutateSettings(mutableSettings);
        SEL updSel = NSSelectorFromString(@"updateSettings:withTransitionContext:completion:");
        if ([scene respondsToSelector:updSel]) {
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(scene, updSel, mutableSettings, nil, nil);
        }
    }
}

#pragma mark - Presentation Attachment

- (BOOL)attachToContainerView:(UIView *)containerView targetFrame:(CGRect)targetFrame {
    self.containerView = containerView;
    self.lastTargetFrame = targetFrame;

    __weak typeof(self) weakSelf = self;
    [self ensureApplicationLaunchedWithCompletion:^(id foundScene) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        if (!foundScene) {
            CPSError("No FBScene available for %{public}@ after launch attempt", strongSelf.bundleIdentifier);
            return;
        }

        strongSelf.scene = foundScene;

        // Save original scene frame for clean restoration later
        id currentSettings = CPSSafeInvoke(foundScene, @"settings");
        if (currentSettings && [currentSettings respondsToSelector:NSSelectorFromString(@"frame")]) {
            strongSelf.originalSceneFrame = ((CGRect (*)(id, SEL))objc_msgSend)(currentSettings, NSSelectorFromString(@"frame"));
            strongSelf.hasSavedOriginalFrame = !CGRectIsEmpty(strongSelf.originalSceneFrame);
        }

        // Acquire UIPresentationManager and create a dedicated presenter for this CarPlay pane
        id presMgr = CPSSafeInvoke(foundScene, @"uiPresentationManager");
        if (!presMgr) {
            CPSError("FBScene for %{public}@ has no uiPresentationManager", strongSelf.bundleIdentifier);
            return;
        }

        id presenter = CPSSafeInvoke1(presMgr, @"createPresenterWithIdentifier:", strongSelf.presenterIdentifier);
        if (!presenter) {
            CPSError("Failed creating UIScenePresenter for %{public}@", strongSelf.bundleIdentifier);
            return;
        }

        // Configure presenter appearance (clip to pane bounds, standard live content)
        SEL modSel = NSSelectorFromString(@"modifyPresentationContext:");
        if ([presenter respondsToSelector:modSel]) {
            void (^ctxBlock)(id) = ^(id mutableContext) {
                CPSSafeInvokeVoidInt(mutableContext, @"setAppearanceStyle:", 2);
                CPSSafeInvokeVoidBool(mutableContext, @"setClippingDisabled:", NO);
            };
            ((void (*)(id, SEL, id))objc_msgSend)(presenter, modSel, ctxBlock);
        }

        CPSSafeInvokeVoid(presenter, @"activate");
        UIView *presView = CPSSafeInvoke(presenter, @"presentationView");
        if (!presView) {
            CPSError("UIScenePresenter returned nil presentationView for %{public}@", strongSelf.bundleIdentifier);
            return;
        }

        strongSelf.scenePresenter = presenter;
        strongSelf.hostedView = presView;
        strongSelf.isActive = YES;

        presView.clipsToBounds = YES;
        presView.userInteractionEnabled = YES;
        [strongSelf.containerView addSubview:presView];

        [strongSelf updateLayoutForTargetFrame:strongSelf.lastTargetFrame
                                   orientation:strongSelf.orientation
                                     zoomScale:strongSelf.zoomScale
                                   scalingMode:strongSelf.scalingMode];

        CPSLog("Successfully hosted %{public}@ inside pane %{public}@", strongSelf.bundleIdentifier, strongSelf.presenterIdentifier);
        if ([strongSelf.delegate respondsToSelector:@selector(sceneHostDidBecomeReady:)]) {
            [strongSelf.delegate sceneHostDidBecomeReady:strongSelf];
        }
    }];

    return YES;
}

- (void)updateLayoutForTargetFrame:(CGRect)targetFrame
                       orientation:(UIInterfaceOrientation)orientation
                         zoomScale:(CGFloat)zoomScale
                       scalingMode:(CPSScalingMode)scalingMode {
    self.lastTargetFrame = targetFrame;
    self.orientation = orientation;
    self.zoomScale = MIN(MAX(zoomScale, 0.65), 1.50);
    self.scalingMode = scalingMode;

    if (!self.isActive || !self.hostedView || !self.scene) return;
    if (CGRectIsEmpty(targetFrame)) return;

    if (scalingMode == CPSScalingModeNativeResize) {
        // Resize scene's logical bounds inversely by zoomScale so UI stays crisp and readable
        CGSize logicalSize = CGSizeMake(targetFrame.size.width / self.zoomScale,
                                        targetFrame.size.height / self.zoomScale);
        [self applySettingsToScene:self.scene
                       logicalSize:logicalSize
                       orientation:orientation
                        foreground:YES];

        self.hostedView.transform = CGAffineTransformIdentity;
        self.hostedView.frame = CGRectMake(0, 0, logicalSize.width, logicalSize.height);
        self.hostedView.transform = CGAffineTransformMakeScale(self.zoomScale, self.zoomScale);
        self.hostedView.center = CGPointMake(targetFrame.size.width / 2.0, targetFrame.size.height / 2.0);
    } else {
        // Fallback: preserve phone screen dimensions and fit inside the pane with aspect scaling
        CGRect phoneBounds = [UIScreen mainScreen].bounds;
        CGSize logicalSize = UIInterfaceOrientationIsLandscape(orientation)
            ? CGSizeMake(MAX(phoneBounds.size.width, phoneBounds.size.height),
                         MIN(phoneBounds.size.width, phoneBounds.size.height))
            : CGSizeMake(MIN(phoneBounds.size.width, phoneBounds.size.height),
                         MAX(phoneBounds.size.width, phoneBounds.size.height));

        [self applySettingsToScene:self.scene
                       logicalSize:logicalSize
                       orientation:orientation
                        foreground:YES];

        CGFloat sx = targetFrame.size.width / logicalSize.width;
        CGFloat sy = targetFrame.size.height / logicalSize.height;
        CGFloat scale = MIN(sx, sy) * self.zoomScale;

        self.hostedView.transform = CGAffineTransformIdentity;
        self.hostedView.frame = CGRectMake(0, 0, logicalSize.width, logicalSize.height);
        self.hostedView.transform = CGAffineTransformMakeScale(scale, scale);
        self.hostedView.center = CGPointMake(targetFrame.size.width / 2.0, targetFrame.size.height / 2.0);
    }
}

- (void)setSceneFocused:(BOOL)focused {
    if (!self.scene) return;
    // Hint FrontBoard / UIKit scene activation state if supported
    SEL performUpdateSel = NSSelectorFromString(@"performUpdate:");
    if ([self.scene respondsToSelector:performUpdateSel]) {
        void (^updateBlock)(id, id) = ^(id mutableSettings, id transitionContext) {
            CPSSafeInvokeVoidBool(mutableSettings, @"setForeground:", YES);
            CPSSafeInvokeVoidBool(mutableSettings, @"setOccluded:", NO);
        };
        ((void (*)(id, SEL, id))objc_msgSend)(self.scene, performUpdateSel, updateBlock);
    }
}

- (void)invalidateAndRestoreToPhone:(BOOL)sendToBackgroundIfNotFrontmost {
    if (!self.isActive && !self.scenePresenter) return;

    CPSLog("Invalidating CPSSceneHost for %{public}@", self.bundleIdentifier);
    self.isActive = NO;

    [self.hostedView removeFromSuperview];
    self.hostedView = nil;

    if (self.scenePresenter) {
        CPSSafeInvokeVoid(self.scenePresenter, @"deactivate");
        CPSSafeInvokeVoid(self.scenePresenter, @"invalidate");
        self.scenePresenter = nil;
    }

    if (self.scene) {
        CGRect restoreFrame = self.hasSavedOriginalFrame
            ? self.originalSceneFrame
            : [UIScreen mainScreen].bounds;

        BOOL keepForeground = !sendToBackgroundIfNotFrontmost;
        if (sendToBackgroundIfNotFrontmost) {
            id frontmost = CPSSafeInvoke([UIApplication sharedApplication], @"_accessibilityFrontMostApplication");
            NSString *frontID = CPSSafeInvoke(frontmost, @"bundleIdentifier");
            if (frontID && [frontID isEqualToString:self.bundleIdentifier]) {
                keepForeground = YES;
            }
        }

        [self applySettingsToScene:self.scene
                       logicalSize:restoreFrame.size
                       orientation:UIInterfaceOrientationPortrait
                        foreground:keepForeground];
    }

    self.scene = nil;
    self.sceneHandle = nil;

    if ([self.delegate respondsToSelector:@selector(sceneHostDidInvalidate:)]) {
        [self.delegate sceneHostDidInvalidate:self];
    }
}

@end
