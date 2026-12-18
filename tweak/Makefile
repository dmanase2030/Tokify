TARGET := iphone:clang:latest:15.0
ARCHS := arm64
FINALPACKAGE := 1
KEEP_LOGOS_INTERMEDIATES := 1

# version.txt at the repo root is the one version. Theos stamps PACKAGE_VERSION
# into the .deb (control has no Version line); a pre-release hyphen becomes a
# tilde so dpkg sorts 1.0.0~beta.1 before 1.0.0.
TK_VERSION := $(or $(shell cat ../version.txt 2>/dev/null),0.0.0)
PACKAGE_VERSION := $(subst -,~,$(TK_VERSION))

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := Tokify

Tokify_FILES := $(shell find Sources -name '*.m' -o -name '*.x' | sort)
Tokify_CFLAGS := -fobjc-arc -ISources
Tokify_FRAMEWORKS := UIKit QuartzCore UniformTypeIdentifiers LocalAuthentication CoreImage AVFoundation MediaPlayer Photos UserNotifications CoreText
# Runtime swizzling instead of Substrate so the dylib has no extra
# dependency inside the IPA.
Tokify_LOGOS_DEFAULT_GENERATOR := internal

include $(THEOS_MAKE_PATH)/tweak.mk
