#pragma once

#import "CPSCommon.h"
#import "CPSSceneHost.h"

@class CPSPaneController;

@protocol CPSPaneControllerDelegate <NSObject>
- (void)paneControllerDidRequestClose:(CPSPaneController *)pane;
- (void)paneControllerDidRequestSwitchApp:(CPSPaneController *)pane;
- (void)paneControllerDidReceiveFocus:(CPSPaneController *)pane;
@end

@interface CPSPaneController : NSObject <CPSSceneHostDelegate>

@property (nonatomic, assign, readonly) CPSPaneSide side;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *displayName;
@property (nonatomic, weak) id<CPSPaneControllerDelegate> delegate;

@property (nonatomic, strong, readonly) UIView *view;
@property (nonatomic, strong, readonly) CPSSceneHost *sceneHost;

@property (nonatomic, assign) UIInterfaceOrientation orientation;
@property (nonatomic, assign) CPSScalingMode scalingMode;
@property (nonatomic, assign) CGFloat zoomScale;
@property (nonatomic, assign) BOOL headerHidden;

- (instancetype)initWithSide:(CPSPaneSide)side;
- (void)loadApplicationWithBundleID:(NSString *)bundleID displayName:(NSString *)displayName;
- (void)updateFrame:(CGRect)frame;
- (void)toggleOrientation;
- (void)toggleScalingMode;
- (void)adjustZoomBy:(CGFloat)delta;
- (void)teardown;

@end
