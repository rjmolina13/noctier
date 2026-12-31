// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Settings card for Menu Bar Tray display, fullscreen, power, Focus, and
/// frontmost-app automation rules. Embedded inside `MenuBarTraySettings`.
struct MenuBarTrayAutomationSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var automation = MenuBarTrayAutomationService.shared
    @Environment(\.colorScheme) private var colorScheme

    @AppStorage(DefaultsKey.menuBarTrayAutoExpandWideDisplay) private var autoExpandWideDisplay = false
    @AppStorage(DefaultsKey.menuBarTrayWideDisplayMinWidth) private var wideDisplayMinWidth = 1920.0
    @AppStorage(DefaultsKey.menuBarTrayAutoIceBarOnNotch) private var autoIceBarOnNotch = true
    @AppStorage(DefaultsKey.menuBarTrayPerDisplayProfilesEnabled) private var perDisplayProfilesEnabled = false
    @AppStorage(DefaultsKey.menuBarTrayPerDisplayProfilesJSON) private var perDisplayProfilesJSON = ""
    @AppStorage(DefaultsKey.menuBarTraySuppressInFullscreen) private var suppressInFullscreen = true
    @AppStorage(DefaultsKey.menuBarTrayExpandOnBattery) private var expandOnBattery = false
    @AppStorage(DefaultsKey.menuBarTrayHideOnFocusDND) private var hideOnFocusDND = false
    @AppStorage(DefaultsKey.menuBarTrayAppRulesJSON) private var appRulesJSON = ""

    @State private var displayProfiles: [MenuBarTrayDisplayProfile] = []
    @State private var appRules: [MenuBarTrayAppRule] = []
    @State private var selectedProfileAction: MenuBarTrayRuleAction = .forceExpanded

    private var text: MenuBarTrayAutomationStrings {
        FeatureStrings.menuBarTrayAutomation(l10n.language)
    }

    private var locale: Locale {
        l10n.language.formattingLocale()
    }

    var body: some View {
        SettingsCard(title: text.cardTitle) {
            wideDisplaySection
            notchSection
            fullscreenSection
            batterySection
            focusSection
            Divider()
            displayProfilesSection
            Divider()
            appRulesSection
        }
        .onAppear {
            reloadPersistedCollections()
        }
        .onChange(of: perDisplayProfilesJSON) { _, _ in
            displayProfiles = MenuBarTrayAutomationConfig.loadDisplayProfiles()
        }
        .onChange(of: appRulesJSON) { _, _ in
            appRules = MenuBarTrayAutomationConfig.loadAppRules()
        }
    }

    // MARK: - Display & Context Toggles

    private var wideDisplaySection: some View {
        Group {
            SettingsRow(
                symbol: "display",
                title: text.autoExpandWideTitle,
                caption: text.autoExpandWideCaption
            ) {
                Toggle(text.autoExpandWideTitle, isOn: $autoExpandWideDisplay)
                    .labelsHidden()
                    .onChange(of: autoExpandWideDisplay) { _, _ in
                        automation.evaluateNow()
                    }
            }

            if autoExpandWideDisplay {
                SettingsRow(
                    symbol: "arrow.left.and.right",
                    title: text.wideThresholdTitle
                ) {
                    HStack(spacing: 8) {
                        Slider(
                            value: $wideDisplayMinWidth,
                            in: MenuBarTrayAutomationConfig.wideDisplayMinRange,
                            step: 64
                        )
                        .frame(width: 150)
                        .onChange(of: wideDisplayMinWidth) { _, newValue in
                            let sanitized = MenuBarTrayAutomationConfig.sanitizedWideThreshold(newValue)
                            if sanitized != newValue {
                                wideDisplayMinWidth = sanitized
                            }
                            automation.evaluateNow()
                        }

                        Text(text.points(wideDisplayMinWidth, locale: locale))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 66, alignment: .trailing)
                    }
                }
                .padding(.leading, settingsRowTextInset)
            }
        }
    }

    private var notchSection: some View {
        SettingsRow(
            symbol: "macbook",
            title: text.autoIceBarNotchTitle,
            caption: text.autoIceBarNotchCaption
        ) {
            Toggle(text.autoIceBarNotchTitle, isOn: $autoIceBarOnNotch)
                .labelsHidden()
                .onChange(of: autoIceBarOnNotch) { _, _ in
                    automation.evaluateNow()
                }
        }
    }

    private var fullscreenSection: some View {
        SettingsRow(
            symbol: "arrow.up.left.and.arrow.down.right",
            title: text.suppressFullscreenTitle,
            caption: text.suppressFullscreenCaption
        ) {
            Toggle(text.suppressFullscreenTitle, isOn: $suppressInFullscreen)
                .labelsHidden()
                .onChange(of: suppressInFullscreen) { _, _ in
                    automation.evaluateNow()
                }
        }
    }

    private var batterySection: some View {
        SettingsRow(
            symbol: "battery.75percent",
            title: text.expandBatteryTitle,
            caption: text.expandBatteryCaption
        ) {
            Toggle(text.expandBatteryTitle, isOn: $expandOnBattery)
                .labelsHidden()
                .onChange(of: expandOnBattery) { _, _ in
                    automation.evaluateNow()
                }
        }
    }

    private var focusSection: some View {
        SettingsRow(
            symbol: "moon.fill",
            title: text.hideFocusTitle,
            caption: text.hideFocusCaption
        ) {
            Toggle(text.hideFocusTitle, isOn: $hideOnFocusDND)
                .labelsHidden()
                .onChange(of: hideOnFocusDND) { _, _ in
                    automation.evaluateNow()
                }
        }
    }

    // MARK: - Per-Display Profiles (#612)

    private var displayProfilesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsRow(
                symbol: "display.2",
                title: text.perDisplayProfilesTitle,
                caption: text.perDisplayProfilesCaption
            ) {
                Toggle(text.perDisplayProfilesTitle, isOn: $perDisplayProfilesEnabled)
                    .labelsHidden()
                    .onChange(of: perDisplayProfilesEnabled) { _, _ in
                        automation.evaluateNow()
                    }
            }

            if perDisplayProfilesEnabled {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Picker("", selection: $selectedProfileAction) {
                            Text(text.actionForceExpanded).tag(MenuBarTrayRuleAction.forceExpanded)
                            Text(text.actionForceHidden).tag(MenuBarTrayRuleAction.forceHidden)
                            Text(text.actionPreferIceBar).tag(MenuBarTrayRuleAction.preferIceBar)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 170)

                        Button(text.saveCurrentDisplayButton) {
                            saveCurrentDisplayProfile()
                        }
                        .controlSize(.small)
                    }

                    if displayProfiles.isEmpty {
                        Text(text.noDisplayProfiles)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(displayProfiles) { profile in
                                displayProfileRow(profile)
                            }
                        }
                    }
                }
                .padding(.leading, settingsRowTextInset)
            }
        }
    }

    private func displayProfileRow(_ profile: MenuBarTrayDisplayProfile) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "display")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 1) {
                Text(profile.displayName.isEmpty ? profile.id : profile.displayName)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(profile.id)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Picker(
                "",
                selection: Binding(
                    get: { profile.action },
                    set: { newAction in
                        updateDisplayProfile(id: profile.id, action: newAction)
                    }
                )
            ) {
                Text(text.actionForceExpanded).tag(MenuBarTrayRuleAction.forceExpanded)
                Text(text.actionForceHidden).tag(MenuBarTrayRuleAction.forceHidden)
                Text(text.actionPreferIceBar).tag(MenuBarTrayRuleAction.preferIceBar)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 155)

            Button {
                removeDisplayProfile(id: profile.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.borderless)
            .help(text.removeRuleButton)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(rowFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(rowBorder, lineWidth: 1)
        )
    }

    // MARK: - Frontmost App Rules

    private var appRulesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsRow(
                symbol: "app.badge.checkmark",
                title: text.appRulesTitle,
                caption: text.appRulesCaption
            ) {
                Menu {
                    let candidates = availableRunningApps()
                    if candidates.isEmpty {
                        Text(text.noRunningApps)
                    } else {
                        ForEach(candidates, id: \.bundleID) { app in
                            Button(app.name) {
                                addAppRule(bundleID: app.bundleID, name: app.name)
                            }
                        }
                    }
                } label: {
                    Label(text.addAppRuleButton, systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            if appRules.isEmpty {
                Text(text.noAppRules)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, settingsRowTextInset)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(appRules) { rule in
                        appRuleRow(rule)
                    }
                }
                .padding(.leading, settingsRowTextInset)
            }
        }
    }

    private func appRuleRow(_ rule: MenuBarTrayAppRule) -> some View {
        HStack(spacing: 8) {
            Toggle(
                "",
                isOn: Binding(
                    get: { rule.isEnabled },
                    set: { newValue in
                        updateAppRule(id: rule.id, isEnabled: newValue)
                    }
                )
            )
            .labelsHidden()
            .controlSize(.small)

            VStack(alignment: .leading, spacing: 1) {
                Text(rule.appName.isEmpty ? rule.bundleIdentifier : rule.appName)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(rule.bundleIdentifier)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Picker(
                "",
                selection: Binding(
                    get: { rule.action },
                    set: { newAction in
                        updateAppRule(id: rule.id, action: newAction)
                    }
                )
            ) {
                Text(text.actionForceExpanded).tag(MenuBarTrayRuleAction.forceExpanded)
                Text(text.actionForceHidden).tag(MenuBarTrayRuleAction.forceHidden)
                Text(text.actionPreferIceBar).tag(MenuBarTrayRuleAction.preferIceBar)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 155)

            Button {
                removeAppRule(id: rule.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.borderless)
            .help(text.removeRuleButton)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(rowFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(rowBorder, lineWidth: 1)
        )
    }

    // MARK: - State Persistence Helpers

    private func reloadPersistedCollections() {
        displayProfiles = MenuBarTrayAutomationConfig.loadDisplayProfiles()
        appRules = MenuBarTrayAutomationConfig.loadAppRules()
    }

    private func saveCurrentDisplayProfile() {
        let current = automation.currentDisplayIdentity()
        let iceBarOverride: Bool? = selectedProfileAction == .preferIceBar ? true : nil
        let updated = MenuBarTrayDisplayProfile(
            id: current.id,
            displayName: current.name,
            action: selectedProfileAction,
            useIceBarOverride: iceBarOverride
        )
        var list = displayProfiles
        if let index = list.firstIndex(where: { $0.id.lowercased() == current.id.lowercased() }) {
            list[index] = updated
        } else {
            list.append(updated)
        }
        displayProfiles = list
        MenuBarTrayAutomationConfig.saveDisplayProfiles(list)
        automation.evaluateNow()
    }

    private func updateDisplayProfile(id: String, action: MenuBarTrayRuleAction) {
        var list = displayProfiles
        guard let index = list.firstIndex(where: { $0.id == id }) else { return }
        list[index].action = action
        list[index].useIceBarOverride = action == .preferIceBar ? true : nil
        displayProfiles = list
        MenuBarTrayAutomationConfig.saveDisplayProfiles(list)
        automation.evaluateNow()
    }

    private func removeDisplayProfile(id: String) {
        let list = displayProfiles.filter { $0.id != id }
        displayProfiles = list
        MenuBarTrayAutomationConfig.saveDisplayProfiles(list)
        automation.evaluateNow()
    }

    private func addAppRule(bundleID: String, name: String) {
        let normalized = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return }
        var list = appRules
        if let existing = list.firstIndex(where: { $0.bundleIdentifier.lowercased() == normalized }) {
            list[existing].isEnabled = true
        } else {
            list.append(
                MenuBarTrayAppRule(
                    bundleIdentifier: bundleID,
                    appName: name,
                    action: .forceExpanded,
                    isEnabled: true
                )
            )
        }
        appRules = list
        MenuBarTrayAutomationConfig.saveAppRules(list)
        automation.evaluateNow()
    }

    private func updateAppRule(id: UUID, isEnabled: Bool? = nil, action: MenuBarTrayRuleAction? = nil) {
        var list = appRules
        guard let index = list.firstIndex(where: { $0.id == id }) else { return }
        if let isEnabled {
            list[index].isEnabled = isEnabled
        }
        if let action {
            list[index].action = action
        }
        appRules = list
        MenuBarTrayAutomationConfig.saveAppRules(list)
        automation.evaluateNow()
    }

    private func removeAppRule(id: UUID) {
        let list = appRules.filter { $0.id != id }
        appRules = list
        MenuBarTrayAutomationConfig.saveAppRules(list)
        automation.evaluateNow()
    }

    private func availableRunningApps() -> [(bundleID: String, name: String)] {
        let existing = Set(appRules.map { $0.bundleIdentifier.lowercased() })
        let ownBundle = Bundle.main.bundleIdentifier?.lowercased()
        var seen = Set<String>()
        var results: [(bundleID: String, name: String)] = []

        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let bundleID = app.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !bundleID.isEmpty else {
                continue
            }
            let lower = bundleID.lowercased()
            if lower == ownBundle || existing.contains(lower) || !seen.insert(lower).inserted {
                continue
            }
            let name = app.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines)
            results.append((bundleID, (name?.isEmpty == false ? name! : bundleID)))
        }

        return results.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private var rowFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.055)
            : Color.black.opacity(0.03)
    }

    private var rowBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.16)
            : Color.black.opacity(0.12)
    }
}
