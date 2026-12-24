#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>
#import <rootless.h>

// ============================================================================
// Logging (os_log — xem qua: log stream --predicate 'subsystem == "com.carplaysplit"')
// ============================================================================

static inline os_log_t CPSLogger(void) {
    static os_log_t logger = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        logger = os_log_create("com.carplaysplit", "core");
    });
    return logger;
}

#define CPSLog(fmt, ...) os_log(CPSLogger(), "[CarPlaySplit] " fmt, ##__VA_ARGS__)
#define CPSError(fmt, ...) os_log_error(CPSLogger(), "[CarPlaySplit][ERR] " fmt, ##__VA_ARGS__)

// ============================================================================
// Rootless-safe Paths & Darwin Notifications
// ============================================================================

#define kCPSPreferencesPath        ROOT_PATH_NS(@"/var/mobile/Library/Preferences/com.carplaysplit.preferences.plist")
#define kCPSActiveStatePath        ROOT_PATH_NS(@"/tmp/carplaysplit_active_state.plist")

#define kCPSDarwinPrefsChanged     "com.carplaysplit.prefs.changed"
#define kCPSDarwinHybridChanged    "com.carplaysplit.hybrid.changed"
#define kCPSDarwinDebugToggle      "com.carplaysplit.debug.toggle"

// ============================================================================
// Core Enums
// ============================================================================

typedef NS_ENUM(NSInteger, CPSLayoutMode) {
    CPSLayoutModeOff = 0,              // Chỉ hiện nút nổi, pass-through toàn bộ xuống CarPlay gốc
    CPSLayoutModeSingle = 1,           // 1 Phone App toàn vùng CarPlay
    CPSLayoutModeDualSplit = 2,        // Chia đôi: Phone App Trái + Phone App Phải
    CPSLayoutModeHybridLeftNative = 3  // Hybrid: CarPlay gốc Trái (pass-through) + Phone App Phải
};

typedef NS_ENUM(NSInteger, CPSPaneSide) {
    CPSPaneSideLeft = 0,
    CPSPaneSideRight = 1
};

typedef NS_ENUM(NSInteger, CPSScalingMode) {
    CPSScalingModeNativeResize = 0,    // Cập nhật FBSMutableSceneSettings.frame (ưu tiên, chữ nét)
    CPSScalingModeAspectScale = 1      // Fallback CGAffineTransform scale cho app khóa layout
};

// ============================================================================
// Safe Dynamic ObjC Invocation Helpers (tránh crash SafeMode khi iOS 26 đổi API)
// ============================================================================

static inline id CPSSafeInvoke(id target, NSString *selName) {
    if (!target || !selName) return nil;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, sel);
}

static inline id CPSSafeInvoke1(id target, NSString *selName, id arg1) {
    if (!target || !selName) return nil;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)(target, sel, arg1);
}

static inline id CPSSafeInvoke2(id target, NSString *selName, id arg1, id arg2) {
    if (!target || !selName) return nil;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL, id, id))objc_msgSend)(target, sel, arg1, arg2);
}

static inline id CPSSafeInvoke3(id target, NSString *selName, id arg1, id arg2, id arg3) {
    if (!target || !selName) return nil;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL, id, id, id))objc_msgSend)(target, sel, arg1, arg2, arg3);
}

static inline BOOL CPSSafeInvokeBool(id target, NSString *selName, BOOL fallback) {
    if (!target || !selName) return fallback;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return fallback;
    return ((BOOL (*)(id, SEL))objc_msgSend)(target, sel);
}

static inline void CPSSafeInvokeVoid(id target, NSString *selName) {
    if (!target || !selName) return;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL))objc_msgSend)(target, sel);
}

static inline void CPSSafeInvokeVoid1(id target, NSString *selName, id arg1) {
    if (!target || !selName) return;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL, id))objc_msgSend)(target, sel, arg1);
}

static inline void CPSSafeInvokeVoidBool(id target, NSString *selName, BOOL val) {
    if (!target || !selName) return;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(target, sel, val);
}

static inline void CPSSafeInvokeVoidInt(id target, NSString *selName, NSInteger val) {
    if (!target || !selName) return;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL, NSInteger))objc_msgSend)(target, sel, val);
}

static inline void CPSSafeInvokeVoidRect(id target, NSString *selName, CGRect rect) {
    if (!target || !selName) return;
    SEL sel = NSSelectorFromString(selName);
    if (![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL, CGRect))objc_msgSend)(target, sel, rect);
}

static inline void CPSPostDarwinNotification(const char *name) {
    CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
    if (!center || !name) return;
    CFStringRef cfName = CFStringCreateWithCString(kCFAllocatorDefault, name, kCFStringEncodingUTF8);
    if (cfName) {
        CFNotificationCenterPostNotification(center, cfName, NULL, NULL, true);
        CFRelease(cfName);
    }
}

extern int (*orig_BKSDisplayServicesSetScreenBlanked)(int);
