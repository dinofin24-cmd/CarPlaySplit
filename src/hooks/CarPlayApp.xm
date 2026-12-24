#import "../CPSCommon.h"
#import "../CPSPreferences.h"

/*
 * CarPlayApp.xm — Hook nhẹ & an toàn cho com.apple.CarPlayApp (DashBoard.framework trên iOS 16–26).
 *
 * Mục tiêu duy nhất ở giai đoạn MVP:
 * Khi SpringBoard bật chế độ Hybrid (Native CarPlay bên Trái + Phone App bên Phải),
 * thu hẹp additionalSafeAreaInsets.right của DBDashboardRootViewController để app CarPlay gốc
 * (Google Maps / Apple Maps) tự dồn UI gọn vào nửa trái màn hình thay vì bị nửa phải che mất.
 *
 * Lưu ý: Dùng dynamic class check trước khi %init để KHÔNG BAO GIỜ crash nếu iOS 26.0.1 đổi tên class.
 * Hãy chạy tools/probe_tweak (CarPlayProbe.deb) trên iPhone 11 để xác nhận tên class chính xác!
 */

static BOOL gCPSHybridActive = NO;
static CGFloat gCPSHybridRatio = 0.50;
static __weak UIViewController *gCPSDashboardRootVC = nil;

static void CPSApplyHybridInsetsIfPossible(void) {
    UIViewController *vc = gCPSDashboardRootVC;
    if (!vc || !vc.isViewLoaded) return;

    CGRect bounds = vc.view.bounds;
    if (CGRectIsEmpty(bounds)) return;

    if (gCPSHybridActive) {
        CGFloat rightInset = floor(bounds.size.width * (1.0 - gCPSHybridRatio));
        vc.additionalSafeAreaInsets = UIEdgeInsetsMake(0, 0, 0, rightInset);
        CPSLog("CarPlayApp applied Hybrid right safeAreaInset=%.1f", rightInset);
    } else {
        vc.additionalSafeAreaInsets = UIEdgeInsetsZero;
    }
    [vc.view setNeedsLayout];
}

static void CPSHybridStateNotificationCallback(CFNotificationCenterRef center,
                                               void *observer,
                                               CFStringRef name,
                                               const void *object,
                                               CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDictionary *state = [CPSPreferences readActiveState];
        gCPSHybridActive = [state[@"hybridActive"] boolValue];
        NSNumber *ratioNum = state[@"splitRatio"];
        if (ratioNum) {
            gCPSHybridRatio = MIN(MAX([ratioNum doubleValue], 0.30), 0.70);
        }
        CPSApplyHybridInsetsIfPossible();
    });
}

%group CARPLAY_DASHBOARD_HOOKS

%hook DBDashboardRootViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    gCPSDashboardRootVC = (UIViewController *)self;
    CPSApplyHybridInsetsIfPossible();
}

- (void)viewDidLayoutSubviews {
    %orig;
    gCPSDashboardRootVC = (UIViewController *)self;
}

%end

%end // CARPLAY_DASHBOARD_HOOKS

%ctor {
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    if (![bundleID isEqualToString:@"com.apple.CarPlayApp"]) {
        return;
    }

    CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(darwin, NULL, CPSHybridStateNotificationCallback,
                                    CFSTR(kCPSDarwinHybridChanged), NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);

    if (NSClassFromString(@"DBDashboardRootViewController") != nil) {
        %init(CARPLAY_DASHBOARD_HOOKS);
        CPSLog("CarPlayApp hooked DBDashboardRootViewController for Hybrid Split insets");
    } else {
        CPSLog("DBDashboardRootViewController not found in CarPlayApp — Hybrid pass-through still works without inset shrink");
    }
}
