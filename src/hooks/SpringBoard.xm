#import "../CPSCommon.h"
#import "../CPSSplitManager.h"
#import <dlfcn.h>
#import <substrate.h>

int (*orig_BKSDisplayServicesSetScreenBlanked)(int) = NULL;

static NSString *CPSBundleIDForFBScene(id scene) {
    if (!scene) return nil;
    id client = CPSSafeInvoke(scene, @"client");
    id process = CPSSafeInvoke(client, @"process");
    NSString *bundleID = CPSSafeInvoke(process, @"bundleIdentifier");
    return bundleID;
}

static int hook_BKSDisplayServicesSetScreenBlanked(int blanked) {
    if (blanked == 1 && [[CPSSplitManager sharedInstance] hasAnyHostedApp]) {
        CPSLog("Intercepted screen blank while CarPlaySplit has active panes — keeping render pipeline alive");
        orig_BKSDisplayServicesSetScreenBlanked(1);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if ([[CPSSplitManager sharedInstance] hasAnyHostedApp] && orig_BKSDisplayServicesSetScreenBlanked) {
                orig_BKSDisplayServicesSetScreenBlanked(0);
            }
        });
        return 0;
    }
    return orig_BKSDisplayServicesSetScreenBlanked(blanked);
}

%group SPRINGBOARD_HOOKS

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    CPSLog("SpringBoard finished launching — initializing CPSSplitManager");
    [[CPSSplitManager sharedInstance] startObservingSystemEvents];
}

%end

// Keep ALL active CarPlaySplit apps awake when the iPhone 11 screen locks
%hook SBSuspendedUnderLockManager

- (BOOL)_shouldBeBackgroundUnderLockForScene:(id)scene withSettings:(id)settings {
    BOOL shouldBackground = %orig;
    if (shouldBackground) {
        NSString *bundleID = CPSBundleIDForFBScene(scene);
        if ([[CPSSplitManager sharedInstance] isBundleIDHostedOnCarPlay:bundleID]) {
            return NO;
        }
    }
    return shouldBackground;
}

%end

// Prevent SpringBoard from suspending CarPlay-hosted apps when switching apps on the iPhone
%hook FBScene

- (void)updateSettings:(id)settings withTransitionContext:(id)context completion:(id)completion {
    NSString *bundleID = CPSBundleIDForFBScene(self);
    if ([[CPSSplitManager sharedInstance] isBundleIDHostedOnCarPlay:bundleID]) {
        BOOL isForeground = CPSSafeInvokeBool(settings, @"isForeground", YES);
        if (!isForeground) {
            return;
        }
    }
    %orig;
}

%end

// Show a clean placeholder on the iPhone main screen if the user opens an app currently hosted on CarPlay
%hook SBDeviceApplicationSceneView

- (void)layoutSubviews {
    %orig;
    id sceneHandle = CPSSafeInvoke(self, @"sceneHandle");
    id app = CPSSafeInvoke(sceneHandle, @"application");
    NSString *bundleID = CPSSafeInvoke(app, @"bundleIdentifier");

    static const NSInteger kCPSPlaceholderTag = 0xCA7517;
    UIView *existingOverlay = [(UIView *)self viewWithTag:kCPSPlaceholderTag];

    if ([[CPSSplitManager sharedInstance] isBundleIDHostedOnCarPlay:bundleID]) {
        if (!existingOverlay) {
            UIView *overlay = [[UIView alloc] initWithFrame:[(UIView *)self bounds]];
            overlay.tag = kCPSPlaceholderTag;
            overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            overlay.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.92];

            UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(24, 0, overlay.bounds.size.width - 48, 80)];
            label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
            label.center = CGPointMake(overlay.bounds.size.width / 2.0, overlay.bounds.size.height / 2.0 - 24.0);
            label.textAlignment = NSTextAlignmentCenter;
            label.numberOfLines = 2;
            label.textColor = [UIColor whiteColor];
            label.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightSemibold];
            label.text = @"Đang hiển thị trên CarPlaySplit";
            [overlay addSubview:label];

            UIButton *returnBtn = [UIButton buttonWithType:UIButtonTypeSystem];
            returnBtn.frame = CGRectMake((overlay.bounds.size.width - 190.0) / 2.0,
                                         CGRectGetMaxY(label.frame) + 12.0, 190.0, 42.0);
            returnBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                                         UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
            returnBtn.backgroundColor = [UIColor systemBlueColor];
            returnBtn.layer.cornerRadius = 10.0;
            [returnBtn setTitle:@"Đưa về màn hình iPhone" forState:UIControlStateNormal];
            [returnBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
            returnBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
            returnBtn.accessibilityIdentifier = bundleID;
            [returnBtn addTarget:self action:@selector(cps_returnAppToPhone:) forControlEvents:UIControlEventTouchUpInside];
            [overlay addSubview:returnBtn];

            [(UIView *)self addSubview:overlay];
        } else {
            existingOverlay.frame = [(UIView *)self bounds];
            [(UIView *)self bringSubviewToFront:existingOverlay];
        }
    } else if (existingOverlay) {
        [existingOverlay removeFromSuperview];
    }
}

%new
- (void)cps_returnAppToPhone:(UIButton *)sender {
    NSString *bundleID = sender.accessibilityIdentifier;
    if (bundleID.length) {
        [[CPSSplitManager sharedInstance] releaseBundleIDBackToPhone:bundleID];
        [(UIView *)self setNeedsLayout];
    }
}

%end

%end // SPRINGBOARD_HOOKS

%ctor {
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    if (![bundleID isEqualToString:@"com.apple.springboard"]) {
        return;
    }

    %init(SPRINGBOARD_HOOKS);

    // Safe dlsym check before hooking C function (prevents crash if symbol changed on iOS 26.0.1)
    void *sym = dlsym(RTLD_DEFAULT, "BKSDisplayServicesSetScreenBlanked");
    if (sym) {
        MSHookFunction(sym, (void *)hook_BKSDisplayServicesSetScreenBlanked, (void **)&orig_BKSDisplayServicesSetScreenBlanked);
        CPSLog("Hooked BKSDisplayServicesSetScreenBlanked at %p", sym);
    } else {
        CPSLog("BKSDisplayServicesSetScreenBlanked symbol not found on this iOS build — skipping hook safely");
    }
}
