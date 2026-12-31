// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// Unit tests for Menu Bar Tray automation evaluation, persistence, Focus DND
/// assertions parsing, fullscreen multi-monitor guards, and 18-locale contracts.
enum MenuBarTrayAutomationTests {
    static func run(_ suite: TestSuite) {
        wideDisplayThresholdAndSanitization(suite)
        notchedDisplayAutoIceBar(suite)
        fullscreenSuppression(suite)
        perDisplayProfilesAndPersistence(suite)
        frontmostAppRulePrecedenceAndPersistence(suite)
        focusDNDParsingAndRule(suite)
        batteryRule(suite)
        localizationContracts(suite)
    }

    // MARK: - Wide Display (#413, #795)

    private static func wideDisplayThresholdAndSanitization(_ suite: TestSuite) {
        suite.expectClose(
            MenuBarTrayAutomationConfig.sanitizedWideThreshold(800),
            1280,
            "clamps too-small wide display threshold up to 1280"
        )
        suite.expectClose(
            MenuBarTrayAutomationConfig.sanitizedWideThreshold(5120),
            3840,
            "clamps too-large wide display threshold down to 3840"
        )
        suite.expectClose(
            MenuBarTrayAutomationConfig.sanitizedWideThreshold(.nan),
            1920,
            "non-finite threshold falls back to default 1920"
        )
        suite.expectClose(
            MenuBarTrayAutomationConfig.sanitizedWideThreshold(2560),
            2560,
            "in-range threshold stays unchanged"
        )

        let config = MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: true,
            wideDisplayMinWidth: 1920,
            autoIceBarOnNotch: true
        )

        let wideEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: "69733248",
            displayWidth: 2560,
            hasNotch: false,
            isFullscreen: false
        )
        let wideDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: wideEnv)
        suite.expect(wideDecision.forceExpanded == true && wideDecision.forceIceBar == false,
                     "wide display meeting threshold expands inline and disables Ice Bar")
        suite.expect(wideDecision.matchedRuleReason == "display:wide",
                     "wide display records display:wide reason")

        let exactEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: "69733248",
            displayWidth: 1920,
            hasNotch: true,
            isFullscreen: false
        )
        let exactDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: exactEnv)
        suite.expect(exactDecision.forceExpanded == true && exactDecision.forceIceBar == false,
                     "display exactly at threshold expands inline even before notch Ice Bar fallback")

        let narrowEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: "69733248",
            displayWidth: 1512,
            hasNotch: false,
            isFullscreen: false
        )
        let narrowDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: narrowEnv)
        suite.expect(narrowDecision.forceExpanded == nil && narrowDecision.forceIceBar == nil,
                     "narrow unnotched display below threshold leaves manual control untouched")
    }

    // MARK: - Notched Display Auto Ice Bar

    private static func notchedDisplayAutoIceBar(_ suite: TestSuite) {
        let enabledConfig = MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: false,
            autoIceBarOnNotch: true
        )
        let notchEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: MenuBarTrayAutomationEvaluator.builtInDisplayKey,
            displayWidth: 1512,
            hasNotch: true,
            isFullscreen: false
        )
        let decision = MenuBarTrayAutomationEvaluator.evaluate(config: enabledConfig, env: notchEnv)
        suite.expect(decision.forceExpanded == nil && decision.forceIceBar == true,
                     "notched display forces Ice Bar when autoIceBarOnNotch is enabled")
        suite.expect(decision.matchedRuleReason == "display:notch",
                     "notched display records display:notch reason")

        let disabledConfig = MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: false,
            autoIceBarOnNotch: false
        )
        let disabledDecision = MenuBarTrayAutomationEvaluator.evaluate(config: disabledConfig, env: notchEnv)
        suite.expect(disabledDecision.forceIceBar == nil,
                     "notched display leaves Ice Bar unset when autoIceBarOnNotch is disabled")
    }

    // MARK: - Fullscreen Suppression (#975, #868, #667)

    private static func fullscreenSuppression(_ suite: TestSuite) {
        let config = MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: false,
            autoIceBarOnNotch: false,
            suppressInFullscreen: true
        )

        let notchlessFullscreen = MenuBarTrayEnvironmentSnapshot(
            displayID: "2001",
            displayWidth: 2560,
            hasNotch: false,
            isFullscreen: true,
            screensHaveSeparateSpaces: true
        )
        let notchlessDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: notchlessFullscreen)
        suite.expect(notchlessDecision.suppressTriggers == true,
                     "notchless display suppresses triggers in fullscreen (#975, #868)")

        let notchedFullscreen = MenuBarTrayEnvironmentSnapshot(
            displayID: MenuBarTrayAutomationEvaluator.builtInDisplayKey,
            displayWidth: 1512,
            hasNotch: true,
            isFullscreen: true,
            screensHaveSeparateSpaces: true
        )
        let notchedDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: notchedFullscreen)
        suite.expect(notchedDecision.suppressTriggers == true,
                     "notched display suppresses triggers in fullscreen when enabled")

        let singleSpaceMultiMonitor = MenuBarTrayEnvironmentSnapshot(
            displayID: MenuBarTrayAutomationEvaluator.builtInDisplayKey,
            displayWidth: 1512,
            hasNotch: true,
            isFullscreen: true,
            screensHaveSeparateSpaces: false
        )
        let singleSpaceDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: singleSpaceMultiMonitor)
        suite.expect(singleSpaceDecision.suppressTriggers == true,
                     "single-space multi-monitor fullscreen suppresses triggers (#667)")

        let disabledConfig = MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: false,
            autoIceBarOnNotch: false,
            suppressInFullscreen: false
        )
        let unsuppressed = MenuBarTrayAutomationEvaluator.evaluate(config: disabledConfig, env: notchlessFullscreen)
        suite.expect(unsuppressed.suppressTriggers == false,
                     "fullscreen suppression stays off when disabled in config")
    }

    // MARK: - Per-Display Profiles (#612)

    private static func perDisplayProfilesAndPersistence(_ suite: TestSuite) {
        let suiteName = "com.noctier.tests.menuBarTrayAutomation.profiles.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            suite.expect(false, "failed to create isolated UserDefaults suite for display profiles")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let profiles = [
            MenuBarTrayDisplayProfile(
                id: "built-in",
                displayName: "Built-in Retina Display",
                action: .preferIceBar,
                useIceBarOverride: true
            ),
            MenuBarTrayDisplayProfile(
                id: "987654",
                displayName: "Studio Display",
                action: .forceExpanded,
                useIceBarOverride: false
            )
        ]

        MenuBarTrayAutomationConfig.saveDisplayProfiles(profiles, to: defaults)
        let reloaded = MenuBarTrayAutomationConfig.loadDisplayProfiles(from: defaults)
        suite.expect(reloaded == profiles,
                     "display profiles survive JSON round-trip persistence")

        defaults.set(true, forKey: DefaultsKey.menuBarTrayPerDisplayProfilesEnabled)
        let loadedConfig = MenuBarTrayAutomationConfig.load(from: defaults)
        suite.expect(loadedConfig.perDisplayProfilesEnabled && loadedConfig.displayProfiles == profiles,
                     "MenuBarTrayAutomationConfig.load decodes saved display profiles")

        // Exact display ID match wins over battery/wide defaults.
        let externalEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: "987654",
            displayWidth: 1600,
            hasNotch: false,
            isFullscreen: false
        )
        let externalDecision = MenuBarTrayAutomationEvaluator.evaluate(config: loadedConfig, env: externalEnv)
        suite.expect(externalDecision.forceExpanded == true && externalDecision.forceIceBar == false,
                     "matching external display profile applies forceExpanded")
        suite.expect(externalDecision.matchedRuleReason == "display:987654",
                     "matching external display profile sets matchedRuleReason")

        // Built-in fallback matches when display has a notch even if numeric ID is passed.
        let builtInNotchEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: "1",
            displayWidth: 1512,
            hasNotch: true,
            isFullscreen: false
        )
        let builtInDecision = MenuBarTrayAutomationEvaluator.evaluate(config: loadedConfig, env: builtInNotchEnv)
        suite.expect(builtInDecision.forceIceBar == true && builtInDecision.matchedRuleReason == "display:built-in",
                     "notched display falls back to built-in profile when exact ID is absent")
    }

    // MARK: - Frontmost App Rules & Precedence

    private static func frontmostAppRulePrecedenceAndPersistence(_ suite: TestSuite) {
        let suiteName = "com.noctier.tests.menuBarTrayAutomation.apps.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            suite.expect(false, "failed to create isolated UserDefaults suite for app rules")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let xcodeRule = MenuBarTrayAppRule(
            bundleIdentifier: "com.apple.dt.Xcode",
            appName: "Xcode",
            action: .forceHidden,
            isEnabled: true
        )
        let disabledSafariRule = MenuBarTrayAppRule(
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari",
            action: .forceHidden,
            isEnabled: false
        )

        MenuBarTrayAutomationConfig.saveAppRules([xcodeRule, disabledSafariRule], to: defaults)
        let reloaded = MenuBarTrayAutomationConfig.loadAppRules(from: defaults)
        suite.expect(reloaded == [xcodeRule, disabledSafariRule],
                     "app rules survive JSON round-trip persistence")

        let config = MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: true,
            wideDisplayMinWidth: 1920,
            autoIceBarOnNotch: true,
            perDisplayProfilesEnabled: true,
            displayProfiles: [
                MenuBarTrayDisplayProfile(
                    id: "555",
                    displayName: "Wide Monitor",
                    action: .forceExpanded,
                    useIceBarOverride: false
                )
            ],
            suppressInFullscreen: true,
            expandOnBattery: true,
            hideOnFocusDND: true,
            appRules: reloaded
        )

        // Enabled frontmost app rule takes precedence over display profile, Focus, Battery, and wide width.
        let xcodeEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: "555",
            displayWidth: 3840,
            hasNotch: false,
            isFullscreen: false,
            frontmostBundleID: "COM.APPLE.DT.XCODE",
            isOnBattery: true,
            isFocusActive: false
        )
        let xcodeDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: xcodeEnv)
        suite.expect(xcodeDecision.forceExpanded == false,
                     "enabled frontmost app rule beats display profile, battery, and wide display")
        suite.expect(xcodeDecision.matchedRuleReason == "app:com.apple.dt.Xcode",
                     "enabled frontmost app rule records app reason")

        // Disabled app rule is ignored so lower-priority rules take effect.
        let safariEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: "555",
            displayWidth: 3840,
            hasNotch: false,
            isFullscreen: false,
            frontmostBundleID: "com.apple.Safari",
            isOnBattery: true,
            isFocusActive: false
        )
        let safariDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: safariEnv)
        suite.expect(safariDecision.forceExpanded == true && safariDecision.matchedRuleReason == "display:555",
                     "disabled frontmost app rule is skipped in favor of next matching rule")
    }

    // MARK: - Focus / DND Assertions Parser & Rule

    private static func focusDNDParsingAndRule(_ suite: TestSuite) {
        let activeJSON = """
        {
          "data": [
            {
              "storeAssertionRecords": [
                {
                  "assertionDetails": {
                    "assertionDetailsModeIdentifier": "com.apple.donotdisturb.mode.default"
                  }
                }
              ]
            }
          ]
        }
        """.data(using: .utf8)
        let emptyJSON = """
        {
          "data": [
            {
              "storeAssertionRecords": []
            }
          ]
        }
        """.data(using: .utf8)
        let malformedJSON = Data("{ not valid json".utf8)

        suite.expect(MenuBarTrayAutomationEvaluator.isFocusDNDActive(assertionsData: activeJSON) == true,
                     "active Assertions.json payload reports Focus active")
        suite.expect(MenuBarTrayAutomationEvaluator.isFocusDNDActive(assertionsData: emptyJSON) == false,
                     "empty storeAssertionRecords payload reports Focus inactive")
        suite.expect(MenuBarTrayAutomationEvaluator.isFocusDNDActive(assertionsData: malformedJSON) == false,
                     "malformed Assertions.json payload returns false safely")
        suite.expect(MenuBarTrayAutomationEvaluator.isFocusDNDActive(assertionsData: nil) == false,
                     "nil Assertions.json payload returns false safely")

        let config = MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: true,
            wideDisplayMinWidth: 1920,
            autoIceBarOnNotch: false,
            expandOnBattery: true,
            hideOnFocusDND: true
        )
        let focusEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: "999",
            displayWidth: 2560,
            hasNotch: false,
            isFullscreen: false,
            isOnBattery: true,
            isFocusActive: true
        )
        let decision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: focusEnv)
        suite.expect(decision.forceExpanded == false && decision.matchedRuleReason == "focus:dnd",
                     "Focus rule forces collapsed and takes precedence over battery and wide display")
    }

    // MARK: - Battery Rule

    private static func batteryRule(_ suite: TestSuite) {
        let config = MenuBarTrayAutomationConfig(
            autoExpandWideDisplay: false,
            autoIceBarOnNotch: true,
            expandOnBattery: true,
            hideOnFocusDND: false
        )
        let batteryEnv = MenuBarTrayEnvironmentSnapshot(
            displayID: MenuBarTrayAutomationEvaluator.builtInDisplayKey,
            displayWidth: 1512,
            hasNotch: true,
            isFullscreen: false,
            isOnBattery: true,
            isFocusActive: false
        )
        let onBatteryDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: batteryEnv)
        suite.expect(onBatteryDecision.forceExpanded == true && onBatteryDecision.matchedRuleReason == "power:battery",
                     "battery rule forces expanded while running on battery power")

        var acEnv = batteryEnv
        acEnv.isOnBattery = false
        let acDecision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: acEnv)
        suite.expect(acDecision.forceExpanded == nil && acDecision.forceIceBar == true,
                     "AC power skips battery rule and falls through to notch Ice Bar")
    }

    // MARK: - 18-Locale Strings Contract

    private static func localizationContracts(_ suite: TestSuite) {
        suite.expect(AppLanguage.allCases.count == 18,
                     "AppLanguage covers all 18 locales")

        let base = FeatureStrings.menuBarTrayAutomation(.enUS)
        let baseChildren = Array(Mirror(reflecting: base).children)

        for language in AppLanguage.allCases {
            let strings = FeatureStrings.menuBarTrayAutomation(language)
            let children = Array(Mirror(reflecting: strings).children)
            suite.expect(children.count == baseChildren.count && !children.isEmpty,
                         "MenuBarTrayAutomationStrings for \(language.rawValue) has complete fields")

            for (baseChild, child) in zip(baseChildren, children) {
                guard let label = baseChild.label,
                      let baseValue = baseChild.value as? String,
                      let value = child.value as? String else {
                    continue
                }

                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                suite.expect(!trimmed.isEmpty,
                             "MenuBarTrayAutomationStrings.\(label) for \(language.rawValue) is non-empty")
                suite.expect(!value.contains("\u{2014}"),
                             "MenuBarTrayAutomationStrings.\(label) for \(language.rawValue) contains no em dash")
                suite.expect(!value.contains("'"),
                             "MenuBarTrayAutomationStrings.\(label) for \(language.rawValue) contains no straight apostrophe")

                if language == .fr {
                    let forbiddenFrench = [" ;", " :", " !", " ?", " \u{00BB}", "\u{00AB} "]
                    suite.expect(!forbiddenFrench.contains(where: { value.contains($0) }),
                                 "MenuBarTrayAutomationStrings.\(label) for fr obeys non-breaking French punctuation")
                }

                if label.hasSuffix("Format") {
                    let expectedArgs = TestFormat.parse(baseValue)?.arguments
                    let actualArgs = TestFormat.parse(value)?.arguments
                    suite.expect(expectedArgs != nil && expectedArgs == actualArgs,
                                 "MenuBarTrayAutomationStrings.\(label) for \(language.rawValue) matches enUS format placeholders")
                }
            }
        }
    }
}
