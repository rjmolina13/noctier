// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation
import SwiftUI

/// Per-element visual style for a menu bar stat block.
enum MenuBarElementStyle: String, CaseIterable, Codable {
    case auto
    case stacked
    case verticalBar
    case verticalLabelRates
    case compactRates
    case ratesOnly
    case batteryPill
    case batteryIconPercent
    case batteryIconOnly
    case batteryPercentOnly
    case powerSigned
    case powerBatteryFlow
    case powerSystemOnly

    static func availableStyles(for metricRawValue: String) -> [MenuBarElementStyle] {
        switch metricRawValue {
        case "cpu", "gpu", "memory", "diskUsage":
            return [.auto, .stacked, .verticalBar]
        case "network", "diskActivity":
            return [.auto, .verticalLabelRates, .compactRates, .ratesOnly]
        case "battery":
            return [.auto, .batteryPill, .batteryIconPercent, .stacked, .batteryIconOnly, .batteryPercentOnly]
        case "power":
            return [.auto, .powerSigned, .powerBatteryFlow, .powerSystemOnly]
        default:
            return [.auto, .stacked]
        }
    }
}

/// Optional vertical divider drawn immediately before a menu bar stat element.
enum MenuBarDividerStyle: String, CaseIterable, Codable {
    case none
    case single
    case double
}

/// Selectable font family for menu bar monitor stats.
enum MenuBarFontFamily: String, CaseIterable {
    case auto
    case system
    case monospaced
    case rounded
    case condensed
    case serif
    case helveticaNeue
    case avenirNext
    case menlo

    static func sanitized(_ raw: String?) -> MenuBarFontFamily {
        guard let raw, let family = MenuBarFontFamily(rawValue: raw) else { return .auto }
        return family
    }

    func nsFont(size: CGFloat, weight: NSFont.Weight, monospacedDefault: Bool) -> NSFont {
        switch self {
        case .auto:
            return monospacedDefault
                ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
                : NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        case .system:
            return NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        case .monospaced:
            return NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .rounded:
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            if let desc = base.fontDescriptor.withDesign(.rounded),
               let font = NSFont(descriptor: desc, size: size) {
                return font
            }
            return base
        case .condensed:
            return NSFont.systemFont(ofSize: size, weight: weight, width: .condensed)
        case .serif:
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            if let desc = base.fontDescriptor.withDesign(.serif),
               let font = NSFont(descriptor: desc, size: size) {
                return font
            }
            return base
        case .helveticaNeue:
            return namedFont(family: "Helvetica Neue", size: size, weight: weight)
        case .avenirNext:
            return namedFont(family: "Avenir Next", size: size, weight: weight)
        case .menlo:
            return namedFont(family: "Menlo", size: size, weight: weight)
        }
    }

    func swiftUIFont(size: CGFloat, weight: Font.Weight, monospacedDefault: Bool) -> Font {
        switch self {
        case .auto:
            return .system(size: size, weight: weight, design: monospacedDefault ? .monospaced : .default)
        case .system:
            return .system(size: size, weight: weight, design: .default)
        case .monospaced:
            return .system(size: size, weight: weight, design: .monospaced)
        case .rounded:
            return .system(size: size, weight: weight, design: .rounded)
        case .condensed:
            return .system(size: size, weight: weight, design: .default).width(.condensed)
        case .serif:
            return .system(size: size, weight: weight, design: .serif)
        case .helveticaNeue:
            return .custom("Helvetica Neue", size: size).weight(weight)
        case .avenirNext:
            return .custom("Avenir Next", size: size).weight(weight)
        case .menlo:
            return .custom("Menlo", size: size).weight(weight)
        }
    }

    private func namedFont(family: String, size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: family,
            .traits: [NSFontDescriptor.TraitKey.weight: weight],
        ])
        if let font = NSFont(descriptor: descriptor, size: size) {
            return font
        }
        return NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    }
}

/// Selectable font weight (style) for menu bar monitor stats.
enum MenuBarFontWeight: String, CaseIterable {
    case auto
    case ultraLight
    case light
    case regular
    case medium
    case semibold
    case bold

    static func sanitized(_ raw: String?) -> MenuBarFontWeight {
        guard let raw, let weight = MenuBarFontWeight(rawValue: raw) else { return .auto }
        return weight
    }

    func nsWeight(fallback: NSFont.Weight) -> NSFont.Weight {
        switch self {
        case .auto: return fallback
        case .ultraLight: return .ultraLight
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        }
    }

    func swiftUIWeight(fallback: Font.Weight) -> Font.Weight {
        switch self {
        case .auto: return fallback
        case .ultraLight: return .ultraLight
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        }
    }
}

/// Resolved menu bar typography settings for both AppKit and SwiftUI rendering.
struct MenuBarTypography: Equatable {
    let valueFamily: MenuBarFontFamily
    let valueWeight: MenuBarFontWeight
    /// `0` means use each block's automatic default size.
    let valueFontSize: Double
    let labelFamily: MenuBarFontFamily
    let labelWeight: MenuBarFontWeight
    /// `0` means use each block's automatic default size.
    let labelFontSize: Double
    /// `true` dynamically adapts vertical spacing between label and value.
    let labelValueSpacingAuto: Bool
    /// Manual spacing in points (`-4.0...4.0`) between label and value when `labelValueSpacingAuto` is `false`.
    let labelValueSpacing: Double

    init(valueFamily: MenuBarFontFamily = .auto,
         valueWeight: MenuBarFontWeight = .auto,
         valueFontSize: Double = 0.0,
         labelFamily: MenuBarFontFamily = .auto,
         labelWeight: MenuBarFontWeight = .auto,
         labelFontSize: Double = 0.0,
         labelValueSpacingAuto: Bool = true,
         labelValueSpacing: Double = 0.0) {
        self.valueFamily = valueFamily
        self.valueWeight = valueWeight
        self.valueFontSize = valueFontSize
        self.labelFamily = labelFamily
        self.labelWeight = labelWeight
        self.labelFontSize = labelFontSize
        self.labelValueSpacingAuto = labelValueSpacingAuto
        self.labelValueSpacing = labelValueSpacing
    }

    static let valueSizeRange: ClosedRange<Double> = 8.0...15.0
    static let labelSizeRange: ClosedRange<Double> = 5.0...10.0
    static let labelValueSpacingRange: ClosedRange<Double> = -4.0...4.0
    static let sizeStep: Double = 0.5

    var isCustom: Bool {
        valueFamily != .auto || valueWeight != .auto || valueFontSize > 0
            || labelFamily != .auto || labelWeight != .auto || labelFontSize > 0
            || !labelValueSpacingAuto
    }

    var cacheKey: String {
        "\(valueFamily.rawValue)|\(valueWeight.rawValue)|\(valueFontSize)|\(labelFamily.rawValue)|\(labelWeight.rawValue)|\(labelFontSize)|\(labelValueSpacingAuto)|\(labelValueSpacing)"
    }

    static func sanitizedValueSize(_ raw: Double) -> Double {
        guard raw.isFinite, raw > 0 else { return 0 }
        let clamped = min(valueSizeRange.upperBound, max(valueSizeRange.lowerBound, raw))
        return (clamped * 2).rounded() / 2
    }

    static func sanitizedLabelSize(_ raw: Double) -> Double {
        guard raw.isFinite, raw > 0 else { return 0 }
        let clamped = min(labelSizeRange.upperBound, max(labelSizeRange.lowerBound, raw))
        return (clamped * 2).rounded() / 2
    }

    static func sanitizedLabelValueSpacing(_ raw: Double) -> Double {
        guard raw.isFinite else { return 0 }
        let clamped = min(labelValueSpacingRange.upperBound, max(labelValueSpacingRange.lowerBound, raw))
        return (clamped * 2).rounded() / 2
    }

    static func current(in defaults: UserDefaults = .standard) -> MenuBarTypography {
        let spacingAuto = defaults.object(forKey: DefaultsKey.menuBarLabelValueSpacingAuto) == nil
            ? true
            : defaults.bool(forKey: DefaultsKey.menuBarLabelValueSpacingAuto)
        return MenuBarTypography(
            valueFamily: MenuBarFontFamily.sanitized(defaults.string(forKey: DefaultsKey.menuBarFontFamily)),
            valueWeight: MenuBarFontWeight.sanitized(defaults.string(forKey: DefaultsKey.menuBarFontWeight)),
            valueFontSize: sanitizedValueSize(defaults.double(forKey: DefaultsKey.menuBarValueFontSize)),
            labelFamily: MenuBarFontFamily.sanitized(defaults.string(forKey: DefaultsKey.menuBarLabelFontFamily)),
            labelWeight: MenuBarFontWeight.sanitized(defaults.string(forKey: DefaultsKey.menuBarLabelFontWeight)),
            labelFontSize: sanitizedLabelSize(defaults.double(forKey: DefaultsKey.menuBarLabelFontSize)),
            labelValueSpacingAuto: spacingAuto,
            labelValueSpacing: sanitizedLabelValueSpacing(defaults.double(forKey: DefaultsKey.menuBarLabelValueSpacing))
        )
    }

    static func reset(in defaults: UserDefaults = .standard) {
        defaults.set(MenuBarFontFamily.auto.rawValue, forKey: DefaultsKey.menuBarFontFamily)
        defaults.set(MenuBarFontWeight.auto.rawValue, forKey: DefaultsKey.menuBarFontWeight)
        defaults.set(0.0, forKey: DefaultsKey.menuBarValueFontSize)
        defaults.set(MenuBarFontFamily.auto.rawValue, forKey: DefaultsKey.menuBarLabelFontFamily)
        defaults.set(MenuBarFontWeight.auto.rawValue, forKey: DefaultsKey.menuBarLabelFontWeight)
        defaults.set(0.0, forKey: DefaultsKey.menuBarLabelFontSize)
        defaults.set(true, forKey: DefaultsKey.menuBarLabelValueSpacingAuto)
        defaults.set(0.0, forKey: DefaultsKey.menuBarLabelValueSpacing)
    }

    /// Computes vertical gap (in points, relative to line-box heights) between
    /// a stacked label and value for AppKit rendering.
    func resolvedAppKitLabelValueGap(labelHeight: CGFloat,
                                     valueHeight: CGFloat,
                                     blockHeight: CGFloat) -> CGFloat {
        if !labelValueSpacingAuto {
            return CGFloat(labelValueSpacing)
        }
        let slack = blockHeight - labelHeight - valueHeight
        return max(-3.5, min(1.5, slack * 0.45))
    }

    /// Computes vertical `VStack` spacing between label and value for SwiftUI
    /// preview rendering, mirroring `resolvedAppKitLabelValueGap`.
    func resolvedSwiftUILabelValueSpacing(labelBaseSize: CGFloat,
                                          valueBaseSize: CGFloat,
                                          blockHeight: CGFloat = 21.0,
                                          defaultSpacing: CGFloat = -1.0) -> CGFloat {
        if !labelValueSpacingAuto {
            return CGFloat(labelValueSpacing)
        }
        guard isCustom else { return defaultSpacing }
        let approxLabelH = resolvedLabelSize(base: labelBaseSize) * 1.2
        let approxValueH = resolvedValueSize(base: valueBaseSize) * 1.2
        let slack = blockHeight - approxLabelH - approxValueH
        return max(-3.5, min(1.5, slack * 0.45))
    }

    func resolvedValueSize(base: CGFloat) -> CGFloat {
        valueFontSize > 0 ? CGFloat(valueFontSize) : base
    }

    func resolvedLabelSize(base: CGFloat) -> CGFloat {
        labelFontSize > 0 ? CGFloat(labelFontSize) : base
    }

    func resolvedRateSize(base: CGFloat) -> CGFloat {
        guard valueFontSize > 0 else { return base }
        let scaled = CGFloat(valueFontSize) * (base / 12.0)
        return min(11.5, max(7.0, (scaled * 2).rounded() / 2))
    }

    func labelNSFont(baseSize: CGFloat, baseWeight: NSFont.Weight) -> NSFont {
        let size = resolvedLabelSize(base: baseSize)
        let resolvedWeight = labelWeight.nsWeight(fallback: baseWeight)
        return labelFamily == .auto
            ? NSFont.systemFont(ofSize: size, weight: resolvedWeight)
            : labelFamily.nsFont(size: size, weight: resolvedWeight, monospacedDefault: false)
    }

    func valueNSFont(baseSize: CGFloat, baseWeight: NSFont.Weight, monospacedDefault: Bool = false) -> NSFont {
        let size = resolvedValueSize(base: baseSize)
        let resolvedWeight = valueWeight.nsWeight(fallback: baseWeight)
        return valueFamily.nsFont(size: size, weight: resolvedWeight, monospacedDefault: monospacedDefault)
    }

    func rateNSFont(baseSize: CGFloat, baseWeight: NSFont.Weight, monospacedDefault: Bool = true) -> NSFont {
        let size = resolvedRateSize(base: baseSize)
        let resolvedWeight = valueWeight.nsWeight(fallback: baseWeight)
        return valueFamily.nsFont(size: size, weight: resolvedWeight, monospacedDefault: monospacedDefault)
    }

    func labelSwiftUIFont(baseSize: CGFloat, baseWeight: Font.Weight) -> Font {
        let size = resolvedLabelSize(base: baseSize)
        let resolvedWeight = labelWeight.swiftUIWeight(fallback: baseWeight)
        return labelFamily.swiftUIFont(size: size, weight: resolvedWeight, monospacedDefault: false)
    }

    func valueSwiftUIFont(baseSize: CGFloat, baseWeight: Font.Weight, monospacedDefault: Bool = false) -> Font {
        let size = resolvedValueSize(base: baseSize)
        let resolvedWeight = valueWeight.swiftUIWeight(fallback: baseWeight)
        return valueFamily.swiftUIFont(size: size, weight: resolvedWeight, monospacedDefault: monospacedDefault)
    }

    func rateSwiftUIFont(baseSize: CGFloat, baseWeight: Font.Weight, monospacedDefault: Bool = true) -> Font {
        let size = resolvedRateSize(base: baseSize)
        let resolvedWeight = valueWeight.swiftUIWeight(fallback: baseWeight)
        return valueFamily.swiftUIFont(size: size, weight: resolvedWeight, monospacedDefault: monospacedDefault)
    }
}

/// Per-element overrides stored as JSON under `DefaultsKey.menuBarElementConfigs`.
struct MenuBarElementConfig: Codable, Equatable {
    var style: MenuBarElementStyle?
    var customLabel: String?
    var showLabel: Bool?
    var dividerBefore: MenuBarDividerStyle?
    var trailingGap: Double?
    var verticalOffset: Double?

    var isEmpty: Bool {
        (style == nil || style == .auto)
            && (customLabel == nil || customLabel?.isEmpty == true)
            && (showLabel == nil || showLabel == true)
            && (dividerBefore == nil || dividerBefore == MenuBarDividerStyle.none)
            && trailingGap == nil
            && verticalOffset == nil
    }
}

/// Storage, sanitization, and preset helpers for customizable iStat-style menu
/// bar stats, dynamic spacing, icon spacing, vertical alignment, and typography.
enum MenuBarCustomStatsSupport {
    static let defaultCustomSpacing: Double = 6.0
    static let defaultIconSpacing: Double = 4.0
    static let spacingRange: ClosedRange<Double> = 0.0...20.0
    static let spacingStep: Double = 0.5
    static let verticalOffsetRange: ClosedRange<Double> = -4.0...4.0
    static let verticalOffsetStep: Double = 0.5
    static let maxCustomLabelLength = 4

    /// Menu bar status font box midpoint (`(ascender 11.21 + descender -2.45) / 2`)
    /// so every block attachment centers optically on the same horizontal axis
    /// regardless of its rendered height (20–24 pt).
    static let menuBarMidline: CGFloat = 4.4

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: DefaultsKey.menuBarCustomStats)
    }

    static func isDynamicSpacingEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: DefaultsKey.menuBarDynamicSpacing)
    }

    static func isCustomIconSpacingEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: DefaultsKey.menuBarCustomIconSpacing)
    }

    static func iconSpacing(in defaults: UserDefaults = .standard) -> Double {
        guard defaults.object(forKey: DefaultsKey.menuBarIconSpacing) != nil else {
            return defaultIconSpacing
        }
        return sanitizedSpacing(defaults.double(forKey: DefaultsKey.menuBarIconSpacing))
    }

    static func isVerticalOffsetAuto(in defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: DefaultsKey.menuBarVerticalOffsetAuto) != nil else {
            return true
        }
        return defaults.bool(forKey: DefaultsKey.menuBarVerticalOffsetAuto)
    }

    static func sanitizedVerticalOffset(_ value: Double) -> Double {
        guard value.isFinite else { return 0.0 }
        let clamped = min(verticalOffsetRange.upperBound, max(verticalOffsetRange.lowerBound, value))
        return (clamped * 2).rounded() / 2
    }

    static func globalVerticalOffset(in defaults: UserDefaults = .standard) -> Double {
        guard !isVerticalOffsetAuto(in: defaults) else { return 0.0 }
        return sanitizedVerticalOffset(defaults.double(forKey: DefaultsKey.menuBarVerticalOffset))
    }

    /// Computes optically centered `NSTextAttachment.bounds.origin.y` for any
    /// rendered menu bar block image, applying the global vertical offset.
    static func attachmentY(imageHeight: CGFloat,
                            legacyNudge: CGFloat,
                            in defaults: UserDefaults = .standard) -> CGFloat {
        menuBarMidline - imageHeight / 2.0 + legacyNudge + CGFloat(globalVerticalOffset(in: defaults))
    }

    static func sanitizedSpacing(_ value: Double) -> Double {
        guard value.isFinite else { return defaultCustomSpacing }
        let clamped = min(spacingRange.upperBound, max(spacingRange.lowerBound, value))
        return (clamped * 2).rounded() / 2
    }

    static func customSpacing(in defaults: UserDefaults = .standard) -> Double {
        guard defaults.object(forKey: DefaultsKey.menuBarCustomSpacing) != nil else {
            return defaultCustomSpacing
        }
        return sanitizedSpacing(defaults.double(forKey: DefaultsKey.menuBarCustomSpacing))
    }

    static func sanitizedLabel(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxCustomLabelLength))
    }

    static func sanitizedTrailingGap(_ value: Double?) -> Double? {
        guard let value else { return nil }
        return sanitizedSpacing(value)
    }

    static func sanitizedElementVerticalOffset(_ value: Double?) -> Double? {
        guard let value else { return nil }
        return sanitizedVerticalOffset(value)
    }

    static func sanitizedConfig(_ config: MenuBarElementConfig,
                                for metricRawValue: String) -> MenuBarElementConfig {
        let allowed = Set(MenuBarElementStyle.availableStyles(for: metricRawValue))
        var clean = MenuBarElementConfig()
        if let style = config.style, style != .auto, allowed.contains(style) {
            clean.style = style
        }
        clean.customLabel = sanitizedLabel(config.customLabel)
        if config.showLabel == false {
            clean.showLabel = false
        }
        if let divider = config.dividerBefore, divider != .none {
            clean.dividerBefore = divider
        }
        clean.trailingGap = sanitizedTrailingGap(config.trailingGap)
        clean.verticalOffset = sanitizedElementVerticalOffset(config.verticalOffset)
        return clean
    }

    static func decodeConfigs(from raw: String?) -> [String: MenuBarElementConfig] {
        guard let raw, !raw.isEmpty, let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: MenuBarElementConfig].self, from: data)
        else { return [:] }
        var result: [String: MenuBarElementConfig] = [:]
        for (key, value) in decoded {
            let clean = sanitizedConfig(value, for: key)
            if !clean.isEmpty {
                result[key] = clean
            }
        }
        return result
    }

    static func encodeConfigs(_ configs: [String: MenuBarElementConfig]) -> String {
        var cleanMap: [String: MenuBarElementConfig] = [:]
        for (key, value) in configs {
            let clean = sanitizedConfig(value, for: key)
            if !clean.isEmpty {
                cleanMap[key] = clean
            }
        }
        guard !cleanMap.isEmpty else { return "{}" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(cleanMap),
              let text = String(data: data, encoding: .utf8)
        else { return "{}" }
        return text
    }

    static func configs(in defaults: UserDefaults = .standard) -> [String: MenuBarElementConfig] {
        decodeConfigs(from: defaults.string(forKey: DefaultsKey.menuBarElementConfigs))
    }

    static func config(for metricRawValue: String,
                       in defaults: UserDefaults = .standard) -> MenuBarElementConfig {
        configs(in: defaults)[metricRawValue] ?? MenuBarElementConfig()
    }

    static func setConfig(_ config: MenuBarElementConfig,
                          for metricRawValue: String,
                          in defaults: UserDefaults = .standard) {
        var all = configs(in: defaults)
        let clean = sanitizedConfig(config, for: metricRawValue)
        if clean.isEmpty {
            all.removeValue(forKey: metricRawValue)
        } else {
            all[metricRawValue] = clean
        }
        defaults.set(encodeConfigs(all), forKey: DefaultsKey.menuBarElementConfigs)
    }

    static func resetElementConfigs(in defaults: UserDefaults = .standard) {
        defaults.set("{}", forKey: DefaultsKey.menuBarElementConfigs)
    }

    static func effectiveStyle(for metricRawValue: String,
                               customStatsEnabled: Bool,
                               globalAppearance: MenuBarMetricAppearance,
                               config: MenuBarElementConfig) -> MenuBarElementStyle {
        if let chosen = config.style, chosen != .auto {
            return chosen
        }
        if customStatsEnabled {
            switch metricRawValue {
            case "network", "diskActivity":
                return .verticalLabelRates
            case "battery":
                return .batteryPill
            case "power":
                return .powerSigned
            case "cpu", "gpu", "memory", "diskUsage":
                return globalAppearance == .bars ? .verticalBar : .stacked
            default:
                return .stacked
            }
        }
        switch metricRawValue {
        case "cpu", "gpu", "memory", "diskUsage":
            return globalAppearance == .bars ? .verticalBar : .stacked
        case "network", "diskActivity":
            return .compactRates
        case "battery":
            return .batteryIconPercent
        case "power":
            return .powerSigned
        default:
            return .stacked
        }
    }

    /// Formats the menu bar Power readout with clear charging vs discharging
    /// distinction:
    /// - `.auto` / `.powerSigned`: `"100W"` while charging (adapter input or
    ///   system draw), `"15W"` on AC, `"-42W"` while discharging on battery.
    /// - `.powerBatteryFlow`: signed net battery flow (`"+82W"` / `"-42W"` / `"0W"`).
    /// - `.powerSystemOnly`: classic unsigned system draw (`"42W"`).
    static func powerMenuBarValue(systemWatts: Double?,
                                  adapterWatts: Double?,
                                  batteryWatts: Double?,
                                  isCharging: Bool,
                                  externalConnected: Bool,
                                  hasBattery: Bool,
                                  style: MenuBarElementStyle = .auto) -> String? {
        func roundedInt(_ raw: Double) -> Int {
            Int(raw.rounded())
        }
        switch style {
        case .powerSystemOnly:
            guard let systemWatts else { return nil }
            return "\(max(0, roundedInt(systemWatts)))W"
        case .powerBatteryFlow:
            if hasBattery, let batteryWatts {
                let watts = roundedInt(batteryWatts)
                if watts > 0 { return "+\(watts)W" }
                if watts < 0 { return "\(watts)W" }
                return "0W"
            }
            guard let systemWatts else { return nil }
            return "\(max(0, roundedInt(systemWatts)))W"
        default:
            let discharging = hasBattery
                && (!externalConnected || (!isCharging && (batteryWatts ?? 0) < -0.5))
            if discharging {
                guard let draw = systemWatts ?? batteryWatts.map(abs) else { return nil }
                let watts = max(0, roundedInt(draw))
                return watts == 0 ? "0W" : "-\(watts)W"
            }
            if isCharging {
                guard let input = adapterWatts ?? systemWatts ?? batteryWatts else { return nil }
                return "\(max(0, roundedInt(input)))W"
            }
            guard let load = systemWatts ?? adapterWatts else { return nil }
            return "\(max(0, roundedInt(load)))W"
        }
    }

    static func defaultLabel(for metricRawValue: String, customStatsEnabled: Bool) -> String {
        switch metricRawValue {
        case "cpu": return "CPU"
        case "gpu": return "GPU"
        case "memory": return customStatsEnabled ? "MEM" : "RAM"
        case "diskUsage": return "DSK"
        case "diskActivity": return "SSD"
        case "network": return "NET"
        case "battery", "batteryTime": return "BAT"
        case "power": return "PWR"
        case "fanSpeed": return "RPM"
        default: return ""
        }
    }

    static func resolvedLabel(for metricRawValue: String,
                              fallback: String,
                              customStatsEnabled: Bool,
                              config: MenuBarElementConfig) -> String? {
        if config.showLabel == false { return nil }
        if let custom = sanitizedLabel(config.customLabel) { return custom }
        let preferred = defaultLabel(for: metricRawValue, customStatsEnabled: customStatsEnabled)
        return preferred.isEmpty ? fallback : preferred
    }

    /// Configures the combined iStat-style menu bar strip:
    /// CPU, GPU, MEM, vertical SSD rates, vertical NET rates, double-bar
    /// divider and proportional Battery pill with 6 pt custom spacing.
    static func applyCompactStatsPreset(in defaults: UserDefaults = .standard,
                                        hasInternalBattery: Bool = true) {
        defaults.set(true, forKey: DefaultsKey.menuBarCustomStats)
        defaults.set(false, forKey: DefaultsKey.menuBarSeparateMetrics)
        defaults.set("values", forKey: DefaultsKey.menuBarMetricAppearance)
        defaults.set("custom", forKey: DefaultsKey.menuBarMetricSpacing)
        defaults.set(6.0, forKey: DefaultsKey.menuBarCustomSpacing)
        defaults.set(true, forKey: DefaultsKey.menuBarDynamicSpacing)

        let enabledKeys: Set<String> = hasInternalBattery
            ? [DefaultsKey.menuBarCPU, DefaultsKey.menuBarGPU, DefaultsKey.menuBarMemory,
               DefaultsKey.menuBarDiskActivity, DefaultsKey.menuBarNetwork, DefaultsKey.menuBarBattery]
            : [DefaultsKey.menuBarCPU, DefaultsKey.menuBarGPU, DefaultsKey.menuBarMemory,
               DefaultsKey.menuBarDiskActivity, DefaultsKey.menuBarNetwork]
        let allMetricKeys = [
            DefaultsKey.menuBarCPU, DefaultsKey.menuBarGPU, DefaultsKey.menuBarMemory,
            DefaultsKey.menuBarCPUTemperature, DefaultsKey.menuBarGPUTemperature,
            DefaultsKey.menuBarBatteryTemperature, DefaultsKey.menuBarNetwork,
            DefaultsKey.menuBarDiskUsage, DefaultsKey.menuBarDiskActivity,
            DefaultsKey.menuBarBattery, DefaultsKey.menuBarBatteryTime,
            DefaultsKey.menuBarPeripheralBattery, DefaultsKey.menuBarPower,
            DefaultsKey.menuBarFanSpeed, DefaultsKey.menuBarConnectedDevices,
        ]
        for key in allMetricKeys {
            defaults.set(enabledKeys.contains(key), forKey: key)
        }

        let leadingOrder = ["cpu", "gpu", "memory", "diskActivity", "network", "battery"]
        let remaining = Defaults.defaultMenuBarMetricOrder.filter { !leadingOrder.contains($0) }
        defaults.set((leadingOrder + remaining).joined(separator: ","),
                     forKey: DefaultsKey.menuBarMetricOrder)

        var elementConfigs: [String: MenuBarElementConfig] = [
            "memory": MenuBarElementConfig(style: .stacked, customLabel: "MEM"),
            "diskActivity": MenuBarElementConfig(style: .verticalLabelRates, customLabel: "SSD"),
            "network": MenuBarElementConfig(style: .verticalLabelRates, customLabel: "NET"),
        ]
        if hasInternalBattery {
            elementConfigs["battery"] = MenuBarElementConfig(style: .batteryPill, dividerBefore: .double)
        }
        defaults.set(encodeConfigs(elementConfigs), forKey: DefaultsKey.menuBarElementConfigs)
    }
}
