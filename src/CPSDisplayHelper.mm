#import "CPSDisplayHelper.h"

@implementation CPSDisplayHelper

+ (id)carPlayCADisplay {
    // Strategy 1: AVExternalDevice (from carplay-cast, still works on many iOS builds)
    Class avExtCls = NSClassFromString(@"AVExternalDevice");
    id avDevice = CPSSafeInvoke(avExtCls, @"currentCarPlayExternalDevice");
    if (avDevice) {
        NSArray *screenIDs = CPSSafeInvoke(avDevice, @"screenIDs");
        NSString *targetUID = (screenIDs.count > 0) ? screenIDs[0] : nil;
        Class caDisplayCls = NSClassFromString(@"CADisplay");
        NSArray *displays = CPSSafeInvoke(caDisplayCls, @"displays");
        for (id display in displays) {
            NSString *uid = CPSSafeInvoke(display, @"uniqueId");
            if (targetUID && uid && [targetUID isEqualToString:uid]) {
                return display;
            }
        }
    }

    // Strategy 2: Scan CADisplay.displays for CarPlay / Stark external display name
    Class caDisplayCls = NSClassFromString(@"CADisplay");
    NSArray *displays = CPSSafeInvoke(caDisplayCls, @"displays");
    for (id display in displays) {
        NSString *name = CPSSafeInvoke(display, @"name");
        NSString *deviceName = CPSSafeInvoke(display, @"deviceName");
        BOOL isExternal = CPSSafeInvokeBool(display, @"isExternal", NO);
        if (isExternal && ([name containsString:@"Car"] || [name containsString:@"Stark"] ||
                           [deviceName containsString:@"Car"] || [deviceName containsString:@"external"])) {
            return display;
        }
    }

    return nil;
}

+ (id)carPlayDisplayConfiguration {
    // Strategy 1 (preferred on iOS 16–26): FBDisplayManager connected identities
    Class fbDispMgrCls = NSClassFromString(@"FBDisplayManager");
    id fbDispMgr = CPSSafeInvoke(fbDispMgrCls, @"sharedInstance");
    if (fbDispMgr) {
        id identities = CPSSafeInvoke(fbDispMgr, @"connectedIdentities");
        if ([identities respondsToSelector:@selector(count)]) {
            for (id identity in identities) {
                BOOL isCar = CPSSafeInvokeBool(identity, @"isCarDisplay", NO);
                if (!isCar) {
                    NSString *desc = [identity description];
                    if ([desc containsString:@"Car["] || [desc containsString:@"CarDisplay"]) {
                        isCar = YES;
                    }
                }
                if (isCar) {
                    id config = CPSSafeInvoke1(fbDispMgr, @"configurationForIdentity:", identity);
                    if (config) {
                        return config;
                    }
                }
            }
        }
    }

    // Strategy 2 (fallback): construct FBSDisplayConfiguration from CADisplay
    id caDisplay = [self carPlayCADisplay];
    if (caDisplay) {
        Class configCls = NSClassFromString(@"FBSDisplayConfiguration");
        SEL initSel = NSSelectorFromString(@"initWithCADisplay:isMainDisplay:");
        id allocObj = [configCls alloc];
        if (allocObj && [allocObj respondsToSelector:initSel]) {
            return ((id (*)(id, SEL, id, BOOL))objc_msgSend)(allocObj, initSel, caDisplay, NO);
        }
    }

    return nil;
}

+ (UIScreen *)carPlayUIScreen {
    for (UIScreen *screen in [UIScreen screens]) {
        if (CPSSafeInvokeBool(screen, @"_isCarScreen", NO)) {
            return screen;
        }
    }
    return nil;
}

+ (BOOL)isCarPlayConnected {
    return ([self carPlayDisplayConfiguration] != nil) || ([self carPlayUIScreen] != nil);
}

+ (CGRect)carPlayDisplayBounds {
    UIScreen *carScreen = [self carPlayUIScreen];
    if (carScreen && !CGRectIsEmpty(carScreen.bounds)) {
        return carScreen.bounds;
    }

    id config = [self carPlayDisplayConfiguration];
    if (config && [config respondsToSelector:NSSelectorFromString(@"bounds")]) {
        CGRect bounds = ((CGRect (*)(id, SEL))objc_msgSend)(config, NSSelectorFromString(@"bounds"));
        if (!CGRectIsEmpty(bounds)) {
            return bounds;
        }
    }

    // Safe fallback matching standard CarPlay head unit (800x480)
    return CGRectMake(0, 0, 800, 480);
}

+ (CGRect)debugSimulatedCarPlayFrameOnMainScreen {
    CGRect mainBounds = [UIScreen mainScreen].bounds;
    CGFloat width = MIN(mainBounds.size.width - 16.0, 800.0);
    CGFloat height = MIN(mainBounds.size.height * 0.52, width * 0.60);
    CGFloat x = (mainBounds.size.width - width) / 2.0;
    CGFloat y = 64.0;
    return CGRectMake(x, y, width, height);
}

@end
