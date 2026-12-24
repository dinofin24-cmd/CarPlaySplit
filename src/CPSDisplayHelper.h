#pragma once

#import "CPSCommon.h"

@interface CPSDisplayHelper : NSObject

+ (BOOL)isCarPlayConnected;
+ (id)carPlayCADisplay;
+ (id)carPlayDisplayConfiguration;
+ (UIScreen *)carPlayUIScreen;
+ (CGRect)carPlayDisplayBounds;
+ (CGRect)debugSimulatedCarPlayFrameOnMainScreen;

@end
