// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

/// Unit tests for Menu Bar Appearance hex parsing, transparent color guard (#967),
/// overlay/split/screen-corner geometry (#960), zero-capture wallpaper signatures (#1037),
/// fullscreen hiding (#975), config defaults/clamping, right-click hit testing (#893),
/// and 18-language localization contracts.
enum MenuBarAppearanceTests {
    static func run(_ suite: TestSuite) {
        hexColorParsingAndGuard(suite)
        overlayGeometry(suite)
        wallpaperSignature(suite)
        fullscreenAndVisibilityPolicy(suite)
        configDefaultsAndClamping(suite)
        emptyMenuBarRightClick(suite)
        localizationContracts(suite)
    }

    // MARK: - Hex Color Parsing & Transparent Color Guard (#967)

    private static func hexColorParsingAndGuard(_ suite: TestSuite) {
        let withHash = MenuBarHexColor.parse("#1C1C1E")
        suite.expect(withHash != nil, "parses #RRGGBB hex string")
        suite.expect(withHash?.hexString == "#1C1C1E", "preserves uppercase #RRGGBB round-trip")
        suite.expectClose(withHash?.a ?? 0, 1.0, "6-digit hex defaults alpha to 1.0")

        let withoutHash = MenuBarHexColor.parse("ff8800")
        suite.expect(withoutHash != nil, "parses lowercase RRGGBB without leading #")
        suite.expect(withoutHash?.hexString == "#FF8800", "serializes lowercase input to uppercase #RRGGBB")
        suite.expectClose(withoutHash?.r ?? 0, 1.0, "red channel matches 0xFF")
        suite.expectClose(withoutHash?.g ?? 0, 136.0 / 255.0, "green channel matches 0x88")
        suite.expectClose(withoutHash?.b ?? 0, 0.0, "blue channel matches 0x00")

        let withAlpha = MenuBarHexColor.parse("#33669980")
        suite.expect(withAlpha != nil, "parses #RRGGBBAA hex string")
        suite.expect(withAlpha?.hexString == "#336699", "hexString strips alpha cleanly to #RRGGBB")
        suite.expectClose(withAlpha?.a ?? 0, 128.0 / 255.0, "8-digit hex decodes alpha channel")

        let invalidInputs = ["", " ", "#", "#123", "#12345", "#1234567", "#123456789", "##112233", "#GGGGGG", "not-a-hex"]
        for bad in invalidInputs {
            suite.expect(MenuBarHexColor.parse(bad) == nil, "rejects invalid hex input: \(bad)")
        }

        // #967 transparent color guard: alpha <= 0.001 must return nil.
        suite.expect(MenuBarHexColor.fromNSColor(.clear) == nil,
                     "fromNSColor rejects NSColor.clear (#967)")
        suite.expect(MenuBarHexColor.fromNSColor(NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 0.0)) == nil,
                     "fromNSColor rejects zero-alpha sRGB color (#967)")
        suite.expect(MenuBarHexColor.fromNSColor(NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 0.0005)) == nil,
                     "fromNSColor rejects alpha <= 0.001 (#967)")

        let opaque = MenuBarHexColor.fromNSColor(NSColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: 1.0))
        suite.expect(opaque != nil, "fromNSColor accepts opaque sRGB color")
        suite.expect(opaque?.hexString == "#3366CC", "fromNSColor formats opaque sRGB to #3366CC")

        let translucent = MenuBarHexColor.fromNSColor(NSColor(calibratedWhite: 1.0, alpha: 0.5))
        suite.expect(translucent != nil && translucent?.hexString == "#FFFFFF",
                     "fromNSColor converts grayscale color space to sRGB when alpha > 0.001")
    }

    // MARK: - Overlay Geometry & Screen Corners (#960)

    private static func overlayGeometry(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let visibleNotched = CGRect(x: 0, y: 0, width: 1512, height: 944)

        // Shape .none without screen corners.
        let noneGeom = MenuBarOverlayGeometry.compute(
            screenFrame: screen,
            visibleFrame: visibleNotched,
            notchWidth: 200,
            shape: .none,
            cornerRadius: 10,
            screenCorners: false,
            screenCornerRadius: 12
        )
        suite.expect(noneGeom.barFrame == CGRect(x: 0, y: 944, width: 1512, height: 38),
                     "computes menu bar frame from screenFrame.maxY - visibleFrame.maxY")
        suite.expect(noneGeom.leftSegment == nil && noneGeom.rightSegment == nil,
                     ".none shape does not populate split segments")
        suite.expect(noneGeom.bottomLeftCorner == nil && noneGeom.bottomRightCorner == nil,
                     "screenCorners false leaves bottom corner rects nil")

        // Shape .fullRounded keeps barFrame and no split segments.
        let roundedGeom = MenuBarOverlayGeometry.compute(
            screenFrame: screen,
            visibleFrame: visibleNotched,
            notchWidth: 0,
            shape: .fullRounded,
            cornerRadius: 10,
            screenCorners: false,
            screenCornerRadius: 12
        )
        suite.expect(roundedGeom.barFrame == CGRect(x: 0, y: 944, width: 1512, height: 38),
                     ".fullRounded computes standard barFrame")
        suite.expect(roundedGeom.leftSegment == nil && roundedGeom.rightSegment == nil,
                     ".fullRounded leaves split segments nil")

        // Shape .split WITH notch flanks the notch cleanly.
        let splitNotched = MenuBarOverlayGeometry.compute(
            screenFrame: screen,
            visibleFrame: visibleNotched,
            notchWidth: 200,
            shape: .split,
            cornerRadius: 10,
            screenCorners: false,
            screenCornerRadius: 12
        )
        suite.expect(splitNotched.leftSegment != nil && splitNotched.rightSegment != nil,
                     ".split with notch populates both left and right segments")
        if let left = splitNotched.leftSegment, let right = splitNotched.rightSegment {
            suite.expectClose(Double(left.minX), Double(MenuBarOverlayGeometry.splitOuterInset),
                              "notched left segment starts at minX + inset")
            suite.expectClose(Double(left.maxX), Double(screen.midX - 100 - MenuBarOverlayGeometry.splitNotchPadding),
                              "notched left segment ends before notch cutout")
            suite.expectClose(Double(right.minX), Double(screen.midX + 100 + MenuBarOverlayGeometry.splitNotchPadding),
                              "notched right segment starts after notch cutout")
            suite.expectClose(Double(right.maxX), Double(screen.maxX - MenuBarOverlayGeometry.splitOuterInset),
                              "notched right segment ends at maxX - inset")
            suite.expect(!left.intersects(right), "notched split segments do not overlap")
        }

        // Shape .split WITHOUT notch splits cleanly around midpoint with small gap.
        let splitPlain = MenuBarOverlayGeometry.compute(
            screenFrame: CGRect(x: 100, y: 50, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 100, y: 50, width: 1920, height: 1080), // hidden menu bar -> fallback 24 pt
            notchWidth: 0,
            shape: .split,
            cornerRadius: 8,
            screenCorners: true,
            screenCornerRadius: 14
        )
        suite.expectClose(Double(splitPlain.barFrame.height), 24.0,
                          "hidden menu bar falls back to minimum 24 pt height")
        if let left = splitPlain.leftSegment, let right = splitPlain.rightSegment {
            suite.expectClose(Double(left.maxX), Double(splitPlain.barFrame.midX - MenuBarOverlayGeometry.splitCenterHalfGap),
                              "notchless left segment ends symmetrically left of center")
            suite.expectClose(Double(right.minX), Double(splitPlain.barFrame.midX + MenuBarOverlayGeometry.splitCenterHalfGap),
                              "notchless right segment starts symmetrically right of center")
            suite.expect(!left.intersects(right), "notchless split segments do not overlap")
        } else {
            suite.expect(false, "notchless split should produce both segments")
        }

        // Bottom screen corners (#960) anchor at bottom-left and bottom-right of screenFrame.
        suite.expect(splitPlain.bottomLeftCorner == CGRect(x: 100, y: 50, width: 14, height: 14),
                     "bottomLeftCorner anchors at (minX, minY) with radius x radius (#960)")
        suite.expect(splitPlain.bottomRightCorner == CGRect(x: 2020 - 14, y: 50, width: 14, height: 14),
                     "bottomRightCorner anchors at (maxX - radius, minY) with radius x radius (#960)")

        // Clamping oversized screenCornerRadius (#960).
        let clampedCorners = MenuBarOverlayGeometry.compute(
            screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 876),
            notchWidth: 0,
            shape: .none,
            cornerRadius: 10,
            screenCorners: true,
            screenCornerRadius: 120
        )
        suite.expect(clampedCorners.bottomLeftCorner == CGRect(x: 0, y: 0, width: 28, height: 28),
                     "screenCornerRadius clamps to upper bound 28 pt (#960)")
    }

    // MARK: - Zero-Capture Wallpaper Signature (#1037)

    private static func wallpaperSignature(_ suite: TestSuite) {
        let urlA = URL(fileURLWithPath: "/System/Library/Desktop Pictures/Sequoia.heic")
        let urlB = URL(fileURLWithPath: "/System/Library/Desktop Pictures/Sonoma.heic")
        let date1 = Date(timeIntervalSince1970: 1_700_000_000)
        let date2 = Date(timeIntervalSince1970: 1_700_000_500)

        let sig1 = MenuBarWallpaperSignature.signature(imageURL: urlA, modifiedAt: date1, isDarkAppearance: true)
        let sigSame = MenuBarWallpaperSignature.signature(imageURL: urlA, modifiedAt: date1, isDarkAppearance: true)
        let sigDifferentPath = MenuBarWallpaperSignature.signature(imageURL: urlB, modifiedAt: date1, isDarkAppearance: true)
        let sigDifferentMtime = MenuBarWallpaperSignature.signature(imageURL: urlA, modifiedAt: date2, isDarkAppearance: true)
        let sigDifferentAppearance = MenuBarWallpaperSignature.signature(imageURL: urlA, modifiedAt: date1, isDarkAppearance: false)
        let sigNil = MenuBarWallpaperSignature.signature(imageURL: nil, modifiedAt: nil, isDarkAppearance: false)

        suite.expect(sig1 == sigSame, "wallpaper signature is stable for identical inputs (#1037)")
        suite.expect(sig1 != sigDifferentPath, "wallpaper signature changes when image URL changes (#1037)")
        suite.expect(sig1 != sigDifferentMtime, "wallpaper signature changes when mtime changes (#1037)")
        suite.expect(sig1 != sigDifferentAppearance, "wallpaper signature changes when dark/light appearance changes (#1037)")
        suite.expect(!sigNil.isEmpty && sigNil != sig1, "wallpaper signature handles nil URL and mtime gracefully")
    }

    // MARK: - Fullscreen & Styling Policy (#975)

    private static func fullscreenAndVisibilityPolicy(_ suite: TestSuite) {
        let disabled = MenuBarAppearanceConfig(enabled: false, tintEnabled: true)
        suite.expect(!disabled.hasVisibleStyling, "disabled config has no visible styling")
        suite.expect(!MenuBarAppearanceSupport.shouldShowOverlay(config: disabled, isFullscreen: false, screensHaveSeparateSpaces: true),
                     "shouldShowOverlay returns false when disabled")

        let enabledEmpty = MenuBarAppearanceConfig(enabled: true)
        suite.expect(!enabledEmpty.hasVisibleStyling, "enabled config with no active styles hasVisibleStyling == false")
        suite.expect(!MenuBarAppearanceSupport.shouldShowOverlay(config: enabledEmpty, isFullscreen: false, screensHaveSeparateSpaces: true),
                     "shouldShowOverlay returns false when no styling attribute is active")

        let variants: [(String, MenuBarAppearanceConfig)] = [
            ("tint", MenuBarAppearanceConfig(enabled: true, tintEnabled: true)),
            ("border", MenuBarAppearanceConfig(enabled: true, borderEnabled: true)),
            ("shadow", MenuBarAppearanceConfig(enabled: true, shadowEnabled: true)),
            ("shape", MenuBarAppearanceConfig(enabled: true, shape: .fullRounded)),
            ("screenCorners", MenuBarAppearanceConfig(enabled: true, screenCorners: true))
        ]
        for (label, cfg) in variants {
            suite.expect(cfg.hasVisibleStyling, "enabled \(label) activates hasVisibleStyling")
            suite.expect(MenuBarAppearanceSupport.shouldShowOverlay(config: cfg, isFullscreen: false, screensHaveSeparateSpaces: true),
                         "shouldShowOverlay returns true outside fullscreen for \(label)")
            suite.expect(!MenuBarAppearanceSupport.shouldShowOverlay(config: cfg, isFullscreen: true, screensHaveSeparateSpaces: true),
                         "shouldShowOverlay hides in fullscreen for \(label) (#975)")
            suite.expect(!MenuBarAppearanceSupport.shouldShowOverlay(config: cfg, isFullscreen: true, screensHaveSeparateSpaces: false),
                         "shouldShowOverlay hides in fullscreen without separate spaces for \(label) (#975)")
        }
    }

    // MARK: - Config Defaults & Clamping

    private static func configDefaultsAndClamping(_ suite: TestSuite) {
        let suiteName = "com.noctier.tests.menubar.appearance.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            suite.expect(false, "failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let initial = MenuBarAppearanceConfig.load(from: defaults)
        suite.expect(!initial.enabled, "default enabled is false")
        suite.expect(!initial.tintEnabled, "default tintEnabled is false")
        suite.expect(initial.tintKind == .solid, "default tintKind is .solid")
        suite.expect(initial.tintHex == "#1C1C1E", "default tintHex is #1C1C1E")
        suite.expect(initial.tintEndHex == "#2C2C2E", "default tintEndHex is #2C2C2E")
        suite.expectClose(initial.tintOpacity, 0.35, "default tintOpacity is 0.35")
        suite.expect(!initial.borderEnabled, "default borderEnabled is false")
        suite.expect(initial.borderHex == "#FFFFFF", "default borderHex is #FFFFFF")
        suite.expectClose(initial.borderWidth, 1.0, "default borderWidth is 1.0")
        suite.expect(!initial.shadowEnabled, "default shadowEnabled is false")
        suite.expect(initial.shape == .none, "default shape is .none")
        suite.expectClose(initial.cornerRadius, 10.0, "default cornerRadius is 10.0")
        suite.expect(!initial.screenCorners, "default screenCorners is false")
        suite.expectClose(initial.screenCornerRadius, 12.0, "default screenCornerRadius is 12.0")
        suite.expect(!initial.rightClickToggle, "default rightClickToggle is false")

        // Out-of-range and malformed values clamp / fall back safely.
        defaults.set(true, forKey: DefaultsKey.menuBarTrayAppearanceEnabled)
        defaults.set(true, forKey: DefaultsKey.menuBarTrayAppearanceTintEnabled)
        defaults.set("invalid_kind", forKey: DefaultsKey.menuBarTrayAppearanceTintKind)
        defaults.set("not-hex", forKey: DefaultsKey.menuBarTrayAppearanceTintHex)
        defaults.set("#112233", forKey: DefaultsKey.menuBarTrayAppearanceTintEndHex)
        defaults.set(2.5, forKey: DefaultsKey.menuBarTrayAppearanceTintOpacity)
        defaults.set(true, forKey: DefaultsKey.menuBarTrayAppearanceBorderEnabled)
        defaults.set("bad", forKey: DefaultsKey.menuBarTrayAppearanceBorderHex)
        defaults.set(9.0, forKey: DefaultsKey.menuBarTrayAppearanceBorderWidth)
        defaults.set("split", forKey: DefaultsKey.menuBarTrayAppearanceShape)
        defaults.set(0.5, forKey: DefaultsKey.menuBarTrayAppearanceCornerRadius)
        defaults.set(true, forKey: DefaultsKey.menuBarTrayAppearanceScreenCorners)
        defaults.set(99.0, forKey: DefaultsKey.menuBarTrayAppearanceScreenCornerRadius)
        defaults.set(true, forKey: DefaultsKey.menuBarTrayAppearanceRightClickToggle)

        let clamped = MenuBarAppearanceConfig.load(from: defaults)
        suite.expect(clamped.enabled && clamped.tintEnabled && clamped.rightClickToggle,
                     "loads boolean overrides")
        suite.expect(clamped.tintKind == .solid, "invalid tintKind falls back to .solid")
        suite.expect(clamped.tintHex == "#1C1C1E", "invalid tintHex falls back to default")
        suite.expect(clamped.tintEndHex == "#112233", "valid tintEndHex is preserved")
        suite.expectClose(clamped.tintOpacity, 0.85, "tintOpacity clamps to 0.85")
        suite.expect(clamped.borderHex == "#FFFFFF", "invalid borderHex falls back to default")
        suite.expectClose(clamped.borderWidth, 3.0, "borderWidth clamps to 3.0")
        suite.expect(clamped.shape == .split, "loads split shape")
        suite.expectClose(clamped.cornerRadius, 2.0, "cornerRadius clamps to lower bound 2.0")
        suite.expectClose(clamped.screenCornerRadius, 28.0, "screenCornerRadius clamps to upper bound 28.0")
    }

    // MARK: - Empty Menu Bar Right-Click Hit Test (#893)

    private static func emptyMenuBarRightClick(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
        let occupied = [CGRect(x: 1380, y: 944, width: 120, height: 38)]

        suite.expect(MenuBarAppearanceSupport.isEmptyMenuBarRightClick(
            location: CGPoint(x: 500, y: 960),
            screenFrame: screen,
            visibleFrame: visible,
            notchWidth: 200,
            occupiedFrames: occupied
        ), "accepts right-click on empty top menu bar area (#893)")

        suite.expect(!MenuBarAppearanceSupport.isEmptyMenuBarRightClick(
            location: CGPoint(x: 500, y: 500),
            screenFrame: screen,
            visibleFrame: visible,
            notchWidth: 200,
            occupiedFrames: occupied
        ), "rejects right-click outside menu bar strip")

        suite.expect(!MenuBarAppearanceSupport.isEmptyMenuBarRightClick(
            location: CGPoint(x: 1400, y: 960),
            screenFrame: screen,
            visibleFrame: visible,
            notchWidth: 200,
            occupiedFrames: occupied
        ), "rejects right-click over an occupied status item")

        suite.expect(!MenuBarAppearanceSupport.isEmptyMenuBarRightClick(
            location: CGPoint(x: screen.midX, y: 960),
            screenFrame: screen,
            visibleFrame: visible,
            notchWidth: 200,
            occupiedFrames: occupied
        ), "rejects right-click inside notch cutout")
    }

    // MARK: - 18-Locale Localization Contract

    private static func localizationContracts(_ suite: TestSuite) {
        suite.expect(AppLanguage.allCases.count == 18,
                     "AppLanguage covers all 18 locales (got \(AppLanguage.allCases.count))")

        let base = FeatureStrings.menuBarTrayAppearance(.enUS)
        let baseChildren = Array(Mirror(reflecting: base).children)

        for language in AppLanguage.allCases {
            let strings = FeatureStrings.menuBarTrayAppearance(language)
            let children = Array(Mirror(reflecting: strings).children)
            suite.expect(children.count == baseChildren.count && !children.isEmpty,
                         "MenuBarTrayAppearanceStrings for \(language.rawValue) has complete fields")

            for (baseChild, child) in zip(baseChildren, children) {
                guard let label = baseChild.label,
                      let baseValue = baseChild.value as? String,
                      let value = child.value as? String else {
                    continue
                }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                suite.expect(!trimmed.isEmpty,
                             "MenuBarTrayAppearanceStrings.\(label) for \(language.rawValue) is non-empty")
                suite.expect(!value.contains("\u{2014}"),
                             "MenuBarTrayAppearanceStrings.\(label) for \(language.rawValue) contains no em dash")
                suite.expect(!value.contains("'"),
                             "MenuBarTrayAppearanceStrings.\(label) for \(language.rawValue) uses curly apostrophes")

                if language == .fr {
                    let forbiddenFrench = [" ;", " :", " !", " ?", " \u{00BB}", "\u{00AB} "]
                    suite.expect(!forbiddenFrench.contains(where: { value.contains($0) }),
                                 "MenuBarTrayAppearanceStrings.\(label) for fr obeys non-breaking French punctuation")
                }

                if label.hasSuffix("Format") {
                    let expectedArgs = TestFormat.parse(baseValue)?.arguments
                    let actualArgs = TestFormat.parse(value)?.arguments
                    suite.expect(expectedArgs != nil && expectedArgs == actualArgs,
                                 "MenuBarTrayAppearanceStrings.\(label) for \(language.rawValue) matches enUS format placeholders")
                }
            }
        }
    }
}
