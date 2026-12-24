#pragma once

#import "CPSCommon.h"

typedef NS_ENUM(NSInteger, CPSPickerTarget) {
    CPSPickerTargetLeft = 0,
    CPSPickerTargetRight = 1,
    CPSPickerTargetFull = 2,
    CPSPickerTargetHybridRight = 3
};

@class CPSAppPickerView;

@protocol CPSAppPickerViewDelegate <NSObject>
- (void)appPicker:(CPSAppPickerView *)picker
didSelectBundleID:(NSString *)bundleID
      displayName:(NSString *)displayName
           target:(CPSPickerTarget)target;
- (void)appPickerDidRequestExitSplit:(CPSAppPickerView *)picker;
- (void)appPickerDidRequestClose:(CPSAppPickerView *)picker;
@end

@interface CPSAppPickerView : UIView

@property (nonatomic, weak) id<CPSAppPickerViewDelegate> delegate;
@property (nonatomic, assign) CPSPickerTarget selectedTarget;

- (void)reloadInstalledApps;

@end
