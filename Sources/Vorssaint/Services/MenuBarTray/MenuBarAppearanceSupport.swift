// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

/// Fill style for the Menu Bar Appearance overlay tint.
enum MenuBarTintKind: String, CaseIterable, Codable, Sendable {
    case solid
    case gradient
}

/// Visual silhouette for the Menu Bar Appearance overlay.
enum MenuBarOverlayShape: String, CaseIterable, Codable, Sendable {
    case none
    case fullRounded
    case split
}

/// Snapshot of all Menu Bar Appearance settings loaded from `UserDefaults`.
struct MenuBarAppearanceConfig: Equatable, Sendable {
    static let defaultTintHex = "#1C1C1E"
    static let defaultTintEndHex = "#2C2C2E"
    static let defaultTintOpacity: Double = 0.35
    static let defaultBorderHex = "#FFFFFF"
    static let defaultBorderWidth: Double = 1.0
    static let defaultCornerRadius: Double = 10.0
    static let defaultScreenCornerRadius: Double = 12.0

    static let tintOpacityRange: ClosedRange<Double> = 0.0...0.85
    static let borderWidthRange: ClosedRange<Double> = 0.5...3.0
    static let cornerRadiusRange: ClosedRange<Double> = 2.0...16.0
    static let screenCornerRadiusRange: ClosedRange<Double> = 4.0...28.0

    var enabled: Bool = false
    var tintEnabled: Bool = false
    var tintKind: MenuBarTintKind = .solid
    var tintHex: String = defaultTintHex
    var tintEndHex: String = defaultTintEndHex
    var tintOpacity: Double = defaultTintOpacity
    var borderEnabled: Bool = false
    var borderHex: String = defaultBorderHex
    var borderWidth: Double = defaultBorderWidth
    var shadowEnabled: Bool = false
    var shape: MenuBarOverlayShape = .none
    var cornerRadius: Double = defaultCornerRadius
    var screenCorners: Bool = false
    var screenCornerRadius: Double = defaultScreenCornerRadius
    var rightClickToggle: Bool = false

    /// True when the overlay is enabled and at least one visible styling attribute is active.
    var hasVisibleStyling: Bool {
        enabled && (tintEnabled || borderEnabled || shadowEnabled || shape != .none || screenCorners)
    }

    static func load(from defaults: UserDefaults = .standard) -> MenuBarAppearanceConfig {
        let enabled = defaults.bool(forKey: DefaultsKey.menuBarTrayAppearanceEnabled)
        let tintEnabled = defaults.bool(forKey: DefaultsKey.menuBarTrayAppearanceTintEnabled)

        let tintKindRaw = defaults.string(forKey: DefaultsKey.menuBarTrayAppearanceTintKind) ?? MenuBarTintKind.solid.rawValue
        let tintKind = MenuBarTintKind(rawValue: tintKindRaw) ?? .solid

        let rawTintHex = defaults.string(forKey: DefaultsKey.menuBarTrayAppearanceTintHex) ?? defaultTintHex
        let tintHex = MenuBarHexColor.parse(rawTintHex)?.hexString ?? defaultTintHex

        let rawTintEndHex = defaults.string(forKey: DefaultsKey.menuBarTrayAppearanceTintEndHex) ?? defaultTintEndHex
        let tintEndHex = MenuBarHexColor.parse(rawTintEndHex)?.hexString ?? defaultTintEndHex

        let tintOpacity = clamp(
            doubleValue(in: defaults, key: DefaultsKey.menuBarTrayAppearanceTintOpacity, fallback: defaultTintOpacity),
            to: tintOpacityRange
        )

        let borderEnabled = defaults.bool(forKey: DefaultsKey.menuBarTrayAppearanceBorderEnabled)
        let rawBorderHex = defaults.string(forKey: DefaultsKey.menuBarTrayAppearanceBorderHex) ?? defaultBorderHex
        let borderHex = MenuBarHexColor.parse(rawBorderHex)?.hexString ?? defaultBorderHex

        let borderWidth = clamp(
            doubleValue(in: defaults, key: DefaultsKey.menuBarTrayAppearanceBorderWidth, fallback: defaultBorderWidth),
            to: borderWidthRange
        )

        let shadowEnabled = defaults.bool(forKey: DefaultsKey.menuBarTrayAppearanceShadowEnabled)

        let shapeRaw = defaults.string(forKey: DefaultsKey.menuBarTrayAppearanceShape) ?? MenuBarOverlayShape.none.rawValue
        let shape = MenuBarOverlayShape(rawValue: shapeRaw) ?? .none

        let cornerRadius = clamp(
            doubleValue(in: defaults, key: DefaultsKey.menuBarTrayAppearanceCornerRadius, fallback: defaultCornerRadius),
            to: cornerRadiusRange
        )

        let screenCorners = defaults.bool(forKey: DefaultsKey.menuBarTrayAppearanceScreenCorners)
        let screenCornerRadius = clamp(
            doubleValue(in: defaults, key: DefaultsKey.menuBarTrayAppearanceScreenCornerRadius, fallback: defaultScreenCornerRadius),
            to: screenCornerRadiusRange
        )

        let rightClickToggle = defaults.bool(forKey: DefaultsKey.menuBarTrayAppearanceRightClickToggle)

        return MenuBarAppearanceConfig(
            enabled: enabled,
            tintEnabled: tintEnabled,
            tintKind: tintKind,
            tintHex: tintHex,
            tintEndHex: tintEndHex,
            tintOpacity: tintOpacity,
            borderEnabled: borderEnabled,
            borderHex: borderHex,
            borderWidth: borderWidth,
            shadowEnabled: shadowEnabled,
            shape: shape,
            cornerRadius: cornerRadius,
            screenCorners: screenCorners,
            screenCornerRadius: screenCornerRadius,
            rightClickToggle: rightClickToggle
        )
    }

    private static func doubleValue(in defaults: UserDefaults, key: String, fallback: Double) -> Double {
        guard defaults.object(forKey: key) != nil else { return fallback }
        let value = defaults.double(forKey: key)
        return value.isFinite ? value : fallback
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

/// Pure sRGB hex color parser and serializer with transparent-color guard (#967).
struct MenuBarHexColor: Equatable, Sendable {
    let r: Double
    let g: Double
    let b: Double
    let a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = min(max(r, 0.0), 1.0)
        self.g = min(max(g, 0.0), 1.0)
        self.b = min(max(b, 0.0), 1.0)
        self.a = min(max(a, 0.0), 1.0)
    }

    /// Parses `#RRGGBB`, `RRGGBB`, `#RRGGBBAA`, or `RRGGBBAA`. Rejects invalid lengths and characters.
    static func parse(_ hex: String) -> MenuBarHexColor? {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let digits: Substring
        if trimmed.hasPrefix("#") {
            digits = trimmed.dropFirst()
        } else {
            digits = trimmed[...]
        }

        guard digits.count == 6 || digits.count == 8 else { return nil }
        guard digits.allSatisfy({ ch in
            (ch >= "0" && ch <= "9")
                || (ch >= "a" && ch <= "f")
                || (ch >= "A" && ch <= "F")
        }) else {
            return nil
        }

        guard let raw = UInt64(digits, radix: 16) else { return nil }
        if digits.count == 6 {
            let red = Double((raw >> 16) & 0xFF) / 255.0
            let green = Double((raw >> 8) & 0xFF) / 255.0
            let blue = Double(raw & 0xFF) / 255.0
            return MenuBarHexColor(r: red, g: green, b: blue, a: 1.0)
        } else {
            let red = Double((raw >> 24) & 0xFF) / 255.0
            let green = Double((raw >> 16) & 0xFF) / 255.0
            let blue = Double((raw >> 8) & 0xFF) / 255.0
            let alpha = Double(raw & 0xFF) / 255.0
            return MenuBarHexColor(r: red, g: green, b: blue, a: alpha)
        }
    }

    /// Uppercase `#RRGGBB` string representation.
    var hexString: String {
        let red = Int((min(max(r, 0.0), 1.0) * 255.0).rounded())
        let green = Int((min(max(g, 0.0), 1.0) * 255.0).rounded())
        let blue = Int((min(max(b, 0.0), 1.0) * 255.0).rounded())
        return String(
            format: "#%02X%02X%02X",
            locale: Locale(identifier: "en_US_POSIX"),
            red, green, blue
        )
    }

    /// Converts to an sRGB `NSColor`.
    var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    /// Converts an `NSColor` to sRGB, guarding against failed conversions and transparent colors (#967).
    static func fromNSColor(_ color: NSColor) -> MenuBarHexColor? {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        let alpha = Double(srgb.alphaComponent)
        guard alpha.isFinite, alpha > 0.001 else { return nil }

        let red = Double(srgb.redComponent)
        let green = Double(srgb.greenComponent)
        let blue = Double(srgb.blueComponent)
        guard red.isFinite, green.isFinite, blue.isFinite else { return nil }

        return MenuBarHexColor(r: red, g: green, b: blue, a: alpha)
    }
}

/// Pure display geometry for the Menu Bar overlay strip, split segments, and bottom screen corner masks (#960).
struct MenuBarOverlayGeometry: Equatable, Sendable {
    static let minimumBarHeight: CGFloat = 24.0
    static let splitOuterInset: CGFloat = 4.0
    static let splitNotchPadding: CGFloat = 4.0
    static let splitCenterHalfGap: CGFloat = 6.0

    let barFrame: CGRect
    let leftSegment: CGRect?
    let rightSegment: CGRect?
    let bottomLeftCorner: CGRect?
    let bottomRightCorner: CGRect?

    static func compute(
        screenFrame: CGRect,
        visibleFrame: CGRect,
        notchWidth: CGFloat,
        shape: MenuBarOverlayShape,
        cornerRadius: CGFloat,
        screenCorners: Bool,
        screenCornerRadius: CGFloat
    ) -> MenuBarOverlayGeometry {
        guard screenFrame.width > 0, screenFrame.height > 0 else {
            return MenuBarOverlayGeometry(
                barFrame: .zero,
                leftSegment: nil,
                rightSegment: nil,
                bottomLeftCorner: nil,
                bottomRightCorner: nil
            )
        }

        let topStrip = max(0, screenFrame.maxY - visibleFrame.maxY)
        let barHeight = min(screenFrame.height, max(minimumBarHeight, topStrip))
        let barFrame = CGRect(
            x: screenFrame.minX,
            y: screenFrame.maxY - barHeight,
            width: screenFrame.width,
            height: barHeight
        )

        let leftSegment: CGRect?
        let rightSegment: CGRect?

        if shape == .split {
            let clampedNotch = max(0, min(notchWidth, screenFrame.width * 0.5))
            let halfGap: CGFloat = clampedNotch > 0
                ? (clampedNotch / 2.0) + splitNotchPadding
                : splitCenterHalfGap

            let leftMinX = barFrame.minX + splitOuterInset
            let leftMaxX = barFrame.midX - halfGap
            let leftWidth = max(0, leftMaxX - leftMinX)

            let rightMinX = barFrame.midX + halfGap
            let rightMaxX = barFrame.maxX - splitOuterInset
            let rightWidth = max(0, rightMaxX - rightMinX)

            leftSegment = leftWidth > 0
                ? CGRect(x: leftMinX, y: barFrame.minY, width: leftWidth, height: barFrame.height)
                : nil
            rightSegment = rightWidth > 0
                ? CGRect(x: rightMinX, y: barFrame.minY, width: rightWidth, height: barFrame.height)
                : nil
        } else {
            leftSegment = nil
            rightSegment = nil
        }

        let bottomLeftCorner: CGRect?
        let bottomRightCorner: CGRect?

        if screenCorners {
            let maxDimensionRadius = min(screenFrame.width / 2.0, screenFrame.height / 2.0)
            let requested = max(CGFloat(MenuBarAppearanceConfig.screenCornerRadiusRange.lowerBound),
                                min(CGFloat(MenuBarAppearanceConfig.screenCornerRadiusRange.upperBound),
                                    screenCornerRadius))
            let clampedRadius = min(requested, maxDimensionRadius)
            if clampedRadius > 0 {
                bottomLeftCorner = CGRect(
                    x: screenFrame.minX,
                    y: screenFrame.minY,
                    width: clampedRadius,
                    height: clampedRadius
                )
                bottomRightCorner = CGRect(
                    x: screenFrame.maxX - clampedRadius,
                    y: screenFrame.minY,
                    width: clampedRadius,
                    height: clampedRadius
                )
            } else {
                bottomLeftCorner = nil
                bottomRightCorner = nil
            }
        } else {
            bottomLeftCorner = nil
            bottomRightCorner = nil
        }

        return MenuBarOverlayGeometry(
            barFrame: barFrame,
            leftSegment: leftSegment,
            rightSegment: rightSegment,
            bottomLeftCorner: bottomLeftCorner,
            bottomRightCorner: bottomRightCorner
        )
    }
}

/// Lightweight zero-capture wallpaper signature derived from file path, mtime, and appearance (#1037).
enum MenuBarWallpaperSignature {
    static func signature(imageURL: URL?, modifiedAt: Date?, isDarkAppearance: Bool) -> String {
        let path = imageURL?.path ?? "none"
        let timestamp: String
        if let modifiedAt, modifiedAt.timeIntervalSince1970.isFinite {
            timestamp = String(
                format: "%.3f",
                locale: Locale(identifier: "en_US_POSIX"),
                modifiedAt.timeIntervalSince1970
            )
        } else {
            timestamp = "0"
        }
        let appearance = isDarkAppearance ? "dark" : "light"
        return "\(path)|\(timestamp)|\(appearance)"
    }
}

/// Pure policy helpers for Menu Bar Appearance overlay visibility (#975) and right-click hit testing (#893).
enum MenuBarAppearanceSupport {
    /// Returns `false` whenever no visible styling is enabled or the display is in full screen (#975).
    static func shouldShowOverlay(
        config: MenuBarAppearanceConfig,
        isFullscreen: Bool,
        screensHaveSeparateSpaces: Bool
    ) -> Bool {
        _ = screensHaveSeparateSpaces
        guard config.hasVisibleStyling else { return false }
        return !isFullscreen
    }

    /// Returns `true` when a right-click lands inside an unoccupied region of the top menu bar strip (#893).
    static func isEmptyMenuBarRightClick(
        location: CGPoint,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        notchWidth: CGFloat,
        occupiedFrames: [CGRect]
    ) -> Bool {
        guard screenFrame.width > 0, screenFrame.height > 0 else { return false }
        let barHeight = min(screenFrame.height, max(MenuBarOverlayGeometry.minimumBarHeight, screenFrame.maxY - visibleFrame.maxY))
        let barFrame = CGRect(
            x: screenFrame.minX,
            y: screenFrame.maxY - barHeight,
            width: screenFrame.width,
            height: barHeight
        )
        guard barFrame.contains(location) else { return false }

        // Ignore the Apple menu / left-edge system zone.
        let appleMenuZone = CGRect(x: barFrame.minX, y: barFrame.minY, width: 44, height: barFrame.height)
        if appleMenuZone.contains(location) {
            return false
        }

        // Ignore clicks inside the camera notch cutout when present.
        let clampedNotch = max(0, min(notchWidth, screenFrame.width * 0.5))
        if clampedNotch > 0 {
            let notchRect = CGRect(
                x: barFrame.midX - (clampedNotch / 2.0),
                y: barFrame.minY,
                width: clampedNotch,
                height: barFrame.height
            )
            if notchRect.contains(location) {
                return false
            }
        }

        for frame in occupiedFrames where !frame.isEmpty {
            if frame.insetBy(dx: -2, dy: -2).contains(location) {
                return false
            }
        }

        return true
    }
}
