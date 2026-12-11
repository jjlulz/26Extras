TARGET := iphone:clang:latest:12.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 26Extras

26Extras_FILES = Core.m LGGlass.m LGSupport.m VolumeHUD.xm ControlCenter.xm TabBar.xm Clock.xm
26Extras_CFLAGS = -fobjc-arc -Os -Wno-unused-function -Wno-deprecated-declarations
26Extras_FRAMEWORKS = UIKit QuartzCore CoreGraphics CoreText

include $(THEOS_MAKE_PATH)/tweak.mk
