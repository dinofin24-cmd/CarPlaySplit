#pragma once

#import "CPSCommon.h"
#import "CPSPaneController.h"
#import "CPSAppPickerView.h"

@class CPSSplitRootWindow;

@protocol CPSSplitRootWindowDelegate <NSObject>
- (void)splitRootWindow:(CPSSplitRootWindow *)window didChangeSplitRatio:(CGFloat)ratio;
- (void)splitRootWindowDidRequestSwapPanes:(CPSSplitRootWindow *)window;
- (void)splitRootWindow:(CPSSplitRootWindow *)window
      didSelectBundleID:(NSString *)bundleID
            displayName:(NSString *)displayName
                 target:(CPSPickerTarget)target;
- (void)splitRootWindowDidRequestExitSplit:(CPSSplitRootWindow *)window;
@end

/**
 * CPSSplitRootWindow manages the CarPlay overlay UIWindow (or debug UIWindow on main screen).
 * It owns the Left & Right pane containers, draggable split divider, floating launcher pill,
 * and pass-through hit-testing so native CarPlay stays interactive in Off & Hybrid modes.
 */
@interface CPSSplitRootWindow : NSObject <CPSAppPickerViewDelegate>

@property (nonatomic, weak) id<CPSSplitRootWindowDelegate> delegate;
@property (nonatomic, strong, readonly) UIWindow *nativeWindow;
@property (nonatomic, assign, readonly) BOOL isDebugMainScreen;

@property (nonatomic, assign) CPSLayoutMode layoutMode;
@property (nonatomic, assign) CGFloat splitRatio;       // 0.30 .. 0.70
@property (nonatomic, assign) CGFloat carPlayDockInset; // leave space for CarPlay dock (e.g. 48pt)

@property (nonatomic, strong, readonly) CPSPaneController *leftPane;
@property (nonatomic, strong, readonly) CPSPaneController *rightPane;

- (instancetype)initWithDisplayConfiguration:(id)displayConfiguration
                           debugOnMainScreen:(BOOL)debugOnMainScreen;

- (void)show;
- (void)hideAndDestroy;
- (void)relayoutAnimated:(BOOL)animated;
- (void)presentAppPickerForTarget:(CPSPickerTarget)target;
- (void)dismissAppPicker;
- (CGRect)hybridNativeLeftRegionRect;

@end
