THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64e
TARGET = iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CarPlaySplit

CarPlaySplit_FILES = \
	src/CPSPreferences.mm \
	src/CPSDisplayHelper.mm \
	src/CPSSceneHost.mm \
	src/CPSPaneController.mm \
	src/CPSAppPickerView.mm \
	src/CPSSplitRootWindow.mm \
	src/CPSSplitManager.mm \
	src/hooks/SpringBoard.xm \
	src/hooks/CarPlayApp.xm \
	src/hooks/AppRuntime.xm

CarPlaySplit_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Isrc
CarPlaySplit_FRAMEWORKS = Foundation UIKit QuartzCore AVFoundation

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 SpringBoard || true"
