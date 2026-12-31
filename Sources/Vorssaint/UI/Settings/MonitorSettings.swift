// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The "Monitor" settings page: pick what shows next to the menu bar icon, how
/// it looks and how often it refreshes, which blocks appear in the panel, when
/// to warn, and which metrics draw a history graph. Everything is opt-in or
/// reversible, so users keep only what they find useful. The live menu bar
/// preview stays pinned while the choices that change it scroll under it.
struct MonitorSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared

    @AppStorage(DefaultsKey.menuBarCombineTemperatures) private var combineTemperatures = true
    @AppStorage(DefaultsKey.menuBarSeparateMetrics) private var separateMetrics = false
    @AppStorage(DefaultsKey.menuBarReadingClicks) private var readingClicks = false
    @AppStorage(DefaultsKey.menuBarMetricSpacing) private var metricSpacing = "standard"
    @AppStorage(DefaultsKey.menuBarCustomSpacing) private var customSpacing = MenuBarCustomStatsSupport.defaultCustomSpacing
    @AppStorage(DefaultsKey.menuBarDynamicSpacing) private var dynamicSpacing = false
    @AppStorage(DefaultsKey.menuBarCustomIconSpacing) private var customIconSpacing = false
    @AppStorage(DefaultsKey.menuBarIconSpacing) private var iconSpacing = MenuBarCustomStatsSupport.defaultIconSpacing
    @AppStorage(DefaultsKey.menuBarVerticalOffsetAuto) private var verticalOffsetAuto = true
    @AppStorage(DefaultsKey.menuBarVerticalOffset) private var verticalOffset = 0.0
    @AppStorage(DefaultsKey.menuBarFontFamily) private var valueFontFamilyRaw = MenuBarFontFamily.auto.rawValue
    @AppStorage(DefaultsKey.menuBarFontWeight) private var valueFontWeightRaw = MenuBarFontWeight.auto.rawValue
    @AppStorage(DefaultsKey.menuBarValueFontSize) private var valueFontSize = 0.0
    @AppStorage(DefaultsKey.menuBarLabelFontFamily) private var labelFontFamilyRaw = MenuBarFontFamily.auto.rawValue
    @AppStorage(DefaultsKey.menuBarLabelFontWeight) private var labelFontWeightRaw = MenuBarFontWeight.auto.rawValue
    @AppStorage(DefaultsKey.menuBarLabelFontSize) private var labelFontSize = 0.0
    @AppStorage(DefaultsKey.menuBarLabelValueSpacingAuto) private var labelValueSpacingAuto = true
    @AppStorage(DefaultsKey.menuBarLabelValueSpacing) private var labelValueSpacing = 0.0
    @AppStorage(DefaultsKey.menuBarCustomStats) private var customStats = false
    @AppStorage(DefaultsKey.menuBarElementConfigs) private var elementConfigs = "{}"
    @AppStorage(DefaultsKey.menuBarMetricAppearance) private var metricAppearance = "values"
    @AppStorage(DefaultsKey.menuBarHideIconWithMetrics) private var hideIconWithMetrics = false
    @AppStorage(DefaultsKey.monitorInterval) private var interval = 2
    @AppStorage(DefaultsKey.monitorGraphScale) private var graphScale = true
    @AppStorage(DefaultsKey.temperatureUnit) private var temperatureUnit = TemperatureUnit.celsius.rawValue
    @AppStorage(DefaultsKey.networkSpeedUnit) private var networkSpeedUnit = NetworkSpeedUnit.bytes
    @AppStorage(DefaultsKey.monitorMemoryMetric) private var memoryMetric = "used"
    @State private var hasActiveMenuBarMetrics = MenuBarMetric.anyEnabled(in: .standard)

    var body: some View {
        // A plain stack, not a lazy one: a lazy stack estimates the rows it
        // has not built yet, and with the taller Bars options this page kept
        // it re-measuring and re-anchoring without ever settling, which hung
        // Settings on the first scroll. Pinned headers exist only on lazy
        // stacks, so the preview sits above the scroll view instead, where it
        // also stays in view for the shared units further down that change it.
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.s.monitorMenuBarPreview)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                MenuBarMetricsPreview()
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(l10n.s.tabMonitor).font(.title2.bold())
                        Text(FeatureStrings.settingsPages(l10n.language).monitorDescription)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    groupHeading(l10n.s.monitorMenuBarSection, symbol: "menubar.rectangle")
                    menuBarCard
                    menuBarStyleCard
                    groupHeading(l10n.s.monitorPanelSection, symbol: "macwindow")
                    panelCard
                    groupHeading(FeatureStrings.monitorLayout(l10n.language).shared, symbol: "slider.horizontal.3")
                    readingsCard
                    alertsCard.settingsSectionAnchor(.monitorAlerts, cornerRadius: 16)
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(22)
            }
        }
        .toggleStyle(.switch)
        .onAppear {
            interval = Defaults.sanitizedMonitorInterval(interval)
            metricAppearance = Defaults.sanitizedMenuBarMetricAppearance(metricAppearance)
            metricSpacing = Defaults.sanitizedMenuBarMetricSpacing(metricSpacing)
            customSpacing = Defaults.sanitizedMenuBarCustomSpacing(customSpacing)
            iconSpacing = MenuBarCustomStatsSupport.sanitizedSpacing(iconSpacing)
            verticalOffset = MenuBarCustomStatsSupport.sanitizedVerticalOffset(verticalOffset)
            valueFontFamilyRaw = MenuBarFontFamily.sanitized(valueFontFamilyRaw).rawValue
            valueFontWeightRaw = MenuBarFontWeight.sanitized(valueFontWeightRaw).rawValue
            valueFontSize = MenuBarTypography.sanitizedValueSize(valueFontSize)
            labelFontFamilyRaw = MenuBarFontFamily.sanitized(labelFontFamilyRaw).rawValue
            labelFontWeightRaw = MenuBarFontWeight.sanitized(labelFontWeightRaw).rawValue
            labelFontSize = MenuBarTypography.sanitizedLabelSize(labelFontSize)
            labelValueSpacing = MenuBarTypography.sanitizedLabelValueSpacing(labelValueSpacing)
            hasActiveMenuBarMetrics = MenuBarMetric.anyEnabled(in: .standard)
            if TemperatureUnit(rawValue: temperatureUnit) == nil {
                temperatureUnit = TemperatureUnit.celsius.rawValue
            }
            memoryMetric = Defaults.sanitizedMonitorMemoryMetric(memoryMetric)
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            DispatchQueue.main.async {
                let active = MenuBarMetric.anyEnabled(in: .standard)
                if active != hasActiveMenuBarMetrics {
                    hasActiveMenuBarMetrics = active
                }
            }
        }
    }

    /// Splits the page into what the menu bar shows, what the panel shows,
    /// and what both share, so an option is never read as the other's.
    private func groupHeading(_ title: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Label(title, systemImage: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.top, 8)
    }

    private var appearanceStrings: MenuBarAppearanceStrings {
        FeatureStrings.menuBarAppearance(l10n.language)
    }

    private var customStatsStrings: MenuBarCustomStatsStrings {
        FeatureStrings.menuBarCustomStats(l10n.language)
    }

    private var appearance: MenuBarMetricAppearance {
        MenuBarMetricAppearance(rawValue: Defaults.sanitizedMenuBarMetricAppearance(metricAppearance)) ?? .values
    }

    /// The readings that can sit in the menu bar, as tiles in the order they
    /// appear there.
    private var menuBarCard: some View {
        SettingsCard {
            Text(l10n.s.monitorMenuBarCaption)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            MenuBarMetricTiles()
            Text(FeatureStrings.notchEditor(l10n.language).reorderHint)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var menuBarStyleCard: some View {
        SettingsCard(title: appearanceStrings.label) {
            HStack(spacing: 10) {
                MenuBarStyleChoice(appearance: .values, title: appearanceStrings.values,
                                   selected: appearance == .values) { metricAppearance = "values" }
                MenuBarStyleChoice(appearance: .bars, title: appearanceStrings.bars,
                                   selected: appearance == .bars) { metricAppearance = "bars" }
            }
            Text(appearanceStrings.caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if appearance == .bars {
                MenuBarUsageBarSettings(strings: appearanceStrings)
            } else {
                SettingsRow(symbol: "thermometer.medium", title: l10n.s.monitorCombineTemperatures,
                            caption: l10n.s.monitorCombineTemperaturesCaption) {
                    Toggle(l10n.s.monitorCombineTemperatures, isOn: $combineTemperatures).labelsHidden()
                }
            }
            Divider()
            SettingsRow(symbol: "slider.horizontal.2.rectangle.and.arrow.trianglehead.2.clockwise.rotate.90",
                        title: customStatsStrings.toggleTitle,
                        caption: customStatsStrings.toggleCaption) {
                Toggle(customStatsStrings.toggleTitle, isOn: $customStats).labelsHidden()
            }
            if customStats || elementConfigs != "{}" {
                HStack(spacing: 8) {
                    Button(customStatsStrings.applyPreset) {
                        MenuBarCustomStatsSupport.applyCompactStatsPreset(
                            hasInternalBattery: PowerSampler.hasInternalBattery
                        )
                    }
                    .controlSize(.small)
                    if elementConfigs != "{}" {
                        Button(customStatsStrings.resetElements) {
                            MenuBarCustomStatsSupport.resetElementConfigs()
                        }
                        .controlSize(.small)
                    }
                    Spacer(minLength: 0)
                }
            }
            Divider()
            SettingsRow(symbol: "arrow.left.and.right", title: l10n.s.menuBarSpacingLabel) {
                Picker(l10n.s.menuBarSpacingLabel, selection: $metricSpacing) {
                    Text(l10n.s.menuBarSpacingStandard).tag("standard")
                    Text(l10n.s.menuBarSpacingCompact).tag("compact")
                    Text(customStatsStrings.spacingCustom).tag("custom")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            if metricSpacing == "custom" {
                SettingsRow(symbol: "space", title: customStatsStrings.spacingSliderTitle) {
                    HStack(spacing: 8) {
                        Slider(value: $customSpacing,
                               in: MenuBarCustomStatsSupport.spacingRange,
                               step: MenuBarCustomStatsSupport.spacingStep)
                            .frame(width: 140)
                        Text(String(format: "%.1f pt", locale: Locale.current, customSpacing))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
            SettingsRow(symbol: "arrow.left.and.right.text.vertical",
                        title: customStatsStrings.dynamicSpacingTitle,
                        caption: customStatsStrings.dynamicSpacingCaption) {
                Toggle(customStatsStrings.dynamicSpacingTitle, isOn: $dynamicSpacing).labelsHidden()
            }
            SettingsRow(symbol: "arrow.left.to.line",
                        title: customStatsStrings.iconSpacingToggle,
                        caption: customStatsStrings.iconSpacingCaption) {
                Toggle(customStatsStrings.iconSpacingToggle, isOn: $customIconSpacing)
                    .labelsHidden()
                    .disabled(hideIconWithMetrics && hasActiveMenuBarMetrics)
            }
            if customIconSpacing && !(hideIconWithMetrics && hasActiveMenuBarMetrics) {
                SettingsRow(symbol: "space", title: customStatsStrings.iconSpacingTitle) {
                    HStack(spacing: 8) {
                        Slider(value: $iconSpacing,
                               in: MenuBarCustomStatsSupport.spacingRange,
                               step: MenuBarCustomStatsSupport.spacingStep)
                            .frame(width: 140)
                        Text(String(format: "%.1f pt", locale: Locale.current, iconSpacing))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
            SettingsRow(symbol: "arrow.up.and.down.text.horizontal",
                        title: customStatsStrings.verticalPositionTitle,
                        caption: customStatsStrings.verticalPositionCaption) {
                HStack(spacing: 8) {
                    if !verticalOffsetAuto {
                        Button {
                            verticalOffsetAuto = true
                            verticalOffset = 0.0
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(customStatsStrings.fontAuto)
                        .accessibilityLabel(customStatsStrings.fontAuto)
                    }
                    Slider(value: Binding(
                            get: { verticalOffsetAuto ? 0.0 : verticalOffset },
                            set: {
                                verticalOffsetAuto = false
                                verticalOffset = MenuBarCustomStatsSupport.sanitizedVerticalOffset($0)
                            }),
                           in: MenuBarCustomStatsSupport.verticalOffsetRange,
                           step: MenuBarCustomStatsSupport.verticalOffsetStep)
                        .frame(width: 140)
                    Text(verticalOffsetAuto
                         ? customStatsStrings.fontAuto
                         : String(format: verticalOffset == 0 ? "%.1f pt" : "%+.1f pt",
                                  locale: Locale.current, verticalOffset))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
            SettingsRow(symbol: "eye.slash", title: l10n.s.menuBarHideIconToggle,
                        caption: hasActiveMenuBarMetrics
                            ? l10n.s.menuBarHideIconCaption
                            : customStatsStrings.hideIconRequiresMetricsCaption) {
                Toggle(l10n.s.menuBarHideIconToggle, isOn: $hideIconWithMetrics)
                    .labelsHidden()
                    .disabled(!hasActiveMenuBarMetrics)
            }
            Divider()
            menuBarTypographyControls
            Divider()
            SettingsRow(symbol: "rectangle.split.3x1", title: l10n.s.monitorSeparateMenuBarMetrics,
                        caption: appearance.allowsCombinedTemperatures
                            ? l10n.s.monitorSeparateMenuBarMetricsCaption : nil) {
                Toggle(l10n.s.monitorSeparateMenuBarMetrics, isOn: $separateMetrics).labelsHidden()
            }
            // Separate items already open their own details.
            if !separateMetrics {
                SettingsRow(symbol: "cursorarrow.click", title: l10n.s.monitorMenuBarReadingClicks,
                            caption: l10n.s.monitorMenuBarReadingClicksCaption) {
                    Toggle(l10n.s.monitorMenuBarReadingClicks, isOn: $readingClicks).labelsHidden()
                }
            }
        }
    }

    private var menuBarTypographyControls: some View {
        let currentTypography = MenuBarTypography(
            valueFamily: MenuBarFontFamily.sanitized(valueFontFamilyRaw),
            valueWeight: MenuBarFontWeight.sanitized(valueFontWeightRaw),
            valueFontSize: MenuBarTypography.sanitizedValueSize(valueFontSize),
            labelFamily: MenuBarFontFamily.sanitized(labelFontFamilyRaw),
            labelWeight: MenuBarFontWeight.sanitized(labelFontWeightRaw),
            labelFontSize: MenuBarTypography.sanitizedLabelSize(labelFontSize),
            labelValueSpacingAuto: labelValueSpacingAuto,
            labelValueSpacing: MenuBarTypography.sanitizedLabelValueSpacing(labelValueSpacing)
        )
        let valueSliderBinding = Binding<Double>(
            get: { valueFontSize > 0 ? valueFontSize : 12.0 },
            set: { valueFontSize = MenuBarTypography.sanitizedValueSize($0) }
        )
        let labelSliderBinding = Binding<Double>(
            get: { labelFontSize > 0 ? labelFontSize : 6.6 },
            set: { labelFontSize = MenuBarTypography.sanitizedLabelSize($0) }
        )
        let labelSpacingBinding = Binding<Double>(
            get: { labelValueSpacingAuto ? -1.0 : labelValueSpacing },
            set: {
                labelValueSpacingAuto = false
                labelValueSpacing = MenuBarTypography.sanitizedLabelValueSpacing($0)
            }
        )
        let valueFamilyBinding = Binding<MenuBarFontFamily>(
            get: { MenuBarFontFamily.sanitized(valueFontFamilyRaw) },
            set: { valueFontFamilyRaw = $0.rawValue }
        )
        let valueWeightBinding = Binding<MenuBarFontWeight>(
            get: { MenuBarFontWeight.sanitized(valueFontWeightRaw) },
            set: { valueFontWeightRaw = $0.rawValue }
        )
        let labelFamilyBinding = Binding<MenuBarFontFamily>(
            get: { MenuBarFontFamily.sanitized(labelFontFamilyRaw) },
            set: { labelFontFamilyRaw = $0.rawValue }
        )
        let labelWeightBinding = Binding<MenuBarFontWeight>(
            get: { MenuBarFontWeight.sanitized(labelFontWeightRaw) },
            set: { labelFontWeightRaw = $0.rawValue }
        )
        return VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(customStatsStrings.typographySectionTitle)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                if currentTypography.isCustom {
                    Button(customStatsStrings.fontResetButton) {
                        MenuBarTypography.reset()
                    }
                    .controlSize(.small)
                }
            }
            Text(customStatsStrings.valueFontSectionTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            SettingsRow(symbol: "textformat", title: customStatsStrings.fontFamilyTitle) {
                MenuBarDropdownPicker(
                    options: MenuBarFontFamily.allCases,
                    selection: valueFamilyBinding,
                    title: fontFamilyTitle,
                    accessibilityLabel: "\(customStatsStrings.valueFontSectionTitle) \(customStatsStrings.fontFamilyTitle)"
                )
                .frame(width: 192)
            }
            SettingsRow(symbol: "bold", title: customStatsStrings.fontWeightTitle) {
                MenuBarDropdownPicker(
                    options: MenuBarFontWeight.allCases,
                    selection: valueWeightBinding,
                    title: fontWeightTitle,
                    accessibilityLabel: "\(customStatsStrings.valueFontSectionTitle) \(customStatsStrings.fontWeightTitle)"
                )
                .frame(width: 192)
            }
            SettingsRow(symbol: "textformat.size.larger", title: customStatsStrings.valueFontSizeTitle) {
                HStack(spacing: 8) {
                    if valueFontSize > 0 {
                        Button {
                            valueFontSize = 0
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(customStatsStrings.fontAuto)
                        .accessibilityLabel(customStatsStrings.fontAuto)
                    }
                    Slider(value: valueSliderBinding,
                           in: MenuBarTypography.valueSizeRange,
                           step: MenuBarTypography.sizeStep)
                        .frame(width: 140)
                    Text(valueFontSize > 0
                         ? String(format: "%.1f pt", locale: Locale.current, valueFontSize)
                         : customStatsStrings.fontAuto)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
            Divider()
            Text(customStatsStrings.labelFontSectionTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            SettingsRow(symbol: "textformat", title: customStatsStrings.fontFamilyTitle) {
                MenuBarDropdownPicker(
                    options: MenuBarFontFamily.allCases,
                    selection: labelFamilyBinding,
                    title: fontFamilyTitle,
                    accessibilityLabel: "\(customStatsStrings.labelFontSectionTitle) \(customStatsStrings.fontFamilyTitle)"
                )
                .frame(width: 192)
            }
            SettingsRow(symbol: "bold", title: customStatsStrings.fontWeightTitle) {
                MenuBarDropdownPicker(
                    options: MenuBarFontWeight.allCases,
                    selection: labelWeightBinding,
                    title: fontWeightTitle,
                    accessibilityLabel: "\(customStatsStrings.labelFontSectionTitle) \(customStatsStrings.fontWeightTitle)"
                )
                .frame(width: 192)
            }
            SettingsRow(symbol: "textformat.size.smaller", title: customStatsStrings.labelFontSizeTitle) {
                HStack(spacing: 8) {
                    if labelFontSize > 0 {
                        Button {
                            labelFontSize = 0
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(customStatsStrings.fontAuto)
                        .accessibilityLabel(customStatsStrings.fontAuto)
                    }
                    Slider(value: labelSliderBinding,
                           in: MenuBarTypography.labelSizeRange,
                           step: MenuBarTypography.sizeStep)
                        .frame(width: 140)
                    Text(labelFontSize > 0
                         ? String(format: "%.1f pt", locale: Locale.current, labelFontSize)
                         : customStatsStrings.fontAuto)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
            SettingsRow(symbol: "arrow.up.and.down", title: customStatsStrings.labelValueSpacingTitle) {
                HStack(spacing: 8) {
                    if !labelValueSpacingAuto {
                        Button {
                            labelValueSpacingAuto = true
                            labelValueSpacing = 0.0
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(customStatsStrings.fontAuto)
                        .accessibilityLabel(customStatsStrings.fontAuto)
                    }
                    Slider(value: labelSpacingBinding,
                           in: MenuBarTypography.labelValueSpacingRange,
                           step: MenuBarTypography.sizeStep)
                        .frame(width: 140)
                    Text(labelValueSpacingAuto
                         ? customStatsStrings.fontAuto
                         : String(format: "%.1f pt", locale: Locale.current, labelValueSpacing))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
    }

    private func fontFamilyTitle(_ family: MenuBarFontFamily) -> String {
        switch family {
        case .auto: return customStatsStrings.fontAuto
        case .system: return customStatsStrings.fontSystem
        case .monospaced: return customStatsStrings.fontMonospaced
        case .rounded: return customStatsStrings.fontRounded
        case .condensed: return customStatsStrings.fontCondensed
        case .serif: return customStatsStrings.fontSerif
        case .helveticaNeue: return "Helvetica Neue"
        case .avenirNext: return "Avenir Next"
        case .menlo: return "Menlo"
        }
    }

    private func fontWeightTitle(_ weight: MenuBarFontWeight) -> String {
        switch weight {
        case .auto: return customStatsStrings.fontAuto
        case .ultraLight: return customStatsStrings.weightUltraLight
        case .light: return customStatsStrings.weightLight
        case .regular: return customStatsStrings.weightRegular
        case .medium: return customStatsStrings.weightMedium
        case .semibold: return customStatsStrings.weightSemibold
        case .bold: return customStatsStrings.weightBold
        }
    }

    private var readingsCard: some View {
        SettingsCard {
            SettingsRow(symbol: "timer", title: l10n.s.monitorIntervalLabel) {
                HStack(spacing: 6) {
                    intervalChip(1, title: l10n.s.monitorInterval1)
                    intervalChip(2, title: l10n.s.monitorInterval2)
                    intervalChip(5, title: l10n.s.monitorInterval5)
                }
            }
            SettingsRow(symbol: "thermometer.medium", title: l10n.s.temperatures) {
                Picker(l10n.s.temperatures, selection: $temperatureUnit) {
                    Text("°C").tag(TemperatureUnit.celsius.rawValue)
                    Text("°F").tag(TemperatureUnit.fahrenheit.rawValue)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            if AppFeature.monitorNetwork.isAvailable {
                let title = FeatureStrings.monitorLayout(l10n.language).networkSpeedUnit
                SettingsRow(symbol: "network", title: title) {
                    Picker(title, selection: $networkSpeedUnit) {
                        Text("MB/s").tag(NetworkSpeedUnit.bytes)
                        Text("Mbps").tag(NetworkSpeedUnit.bits)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            if AppFeature.monitorMemory.isAvailable {
                SettingsRow(symbol: "memorychip", title: l10n.s.monitorMemoryMetricLabel) {
                    Picker(l10n.s.monitorMemoryMetricLabel, selection: $memoryMetric) {
                        Text(l10n.s.memoryMetricUsed).tag("used")
                        Text(l10n.s.memoryMetricApp).tag("app")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }

    private func intervalChip(_ seconds: Int, title: String) -> some View {
        let selected = interval == seconds
        return Button {
            interval = seconds
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(selected ? Color.accentColor : .primary)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(selected ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor.opacity(0.7) : .clear, lineWidth: 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var alertsCard: some View {
        SettingsCard(title: FeatureStrings.monitorAlerts(l10n.language).section) {
            MonitorAlertsControls(compact: false)
        }
    }

    private var panelCard: some View {
        SettingsCard {
            MonitorPanelConfig(tiles: true)
            Text(l10n.s.monitorPanelConfigHint)
                .font(.caption)
                .foregroundStyle(.secondary)
            SettingsRow(symbol: "arrow.up.to.line", title: GraphScaleStrings.localized(l10n.language).title) {
                Toggle(GraphScaleStrings.localized(l10n.language).title, isOn: $graphScale).labelsHidden()
            }
        }
    }
}

/// Native AppKit `NSPopUpButton` sized cleanly to the proposed width (192 pt)
/// so stacked dropdown controls keep genuine macOS bezel styling, checkmarks,
/// hover/focus states, and identical left/right edges matching slider rows.
private struct MenuBarDropdownPicker<Option: Hashable>: NSViewRepresentable {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    let accessibilityLabel: String

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.controlSize = .regular
        button.lineBreakMode = .byTruncatingTail
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.target = context.coordinator
        button.action = #selector(Coordinator.selectionChanged(_:))
        sync(button, coordinator: context.coordinator)
        return button
    }

    func updateNSView(_ nsView: NSPopUpButton, context: Context) {
        context.coordinator.parent = self
        sync(nsView, coordinator: context.coordinator)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        let intrinsic = nsView.intrinsicContentSize
        let height = intrinsic.height > 0 ? intrinsic.height : 24
        return CGSize(width: proposal.width ?? 192, height: height)
    }

    private func sync(_ button: NSPopUpButton, coordinator: Coordinator) {
        let titles = options.map(title)
        if coordinator.lastTitles != titles {
            button.removeAllItems()
            for itemTitle in titles {
                button.menu?.addItem(NSMenuItem(title: itemTitle, action: nil, keyEquivalent: ""))
            }
            coordinator.lastTitles = titles
        }
        if let index = options.firstIndex(of: selection), button.indexOfSelectedItem != index {
            button.selectItem(at: index)
        }
        button.setAccessibilityLabel(accessibilityLabel)
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: MenuBarDropdownPicker
        var lastTitles: [String] = []

        init(parent: MenuBarDropdownPicker) {
            self.parent = parent
        }

        @objc func selectionChanged(_ sender: NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            guard parent.options.indices.contains(index) else { return }
            let chosen = parent.options[index]
            if parent.selection != chosen {
                parent.selection = chosen
            }
        }
    }
}

/// Values or bars, each drawn the way the menu bar would draw a CPU reading.
private struct MenuBarStyleChoice: View {
    let appearance: MenuBarMetricAppearance
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                mockup
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(selected ? Color.accentColor : .primary)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(selected ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.05),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor.opacity(0.55) : .clear, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // The same proportions the real blocks use (MenuBarRenderer), reduced to
    // a CPU sample so the two styles read as themselves.
    @ViewBuilder
    private var mockup: some View {
        switch appearance {
        case .values:
            HStack(spacing: 10) {
                block(label: "CPU", value: "42%")
                block(label: "RAM", value: "61%")
            }
        case .bars:
            HStack(spacing: 10) {
                bar(label: "CPU", fraction: 0.42)
                bar(label: "RAM", fraction: 0.61)
            }
        }
    }

    private func block(label: String, value: String) -> some View {
        VStack(spacing: -1) {
            Text(label)
                .font(.system(size: 6.6, weight: .medium))
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(.white)
    }

    private func bar(label: String, fraction: CGFloat) -> some View {
        HStack(spacing: 2) {
            VStack(spacing: -1.8) {
                ForEach(Array(label.enumerated()), id: \.offset) { _, character in
                    Text(String(character))
                        .font(.system(size: 6.1, weight: .semibold))
                }
            }
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                    .stroke(Color.white, lineWidth: 1.15)
                RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                    .fill(Color(red: 0.39, green: 0.82, blue: 1.0))
                    .frame(width: 4.8, height: 13.8 * fraction)
                    .padding(.bottom, 2.1)
            }
            .frame(width: 9, height: 18)
        }
        .foregroundStyle(.white)
    }
}

/// The menu bar readings as tiles: drag to put them in order, click the
/// checkmark to show or hide one. The order stays independent from which
/// metrics are visible, so toggles do not reshuffle it.
private struct MenuBarMetricTiles: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @AppStorage(DefaultsKey.menuBarMetricOrder) private var metricOrder = ""
    @State private var order: [MenuBarMetric] = MenuBarMetric.order(in: .standard)
    @State private var dragging: MenuBarMetric?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: monitorTokenColumns, spacing: 8) {
                ForEach(visibleOrder) { metric in
                    // Dragging moves within the full saved order, so metrics
                    // hidden by the hub keep their slot for their return.
                    PanelReorderableItem(item: metric, order: $order, dragging: $dragging) {
                        MenuBarMetricTile(metric: metric)
                    }
                }
            }
            .monitorTokenGroup()
        }
        .onAppear { order = MenuBarMetric.order(in: .standard) }
        .onChange(of: order) { _, order in
            // Only a drag writes; reloading the saved order must not.
            if order != MenuBarMetric.order(in: .standard) { MenuBarMetric.setOrder(order) }
        }
        .onChange(of: metricOrder) { _, _ in order = MenuBarMetric.order(in: .standard) }
    }

    /// Metrics whose family left the hub keep their saved slot but stay out
    /// of the editor until they return.
    private var visibleOrder: [MenuBarMetric] {
        order.filter { $0.feature.isAvailable && $0.isAvailableOnCurrentHardware }
    }
}

extension MenuBarMetric: PanelOrderItem {}

/// One reading, backed by its own key so the preview above updates the
/// moment it is ticked. A reading with its own option carries it in its card.
private struct MenuBarMetricTile: View {
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var colorScheme
    let metric: MenuBarMetric
    @AppStorage private var shown: Bool
    @AppStorage(DefaultsKey.menuBarCustomStats) private var customStats = false
    @AppStorage(DefaultsKey.menuBarElementConfigs) private var elementConfigsRaw = "{}"
    @AppStorage(DefaultsKey.menuBarMemoryStyle) private var memoryStyle = "percent"
    @AppStorage(DefaultsKey.menuBarNetworkUploadFirst) private var uploadFirst = false
    @AppStorage(DiskMenuBarStyle.defaultsKey) private var diskStyle = DiskMenuBarStyle.percent

    init(metric: MenuBarMetric) {
        self.metric = metric
        _shown = AppStorage(wrappedValue: false, metric.defaultsKey)
    }

    private var customStrings: MenuBarCustomStatsStrings {
        FeatureStrings.menuBarCustomStats(l10n.language)
    }

    private var elementConfig: MenuBarElementConfig {
        MenuBarCustomStatsSupport.decodeConfigs(from: elementConfigsRaw)[metric.rawValue] ?? MenuBarElementConfig()
    }

    private func updateElementConfig(_ mutate: (inout MenuBarElementConfig) -> Void) {
        var config = elementConfig
        mutate(&config)
        MenuBarCustomStatsSupport.setConfig(config, for: metric.rawValue)
    }

    var body: some View {
        MonitorToken(symbol: metric.symbolName, title: metric.title(l10n.s), included: $shown,
                     options: options, optionsSummary: optionsSummary)
    }

    /// What the reading's option makes the menu bar show, in its own terms.
    private var optionsSummary: String {
        if let style = elementConfig.style, style != .auto {
            return styleTitle(style)
        }
        switch metric {
        case .memory:
            return Defaults.sanitizedMenuBarMemoryStyle(memoryStyle) != "percent"
                ? l10n.s.monitorMemoryPressureDot : customStrings.customizeSummary
        case .network:
            return uploadFirst ? "↑ ↓" : "↓ ↑"
        case .diskUsage:
            switch diskStyle {
            case DiskMenuBarStyle.free: return l10n.s.diskMenuBarAvailableSpace
            case DiskMenuBarStyle.used: return l10n.s.diskMenuBarUsedSpace
            default: return l10n.s.diskMenuBarUsedPercentage
            }
        default:
            return elementConfig.isEmpty ? customStrings.customizeSummary : customStrings.spacingCustom
        }
    }

    private func styleTitle(_ style: MenuBarElementStyle) -> String {
        switch style {
        case .auto: return customStrings.styleAuto
        case .stacked: return customStrings.styleStacked
        case .verticalBar: return customStrings.styleVerticalBar
        case .verticalLabelRates: return customStrings.styleVerticalLabelRates
        case .compactRates: return customStrings.styleCompactRates
        case .ratesOnly: return customStrings.styleRatesOnly
        case .batteryPill: return customStrings.styleBatteryPill
        case .batteryIconPercent: return customStrings.styleBatteryIconPercent
        case .batteryIconOnly: return customStrings.styleBatteryIconOnly
        case .batteryPercentOnly: return customStrings.styleBatteryPercentOnly
        case .powerSigned: return customStrings.stylePowerSigned
        case .powerBatteryFlow: return customStrings.stylePowerBatteryFlow
        case .powerSystemOnly: return customStrings.stylePowerSystemOnly
        }
    }

    private var options: AnyView? {
        let styles = MenuBarElementStyle.availableStyles(for: metric.rawValue)
        let styleBinding = Binding<MenuBarElementStyle>(
            get: { elementConfig.style ?? .auto },
            set: { next in updateElementConfig { $0.style = next == .auto ? nil : next } }
        )
        let showLabelBinding = Binding<Bool>(
            get: { elementConfig.showLabel ?? true },
            set: { next in updateElementConfig { $0.showLabel = next ? nil : false } }
        )
        let labelBinding = Binding<String>(
            get: { elementConfig.customLabel ?? "" },
            set: { next in updateElementConfig { $0.customLabel = next.isEmpty ? nil : next } }
        )
        let dividerBinding = Binding<MenuBarDividerStyle>(
            get: { elementConfig.dividerBefore ?? .none },
            set: { next in updateElementConfig { $0.dividerBefore = next == .none ? nil : next } }
        )
        let hasCustomGapBinding = Binding<Bool>(
            get: { elementConfig.trailingGap != nil },
            set: { enabled in
                updateElementConfig {
                    $0.trailingGap = enabled ? MenuBarCustomStatsSupport.customSpacing() : nil
                }
            }
        )
        let gapBinding = Binding<Double>(
            get: { elementConfig.trailingGap ?? MenuBarCustomStatsSupport.customSpacing() },
            set: { next in updateElementConfig { $0.trailingGap = next } }
        )
        let hasCustomVerticalPositionBinding = Binding<Bool>(
            get: { elementConfig.verticalOffset != nil },
            set: { enabled in
                updateElementConfig {
                    $0.verticalOffset = enabled ? 0.0 : nil
                }
            }
        )
        let verticalPositionBinding = Binding<Double>(
            get: { elementConfig.verticalOffset ?? 0.0 },
            set: { next in updateElementConfig { $0.verticalOffset = next } }
        )
        let defaultLabel = MenuBarCustomStatsSupport.defaultLabel(for: metric.rawValue,
                                                                  customStatsEnabled: customStats)
        return AnyView(VStack(alignment: .leading, spacing: 10) {
            if styles.count > 1 {
                HStack(spacing: 8) {
                    Text(customStrings.styleLabel)
                        .font(.system(size: 12))
                    Spacer(minLength: 8)
                    Picker(customStrings.styleLabel, selection: styleBinding) {
                        ForEach(styles, id: \.self) { style in
                            Text(styleTitle(style)).tag(style)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            switch metric {
            case .memory:
                MonitorTokenOption(
                    symbol: "circle.fill",
                    title: l10n.s.monitorMemoryPressureDot,
                    tint: PanelMetricColor.green(for: colorScheme),
                    isOn: Binding(get: { Defaults.sanitizedMenuBarMemoryStyle(memoryStyle) != "percent" },
                                  set: { memoryStyle = $0 ? "both" : "percent" }))
            case .network:
                MonitorTokenOption(symbol: "arrow.up.arrow.down",
                                   title: l10n.s.monitorNetworkUploadFirst,
                                   isOn: $uploadFirst)
            case .diskUsage:
                HStack(spacing: 8) {
                    Text(l10n.s.diskMenuBarStyleLabel)
                        .font(.system(size: 12))
                    Spacer(minLength: 8)
                    Picker(l10n.s.diskMenuBarStyleLabel, selection: $diskStyle) {
                        Text(l10n.s.diskMenuBarUsedPercentage).tag(DiskMenuBarStyle.percent)
                        Text(l10n.s.diskMenuBarAvailableSpace).tag(DiskMenuBarStyle.free)
                        Text(l10n.s.diskMenuBarUsedSpace).tag(DiskMenuBarStyle.used)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }
            default:
                EmptyView()
            }
            Divider()
            MonitorTokenOption(symbol: "tag", title: customStrings.showLabel, isOn: showLabelBinding)
            if elementConfig.showLabel ?? true {
                HStack(spacing: 8) {
                    Text(customStrings.customLabelTitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    TextField(defaultLabel.isEmpty ? customStrings.customLabelPlaceholder : defaultLabel,
                              text: labelBinding)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11))
                        .frame(width: 96)
                }
            }
            HStack(spacing: 8) {
                Text(customStrings.dividerBeforeLabel)
                    .font(.system(size: 12))
                Spacer(minLength: 8)
                Picker(customStrings.dividerBeforeLabel, selection: dividerBinding) {
                    Text(customStrings.dividerNone).tag(MenuBarDividerStyle.none)
                    Text(customStrings.dividerSingle).tag(MenuBarDividerStyle.single)
                    Text(customStrings.dividerDouble).tag(MenuBarDividerStyle.double)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
            }
            MonitorTokenOption(symbol: "arrow.left.and.right",
                               title: customStrings.customGapToggle,
                               isOn: hasCustomGapBinding)
            if elementConfig.trailingGap != nil {
                HStack(spacing: 6) {
                    Slider(value: gapBinding,
                           in: MenuBarCustomStatsSupport.spacingRange,
                           step: MenuBarCustomStatsSupport.spacingStep)
                    Text(String(format: "%.1f pt", locale: Locale.current, gapBinding.wrappedValue))
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            MonitorTokenOption(symbol: "arrow.up.and.down",
                               title: customStrings.customVerticalPositionToggle,
                               isOn: hasCustomVerticalPositionBinding)
            if elementConfig.verticalOffset != nil {
                HStack(spacing: 6) {
                    Slider(value: verticalPositionBinding,
                           in: MenuBarCustomStatsSupport.verticalOffsetRange,
                           step: MenuBarCustomStatsSupport.verticalOffsetStep)
                    let yVal = verticalPositionBinding.wrappedValue
                    Text(String(format: yVal == 0 ? "%.1f pt" : "%+.1f pt", locale: Locale.current, yVal))
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
        })
    }
}

private struct MenuBarUsageBarSettings: View {
    let strings: MenuBarAppearanceStrings

    @AppStorage(DefaultsKey.menuBarUsageBarNormalColor) private var normalColor = MenuBarUsageBarSupport.defaultNormalColor
    @AppStorage(DefaultsKey.menuBarUsageBarElevatedColor) private var elevatedColor = MenuBarUsageBarSupport.defaultElevatedColor
    @AppStorage(DefaultsKey.menuBarUsageBarCriticalColor) private var criticalColor = MenuBarUsageBarSupport.defaultCriticalColor
    @AppStorage(DefaultsKey.menuBarUsageBarMediumThreshold) private var mediumThreshold = MenuBarUsageBarSupport.defaultMediumThreshold
    @AppStorage(DefaultsKey.menuBarUsageBarHighThreshold) private var highThreshold = MenuBarUsageBarSupport.defaultHighThreshold

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(strings.customize)
                .font(.subheadline.weight(.semibold))

            ColorPicker(strings.normalColor,
                        selection: colorBinding($normalColor,
                                                fallback: MenuBarUsageBarSupport.defaultNormalColor),
                        supportsOpacity: false)
            ColorPicker(strings.mediumColor,
                        selection: colorBinding($elevatedColor,
                                                fallback: MenuBarUsageBarSupport.defaultElevatedColor),
                        supportsOpacity: false)
            ColorPicker(strings.highColor,
                        selection: colorBinding($criticalColor,
                                                fallback: MenuBarUsageBarSupport.defaultCriticalColor),
                        supportsOpacity: false)

            Divider()

            Stepper(value: mediumBinding, in: 1...99) {
                HStack {
                    Text(strings.mediumFrom)
                    Spacer()
                    Text("\(mediumThreshold)%")
                        .monospacedDigit()
                }
            }
            Stepper(value: highBinding, in: 2...100) {
                HStack {
                    Text(strings.highFrom)
                    Spacer()
                    Text("\(highThreshold)%")
                        .monospacedDigit()
                }
            }
        }
        .onAppear(perform: sanitize)
    }

    private var mediumBinding: Binding<Int> {
        Binding(get: { mediumThreshold },
                set: { mediumThreshold = min(max(1, $0), max(1, highThreshold - 1)) })
    }

    private var highBinding: Binding<Int> {
        Binding(get: { highThreshold },
                set: { highThreshold = min(100, max(mediumThreshold + 1, $0)) })
    }

    private func colorBinding(_ storage: Binding<String>, fallback: String) -> Binding<Color> {
        Binding {
            let rgb = MenuBarUsageBarSupport.rgb(for: storage.wrappedValue, fallback: fallback)
            return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
        } set: { color in
            guard let converted = NSColor(color).usingColorSpace(.sRGB) else { return }
            storage.wrappedValue = MenuBarUsageBarSupport.hex(red: Double(converted.redComponent),
                                                              green: Double(converted.greenComponent),
                                                              blue: Double(converted.blueComponent))
        }
    }

    private func sanitize() {
        normalColor = MenuBarUsageBarSupport.sanitizedColorHex(normalColor,
                                                               fallback: MenuBarUsageBarSupport.defaultNormalColor)
        elevatedColor = MenuBarUsageBarSupport.sanitizedColorHex(elevatedColor,
                                                                 fallback: MenuBarUsageBarSupport.defaultElevatedColor)
        criticalColor = MenuBarUsageBarSupport.sanitizedColorHex(criticalColor,
                                                                 fallback: MenuBarUsageBarSupport.defaultCriticalColor)
        let thresholds = MenuBarUsageBarSupport.thresholds(medium: mediumThreshold,
                                                           high: highThreshold)
        mediumThreshold = thresholds.medium
        highThreshold = thresholds.high
    }
}
