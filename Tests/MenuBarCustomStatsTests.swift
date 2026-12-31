// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Verifies the customizable iStat-style menu bar stats model, dynamic spacing,
/// custom icon spacing, typography controls, global and per-element spacing,
/// preset configuration, backup round-trip, and 18-locale string coverage.
enum MenuBarCustomStatsTests {
    static func run(_ suite: TestSuite) {
        let domain = "com.noctier.tests.menu-bar-custom-stats"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        defer { defaults.removePersistentDomain(forName: domain) }

        spacingContracts(suite)
        dynamicAndIconSpacingContracts(suite, defaults: defaults)
        typographyContracts(suite, defaults: defaults)
        configSerializationContracts(suite, defaults: defaults)
        presetContracts(suite, defaults: defaults)
        powerIndicatorContracts(suite)
        rateFormatContracts(suite)
        backupContracts(suite)
        localizationContracts(suite)
    }

    private static func spacingContracts(_ suite: TestSuite) {
        suite.expect(Defaults.sanitizedMenuBarMetricSpacing("standard") == "standard"
                     && Defaults.sanitizedMenuBarMetricSpacing("compact") == "compact"
                     && Defaults.sanitizedMenuBarMetricSpacing("custom") == "custom"
                     && Defaults.sanitizedMenuBarMetricSpacing("invalid") == "compact",
                     "menu bar metric spacing accepts standard, compact and custom while rejecting invalid values")

        suite.expect(Defaults.sanitizedMenuBarCustomSpacing(-4) == 0.0
                     && Defaults.sanitizedMenuBarCustomSpacing(25) == 20.0
                     && Defaults.sanitizedMenuBarCustomSpacing(6.24) == 6.0
                     && Defaults.sanitizedMenuBarCustomSpacing(6.26) == 6.5
                     && Defaults.sanitizedMenuBarCustomSpacing(.nan) == 6.0,
                     "custom spacing clamps to 0...20 pt in half-point steps and recovers from non-finite values")

        suite.expect(MenuBarSpacingSupport.blockSpacerWidth(readableStyle: false, spacing: .custom, customSpacing: 8.5) == 8.5
                     && MenuBarSpacingSupport.blockSpacerWidth(readableStyle: true, spacing: .custom, customSpacing: 10.0) == 10.0
                     && MenuBarSpacingSupport.blockSpacerWidth(readableStyle: false, spacing: .compact) == 2.5
                     && MenuBarSpacingSupport.blockSpacerWidth(readableStyle: false, spacing: .standard) == nil,
                     "custom spacing returns exact point widths across styles")

        let a = MenuBarSpacingSupport.spacerAttachment(width: 7.5)
        let b = MenuBarSpacingSupport.spacerAttachment(width: 7.5)
        let imgA = a.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
        let imgB = b.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
        suite.expect(imgA?.image === imgB?.image && imgA?.bounds.width == 7.5,
                     "custom spacer attachments reuse cached NSImage instances for metricTitleMatches stability")
        suite.expect(MenuBarSpacingSupport.spacerAttachment(width: 0).length == 0,
                     "zero-point custom spacing emits an empty attributed string")
    }

    private static func dynamicAndIconSpacingContracts(_ suite: TestSuite, defaults: UserDefaults) {
        suite.expect(!MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: defaults),
                     "dynamic spacing defaults to off")
        defaults.set(true, forKey: DefaultsKey.menuBarDynamicSpacing)
        suite.expect(MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: defaults),
                     "dynamic spacing reads enabled state from defaults")

        suite.expect(!MenuBarCustomStatsSupport.isCustomIconSpacingEnabled(in: defaults)
                     && MenuBarCustomStatsSupport.iconSpacing(in: defaults) == 4.0,
                     "custom icon spacing defaults to off with 4.0 pt fallback")
        defaults.set(true, forKey: DefaultsKey.menuBarCustomIconSpacing)
        defaults.set(1.76, forKey: DefaultsKey.menuBarIconSpacing)
        suite.expect(MenuBarCustomStatsSupport.isCustomIconSpacingEnabled(in: defaults)
                     && MenuBarCustomStatsSupport.iconSpacing(in: defaults) == 2.0,
                     "custom icon spacing snaps to half-point increments")
        defaults.set(-5.0, forKey: DefaultsKey.menuBarIconSpacing)
        suite.expect(MenuBarCustomStatsSupport.iconSpacing(in: defaults) == 0.0,
                     "custom icon spacing clamps negative values to 0 pt")
        defaults.set(42.0, forKey: DefaultsKey.menuBarIconSpacing)
        suite.expect(MenuBarCustomStatsSupport.iconSpacing(in: defaults) == 20.0,
                     "custom icon spacing clamps excessive values to 20 pt")

        // Global vertical position & auto optical centering across mismatched block heights.
        suite.expect(MenuBarCustomStatsSupport.isVerticalOffsetAuto(in: defaults)
                     && MenuBarCustomStatsSupport.globalVerticalOffset(in: defaults) == 0.0,
                     "vertical position defaults to Auto optical centering (0 pt offset)")
        let y20 = MenuBarCustomStatsSupport.attachmentY(imageHeight: 20, legacyNudge: 0, in: defaults)
        let y24 = MenuBarCustomStatsSupport.attachmentY(imageHeight: 24, legacyNudge: 0, in: defaults)
        suite.expect(abs((y20 + 10) - (y24 + 12)) < 0.001,
                     "auto optical centering aligns 20 pt and 24 pt blocks on the exact same menu bar midline")

        defaults.set(false, forKey: DefaultsKey.menuBarVerticalOffsetAuto)
        defaults.set(1.26, forKey: DefaultsKey.menuBarVerticalOffset)
        suite.expect(MenuBarCustomStatsSupport.globalVerticalOffset(in: defaults) == 1.5
                     && abs(MenuBarCustomStatsSupport.attachmentY(imageHeight: 20, legacyNudge: 0, in: defaults) - (y20 + 1.5)) < 0.001,
                     "manual global vertical offset snaps to 0.5 pt steps and shifts attachment Y")
        suite.expect(MenuBarCustomStatsSupport.sanitizedVerticalOffset(-12.0) == -4.0
                     && MenuBarCustomStatsSupport.sanitizedVerticalOffset(12.0) == 4.0
                     && MenuBarCustomStatsSupport.sanitizedVerticalOffset(.nan) == 0.0,
                     "vertical offset clamps to -4...4 pt and recovers from non-finite values")
    }

    private static func typographyContracts(_ suite: TestSuite, defaults: UserDefaults) {
        let initial = MenuBarTypography.current(in: defaults)
        suite.expect(!initial.isCustom
                     && initial.valueFamily == .auto
                     && initial.valueWeight == .auto
                     && initial.valueFontSize == 0
                     && initial.labelFamily == .auto
                     && initial.labelWeight == .auto
                     && initial.labelFontSize == 0
                     && initial.labelValueSpacingAuto
                     && initial.labelValueSpacing == 0,
                     "menu bar typography defaults to automatic value and label families, styles, sizes, and spacing")

        suite.expect(MenuBarFontFamily.sanitized("rounded") == .rounded
                     && MenuBarFontFamily.sanitized("invalid") == .auto
                     && MenuBarFontWeight.sanitized("bold") == .bold
                     && MenuBarFontWeight.sanitized("invalid") == .auto,
                     "font family and weight sanitizers accept known cases and fall back to auto")

        suite.expect(MenuBarTypography.sanitizedValueSize(0) == 0
                     && MenuBarTypography.sanitizedValueSize(-2) == 0
                     && MenuBarTypography.sanitizedValueSize(6.0) == 8.0
                     && MenuBarTypography.sanitizedValueSize(20.0) == 15.0
                     && MenuBarTypography.sanitizedValueSize(11.26) == 11.5
                     && MenuBarTypography.sanitizedLabelSize(0) == 0
                     && MenuBarTypography.sanitizedLabelSize(3.0) == 5.0
                     && MenuBarTypography.sanitizedLabelSize(14.0) == 10.0
                     && MenuBarTypography.sanitizedLabelSize(7.24) == 7.0
                     && MenuBarTypography.sanitizedLabelValueSpacing(-10.0) == -4.0
                     && MenuBarTypography.sanitizedLabelValueSpacing(10.0) == 4.0
                     && MenuBarTypography.sanitizedLabelValueSpacing(1.26) == 1.5
                     && MenuBarTypography.sanitizedLabelValueSpacing(.nan) == 0.0,
                     "value size, label size, and label-value spacing clamp cleanly to supported ranges in 0.5 pt steps")

        defaults.set(MenuBarFontFamily.avenirNext.rawValue, forKey: DefaultsKey.menuBarFontFamily)
        defaults.set(MenuBarFontWeight.medium.rawValue, forKey: DefaultsKey.menuBarFontWeight)
        defaults.set(13.5, forKey: DefaultsKey.menuBarValueFontSize)
        defaults.set(MenuBarFontFamily.condensed.rawValue, forKey: DefaultsKey.menuBarLabelFontFamily)
        defaults.set(MenuBarFontWeight.bold.rawValue, forKey: DefaultsKey.menuBarLabelFontWeight)
        defaults.set(7.5, forKey: DefaultsKey.menuBarLabelFontSize)
        defaults.set(false, forKey: DefaultsKey.menuBarLabelValueSpacingAuto)
        defaults.set(1.5, forKey: DefaultsKey.menuBarLabelValueSpacing)

        let custom = MenuBarTypography.current(in: defaults)
        suite.expect(custom.isCustom
                     && custom.valueFamily == .avenirNext
                     && custom.valueWeight == .medium
                     && custom.resolvedValueSize(base: 12.0) == 13.5
                     && custom.labelFamily == .condensed
                     && custom.labelWeight == .bold
                     && custom.resolvedLabelSize(base: 6.6) == 7.5
                     && !custom.labelValueSpacingAuto
                     && custom.labelValueSpacing == 1.5
                     && custom.resolvedAppKitLabelValueGap(labelHeight: 8.0, valueHeight: 12.0, blockHeight: 21.0) == 1.5
                     && custom.resolvedSwiftUILabelValueSpacing(labelBaseSize: 6.6, valueBaseSize: 12.0) == 1.5
                     && custom.cacheKey != initial.cacheKey,
                     "custom typography reads independent value and label settings from defaults and updates cache key")

        let autoDynamic = MenuBarTypography(valueFamily: .system, valueFontSize: 10.5, labelFamily: .rounded, labelFontSize: 6.5)
        let dynamicGap = autoDynamic.resolvedAppKitLabelValueGap(labelHeight: 8.0, valueHeight: 12.5, blockHeight: 21.0)
        suite.expect(autoDynamic.labelValueSpacingAuto && dynamicGap >= -3.5 && dynamicGap <= 1.5,
                     "auto label spacing dynamically adapts within safe vertical bounds")

        for family in MenuBarFontFamily.allCases {
            for weight in MenuBarFontWeight.allCases {
                let t = MenuBarTypography(valueFamily: family, valueWeight: weight, valueFontSize: 11.5,
                                          labelFamily: family, labelWeight: weight, labelFontSize: 7.0)
                let valFont = t.valueNSFont(baseSize: 12.0, baseWeight: .semibold)
                let lblFont = t.labelNSFont(baseSize: 6.6, baseWeight: .medium)
                let rateFont = t.rateNSFont(baseSize: 8.6, baseWeight: .semibold)
                suite.expect(valFont.pointSize == 11.5 && lblFont.pointSize == 7.0 && rateFont.pointSize > 0,
                             "typography creates valid NSFonts for \(family.rawValue)/\(weight.rawValue)")
            }
        }

        MenuBarTypography.reset(in: defaults)
        suite.expect(!MenuBarTypography.current(in: defaults).isCustom,
                     "resetting typography restores automatic defaults")
    }

    private static func configSerializationContracts(_ suite: TestSuite, defaults: UserDefaults) {
        let battery = MenuBarElementConfig(style: .batteryPill,
                                           customLabel: " bat ",
                                           showLabel: true,
                                           dividerBefore: .double,
                                           trailingGap: 9.26,
                                           verticalOffset: -1.76)
        MenuBarCustomStatsSupport.setConfig(battery, for: "battery", in: defaults)
        let loaded = MenuBarCustomStatsSupport.config(for: "battery", in: defaults)
        suite.expect(loaded.style == .batteryPill
                     && loaded.customLabel == "BAT"
                     && loaded.showLabel == nil
                     && loaded.dividerBefore == .double
                     && loaded.trailingGap == 9.5
                     && loaded.verticalOffset == -2.0,
                     "per-element config sanitizes label casing/length, gap rounding, vertical offset, and divider choice")

        // Unsupported style for a metric is dropped on sanitization.
        MenuBarCustomStatsSupport.setConfig(MenuBarElementConfig(style: .batteryPill), for: "cpu", in: defaults)
        suite.expect(MenuBarCustomStatsSupport.config(for: "cpu", in: defaults).isEmpty,
                     "incompatible per-element styles are rejected instead of persisted")

        // Long labels clamp to 4 uppercase characters.
        MenuBarCustomStatsSupport.setConfig(MenuBarElementConfig(customLabel: "memory"), for: "memory", in: defaults)
        suite.expect(MenuBarCustomStatsSupport.config(for: "memory", in: defaults).customLabel == "MEMO",
                     "custom labels clamp to four uppercase characters")

        // Deterministic sorted-key JSON across repeated encodings.
        let raw1 = MenuBarCustomStatsSupport.encodeConfigs(MenuBarCustomStatsSupport.configs(in: defaults))
        let raw2 = MenuBarCustomStatsSupport.encodeConfigs(MenuBarCustomStatsSupport.configs(in: defaults))
        suite.expect(raw1 == raw2 && raw1.contains("\"battery\""),
                     "element configs encode deterministically with sorted keys")

        MenuBarCustomStatsSupport.resetElementConfigs(in: defaults)
        suite.expect(MenuBarCustomStatsSupport.configs(in: defaults).isEmpty,
                     "resetting element configs clears all per-element overrides")
    }

    private static func presetContracts(_ suite: TestSuite, defaults: UserDefaults) {
        MenuBarCustomStatsSupport.applyCompactStatsPreset(in: defaults, hasInternalBattery: true)
        suite.expect(MenuBarCustomStatsSupport.isEnabled(in: defaults)
                     && MenuBarCustomStatsSupport.isDynamicSpacingEnabled(in: defaults)
                     && defaults.string(forKey: DefaultsKey.menuBarMetricSpacing) == "custom"
                     && MenuBarCustomStatsSupport.customSpacing(in: defaults) == 6.0
                     && !defaults.bool(forKey: DefaultsKey.menuBarSeparateMetrics),
                     "compact stats preset turns on combined custom stats with dynamic spacing and 6 pt custom spacing")

        let order = Defaults.sanitizedMenuBarMetricOrder(defaults.string(forKey: DefaultsKey.menuBarMetricOrder) ?? "")
        suite.expect(Array(order.prefix(6)) == ["cpu", "gpu", "memory", "diskActivity", "network", "battery"],
                     "compact stats preset arranges CPU, GPU, MEM, SSD, NET and Battery in order")

        let ssd = MenuBarCustomStatsSupport.config(for: "diskActivity", in: defaults)
        let net = MenuBarCustomStatsSupport.config(for: "network", in: defaults)
        let bat = MenuBarCustomStatsSupport.config(for: "battery", in: defaults)
        suite.expect(ssd.style == .verticalLabelRates && ssd.customLabel == "SSD"
                     && net.style == .verticalLabelRates && net.customLabel == "NET"
                     && bat.style == .batteryPill && bat.dividerBefore == .double,
                     "compact stats preset configures vertical SSD/NET labels, double-bar divider and battery pill")

        // Default resolution honors customStatsEnabled when config is empty.
        suite.expect(MenuBarCustomStatsSupport.effectiveStyle(for: "network", customStatsEnabled: true,
                                                              globalAppearance: .values, config: MenuBarElementConfig()) == .verticalLabelRates
                     && MenuBarCustomStatsSupport.effectiveStyle(for: "network", customStatsEnabled: false,
                                                                 globalAppearance: .values, config: MenuBarElementConfig()) == .compactRates
                     && MenuBarCustomStatsSupport.effectiveStyle(for: "battery", customStatsEnabled: true,
                                                                 globalAppearance: .values, config: MenuBarElementConfig()) == .batteryPill
                     && MenuBarCustomStatsSupport.defaultLabel(for: "memory", customStatsEnabled: true) == "MEM"
                     && MenuBarCustomStatsSupport.defaultLabel(for: "memory", customStatsEnabled: false) == "RAM",
                     "automatic styles and labels adapt cleanly when custom stats mode toggles")
    }

    private static func powerIndicatorContracts(_ suite: TestSuite) {
        // Charging on adapter -> unsigned adapter input (e.g. 100W).
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 18.0, adapterWatts: 100.2, batteryWatts: 82.0,
            isCharging: true, externalConnected: true, hasBattery: true
        ) == "100W", "power indicator shows unsigned adapter input while charging")

        // Discharging on battery -> signed negative wattage (e.g. -42W).
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 42.3, adapterWatts: nil, batteryWatts: -42.3,
            isCharging: false, externalConnected: false, hasBattery: true
        ) == "-42W", "power indicator prefixes minus while discharging on battery")

        // Plugged in and full (not charging, not discharging) -> unsigned system load.
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 15.2, adapterWatts: 15.4, batteryWatts: 0.0,
            isCharging: false, externalConnected: true, hasBattery: true
        ) == "15W", "power indicator shows unsigned wattage when running on AC without discharging")

        // Plugged into an underpowered charger while battery drains -> signed negative.
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 65.0, adapterWatts: 30.0, batteryWatts: -35.0,
            isCharging: false, externalConnected: true, hasBattery: true
        ) == "-65W", "power indicator prefixes minus when battery actively drains under heavy load")

        // Never emits -0W when discharging near zero.
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 0.2, adapterWatts: nil, batteryWatts: -0.2,
            isCharging: false, externalConnected: false, hasBattery: true
        ) == "0W", "power indicator avoids -0W")

        // Desktop Mac without internal battery -> always unsigned.
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 38.4, adapterWatts: nil, batteryWatts: nil,
            isCharging: false, externalConnected: true, hasBattery: false
        ) == "38W", "desktop Macs without batteries stay unsigned")

        // Optional Battery flow (+ / -) and System load styles.
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 18.0, adapterWatts: 100.0, batteryWatts: 82.0,
            isCharging: true, externalConnected: true, hasBattery: true,
            style: .powerBatteryFlow
        ) == "+82W", "battery flow style prefixes + while charging")
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 42.3, adapterWatts: nil, batteryWatts: -42.3,
            isCharging: false, externalConnected: false, hasBattery: true,
            style: .powerBatteryFlow
        ) == "-42W", "battery flow style prefixes - while discharging")
        suite.expect(MenuBarCustomStatsSupport.powerMenuBarValue(
            systemWatts: 42.3, adapterWatts: nil, batteryWatts: -42.3,
            isCharging: false, externalConnected: false, hasBattery: true,
            style: .powerSystemOnly
        ) == "42W", "system load style stays unsigned")
    }

    private static func rateFormatContracts(_ suite: TestSuite) {
        suite.expect(MetricFormat.bytesPerSecMenuBar(0) == "0 KB/s"
                     && MetricFormat.bytesPerSecMenuBar(460 * 1024) == "460 KB/s"
                     && MetricFormat.bytesPerSecMenuBar(4.2 * 1024 * 1024) == "4.2 MB/s"
                     && MetricFormat.networkRateMenuBar(0, inBits: true) == "0 Kbps"
                     && MetricFormat.networkRateMenuBar(250_000, inBits: true) == "2.0 Mbps",
                     "menu bar rate formatter emits clean KB/s, MB/s and Mbps units")
    }

    private static func backupContracts(_ suite: TestSuite) {
        let keys = SettingsBackupSupport.exportKeys()
        suite.expect(keys.contains(DefaultsKey.menuBarCustomStats)
                     && keys.contains(DefaultsKey.menuBarCustomSpacing)
                     && keys.contains(DefaultsKey.menuBarElementConfigs)
                     && keys.contains(DefaultsKey.menuBarDynamicSpacing)
                     && keys.contains(DefaultsKey.menuBarCustomIconSpacing)
                     && keys.contains(DefaultsKey.menuBarIconSpacing)
                     && keys.contains(DefaultsKey.menuBarVerticalOffsetAuto)
                     && keys.contains(DefaultsKey.menuBarVerticalOffset)
                     && keys.contains(DefaultsKey.menuBarFontFamily)
                     && keys.contains(DefaultsKey.menuBarFontWeight)
                     && keys.contains(DefaultsKey.menuBarValueFontSize)
                     && keys.contains(DefaultsKey.menuBarLabelFontFamily)
                     && keys.contains(DefaultsKey.menuBarLabelFontWeight)
                     && keys.contains(DefaultsKey.menuBarLabelFontSize)
                     && keys.contains(DefaultsKey.menuBarLabelValueSpacingAuto)
                     && keys.contains(DefaultsKey.menuBarLabelValueSpacing),
                     "all custom menu bar stats, spacing, and typography preferences participate in settings backup")
    }

    private static func localizationContracts(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let s = FeatureStrings.menuBarCustomStats(language)
            let values = [
                s.toggleTitle, s.toggleCaption, s.applyPreset, s.resetElements,
                s.spacingCustom, s.spacingSliderTitle,
                s.dynamicSpacingTitle, s.dynamicSpacingCaption,
                s.iconSpacingToggle, s.iconSpacingCaption, s.iconSpacingTitle,
                s.verticalPositionTitle, s.verticalPositionCaption, s.customVerticalPositionToggle,
                s.hideIconRequiresMetricsCaption,
                s.typographySectionTitle, s.valueFontSectionTitle, s.labelFontSectionTitle,
                s.fontFamilyTitle, s.fontWeightTitle,
                s.valueFontSizeTitle, s.labelFontSizeTitle, s.labelValueSpacingTitle, s.fontResetButton,
                s.fontAuto, s.fontSystem, s.fontMonospaced, s.fontRounded,
                s.fontCondensed, s.fontSerif,
                s.weightUltraLight, s.weightLight, s.weightRegular,
                s.weightMedium, s.weightSemibold, s.weightBold,
                s.styleLabel, s.styleAuto,
                s.styleStacked, s.styleVerticalBar, s.styleVerticalLabelRates,
                s.styleCompactRates, s.styleRatesOnly, s.styleBatteryPill,
                s.styleBatteryIconPercent, s.styleBatteryIconOnly, s.styleBatteryPercentOnly,
                s.stylePowerSigned, s.stylePowerBatteryFlow, s.stylePowerSystemOnly,
                s.showLabel, s.customLabelTitle, s.customLabelPlaceholder,
                s.dividerBeforeLabel, s.dividerNone, s.dividerSingle, s.dividerDouble,
                s.customGapToggle, s.customGapTitle, s.customizeSummary,
            ]
            suite.expect(values.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.contains("—") },
                         "custom stats strings are non-empty and em-dash free for \(language.rawValue)")
        }
    }
}
