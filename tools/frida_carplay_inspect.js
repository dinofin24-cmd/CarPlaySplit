/*
 * CarPlaySplit — Live Frida Runtime Inspector for iOS 26.0.1 (Dopamine Rootless)
 *
 * Cách dùng:
 *   frida -U SpringBoard -l tools/frida_carplay_inspect.js
 *   frida -U CarPlay -l tools/frida_carplay_inspect.js
 */

'use strict';

if (!ObjC.available) {
    console.log('[!] Objective-C runtime is not available.');
} else {
    const bundleId = ObjC.classes.NSBundle.mainBundle().bundleIdentifier().toString();
    const osVersion = ObjC.classes.UIDevice.currentDevice().systemVersion().toString();
    console.log(`\n=== CarPlaySplit Frida Inspector ===`);
    console.log(`Process BundleID : ${bundleId}`);
    console.log(`iOS Version      : ${osVersion}`);

    function inspectClass(name, filterRegex) {
        const cls = ObjC.classes[name];
        if (!cls) {
            console.log(`[-] Class NOT FOUND: ${name}`);
            return;
        }
        console.log(`\n[+] Class FOUND: ${name}`);
        const methods = cls.$ownMethods;
        const matched = filterRegex
            ? methods.filter(m => filterRegex.test(m))
            : methods.slice(0, 60);
        console.log(`    Total own methods: ${methods.length} (showing ${matched.length})`);
        matched.forEach(m => console.log(`      ${m}`));
    }

    function searchClasses(pattern, limit = 40) {
        const regex = new RegExp(pattern, 'i');
        const hits = Object.keys(ObjC.classes).filter(k => regex.test(k)).sort();
        console.log(`\n[*] Classes matching /${pattern}/i (${hits.length} total, showing up to ${limit}):`);
        hits.slice(0, limit).forEach(k => console.log(`    - ${k}`));
    }

    // 1. Check critical C symbols
    const bksSym = Module.findExportByName(null, 'BKSDisplayServicesSetScreenBlanked');
    const bkshidSym = Module.findExportByName(null, 'BKSHIDServicesGetBacklightFactor');
    console.log(`\n[*] C Symbols:`);
    console.log(`    BKSDisplayServicesSetScreenBlanked : ${bksSym || 'NOT FOUND'}`);
    console.log(`    BKSHIDServicesGetBacklightFactor   : ${bkshidSym || 'NOT FOUND'}`);

    // 2. Inspect CADisplay / UIScreen / AVExternalDevice
    try {
        const displays = ObjC.classes.CADisplay.displays();
        console.log(`\n[*] CADisplay count: ${displays.count()}`);
        for (let i = 0; i < displays.count(); i++) {
            const d = displays.objectAtIndex_(i);
            console.log(`    [${i}] name=${d.name()} uniqueId=${d.uniqueId()} bounds=${d.bounds()}`);
        }
    } catch (e) {
        console.log(`[!] CADisplay inspect error: ${e}`);
    }

    if (bundleId === 'com.apple.springboard') {
        inspectClass('SBSceneManagerCoordinator', /mainDisplay|sceneManager/i);
        inspectClass('SBMainDisplaySceneManager', /scene|identity|handle|layout|display/i);
        inspectClass('SBApplicationController', /shared|application|installed/i);
        inspectClass('SBDeviceApplicationSceneHandle', /scene|viewController|placeholder/i);
        inspectClass('SBDeviceApplicationSceneView', /displayMode|background|sceneHandle|layout/i);
        inspectClass('SBDeviceApplicationSceneViewController', /scene|view|init/i);
        inspectClass('SBSuspendedUnderLockManager', /lock|background|scene/i);
        inspectClass('FBSceneManager', /shared|scene|create|update/i);
        inspectClass('FBScene', /update|performUpdate|settings|client|presentation|uiPresentation/i);
        inspectClass('UIRootSceneWindow', /init|display/i);
        inspectClass('UIScenePresentationManager', /presenter|create/i);
        inspectClass('FBDisplayManager', /shared|main|connected|configuration/i);
        searchClasses('^SB.*SceneViewController$', 30);
    } else if (bundleId === 'com.apple.CarPlayApp') {
        searchClasses('^DB(Dashboard|Application|Workspace|AppDock|Icon|Root)', 60);
        searchClasses('^CAR(Application|Dashboard|Workspace|Icon|Session)', 40);
        inspectClass('DBDashboard', /root|scene|workspace|window|frame|layout/i);
        inspectClass('DBDashboardRootViewController', /dock|view|frame|layout|safeArea|app/i);
        inspectClass('DBApplicationController', /app|library|all/i);
        inspectClass('CARApplication', /library|dashboard|history/i);
    } else {
        inspectClass('UIWindow', /rotat|orientation|scene/i);
        inspectClass('UIWindowScene', /geometry|orientation|interface/i);
    }

    console.log('\n=== Inspection Complete ===\n');
}
