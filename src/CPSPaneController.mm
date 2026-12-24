#import "CPSPaneController.h"
#import "CPSPreferences.h"

static const CGFloat kCPSPaneHeaderHeight = 28.0;

@interface CPSPaneController ()
@property (nonatomic, assign, readwrite) CPSPaneSide side;
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, copy, readwrite) NSString *displayName;
@property (nonatomic, strong, readwrite) UIView *view;
@property (nonatomic, strong, readwrite) CPSSceneHost *sceneHost;

@property (nonatomic, strong) UIView *headerBar;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *switchButton;
@property (nonatomic, strong) UIButton *rotateButton;
@property (nonatomic, strong) UIButton *scaleModeButton;
@property (nonatomic, strong) UIButton *zoomOutButton;
@property (nonatomic, strong) UIButton *zoomInButton;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIView *contentContainer;
@property (nonatomic, strong) UILabel *statusLabel;
@end

@implementation CPSPaneController

- (instancetype)initWithSide:(CPSPaneSide)side {
    self = [super init];
    if (self) {
        _side = side;
        _orientation = UIInterfaceOrientationPortrait;
        _scalingMode = [CPSPreferences sharedInstance].preferNativeSceneResize
            ? CPSScalingModeNativeResize : CPSScalingModeAspectScale;
        _zoomScale = [CPSPreferences sharedInstance].defaultZoomScale;
        [self buildViewHierarchy];
    }
    return self;
}

- (UIButton *)makeHeaderButtonWithSystemImage:(NSString *)symbolName action:(SEL)action tint:(UIColor *)tint {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold];
    UIImage *img = [UIImage systemImageNamed:symbolName withConfiguration:cfg];
    [btn setImage:img forState:UIControlStateNormal];
    btn.tintColor = tint ?: [UIColor whiteColor];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)buildViewHierarchy {
    _view = [[UIView alloc] initWithFrame:CGRectZero];
    _view.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.96];
    _view.clipsToBounds = YES;
    _view.layer.cornerRadius = 10.0;
    _view.layer.borderWidth = 1.0;
    _view.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;

    // Header bar
    _headerBar = [[UIView alloc] initWithFrame:CGRectZero];
    _headerBar.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.92];
    [_view addSubview:_headerBar];

    _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
    _titleLabel.textColor = [UIColor whiteColor];
    _titleLabel.text = (_side == CPSPaneSideLeft) ? @"Pane Trái" : @"Pane Phải";
    [_headerBar addSubview:_titleLabel];

    _switchButton = [self makeHeaderButtonWithSystemImage:@"square.grid.2x2" action:@selector(handleSwitchApp) tint:[UIColor systemCyanColor]];
    _rotateButton = [self makeHeaderButtonWithSystemImage:@"rotate.right" action:@selector(handleRotate) tint:[UIColor whiteColor]];
    _scaleModeButton = [self makeHeaderButtonWithSystemImage:@"arrow.up.left.and.arrow.down.right" action:@selector(handleToggleScaleMode) tint:[UIColor whiteColor]];
    _zoomOutButton = [self makeHeaderButtonWithSystemImage:@"minus.magnifyingglass" action:@selector(handleZoomOut) tint:[UIColor whiteColor]];
    _zoomInButton = [self makeHeaderButtonWithSystemImage:@"plus.magnifyingglass" action:@selector(handleZoomIn) tint:[UIColor whiteColor]];
    _closeButton = [self makeHeaderButtonWithSystemImage:@"xmark.circle.fill" action:@selector(handleClose) tint:[UIColor systemRedColor]];

    [_headerBar addSubview:_switchButton];
    [_headerBar addSubview:_rotateButton];
    [_headerBar addSubview:_scaleModeButton];
    [_headerBar addSubview:_zoomOutButton];
    [_headerBar addSubview:_zoomInButton];
    [_headerBar addSubview:_closeButton];

    // Content container
    _contentContainer = [[UIView alloc] initWithFrame:CGRectZero];
    _contentContainer.backgroundColor = [UIColor blackColor];
    _contentContainer.clipsToBounds = YES;
    [_view addSubview:_contentContainer];

    _statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _statusLabel.textAlignment = NSTextAlignmentCenter;
    _statusLabel.numberOfLines = 0;
    _statusLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    _statusLabel.textColor = [UIColor colorWithWhite:0.75 alpha:1.0];
    _statusLabel.text = @"Chạm nút ô vuông để chọn ứng dụng";
    [_contentContainer addSubview:_statusLabel];

    // Focus tap recognizer (does not cancel touches sent to hosted scene)
    UITapGestureRecognizer *focusTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleFocusTap)];
    focusTap.cancelsTouchesInView = NO;
    [_contentContainer addGestureRecognizer:focusTap];
}

- (void)loadApplicationWithBundleID:(NSString *)bundleID displayName:(NSString *)displayName {
    if (!bundleID.length) return;

    if (self.sceneHost) {
        [self.sceneHost invalidateAndRestoreToPhone:YES];
        self.sceneHost = nil;
    }

    self.bundleIdentifier = bundleID;
    self.displayName = displayName.length ? displayName : bundleID;
    self.titleLabel.text = self.displayName;
    self.statusLabel.hidden = NO;
    self.statusLabel.text = [NSString stringWithFormat:@"Đang mở %@...", self.displayName];

    // Auto-select orientation based on pane aspect ratio
    CGRect contentBounds = self.contentContainer.bounds;
    if (!CGRectIsEmpty(contentBounds)) {
        self.orientation = (contentBounds.size.width > contentBounds.size.height * 1.15)
            ? UIInterfaceOrientationLandscapeRight
            : UIInterfaceOrientationPortrait;
    }

    NSString *presenterID = [NSString stringWithFormat:@"com.carplaysplit.pane.%ld.%@", (long)self.side, bundleID];
    self.sceneHost = [[CPSSceneHost alloc] initWithBundleIdentifier:bundleID presenterIdentifier:presenterID];
    self.sceneHost.delegate = self;
    self.sceneHost.orientation = self.orientation;
    self.sceneHost.scalingMode = self.scalingMode;
    self.sceneHost.zoomScale = self.zoomScale;

    [self.sceneHost attachToContainerView:self.contentContainer targetFrame:self.contentContainer.bounds];
}

- (void)updateFrame:(CGRect)frame {
    self.view.frame = frame;

    CGFloat w = frame.size.width;
    CGFloat h = frame.size.height;
    CGFloat headerH = self.headerHidden ? 0.0 : kCPSPaneHeaderHeight;

    self.headerBar.hidden = self.headerHidden;
    self.headerBar.frame = CGRectMake(0, 0, w, headerH);

    if (!self.headerHidden && w > 0) {
        CGFloat btnW = 26.0;
        CGFloat rightX = w - 4.0;

        self.closeButton.frame = CGRectMake(rightX - btnW, 0, btnW, headerH);
        rightX -= btnW;
        self.zoomInButton.frame = CGRectMake(rightX - btnW, 0, btnW, headerH);
        rightX -= btnW;
        self.zoomOutButton.frame = CGRectMake(rightX - btnW, 0, btnW, headerH);
        rightX -= btnW;
        self.scaleModeButton.frame = CGRectMake(rightX - btnW, 0, btnW, headerH);
        rightX -= btnW;
        self.rotateButton.frame = CGRectMake(rightX - btnW, 0, btnW, headerH);
        rightX -= btnW;
        self.switchButton.frame = CGRectMake(rightX - btnW, 0, btnW, headerH);
        rightX -= (btnW + 4.0);

        self.titleLabel.frame = CGRectMake(8.0, 0, MAX(0, rightX - 8.0), headerH);
    }

    self.contentContainer.frame = CGRectMake(0, headerH, w, MAX(0, h - headerH));
    self.statusLabel.frame = CGRectInset(self.contentContainer.bounds, 12.0, 12.0);

    if (self.sceneHost && self.sceneHost.isActive) {
        [self.sceneHost updateLayoutForTargetFrame:self.contentContainer.bounds
                                       orientation:self.orientation
                                         zoomScale:self.zoomScale
                                       scalingMode:self.scalingMode];
    }
}

#pragma mark - Actions

- (void)handleClose {
    if ([self.delegate respondsToSelector:@selector(paneControllerDidRequestClose:)]) {
        [self.delegate paneControllerDidRequestClose:self];
    }
}

- (void)handleSwitchApp {
    if ([self.delegate respondsToSelector:@selector(paneControllerDidRequestSwitchApp:)]) {
        [self.delegate paneControllerDidRequestSwitchApp:self];
    }
}

- (void)handleRotate {
    [self toggleOrientation];
}

- (void)handleToggleScaleMode {
    [self toggleScalingMode];
}

- (void)handleZoomOut {
    [self adjustZoomBy:-0.10];
}

- (void)handleZoomIn {
    [self adjustZoomBy:0.10];
}

- (void)handleFocusTap {
    [self.sceneHost setSceneFocused:YES];
    if ([self.delegate respondsToSelector:@selector(paneControllerDidReceiveFocus:)]) {
        [self.delegate paneControllerDidReceiveFocus:self];
    }
}

- (void)toggleOrientation {
    self.orientation = UIInterfaceOrientationIsLandscape(self.orientation)
        ? UIInterfaceOrientationPortrait
        : UIInterfaceOrientationLandscapeRight;
    [self.sceneHost updateLayoutForTargetFrame:self.contentContainer.bounds
                                   orientation:self.orientation
                                     zoomScale:self.zoomScale
                                   scalingMode:self.scalingMode];
}

- (void)toggleScalingMode {
    self.scalingMode = (self.scalingMode == CPSScalingModeNativeResize)
        ? CPSScalingModeAspectScale
        : CPSScalingModeNativeResize;
    self.scaleModeButton.tintColor = (self.scalingMode == CPSScalingModeNativeResize)
        ? [UIColor whiteColor]
        : [UIColor systemYellowColor];
    [self.sceneHost updateLayoutForTargetFrame:self.contentContainer.bounds
                                   orientation:self.orientation
                                     zoomScale:self.zoomScale
                                   scalingMode:self.scalingMode];
}

- (void)adjustZoomBy:(CGFloat)delta {
    self.zoomScale = MIN(MAX(self.zoomScale + delta, 0.65), 1.50);
    [self.sceneHost updateLayoutForTargetFrame:self.contentContainer.bounds
                                   orientation:self.orientation
                                     zoomScale:self.zoomScale
                                   scalingMode:self.scalingMode];
}

- (void)teardown {
    if (self.sceneHost) {
        [self.sceneHost invalidateAndRestoreToPhone:YES];
        self.sceneHost = nil;
    }
    self.bundleIdentifier = nil;
    self.displayName = nil;
    self.titleLabel.text = (self.side == CPSPaneSideLeft) ? @"Pane Trái" : @"Pane Phải";
    self.statusLabel.hidden = NO;
    self.statusLabel.text = @"Chạm nút ô vuông để chọn ứng dụng";
}

#pragma mark - CPSSceneHostDelegate

- (void)sceneHostDidBecomeReady:(CPSSceneHost *)host {
    self.statusLabel.hidden = YES;
}

- (void)sceneHostDidInvalidate:(CPSSceneHost *)host {
    self.statusLabel.hidden = NO;
    self.statusLabel.text = @"Ứng dụng đã đóng";
}

@end
