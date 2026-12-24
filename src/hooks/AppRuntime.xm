#import "../CPSCommon.h"
#import "../CPSPreferences.h"
#import <AVFoundation/AVFoundation.h>

/*
 * AppRuntime.xm — Hook siêu nhẹ trong User Apps (chỉ kích hoạt khi app đó đang chạy trên CarPlaySplit):
 *   1. Mở khóa supportedInterfaceOrientations để app khóa dọc vẫn xoay ngang được khi cần.
 *   2. Tùy chọn trộn âm thanh (AVAudioSessionCategoryOptionMixWithOthers) để 2 app chạy song song
 *      (ví dụ Maps dẫn đường + YouTube/Spotify) không tự tắt tiếng lẫn nhau.
 */

static BOOL gCPSThisAppHosted = NO;
static BOOL gCPSAudioMixEnabled = YES;

static void CPSRefreshAppRuntimeState(void) {
    NSString *myBundleID = [[NSBundle mainBundle] bundleIdentifier];
    if (!myBundleID.length) return;

    NSDictionary *state = [CPSPreferences readActiveState];
    NSArray *activeList = state[@"activeBundleIDs"];
    gCPSThisAppHosted = ([activeList isKindOfClass:[NSArray class]] && [activeList containsObject:myBundleID]);
    if (state[@"audioMixing"] != nil) {
        gCPSAudioMixEnabled = [state[@"audioMixing"] boolValue];
    }
}

static void CPSAppRuntimeDarwinCallback(CFNotificationCenterRef center,
                                        void *observer,
                                        CFStringRef name,
                                        const void *object,
                                        CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        CPSRefreshAppRuntimeState();
    });
}

%group USER_APP_HOOKS

%hook UIApplication

- (UIInterfaceOrientationMask)supportedInterfaceOrientationsForWindow:(UIWindow *)window {
    if (gCPSThisAppHosted) {
        return UIInterfaceOrientationMaskAllButUpsideDown;
    }
    return %orig;
}

%end

%hook AVAudioSession

- (BOOL)setCategory:(AVAudioSessionCategory)category
        withOptions:(AVAudioSessionCategoryOptions)options
              error:(NSError **)outError {
    if (gCPSThisAppHosted && gCPSAudioMixEnabled && [category isEqualToString:AVAudioSessionCategoryPlayback]) {
        options |= AVAudioSessionCategoryOptionMixWithOthers;
    }
    return %orig(category, options, outError);
}

- (BOOL)setCategory:(AVAudioSessionCategory)category
               mode:(AVAudioSessionMode)mode
            options:(AVAudioSessionCategoryOptions)options
              error:(NSError **)outError {
    if (gCPSThisAppHosted && gCPSAudioMixEnabled && [category isEqualToString:AVAudioSessionCategoryPlayback]) {
        options |= AVAudioSessionCategoryOptionMixWithOthers;
    }
    return %orig(category, mode, options, outError);
}

%end

%end // USER_APP_HOOKS

%ctor {
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    if (!bundlePath.length || !bundleID.length) return;

    // Only inject into non-Apple User apps
    if ([bundlePath containsString:@".app"] && ![bundleID hasPrefix:@"com.apple."]) {
        CPSRefreshAppRuntimeState();
        CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
        CFNotificationCenterAddObserver(darwin, NULL, CPSAppRuntimeDarwinCallback,
                                        CFSTR(kCPSDarwinHybridChanged), NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        %init(USER_APP_HOOKS);
    }
}
