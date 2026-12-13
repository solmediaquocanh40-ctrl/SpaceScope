TARGET := iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = SpaceScope

SpaceScope_FILES = main.m SSAppDelegate.m SSLog.m SSUtil.m SSModels.m SSScanner.m SSOverviewVC.m SSFilesVC.m SSDupsVC.m SSCleanVC.m SSAppsVC.m SSSettingsVC.m SSThumb.m SSFileDetailVC.m SSFastCore.cpp Sources/SpaceScopeSwift/SSSwiftGlassView.swift ADLog/ADLog.m
SpaceScope_FRAMEWORKS = UIKit Foundation CoreGraphics Photos AVFoundation AVKit ImageIO QuickLook
SpaceScope_CFLAGS = -fobjc-arc
SpaceScope_CXXFLAGS = -std=c++17
SpaceScope_SWIFTFLAGS = -ISources/SpaceScopeC/include
SpaceScope_LIBRARIES = c++
SpaceScope_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk

# Helper chay quyen root (setuid) quet container cua cac app khac — xem helper/main.m.
SUBPROJECTS += helper
include $(THEOS_MAKE_PATH)/aggregate.mk
