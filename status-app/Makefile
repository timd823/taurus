TARGET := iphone:clang:latest:16.0
ARCHS := arm64
FINALPACKAGE := 1

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME := TaurusAndroidStatus

TaurusAndroidStatus_FILES := $(wildcard Sources/*.swift)
TaurusAndroidStatus_FRAMEWORKS := UIKit Foundation
TaurusAndroidStatus_SWIFT_VERSION := 5
TaurusAndroidStatus_RESOURCE_DIRS := Resources
TaurusAndroidStatus_INFOPLIST := Resources/Info.plist

include $(THEOS_MAKE_PATH)/application.mk
