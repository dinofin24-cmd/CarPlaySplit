#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <os/log.h>
#import <rootless.h>

static os_log_t probeLog(void) {
    static os_log_t logger = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        logger = os_log_create("com.carplaysplit", "probe");
    });
    return logger;
}

static void appendClassDetails(NSMutableString *out, NSString *className, NSArray<NSString *> *keywords) {
    Class cls = NSClassFromString(className);
    if (!cls) {
        [out appendFormat:@"[-] CLASS NOT FOUND: %@\n", className];
        return;
    }

    Class superCls = class_getSuperclass(cls);
    [out appendFormat:@"\n[+] CLASS: %@ : %@\n", className, superCls ? NSStringFromClass(superCls) : @"(root)"];

    // Class methods
    unsigned int classMethodCount = 0;
    Method *classMethods = class_copyMethodList(object_getClass((id)cls), &classMethodCount);
    NSMutableArray<NSString *> *matchedClassMethods = [NSMutableArray array];
    for (unsigned int i = 0; i < classMethodCount; i++) {
        NSString *selName = NSStringFromSelector(method_getName(classMethods[i]));
        const char *enc = method_getTypeEncoding(classMethods[i]);
        BOOL match = (keywords.count == 0);
        for (NSString *kw in keywords) {
            if ([selName rangeOfString:kw options:NSCaseInsensitiveSearch].location != NSNotFound) {
                match = YES;
                break;
            }
        }
        if (match) {
            [matchedClassMethods addObject:[NSString stringWithFormat:@"  + %@   [%s]", selName, enc ?: "?"]];
        }
    }
    if (classMethods) free(classMethods);
    [matchedClassMethods sortUsingSelector:@selector(compare:)];

    // Instance methods
    unsigned int instMethodCount = 0;
    Method *instMethods = class_copyMethodList(cls, &instMethodCount);
    NSMutableArray<NSString *> *matchedInstMethods = [NSMutableArray array];
    for (unsigned int i = 0; i < instMethodCount; i++) {
        NSString *selName = NSStringFromSelector(method_getName(instMethods[i]));
        const char *enc = method_getTypeEncoding(instMethods[i]);
        BOOL match = (keywords.count == 0);
        for (NSString *kw in keywords) {
            if ([selName rangeOfString:kw options:NSCaseInsensitiveSearch].location != NSNotFound) {
                match = YES;
                break;
            }
        }
        if (match) {
            [matchedInstMethods addObject:[NSString stringWithFormat:@"  - %@   [%s]", selName, enc ?: "?"]];
        }
    }
    if (instMethods) free(instMethods);
    [matchedInstMethods sortUsingSelector:@selector(compare:)];

    // Ivars
    unsigned int ivarCount = 0;
    Ivar *ivars = class_copyIvarList(cls, &ivarCount);
    NSMutableArray<NSString *> *ivarLines = [NSMutableArray array];
    for (unsigned int i = 0; i < ivarCount; i++) {
        const char *name = ivar_getName(ivars[i]);
        const char *type = ivar_getTypeEncoding(ivars[i]);
        if (name) {
            [ivarLines addObject:[NSString stringWithFormat:@"    ivar %s : %s", name, type ?: "?"]];
        }
    }
    if (ivars) free(ivars);

    [out appendFormat:@"  (classMethods=%u matched=%lu, instMethods=%u matched=%lu, ivars=%u)\n",
        classMethodCount, (unsigned long)matchedClassMethods.count,
        instMethodCount, (unsigned long)matchedInstMethods.count,
        ivarCount];

    for (NSString *line in matchedClassMethods) {
        [out appendFormat:@"%@\n", line];
    }
    for (NSString *line in matchedInstMethods) {
        [out appendFormat:@"%@\n", line];
    }
    if (ivarLines.count > 0 && ivarLines.count <= 40) {
        for (NSString *line in ivarLines) {
            [out appendFormat:@"%@\n", line];
        }
    }
}

static void appendLoadedClassesMatchingPrefixes(NSMutableString *out, NSArray<NSString *> *prefixes) {
    int numClasses = objc_getClassList(NULL, 0);
    if (numClasses <= 0) return;

    Class *classes = (Class *)calloc((size_t)numClasses, sizeof(Class));
    if (!classes) return;
    numClasses = objc_getClassList(classes, numClasses);

    NSMutableArray<NSString *> *matched = [NSMutableArray array];
    for (int i = 0; i < numClasses; i++) {
        NSString *name = NSStringFromClass(classes[i]);
        for (NSString *prefix in prefixes) {
            if ([name hasPrefix:prefix]) {
                [matched addObject:name];
                break;
            }
        }
    }
    free(classes);

    [matched sortUsingSelector:@selector(compare:)];
    [out appendFormat:@"\n=== Loaded Classes Matching %@ (%lu hits) ===\n",
        [prefixes componentsJoinedByString:@", "], (unsigned long)matched.count];

    NSUInteger limit = MIN((NSUInteger)250, matched.count);
    for (NSUInteger i = 0; i < limit; i++) {
        [out appendFormat:@"  %@\n", matched[i]];
    }
    if (matched.count > limit) {
        [out appendFormat:@"  ... (%lu more omitted)\n", (unsigned long)(matched.count - limit)];
    }
}

static void runProbeReport(void) {
    @autoreleasepool {
        NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"unknown";
        NSString *procName = [[NSProcessInfo processInfo] processName] ?: @"unknown";
        NSString *osVer = [[UIDevice currentDevice] systemVersion] ?: @"unknown";

        NSMutableString *report = [NSMutableString string];
        [report appendString:@"============================================================\n"];
        [report appendFormat:@" CarPlayProbe Report — %@ (%@)\n", procName, bundleID];
        [report appendFormat:@" iOS Version : %@\n", osVer];
        [report appendFormat:@" Timestamp   : %@\n", [NSDate date]];
        [report appendString:@"============================================================\n\n"];

        // 1. C symbols
        void *symBlank = dlsym(RTLD_DEFAULT, "BKSDisplayServicesSetScreenBlanked");
        void *symBacklight = dlsym(RTLD_DEFAULT, "BKSHIDServicesGetBacklightFactor");
        [report appendString:@"=== C Symbol Checks ===\n"];
        [report appendFormat:@"  BKSDisplayServicesSetScreenBlanked : %s (%p)\n", symBlank ? "FOUND" : "MISSING", symBlank];
        [report appendFormat:@"  BKSHIDServicesGetBacklightFactor   : %s (%p)\n", symBacklight ? "FOUND" : "MISSING", symBacklight];

        // 2. Active displays
        [report appendString:@"\n=== Active CADisplay & UIScreen ===\n"];
        Class caDisplayCls = NSClassFromString(@"CADisplay");
        if (caDisplayCls && [caDisplayCls respondsToSelector:NSSelectorFromString(@"displays")]) {
            NSArray *displays = ((id (*)(id, SEL))objc_msgSend)(caDisplayCls, NSSelectorFromString(@"displays"));
            for (id d in displays) {
                NSString *name = [d respondsToSelector:NSSelectorFromString(@"name")]
                    ? ((id (*)(id, SEL))objc_msgSend)(d, NSSelectorFromString(@"name")) : @"?";
                NSString *uid = [d respondsToSelector:NSSelectorFromString(@"uniqueId")]
                    ? ((id (*)(id, SEL))objc_msgSend)(d, NSSelectorFromString(@"uniqueId")) : @"?";
                [report appendFormat:@"  CADisplay: name=%@ uniqueId=%@ desc=%@\n", name, uid, d];
            }
        }
        for (UIScreen *scr in [UIScreen screens]) {
            BOOL isCar = NO;
            SEL carSel = NSSelectorFromString(@"_isCarScreen");
            if ([scr respondsToSelector:carSel]) {
                isCar = ((BOOL (*)(id, SEL))objc_msgSend)(scr, carSel);
            }
            [report appendFormat:@"  UIScreen: bounds=%@ scale=%.1f isCar=%d\n",
                NSStringFromCGRect(scr.bounds), scr.scale, isCar];
        }

        // 3. Process-specific class inspection
        if ([bundleID isEqualToString:@"com.apple.springboard"]) {
            [report appendString:@"\n=== SpringBoard / FrontBoard Target Classes ===\n"];
            appendClassDetails(report, @"SBSceneManagerCoordinator", @[@"mainDisplay", @"sceneManager", @"shared"]);
            appendClassDetails(report, @"SBMainDisplaySceneManager", @[@"scene", @"identity", @"handle", @"layout", @"display"]);
            appendClassDetails(report, @"SBApplicationController", @[@"shared", @"application", @"installed", @"all"]);
            appendClassDetails(report, @"SBDeviceApplicationSceneHandle", @[@"scene", @"viewController", @"placeholder", @"newScene"]);
            appendClassDetails(report, @"SBDeviceApplicationSceneEntity", @[@"init", @"sceneHandle"]);
            appendClassDetails(report, @"SBDeviceApplicationSceneView", @[@"displayMode", @"background", @"sceneHandle", @"layout", @"content"]);
            appendClassDetails(report, @"SBDeviceApplicationSceneViewController", @[@"init", @"scene", @"view", @"displayMode"]);
            appendClassDetails(report, @"SBAppViewController", @[@"init", @"scene", @"mode", @"transaction"]);
            appendClassDetails(report, @"SBSuspendedUnderLockManager", @[@"lock", @"background", @"scene"]);
            appendClassDetails(report, @"FBSceneManager", @[@"shared", @"scene", @"create", @"destroy", @"observer"]);
            appendClassDetails(report, @"FBScene", @[@"update", @"performUpdate", @"settings", @"client", @"presentation", @"uiPresentation", @"layer"]);
            appendClassDetails(report, @"FBSMutableSceneSettings", @[@"frame", @"foreground", @"background", @"orientation", @"display", @"occluded"]);
            appendClassDetails(report, @"FBDisplayManager", @[@"shared", @"main", @"connected", @"configuration", @"identity"]);
            appendClassDetails(report, @"FBSDisplayConfiguration", @[@"init", @"identity", @"bounds", @"CADisplay"]);
            appendClassDetails(report, @"UIRootSceneWindow", @[@"init", @"display", @"scene"]);
            appendClassDetails(report, @"UIScenePresentationManager", @[@"presenter", @"create", @"modify"]);
            appendClassDetails(report, @"AVExternalDevice", @[@"carPlay", @"screen", @"current"]);
            appendClassDetails(report, @"CARSessionStatus", @[@"init", @"session"]);

            appendLoadedClassesMatchingPrefixes(report, @[
                @"SBDeviceApplicationScene",
                @"SBSuspendedUnderLock",
                @"UIScenePresent"
            ]);
        } else if ([bundleID isEqualToString:@"com.apple.CarPlayApp"]) {
            [report appendString:@"\n=== CarPlayApp / DashBoard Target Classes ===\n"];
            appendClassDetails(report, @"DBDashboard", @[@"root", @"scene", @"workspace", @"window", @"frame", @"layout", @"event", @"foreground"]);
            appendClassDetails(report, @"DBDashboardRootViewController", @[@"dock", @"view", @"frame", @"layout", @"safeArea", @"app", @"content"]);
            appendClassDetails(report, @"DBWorkspace", @[@"state", @"request", @"scene", @"entity"]);
            appendClassDetails(report, @"DBApplicationController", @[@"shared", @"app", @"library", @"all", @"declaration"]);
            appendClassDetails(report, @"DBAppDockViewController", @[@"dock", @"button", @"refresh", @"width", @"frame"]);
            appendClassDetails(report, @"DBIconView", @[@"init", @"icon"]);
            appendClassDetails(report, @"CARApplication", @[@"library", @"dashboard", @"history"]);
            appendClassDetails(report, @"CARDashboard", @[@"root", @"scene", @"event"]);
            appendClassDetails(report, @"CRCarPlayAppDeclaration", @[@"template", @"map", @"bundle"]);

            appendLoadedClassesMatchingPrefixes(report, @[
                @"DBDashboard",
                @"DBApplication",
                @"DBAppDock",
                @"DBWorkspace",
                @"DBIcon",
                @"CARApplication",
                @"CARDashboard"
            ]);
        }

        // Write report to /var/jb/tmp/ (rootless safe)
        NSString *tmpDir = ROOT_PATH_NS(@"/tmp");
        [[NSFileManager defaultManager] createDirectoryAtPath:tmpDir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *fileName = [NSString stringWithFormat:@"carplaysplit_probe_%@.txt", procName];
        NSString *outPath = [tmpDir stringByAppendingPathComponent:fileName];

        NSError *writeErr = nil;
        BOOL ok = [report writeToFile:outPath atomically:YES encoding:NSUTF8StringEncoding error:&writeErr];
        if (ok) {
            os_log(probeLog(), "[CarPlayProbe] Wrote report to %{public}@ (%lu bytes)", outPath, (unsigned long)report.length);
        } else {
            os_log_error(probeLog(), "[CarPlayProbe] Failed writing %{public}@: %{public}@", outPath, writeErr);
        }
    }
}

%ctor {
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    if ([bundleID isEqualToString:@"com.apple.springboard"] ||
        [bundleID isEqualToString:@"com.apple.CarPlayApp"]) {
        os_log(probeLog(), "[CarPlayProbe] Loaded in %{public}@; scheduling read-only runtime probe in 3s", bundleID);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            runProbeReport();
        });
    }
}
