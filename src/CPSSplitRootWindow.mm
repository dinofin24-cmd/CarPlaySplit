#import "CPSSplitRootWindow.h"
#import "CPSDisplayHelper.h"

static const CGFloat kCPSDividerWidth = 14.0;
static const CGFloat kCPSDefaultDockInset = 48.0;

// Custom UIWindow subclass used in debug mode (and pass-through container)
@interface CPSPassthroughWindow : UIWindow
@property (nonatomic, copy) BOOL (^shouldInterceptPointBlock)(CGPoint pt);
@end

@implementation CPSPassthroughWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.shouldInterceptPointBlock && !self.shouldInterceptPointBlock(point)) {
        return nil;
    }
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self) ? nil : hit;
}

@end

// Pass-through canvas added inside UIRootSceneWindow on CarPlay
@interface CPSPassthroughCanvasView : UIView
@property (nonatomic, copy) BOOL (^shouldInterceptPointBlock)(CGPoint pt);
@end

@implementation CPSPassthroughCanvasView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.shouldInterceptPointBlock && !self.shouldInterceptPointBlock(point)) {
        return nil;
    }
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self) ? nil : hit;
}

@end

@interface CPSSplitRootWindow ()
@property (nonatomic, strong, readwrite) UIWindow *nativeWindow;
@property (nonatomic, assign, readwrite) BOOL isDebugMainScreen;
@property (nonatomic, strong, readwrite) CPSPaneController *leftPane;
@property (nonatomic, strong, readwrite) CPSPaneController *rightPane;

@property (nonatomic, strong) CPSPassthroughCanvasView *canvasView;
@property (nonatomic, strong) UIView *dividerView;
@property (nonatomic, strong) UIView *dividerGrip;
@property (nonatomic, strong) UIButton *floatingPill;
@property (nonatomic, strong) CPSAppPickerView *appPickerView;
@property (nonatomic, assign) BOOL pickerVisible;
@end

@implementation CPSSplitRootWindow

- (instancetype)initWithDisplayConfiguration:(id)displayConfiguration
                           debugOnMainScreen:(BOOL)debugOnMainScreen {
    self = [super init];
    if (self) {
        _isDebugMainScreen = debugOnMainScreen;
        _layoutMode = CPSLayoutModeOff;
        _splitRatio = 0.50;
        _carPlayDockInset = debugOnMainScreen ? 0.0 : kCPSDefaultDockInset;

        [self createNativeWindowWithDisplayConfig:displayConfiguration];
        [self setupCanvasAndControls];
        [self relayoutAnimated:NO];
    }
    return self;
}

- (void)createNativeWindowWithDisplayConfig:(id)displayConfiguration {
    if (self.isDebugMainScreen) {
        CGRect debugFrame = [CPSDisplayHelper debugSimulatedCarPlayFrameOnMainScreen];
        CPSPassthroughWindow *win = [[CPSPassthroughWindow alloc] initWithFrame:debugFrame];
        win.windowLevel = UIWindowLevelStatusBar + 120.0;
        win.backgroundColor = [UIColor colorWithWhite:0.05 alpha:0.25];
        win.layer.cornerRadius = 14.0;
        win.layer.borderWidth = 1.5;
        win.layer.borderColor = [UIColor systemCyanColor].CGColor;
        win.clipsToBounds = YES;
        __weak typeof(self) weakSelf = self;
        win.shouldInterceptPointBlock = ^BOOL(CGPoint pt) {
            return [weakSelf shouldInterceptTouchAtPoint:pt];
        };
        self.nativeWindow = win;
        CPSLog("Created DEBUG CarPlay window on main screen: %{public}@", NSStringFromCGRect(debugFrame));
        return;
    }

    // Production CarPlay window: UIRootSceneWindow bound to CarPlay FBSDisplayConfiguration
    Class rootSceneWinCls = NSClassFromString(@"UIRootSceneWindow");
    if (rootSceneWinCls && displayConfiguration) {
        id allocWin = [rootSceneWinCls alloc];
        SEL initSel = NSSelectorFromString(@"initWithDisplayConfiguration:");
        if ([allocWin respondsToSelector:initSel]) {
            self.nativeWindow = ((UIWindow *(*)(id, SEL, id))objc_msgSend)(allocWin, initSel, displayConfiguration);
        }
    }

    if (!self.nativeWindow) {
        // Fallback: standard UIWindow attached to CarPlay UIScreen if available
        UIScreen *carScreen = [CPSDisplayHelper carPlayUIScreen];
        CGRect bounds = carScreen ? carScreen.bounds : [CPSDisplayHelper carPlayDisplayBounds];
        CPSPassthroughWindow *win = [[CPSPassthroughWindow alloc] initWithFrame:bounds];
        if (carScreen && [win respondsToSelector:@selector(setScreen:)]) {
            [win setScreen:carScreen];
        }
        self.nativeWindow = win;
    }

    self.nativeWindow.backgroundColor = [UIColor clearColor];
    self.nativeWindow.windowLevel = UIWindowLevelStatusBar + 50.0;
    CPSLog("Created CarPlay window %{public}@ bounds=%{public}@",
           NSStringFromClass([self.nativeWindow class]),
           NSStringFromCGRect(self.nativeWindow.bounds));
}

- (void)setupCanvasAndControls {
    _canvasView = [[CPSPassthroughCanvasView alloc] initWithFrame:self.nativeWindow.bounds];
    _canvasView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _canvasView.backgroundColor = [UIColor clearColor];
    __weak typeof(self) weakSelf = self;
    _canvasView.shouldInterceptPointBlock = ^BOOL(CGPoint pt) {
        return [weakSelf shouldInterceptTouchAtPoint:pt];
    };
    [self.nativeWindow addSubview:_canvasView];

    // Panes
    _leftPane = [[CPSPaneController alloc] initWithSide:CPSPaneSideLeft];
    _rightPane = [[CPSPaneController alloc] initWithSide:CPSPaneSideRight];
    [_canvasView addSubview:_leftPane.view];
    [_canvasView addSubview:_rightPane.view];

    // Draggable divider
    _dividerView = [[UIView alloc] initWithFrame:CGRectZero];
    _dividerView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.85];
    _dividerView.userInteractionEnabled = YES;

    _dividerGrip = [[UIView alloc] initWithFrame:CGRectMake(5.0, 0, 4.0, 44.0)];
    _dividerGrip.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.65];
    _dividerGrip.layer.cornerRadius = 2.0;
    [_dividerView addSubview:_dividerGrip];

    UIPanGestureRecognizer *divPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleDividerPan:)];
    [_dividerView addGestureRecognizer:divPan];

    UITapGestureRecognizer *divDoubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDividerDoubleTap:)];
    divDoubleTap.numberOfTapsRequired = 2;
    [_dividerView addGestureRecognizer:divDoubleTap];
    [_canvasView addSubview:_dividerView];

    // App picker overlay (hidden by default)
    _appPickerView = [[CPSAppPickerView alloc] initWithFrame:CGRectZero];
    _appPickerView.delegate = self;
    _appPickerView.hidden = YES;
    _appPickerView.alpha = 0.0;
    [_canvasView addSubview:_appPickerView];

    // Floating trigger pill (always accessible to enter/edit split mode)
    _floatingPill = [UIButton buttonWithType:UIButtonTypeSystem];
    _floatingPill.backgroundColor = [UIColor colorWithRed:0.08 green:0.12 blue:0.18 alpha:0.88];
    _floatingPill.layer.cornerRadius = 16.0;
    _floatingPill.layer.borderWidth = 1.0;
    _floatingPill.layer.borderColor = [UIColor colorWithRed:0.25 green:0.78 blue:1.0 alpha:0.7].CGColor;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightBold];
    [_floatingPill setImage:[UIImage systemImageNamed:@"rectangle.split.2x1.fill" withConfiguration:cfg] forState:UIControlStateNormal];
    _floatingPill.tintColor = [UIColor whiteColor];
    [_floatingPill addTarget:self action:@selector(handleFloatingPillTap) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pillPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePillPan:)];
    [_floatingPill addGestureRecognizer:pillPan];

    CGRect b = _canvasView.bounds;
    _floatingPill.frame = CGRectMake(MAX(8.0, b.size.width - 46.0), 10.0, 38.0, 32.0);
    [_canvasView addSubview:_floatingPill];
}

#pragma mark - Pass-through Touch Logic

- (BOOL)shouldInterceptTouchAtPoint:(CGPoint)point {
    if (self.pickerVisible) {
        return YES;
    }
    if (CGRectContainsPoint(CGRectInset(self.floatingPill.frame, -6.0, -6.0), point)) {
        return YES;
    }

    switch (self.layoutMode) {
        case CPSLayoutModeOff:
            // Only the floating pill is interactive; everything else passes straight to CarPlayApp
            return NO;
        case CPSLayoutModeHybridLeftNative:
            // Left region passes through to native CarPlayApp; divider & right pane capture touches
            if (CGRectContainsPoint(self.dividerView.frame, point)) return YES;
            if (CGRectContainsPoint(self.rightPane.view.frame, point)) return YES;
            return NO;
        case CPSLayoutModeSingle:
            return CGRectContainsPoint(self.leftPane.view.frame, point);
        case CPSLayoutModeDualSplit:
            return CGRectContainsPoint(self.leftPane.view.frame, point) ||
                   CGRectContainsPoint(self.dividerView.frame, point) ||
                   CGRectContainsPoint(self.rightPane.view.frame, point);
    }
    return NO;
}

#pragma mark - Layout

- (CGRect)usableContentRect {
    CGRect b = self.canvasView.bounds;
    CGFloat dock = self.carPlayDockInset;
    return CGRectMake(dock, 0.0, MAX(0.0, b.size.width - dock), b.size.height);
}

- (CGRect)hybridNativeLeftRegionRect {
    CGRect usable = [self usableContentRect];
    CGFloat leftW = floor(usable.size.width * self.splitRatio) - (kCPSDividerWidth / 2.0);
    return CGRectMake(usable.origin.x, usable.origin.y, MAX(0.0, leftW), usable.size.height);
}

- (void)relayoutAnimated:(BOOL)animated {
    void (^applyLayout)(void) = ^{
        CGRect usable = [self usableContentRect];
        CGFloat w = usable.size.width;
        CGFloat h = usable.size.height;
        CGFloat x0 = usable.origin.x;

        if (self.layoutMode == CPSLayoutModeOff) {
            self.leftPane.view.hidden = YES;
            self.rightPane.view.hidden = YES;
            self.dividerView.hidden = YES;
        } else if (self.layoutMode == CPSLayoutModeSingle) {
            self.leftPane.view.hidden = NO;
            self.rightPane.view.hidden = YES;
            self.dividerView.hidden = YES;
            [self.leftPane updateFrame:CGRectInset(usable, 3.0, 3.0)];
        } else if (self.layoutMode == CPSLayoutModeHybridLeftNative) {
            self.leftPane.view.hidden = YES;
            self.rightPane.view.hidden = NO;
            self.dividerView.hidden = NO;

            CGFloat splitX = x0 + floor(w * self.splitRatio);
            CGRect divFrame = CGRectMake(splitX - kCPSDividerWidth / 2.0, 0.0, kCPSDividerWidth, h);
            self.dividerView.frame = divFrame;
            self.dividerGrip.center = CGPointMake(divFrame.size.width / 2.0, divFrame.size.height / 2.0);

            CGFloat rightX = CGRectGetMaxX(divFrame);
            CGRect rightRect = CGRectMake(rightX, 0.0, MAX(0.0, (x0 + w) - rightX), h);
            [self.rightPane updateFrame:CGRectInset(rightRect, 3.0, 3.0)];
        } else {
            // CPSLayoutModeDualSplit
            self.leftPane.view.hidden = NO;
            self.rightPane.view.hidden = NO;
            self.dividerView.hidden = NO;

            CGFloat splitX = x0 + floor(w * self.splitRatio);
            CGRect divFrame = CGRectMake(splitX - kCPSDividerWidth / 2.0, 0.0, kCPSDividerWidth, h);
            self.dividerView.frame = divFrame;
            self.dividerGrip.center = CGPointMake(divFrame.size.width / 2.0, divFrame.size.height / 2.0);

            CGRect leftRect = CGRectMake(x0, 0.0, MAX(0.0, divFrame.origin.x - x0), h);
            CGFloat rightX = CGRectGetMaxX(divFrame);
            CGRect rightRect = CGRectMake(rightX, 0.0, MAX(0.0, (x0 + w) - rightX), h);

            [self.leftPane updateFrame:CGRectInset(leftRect, 3.0, 3.0)];
            [self.rightPane updateFrame:CGRectInset(rightRect, 3.0, 3.0)];
        }

        // Picker overlay frame
        self.appPickerView.frame = CGRectInset(usable, 24.0, 20.0);

        // Keep floating pill inside bounds
        CGRect pillFrame = self.floatingPill.frame;
        pillFrame.origin.x = MIN(MAX(pillFrame.origin.x, 4.0), MAX(4.0, self.canvasView.bounds.size.width - pillFrame.size.width - 4.0));
        pillFrame.origin.y = MIN(MAX(pillFrame.origin.y, 4.0), MAX(4.0, self.canvasView.bounds.size.height - pillFrame.size.height - 4.0));
        self.floatingPill.frame = pillFrame;
    };

    if (animated) {
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:applyLayout completion:nil];
    } else {
        applyLayout();
    }
}

#pragma mark - Visibility & Picker

- (void)show {
    self.nativeWindow.hidden = NO;
    self.nativeWindow.alpha = 1.0;
    [self relayoutAnimated:NO];
}

- (void)hideAndDestroy {
    [self.leftPane teardown];
    [self.rightPane teardown];
    self.nativeWindow.hidden = YES;
    self.nativeWindow = nil;
}

- (void)presentAppPickerForTarget:(CPSPickerTarget)target {
    self.appPickerView.selectedTarget = target;
    [self.appPickerView reloadInstalledApps];
    self.pickerVisible = YES;
    self.appPickerView.hidden = NO;
    [self.canvasView bringSubviewToFront:self.appPickerView];
    [self.canvasView bringSubviewToFront:self.floatingPill];
    [UIView animateWithDuration:0.2 animations:^{
        self.appPickerView.alpha = 1.0;
    }];
}

- (void)dismissAppPicker {
    self.pickerVisible = NO;
    [UIView animateWithDuration:0.18 animations:^{
        self.appPickerView.alpha = 0.0;
    } completion:^(BOOL finished) {
        if (!self.pickerVisible) {
            self.appPickerView.hidden = YES;
        }
    }];
}

#pragma mark - Gestures

- (void)handleFloatingPillTap {
    if (self.pickerVisible) {
        [self dismissAppPicker];
    } else {
        CPSPickerTarget defaultTarget = (self.layoutMode == CPSLayoutModeOff)
            ? CPSPickerTargetHybridRight
            : CPSPickerTargetRight;
        [self presentAppPickerForTarget:defaultTarget];
    }
}

- (void)handlePillPan:(UIPanGestureRecognizer *)pan {
    CGPoint delta = [pan translationInView:self.canvasView];
    CGPoint center = self.floatingPill.center;
    center.x += delta.x;
    center.y += delta.y;
    center.x = MIN(MAX(center.x, 22.0), self.canvasView.bounds.size.width - 22.0);
    center.y = MIN(MAX(center.y, 20.0), self.canvasView.bounds.size.height - 20.0);
    self.floatingPill.center = center;
    [pan setTranslation:CGPointZero inView:self.canvasView];
}

- (void)handleDividerPan:(UIPanGestureRecognizer *)pan {
    CGRect usable = [self usableContentRect];
    if (usable.size.width <= 1.0) return;

    CGPoint loc = [pan locationInView:self.canvasView];
    CGFloat rawRatio = (loc.x - usable.origin.x) / usable.size.width;
    rawRatio = MIN(MAX(rawRatio, 0.30), 0.70);

    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        // Snap gently to clean driving presets: 35%, 50%, 60%, 70%
        CGFloat snaps[] = {0.35, 0.50, 0.60, 0.70};
        CGFloat closest = rawRatio;
        CGFloat bestDist = 0.06;
        for (int i = 0; i < 4; i++) {
            CGFloat d = fabs(rawRatio - snaps[i]);
            if (d < bestDist) {
                bestDist = d;
                closest = snaps[i];
            }
        }
        self.splitRatio = closest;
        [self relayoutAnimated:YES];
        if ([self.delegate respondsToSelector:@selector(splitRootWindow:didChangeSplitRatio:)]) {
            [self.delegate splitRootWindow:self didChangeSplitRatio:self.splitRatio];
        }
    } else {
        self.splitRatio = rawRatio;
        [self relayoutAnimated:NO];
    }
}

- (void)handleDividerDoubleTap:(UITapGestureRecognizer *)tap {
    if ([self.delegate respondsToSelector:@selector(splitRootWindowDidRequestSwapPanes:)]) {
        [self.delegate splitRootWindowDidRequestSwapPanes:self];
    }
}

#pragma mark - CPSAppPickerViewDelegate

- (void)appPicker:(CPSAppPickerView *)picker
didSelectBundleID:(NSString *)bundleID
      displayName:(NSString *)displayName
           target:(CPSPickerTarget)target {
    [self dismissAppPicker];
    if ([self.delegate respondsToSelector:@selector(splitRootWindow:didSelectBundleID:displayName:target:)]) {
        [self.delegate splitRootWindow:self
                     didSelectBundleID:bundleID
                           displayName:displayName
                                target:target];
    }
}

- (void)appPickerDidRequestExitSplit:(CPSAppPickerView *)picker {
    [self dismissAppPicker];
    if ([self.delegate respondsToSelector:@selector(splitRootWindowDidRequestExitSplit:)]) {
        [self.delegate splitRootWindowDidRequestExitSplit:self];
    }
}

- (void)appPickerDidRequestClose:(CPSAppPickerView *)picker {
    [self dismissAppPicker];
}

@end
