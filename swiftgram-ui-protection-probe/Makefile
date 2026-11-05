ARCHS = arm64
TARGET = iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = SwiftgramUIProtectionProbe

SwiftgramUIProtectionProbe_FILES = Probe.m
SwiftgramUIProtectionProbe_FRAMEWORKS = Foundation UIKit
SwiftgramUIProtectionProbe_CFLAGS = -fobjc-arc -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations
SwiftgramUIProtectionProbe_LDFLAGS = -Wl,-install_name,@rpath/SwiftgramUIProtectionProbe.dylib
SwiftgramUIProtectionProbe_INSTALL_PATH = /Library/MobileSubstrate/DynamicLibraries

include $(THEOS_MAKE_PATH)/library.mk
