THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64e
TARGET = iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CarPlayProbe

CarPlayProbe_FILES = Tweak.xm
CarPlayProbe_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
CarPlayProbe_FRAMEWORKS = Foundation UIKit QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk
