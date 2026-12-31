// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Settings card for Menu Bar Appearance overlays: live mini preview, shape,
/// tint/gradient, border, shadow, bottom screen corners (#960), and right-click toggle (#893).
struct MenuBarAppearanceSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = MenuBarAppearanceService.shared

    @AppStorage(DefaultsKey.menuBarTrayAppearanceEnabled) private var enabled = false
    @AppStorage(DefaultsKey.menuBarTrayAppearanceTintEnabled) private var tintEnabled = false
    @AppStorage(DefaultsKey.menuBarTrayAppearanceTintKind) private var tintKindRaw = MenuBarTintKind.solid.rawValue
    @AppStorage(DefaultsKey.menuBarTrayAppearanceTintHex) private var tintHex = MenuBarAppearanceConfig.defaultTintHex
    @AppStorage(DefaultsKey.menuBarTrayAppearanceTintEndHex) private var tintEndHex = MenuBarAppearanceConfig.defaultTintEndHex
    @AppStorage(DefaultsKey.menuBarTrayAppearanceTintOpacity) private var tintOpacity = MenuBarAppearanceConfig.defaultTintOpacity
    @AppStorage(DefaultsKey.menuBarTrayAppearanceBorderEnabled) private var borderEnabled = false
    @AppStorage(DefaultsKey.menuBarTrayAppearanceBorderHex) private var borderHex = MenuBarAppearanceConfig.defaultBorderHex
    @AppStorage(DefaultsKey.menuBarTrayAppearanceBorderWidth) private var borderWidth = MenuBarAppearanceConfig.defaultBorderWidth
    @AppStorage(DefaultsKey.menuBarTrayAppearanceShadowEnabled) private var shadowEnabled = false
    @AppStorage(DefaultsKey.menuBarTrayAppearanceShape) private var shapeRaw = MenuBarOverlayShape.none.rawValue
    @AppStorage(DefaultsKey.menuBarTrayAppearanceCornerRadius) private var cornerRadius = MenuBarAppearanceConfig.defaultCornerRadius
    @AppStorage(DefaultsKey.menuBarTrayAppearanceScreenCorners) private var screenCorners = false
    @AppStorage(DefaultsKey.menuBarTrayAppearanceScreenCornerRadius) private var screenCornerRadius = MenuBarAppearanceConfig.defaultScreenCornerRadius
    @AppStorage(DefaultsKey.menuBarTrayAppearanceRightClickToggle) private var rightClickToggle = false

    private var text: MenuBarTrayAppearanceStrings {
        FeatureStrings.menuBarTrayAppearance(l10n.language)
    }

    private var locale: Locale {
        l10n.language.formattingLocale()
    }

    private var tintKind: MenuBarTintKind {
        MenuBarTintKind(rawValue: tintKindRaw) ?? .solid
    }

    private var shape: MenuBarOverlayShape {
        MenuBarOverlayShape(rawValue: shapeRaw) ?? .none
    }

    private var previewConfig: MenuBarAppearanceConfig {
        MenuBarAppearanceConfig(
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

    var body: some View {
        SettingsCard(title: text.cardTitle) {
            MenuBarAppearancePreviewStrip(
                config: previewConfig,
                previewLabel: text.previewLabel
            )

            SettingsRow(
                symbol: "paintbrush",
                title: text.enableToggle,
                caption: text.enableCaption
            ) {
                Toggle(text.enableToggle, isOn: $enabled)
                    .labelsHidden()
                    .onChange(of: enabled) { _, _ in
                        service.syncConfiguration()
                    }
            }

            if enabled {
                Divider()

                SettingsChoiceRow(
                    symbol: "rectangle.roundedtop",
                    title: text.shapeLabel,
                    selection: $shapeRaw
                ) {
                    Text(text.shapeNone).tag(MenuBarOverlayShape.none.rawValue)
                    Text(text.shapeFullRounded).tag(MenuBarOverlayShape.fullRounded.rawValue)
                    Text(text.shapeSplit).tag(MenuBarOverlayShape.split.rawValue)
                }
                .onChange(of: shapeRaw) { _, _ in
                    service.syncConfiguration()
                }

                if shape != .none {
                    SettingsRow(
                        symbol: "square.on.square",
                        title: text.cornerRadiusLabel
                    ) {
                        HStack(spacing: 8) {
                            Slider(
                                value: $cornerRadius,
                                in: MenuBarAppearanceConfig.cornerRadiusRange,
                                step: 1.0
                            )
                            .frame(width: 140)
                            .onChange(of: cornerRadius) { _, _ in
                                service.syncConfiguration()
                            }
                            Text(text.points(Int(cornerRadius.rounded()), locale: locale))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                    .padding(.leading, settingsRowTextInset)
                }

                Divider()

                SettingsRow(
                    symbol: "paintpalette",
                    title: text.tintEnableToggle,
                    caption: text.tintEnableCaption
                ) {
                    Toggle(text.tintEnableToggle, isOn: $tintEnabled)
                        .labelsHidden()
                        .onChange(of: tintEnabled) { _, _ in
                            service.syncConfiguration()
                        }
                }

                if tintEnabled {
                    SettingsChoiceRow(
                        symbol: "circle.lefthalf.filled",
                        title: text.tintKindLabel,
                        selection: $tintKindRaw
                    ) {
                        Text(text.tintKindSolid).tag(MenuBarTintKind.solid.rawValue)
                        Text(text.tintKindGradient).tag(MenuBarTintKind.gradient.rawValue)
                    }
                    .padding(.leading, settingsRowTextInset)
                    .onChange(of: tintKindRaw) { _, _ in
                        service.syncConfiguration()
                    }

                    if tintKind == .solid {
                        SettingsRow(
                            symbol: "eyedropper",
                            title: text.tintColorLabel
                        ) {
                            ColorPicker(
                                text.tintColorLabel,
                                selection: hexColorBinding($tintHex, fallback: MenuBarAppearanceConfig.defaultTintHex),
                                supportsOpacity: false
                            )
                            .labelsHidden()
                        }
                        .padding(.leading, settingsRowTextInset)
                    } else {
                        SettingsRow(
                            symbol: "eyedropper",
                            title: text.tintStartColorLabel
                        ) {
                            ColorPicker(
                                text.tintStartColorLabel,
                                selection: hexColorBinding($tintHex, fallback: MenuBarAppearanceConfig.defaultTintHex),
                                supportsOpacity: false
                            )
                            .labelsHidden()
                        }
                        .padding(.leading, settingsRowTextInset)

                        SettingsRow(
                            symbol: "eyedropper.halffull",
                            title: text.tintEndColorLabel
                        ) {
                            ColorPicker(
                                text.tintEndColorLabel,
                                selection: hexColorBinding($tintEndHex, fallback: MenuBarAppearanceConfig.defaultTintEndHex),
                                supportsOpacity: false
                            )
                            .labelsHidden()
                        }
                        .padding(.leading, settingsRowTextInset)
                    }

                    SettingsRow(
                        symbol: "circle.dotted",
                        title: text.tintOpacityLabel
                    ) {
                        HStack(spacing: 8) {
                            Slider(value: $tintOpacity, in: 0.05...0.85, step: 0.05)
                                .frame(width: 140)
                                .onChange(of: tintOpacity) { _, _ in
                                    service.syncConfiguration()
                                }
                            Text(text.percent(Int((tintOpacity * 100.0).rounded()), locale: locale))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                    .padding(.leading, settingsRowTextInset)
                }

                Divider()

                SettingsRow(
                    symbol: "square.dashed",
                    title: text.borderEnableToggle,
                    caption: text.borderEnableCaption
                ) {
                    Toggle(text.borderEnableToggle, isOn: $borderEnabled)
                        .labelsHidden()
                        .onChange(of: borderEnabled) { _, _ in
                            service.syncConfiguration()
                        }
                }

                if borderEnabled {
                    SettingsRow(
                        symbol: "eyedropper",
                        title: text.borderColorLabel
                    ) {
                        ColorPicker(
                            text.borderColorLabel,
                            selection: hexColorBinding($borderHex, fallback: MenuBarAppearanceConfig.defaultBorderHex),
                            supportsOpacity: false
                        )
                        .labelsHidden()
                    }
                    .padding(.leading, settingsRowTextInset)

                    SettingsRow(
                        symbol: "lineweight",
                        title: text.borderWidthLabel
                    ) {
                        HStack(spacing: 8) {
                            Slider(
                                value: $borderWidth,
                                in: MenuBarAppearanceConfig.borderWidthRange,
                                step: 0.5
                            )
                            .frame(width: 140)
                            .onChange(of: borderWidth) { _, _ in
                                service.syncConfiguration()
                            }
                            Text(text.points(borderWidth, locale: locale))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                    .padding(.leading, settingsRowTextInset)
                }

                Divider()

                SettingsRow(
                    symbol: "shadow",
                    title: text.shadowEnableToggle,
                    caption: text.shadowEnableCaption
                ) {
                    Toggle(text.shadowEnableToggle, isOn: $shadowEnabled)
                        .labelsHidden()
                        .onChange(of: shadowEnabled) { _, _ in
                            service.syncConfiguration()
                        }
                }

                Divider()

                SettingsRow(
                    symbol: "viewfinder",
                    title: text.screenCornersToggle,
                    caption: text.screenCornersCaption
                ) {
                    Toggle(text.screenCornersToggle, isOn: $screenCorners)
                        .labelsHidden()
                        .onChange(of: screenCorners) { _, _ in
                            service.syncConfiguration()
                        }
                }

                if screenCorners {
                    SettingsRow(
                        symbol: "arrow.down.left.and.arrow.up.right",
                        title: text.screenCornerRadiusLabel
                    ) {
                        HStack(spacing: 8) {
                            Slider(
                                value: $screenCornerRadius,
                                in: MenuBarAppearanceConfig.screenCornerRadiusRange,
                                step: 1.0
                            )
                            .frame(width: 140)
                            .onChange(of: screenCornerRadius) { _, _ in
                                service.syncConfiguration()
                            }
                            Text(text.points(Int(screenCornerRadius.rounded()), locale: locale))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                    .padding(.leading, settingsRowTextInset)
                }

                Divider()

                SettingsRow(
                    symbol: "cursorarrow.click",
                    title: text.rightClickToggle,
                    caption: text.rightClickCaption
                ) {
                    Toggle(text.rightClickToggle, isOn: $rightClickToggle)
                        .labelsHidden()
                        .onChange(of: rightClickToggle) { _, _ in
                            service.syncConfiguration()
                        }
                }
            }
        }
    }

    /// Converts between SwiftUI `Color` and persisted hex strings while rejecting transparent colors (#967).
    private func hexColorBinding(_ hex: Binding<String>, fallback: String) -> Binding<Color> {
        Binding(
            get: {
                let parsed = MenuBarHexColor.parse(hex.wrappedValue)
                    ?? MenuBarHexColor.parse(fallback)
                    ?? MenuBarHexColor(r: 0.11, g: 0.11, b: 0.12)
                return Color(nsColor: parsed.nsColor)
            },
            set: { newColor in
                let nsColor = NSColor(newColor)
                guard let converted = MenuBarHexColor.fromNSColor(nsColor) else { return }
                hex.wrappedValue = converted.hexString
                service.syncConfiguration()
            }
        )
    }
}

/// Live miniature preview of the menu bar overlay styling inside Settings.
private struct MenuBarAppearancePreviewStrip: View {
    let config: MenuBarAppearanceConfig
    let previewLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(previewLabel)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [
                        Color(red: 0.16, green: 0.28, blue: 0.48),
                        Color(red: 0.34, green: 0.24, blue: 0.52),
                        Color(red: 0.18, green: 0.42, blue: 0.46)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                barPreviewLayer
                    .opacity(config.enabled ? 1.0 : 0.45)

                // Simulated menu bar items on left and right sides so icon legibility is clear.
                HStack(spacing: 6) {
                    Circle().fill(Color.white.opacity(0.9)).frame(width: 6, height: 6)
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.75)).frame(width: 24, height: 5)
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.55)).frame(width: 18, height: 5)
                    Spacer()
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.75)).frame(width: 10, height: 5)
                    Circle().fill(Color.white.opacity(0.85)).frame(width: 5, height: 5)
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.9)).frame(width: 22, height: 5)
                }
                .padding(.horizontal, 12)
                .frame(height: 24)
            }
            .frame(height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(previewLabel)
        }
    }

    @ViewBuilder
    private var barPreviewLayer: some View {
        let radius = min(CGFloat(config.cornerRadius) * 0.7, 10)
        let strokeWidth = CGFloat(min(max(config.borderWidth, 0.5), 3.0))

        switch config.shape {
        case .none:
            Rectangle()
                .fill(fillStyle)
                .frame(height: 24)
                .overlay(alignment: .bottom) {
                    if config.borderEnabled {
                        Rectangle()
                            .fill(borderColor)
                            .frame(height: strokeWidth)
                    }
                }
                .shadow(color: config.shadowEnabled ? Color.black.opacity(0.45) : .clear, radius: 4, x: 0, y: 3)

        case .fullRounded:
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(fillStyle)
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(config.borderEnabled ? borderColor : .clear, lineWidth: strokeWidth)
                )
                .shadow(color: config.shadowEnabled ? Color.black.opacity(0.45) : .clear, radius: 4, x: 0, y: 3)
                .frame(height: 20)
                .padding(.horizontal, 4)
                .padding(.top, 2)

        case .split:
            HStack(spacing: 16) {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fillStyle)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(config.borderEnabled ? borderColor : .clear, lineWidth: strokeWidth)
                    )
                    .shadow(color: config.shadowEnabled ? Color.black.opacity(0.45) : .clear, radius: 4, x: 0, y: 3)

                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fillStyle)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(config.borderEnabled ? borderColor : .clear, lineWidth: strokeWidth)
                    )
                    .shadow(color: config.shadowEnabled ? Color.black.opacity(0.45) : .clear, radius: 4, x: 0, y: 3)
            }
            .frame(height: 20)
            .padding(.horizontal, 4)
            .padding(.top, 2)
        }
    }

    private var fillStyle: AnyShapeStyle {
        guard config.tintEnabled else {
            return AnyShapeStyle(Color.white.opacity(0.14))
        }

        let opacity = min(max(config.tintOpacity, MenuBarAppearanceConfig.tintOpacityRange.lowerBound),
                          MenuBarAppearanceConfig.tintOpacityRange.upperBound)
        let startHex = MenuBarHexColor.parse(config.tintHex)
            ?? MenuBarHexColor.parse(MenuBarAppearanceConfig.defaultTintHex)
            ?? MenuBarHexColor(r: 0.11, g: 0.11, b: 0.12)
        let startColor = Color(nsColor: startHex.nsColor).opacity(opacity)

        switch config.tintKind {
        case .solid:
            return AnyShapeStyle(startColor)
        case .gradient:
            let endHex = MenuBarHexColor.parse(config.tintEndHex)
                ?? MenuBarHexColor.parse(MenuBarAppearanceConfig.defaultTintEndHex)
                ?? startHex
            let endColor = Color(nsColor: endHex.nsColor).opacity(opacity)
            return AnyShapeStyle(
                LinearGradient(colors: [startColor, endColor], startPoint: .leading, endPoint: .trailing)
            )
        }
    }

    private var borderColor: Color {
        let parsed = MenuBarHexColor.parse(config.borderHex)
            ?? MenuBarHexColor.parse(MenuBarAppearanceConfig.defaultBorderHex)
            ?? MenuBarHexColor(r: 1.0, g: 1.0, b: 1.0)
        return Color(nsColor: parsed.nsColor).opacity(0.78)
    }
}
