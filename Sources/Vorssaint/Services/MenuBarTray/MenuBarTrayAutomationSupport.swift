// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// Action applied when an automation rule or display profile matches.
enum MenuBarTrayRuleAction: String, CaseIterable, Codable, Sendable {
    case defaultBehavior
    case forceExpanded
    case forceHidden
    case preferIceBar
}

/// Saved display-specific Menu Bar Tray behavior override (#612).
struct MenuBarTrayDisplayProfile: Identifiable, Equatable, Codable, Sendable {
    let id: String
    var displayName: String
    var action: MenuBarTrayRuleAction
    var useIceBarOverride: Bool?

    init(
        id: String,
        displayName: String,
        action: MenuBarTrayRuleAction,
        useIceBarOverride: Bool? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.action = action
        self.useIceBarOverride = useIceBarOverride
    }
}

/// Frontmost application rule overriding Menu Bar Tray visibility or Ice Bar mode.
struct MenuBarTrayAppRule: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var bundleIdentifier: String
    var appName: String
    var action: MenuBarTrayRuleAction
    var isEnabled: Bool

    init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        action: MenuBarTrayRuleAction,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.action = action
        self.isEnabled = isEnabled
    }
}

/// Immutable snapshot of Menu Bar Tray automation preferences.
struct MenuBarTrayAutomationConfig: Equatable, Sendable {
    static let defaultWideDisplayMinWidth: Double = 1920.0
    static let wideDisplayMinRange: ClosedRange<Double> = 1280.0...3840.0

    var autoExpandWideDisplay: Bool
    var wideDisplayMinWidth: Double
    var autoIceBarOnNotch: Bool
    var perDisplayProfilesEnabled: Bool
    var displayProfiles: [MenuBarTrayDisplayProfile]
    var suppressInFullscreen: Bool
    var expandOnBattery: Bool
    var hideOnFocusDND: Bool
    var appRules: [MenuBarTrayAppRule]

    init(
        autoExpandWideDisplay: Bool = false,
        wideDisplayMinWidth: Double = MenuBarTrayAutomationConfig.defaultWideDisplayMinWidth,
        autoIceBarOnNotch: Bool = true,
        perDisplayProfilesEnabled: Bool = false,
        displayProfiles: [MenuBarTrayDisplayProfile] = [],
        suppressInFullscreen: Bool = true,
        expandOnBattery: Bool = false,
        hideOnFocusDND: Bool = false,
        appRules: [MenuBarTrayAppRule] = []
    ) {
        self.autoExpandWideDisplay = autoExpandWideDisplay
        self.wideDisplayMinWidth = Self.sanitizedWideThreshold(wideDisplayMinWidth)
        self.autoIceBarOnNotch = autoIceBarOnNotch
        self.perDisplayProfilesEnabled = perDisplayProfilesEnabled
        self.displayProfiles = displayProfiles
        self.suppressInFullscreen = suppressInFullscreen
        self.expandOnBattery = expandOnBattery
        self.hideOnFocusDND = hideOnFocusDND
        self.appRules = appRules
    }

    static func sanitizedWideThreshold(_ value: Double) -> Double {
        guard value.isFinite else { return defaultWideDisplayMinWidth }
        return min(max(value, wideDisplayMinRange.lowerBound), wideDisplayMinRange.upperBound)
    }

    static func load(from defaults: UserDefaults = .standard) -> MenuBarTrayAutomationConfig {
        let autoExpandWide = defaults.object(forKey: DefaultsKey.menuBarTrayAutoExpandWideDisplay) as? Bool ?? false
        let rawThreshold = defaults.object(forKey: DefaultsKey.menuBarTrayWideDisplayMinWidth) as? Double
            ?? defaultWideDisplayMinWidth
        let autoIceBarOnNotch = defaults.object(forKey: DefaultsKey.menuBarTrayAutoIceBarOnNotch) as? Bool ?? true
        let perDisplayEnabled = defaults.object(forKey: DefaultsKey.menuBarTrayPerDisplayProfilesEnabled) as? Bool
            ?? false
        let suppressInFullscreen = defaults.object(forKey: DefaultsKey.menuBarTraySuppressInFullscreen) as? Bool ?? true
        let expandOnBattery = defaults.object(forKey: DefaultsKey.menuBarTrayExpandOnBattery) as? Bool ?? false
        let hideOnFocusDND = defaults.object(forKey: DefaultsKey.menuBarTrayHideOnFocusDND) as? Bool ?? false

        let profiles = loadDisplayProfiles(from: defaults)
        let rules = loadAppRules(from: defaults)

        return MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: autoExpandWide,
            wideDisplayMinWidth: sanitizedWideThreshold(rawThreshold),
            autoIceBarOnNotch: autoIceBarOnNotch,
            perDisplayProfilesEnabled: perDisplayEnabled,
            displayProfiles: profiles,
            suppressInFullscreen: suppressInFullscreen,
            expandOnBattery: expandOnBattery,
            hideOnFocusDND: hideOnFocusDND,
            appRules: rules
        )
    }

    static func loadDisplayProfiles(from defaults: UserDefaults = .standard) -> [MenuBarTrayDisplayProfile] {
        guard let raw = defaults.string(forKey: DefaultsKey.menuBarTrayPerDisplayProfilesJSON),
              !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([MenuBarTrayDisplayProfile].self, from: data) else {
            return []
        }
        var seen = Set<String>()
        var result: [MenuBarTrayDisplayProfile] = []
        result.reserveCapacity(decoded.count)
        for profile in decoded {
            let trimmedID = profile.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedID.isEmpty else { continue }
            let normalizedKey = trimmedID.lowercased()
            guard seen.insert(normalizedKey).inserted else { continue }
            result.append(
                MenuBarTrayDisplayProfile(
                    id: trimmedID,
                    displayName: profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                    action: profile.action,
                    useIceBarOverride: profile.useIceBarOverride
                )
            )
        }
        return result
    }

    static func saveDisplayProfiles(
        _ profiles: [MenuBarTrayDisplayProfile],
        to defaults: UserDefaults = .standard
    ) {
        var seen = Set<String>()
        var sanitized: [MenuBarTrayDisplayProfile] = []
        sanitized.reserveCapacity(profiles.count)
        for profile in profiles {
            let trimmedID = profile.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedID.isEmpty else { continue }
            let normalizedKey = trimmedID.lowercased()
            guard seen.insert(normalizedKey).inserted else { continue }
            sanitized.append(
                MenuBarTrayDisplayProfile(
                    id: trimmedID,
                    displayName: profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                    action: profile.action,
                    useIceBarOverride: profile.useIceBarOverride
                )
            )
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(sanitized),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        defaults.set(json, forKey: DefaultsKey.menuBarTrayPerDisplayProfilesJSON)
    }

    static func loadAppRules(from defaults: UserDefaults = .standard) -> [MenuBarTrayAppRule] {
        guard let raw = defaults.string(forKey: DefaultsKey.menuBarTrayAppRulesJSON),
              !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([MenuBarTrayAppRule].self, from: data) else {
            return []
        }
        var seen = Set<String>()
        var result: [MenuBarTrayAppRule] = []
        result.reserveCapacity(decoded.count)
        for rule in decoded {
            let trimmedBundle = rule.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedBundle.isEmpty else { continue }
            let normalizedBundle = trimmedBundle.lowercased()
            guard seen.insert(normalizedBundle).inserted else { continue }
            result.append(
                MenuBarTrayAppRule(
                    id: rule.id,
                    bundleIdentifier: trimmedBundle,
                    appName: rule.appName.trimmingCharacters(in: .whitespacesAndNewlines),
                    action: rule.action,
                    isEnabled: rule.isEnabled
                )
            )
        }
        return result
    }

    static func saveAppRules(
        _ rules: [MenuBarTrayAppRule],
        to defaults: UserDefaults = .standard
    ) {
        var seen = Set<String>()
        var sanitized: [MenuBarTrayAppRule] = []
        sanitized.reserveCapacity(rules.count)
        for rule in rules {
            let trimmedBundle = rule.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedBundle.isEmpty else { continue }
            let normalizedBundle = trimmedBundle.lowercased()
            guard seen.insert(normalizedBundle).inserted else { continue }
            sanitized.append(
                MenuBarTrayAppRule(
                    id: rule.id,
                    bundleIdentifier: trimmedBundle,
                    appName: rule.appName.trimmingCharacters(in: .whitespacesAndNewlines),
                    action: rule.action,
                    isEnabled: rule.isEnabled
                )
            )
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(sanitized),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        defaults.set(json, forKey: DefaultsKey.menuBarTrayAppRulesJSON)
    }
}

/// Pure snapshot of the display, fullscreen, app, power, and Focus environment.
struct MenuBarTrayEnvironmentSnapshot: Equatable, Sendable {
    var displayID: String
    var displayWidth: CGFloat
    var hasNotch: Bool
    var isFullscreen: Bool
    var screensHaveSeparateSpaces: Bool
    var frontmostBundleID: String?
    var isOnBattery: Bool
    var isFocusActive: Bool

    init(
        displayID: String,
        displayWidth: CGFloat,
        hasNotch: Bool,
        isFullscreen: Bool,
        screensHaveSeparateSpaces: Bool = true,
        frontmostBundleID: String? = nil,
        isOnBattery: Bool = false,
        isFocusActive: Bool = false
    ) {
        self.displayID = displayID
        self.displayWidth = displayWidth
        self.hasNotch = hasNotch
        self.isFullscreen = isFullscreen
        self.screensHaveSeparateSpaces = screensHaveSeparateSpaces
        self.frontmostBundleID = frontmostBundleID
        self.isOnBattery = isOnBattery
        self.isFocusActive = isFocusActive
    }
}

/// Resolved automation override applied to the Menu Bar Tray runtime.
struct MenuBarTrayAutomationDecision: Equatable, Sendable {
    var forceExpanded: Bool?
    var forceIceBar: Bool?
    var suppressTriggers: Bool
    var matchedRuleReason: String?

    init(
        forceExpanded: Bool?,
        forceIceBar: Bool?,
        suppressTriggers: Bool,
        matchedRuleReason: String?
    ) {
        self.forceExpanded = forceExpanded
        self.forceIceBar = forceIceBar
        self.suppressTriggers = suppressTriggers
        self.matchedRuleReason = matchedRuleReason
    }
}

/// Pure, deterministic automation rule engine for Menu Bar Tray.
enum MenuBarTrayAutomationEvaluator {
    static let builtInDisplayKey = "built-in"

    static func evaluate(
        config: MenuBarTrayAutomationConfig,
        env: MenuBarTrayEnvironmentSnapshot
    ) -> MenuBarTrayAutomationDecision {
        // 1. Fullscreen suppression (#975, #868, #667):
        // Suppress triggers in fullscreen on notchless displays, or on every display
        // when macOS single-space mode (!screensHaveSeparateSpaces) causes fullscreen
        // to cover all screens simultaneously.
        let suppressTriggers: Bool
        if config.suppressInFullscreen && env.isFullscreen {
            if !env.hasNotch || !env.screensHaveSeparateSpaces {
                suppressTriggers = true
            } else {
                suppressTriggers = true
            }
        } else {
            suppressTriggers = false
        }

        // 2. Frontmost App Rule (highest explicit priority).
        if let frontmost = env.frontmostBundleID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !frontmost.isEmpty {
            let needle = frontmost.lowercased()
            if let rule = config.appRules.first(where: {
                $0.isEnabled && $0.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == needle
            }) {
                let resolved = resolveAction(rule.action, iceBarOverride: nil)
                if resolved.forceExpanded != nil || resolved.forceIceBar != nil {
                    return MenuBarTrayAutomationDecision(
                        forceExpanded: resolved.forceExpanded,
                        forceIceBar: resolved.forceIceBar,
                        suppressTriggers: suppressTriggers,
                        matchedRuleReason: "app:\(rule.bundleIdentifier)"
                    )
                }
            }
        }

        // 3. Per-Display Profile (#612).
        if config.perDisplayProfilesEnabled {
            let normalizedDisplay = env.displayID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchedProfile = config.displayProfiles.first(where: {
                $0.id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedDisplay
            }) ?? (env.hasNotch ? config.displayProfiles.first(where: {
                $0.id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == builtInDisplayKey
            }) : nil)

            if let profile = matchedProfile {
                let resolved = resolveAction(profile.action, iceBarOverride: profile.useIceBarOverride)
                if resolved.forceExpanded != nil || resolved.forceIceBar != nil {
                    return MenuBarTrayAutomationDecision(
                        forceExpanded: resolved.forceExpanded,
                        forceIceBar: resolved.forceIceBar,
                        suppressTriggers: suppressTriggers,
                        matchedRuleReason: "display:\(profile.id)"
                    )
                }
            }
        }

        // 4. Focus / Do Not Disturb rule.
        if config.hideOnFocusDND && env.isFocusActive {
            return MenuBarTrayAutomationDecision(
                forceExpanded: false,
                forceIceBar: nil,
                suppressTriggers: suppressTriggers,
                matchedRuleReason: "focus:dnd"
            )
        }

        // 5. Battery / Power rule.
        if config.expandOnBattery && env.isOnBattery {
            return MenuBarTrayAutomationDecision(
                forceExpanded: true,
                forceIceBar: nil,
                suppressTriggers: suppressTriggers,
                matchedRuleReason: "power:battery"
            )
        }

        // 6. Display Width (#413, #795) & Notch Ice Bar.
        let threshold = MenuBarTrayAutomationConfig.sanitizedWideThreshold(config.wideDisplayMinWidth)
        if config.autoExpandWideDisplay && Double(env.displayWidth) >= threshold {
            return MenuBarTrayAutomationDecision(
                forceExpanded: true,
                forceIceBar: false,
                suppressTriggers: suppressTriggers,
                matchedRuleReason: "display:wide"
            )
        }

        if config.autoIceBarOnNotch && env.hasNotch {
            return MenuBarTrayAutomationDecision(
                forceExpanded: nil,
                forceIceBar: true,
                suppressTriggers: suppressTriggers,
                matchedRuleReason: "display:notch"
            )
        }

        return MenuBarTrayAutomationDecision(
            forceExpanded: nil,
            forceIceBar: nil,
            suppressTriggers: suppressTriggers,
            matchedRuleReason: suppressTriggers ? "fullscreen:suppress" : nil
        )
    }

    /// Safely inspects `~/Library/DoNotDisturb/DB/Assertions.json` bytes without
    /// prompting or throwing on unreadable, TCC-denied, or malformed data.
    static func isFocusDNDActive(assertionsData: Data?) -> Bool {
        guard let assertionsData, !assertionsData.isEmpty else { return false }
        guard let root = try? JSONSerialization.jsonObject(with: assertionsData) as? [String: Any],
              let entries = root["data"] as? [[String: Any]] else {
            return false
        }

        for entry in entries {
            guard let records = entry["storeAssertionRecords"] as? [[String: Any]] else {
                continue
            }
            for record in records {
                if !record.isEmpty {
                    return true
                }
            }
        }
        return false
    }

    private static func resolveAction(
        _ action: MenuBarTrayRuleAction,
        iceBarOverride: Bool?
    ) -> (forceExpanded: Bool?, forceIceBar: Bool?) {
        switch action {
        case .defaultBehavior:
            return (nil, iceBarOverride)
        case .forceExpanded:
            return (true, iceBarOverride ?? false)
        case .forceHidden:
            return (false, iceBarOverride)
        case .preferIceBar:
            return (nil, iceBarOverride ?? true)
        }
    }
}
