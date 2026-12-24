#pragma once

#import "CPSCommon.h"

@class CPSSceneHost;

@protocol CPSSceneHostDelegate <NSObject>
@optional
- (void)sceneHostDidBecomeReady:(CPSSceneHost *)host;
- (void)sceneHostDidInvalidate:(CPSSceneHost *)host;
@end

/**
 * CPSSceneHost abstracts launching & presenting a single iOS application's FBScene
 * inside a target UIView container on CarPlay (or debug main screen).
 *
 * Supports two rendering strategies:
 *   1. NativeResize (default): updates FBSMutableSceneSettings.frame to match pane logical size
 *      and attaches UIScenePresenter.presentationView.
 *   2. AspectScale (fallback): preserves app's phone frame and applies CGAffineTransform scaling.
 */
@interface CPSSceneHost : NSObject

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *presenterIdentifier;
@property (nonatomic, weak) id<CPSSceneHostDelegate> delegate;

@property (nonatomic, strong, readonly) UIView *hostedView;
@property (nonatomic, strong, readonly) id scene;           // FBScene *
@property (nonatomic, strong, readonly) id sceneHandle;     // SBDeviceApplicationSceneHandle *
@property (nonatomic, strong, readonly) id scenePresenter;  // id<UIScenePresenter>

@property (nonatomic, assign) CPSScalingMode scalingMode;
@property (nonatomic, assign) UIInterfaceOrientation orientation;
@property (nonatomic, assign) CGFloat zoomScale;            // 0.65 .. 1.50
@property (nonatomic, assign, readonly) BOOL isActive;

- (instancetype)initWithBundleIdentifier:(NSString *)bundleID
                     presenterIdentifier:(NSString *)presenterID;

- (BOOL)attachToContainerView:(UIView *)containerView
                  targetFrame:(CGRect)targetFrame;

- (void)updateLayoutForTargetFrame:(CGRect)targetFrame
                       orientation:(UIInterfaceOrientation)orientation
                         zoomScale:(CGFloat)zoomScale
                       scalingMode:(CPSScalingMode)scalingMode;

- (void)setSceneFocused:(BOOL)focused;
- (void)invalidateAndRestoreToPhone:(BOOL)sendToBackgroundIfNotFrontmost;

@end
