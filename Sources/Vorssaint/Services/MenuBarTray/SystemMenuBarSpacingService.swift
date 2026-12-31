// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Reads, writes, and resets global macOS menu bar item spacing preferences
/// (`NSStatusItemSpacing` and `NSStatusItemSelectionPadding`), and safely
/// relaunches non-protected menu bar accessory apps so changes take effect (#5287).
enum SystemMenuBarSpacingService {
    static let minValue = 0
    static let maxValue = 24
    static let spacingKey = "NSStatusItemSpacing"
    static let selectionPaddingKey = "NSStatusItemSelectionPadding"

    private static let defaultsPath = "/usr/bin/defaults"
    private static let killallPath = "/usr/bin/killall"
    private static let commandTimeout: TimeInterval = 5.0
    private static let killallTimeout: TimeInterval = 3.0

    struct Configuration: Equatable, Sendable {
        var spacing: Int?
        var selectionPadding: Int?

        init(spacing: Int? = nil, selectionPadding: Int? = nil) {
            self.spacing = spacing
            self.selectionPadding = selectionPadding
        }
    }

    enum SpacingPreset: String, CaseIterable, Sendable {
        case ultraCompact
        case compact
        case balanced
        case macOSDefault

        var configuration: Configuration {
            switch self {
            case .ultraCompact:
                return Configuration(spacing: 2, selectionPadding: 2)
            case .compact:
                return Configuration(spacing: 6, selectionPadding: 4)
            case .balanced:
                return Configuration(spacing: 10, selectionPadding: 6)
            case .macOSDefault:
                return Configuration(spacing: nil, selectionPadding: nil)
            }
        }

        static func matching(_ config: Configuration) -> SpacingPreset? {
            let normalized = Configuration(
                spacing: sanitized(config.spacing),
                selectionPadding: sanitized(config.selectionPadding)
            )
            return Self.allCases.first { $0.configuration == normalized }
        }
    }

    struct ApplyReport: Equatable, Sendable {
        let succeeded: Bool
        let verifiedConfig: Configuration
        let refreshedSystemDaemons: [String]
        let relaunchedAppCount: Int

        init(
            succeeded: Bool,
            verifiedConfig: Configuration,
            refreshedSystemDaemons: [String],
            relaunchedAppCount: Int
        ) {
            self.succeeded = succeeded
            self.verifiedConfig = verifiedConfig
            self.refreshedSystemDaemons = refreshedSystemDaemons
            self.relaunchedAppCount = relaunchedAppCount
        }
    }

    /// System and critical macOS processes that must never be terminated when
    /// refreshing menu bar spacing.
    static let defaultProtectedBundleIDs: Set<String> = {
        var protected: Set<String> = [
            "com.apple.controlcenter",
            "com.apple.SystemUIServer",
            "com.apple.WindowManager",
            "com.apple.dock",
            "com.apple.finder",
            "com.apple.Spotlight",
            "com.apple.loginwindow",
            "com.apple.NotificationCenter",
            "com.apple.universalaccesscontrol",
            "com.apple.VoiceOver",
            "com.apple.ScreenContinuity",
            "com.apple.accessibility.universalAccessAuthWarn"
        ]
        if let ownBundleID = Bundle.main.bundleIdentifier, !ownBundleID.isEmpty {
            protected.insert(ownBundleID)
        }
        return protected
    }()

    /// Clamps valid spacing values to `minValue...maxValue` and normalizes `nil`
    /// or negative values to `nil` (system default).
    static func sanitized(_ value: Int?) -> Int? {
        guard let value, value >= minValue else { return nil }
        return min(maxValue, value)
    }

    /// Reads the active global domain configuration for status item spacing and
    /// selection padding, checking `kCFPreferencesCurrentHost` first before
    /// falling back to `kCFPreferencesAnyHost` to match macOS lookup order.
    static func readCurrent(
        currentHostDomain: [String: Any]? = nil,
        anyHostDomain: [String: Any]? = nil
    ) -> Configuration {
        if currentHostDomain == nil || anyHostDomain == nil {
            CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        }

        let anyFallback: [String: Any]?
        if let anyHostDomain {
            anyFallback = anyHostDomain
        } else {
            anyFallback = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)
        }

        func readKey(_ key: String) -> Int? {
            let currentValue: Any?
            if let currentHostDomain {
                currentValue = currentHostDomain[key]
            } else {
                currentValue = CFPreferencesCopyValue(
                    key as CFString,
                    kCFPreferencesAnyApplication,
                    kCFPreferencesCurrentUser,
                    kCFPreferencesCurrentHost
                )
            }
            if let currentValue, let parsed = parseInt(currentValue) {
                return sanitized(parsed)
            }

            let anyValue: Any?
            if let anyHostDomain {
                anyValue = anyHostDomain[key]
            } else {
                anyValue = CFPreferencesCopyValue(
                    key as CFString,
                    kCFPreferencesAnyApplication,
                    kCFPreferencesCurrentUser,
                    kCFPreferencesAnyHost
                ) ?? anyFallback?[key]
            }
            return sanitized(parseInt(anyValue))
        }

        return Configuration(
            spacing: readKey(spacingKey),
            selectionPadding: readKey(selectionPaddingKey)
        )
    }

    /// Reads status item spacing configuration from an explicit global domain
    /// dictionary, or from live macOS preferences when `globalDomain` is `nil`.
    static func readCurrent(globalDomain: [String: Any]?) -> Configuration {
        guard let globalDomain else {
            return readCurrent(currentHostDomain: nil, anyHostDomain: nil)
        }
        return readCurrent(currentHostDomain: [:], anyHostDomain: globalDomain)
    }

    /// Applies spacing and selection padding values to both `-currentHost` and
    /// `-globalDomain` via `/usr/bin/defaults` with a bounded 5-second timeout,
    /// then synchronizes CFPreferences so newly spawned processes see the update.
    ///
    /// A `nil` field deletes the corresponding preference key from both hosts to
    /// restore macOS default.
    @discardableResult
    static func apply(_ config: Configuration) -> Bool {
        let cleanSpacing = sanitized(config.spacing)
        let cleanPadding = sanitized(config.selectionPadding)

        let spacingCurrentHost = writeOrDeleteKey(spacingKey, value: cleanSpacing, currentHost: true)
        let spacingAnyHost = writeOrDeleteKey(spacingKey, value: cleanSpacing, currentHost: false)
        let paddingCurrentHost = writeOrDeleteKey(selectionPaddingKey, value: cleanPadding, currentHost: true)
        let paddingAnyHost = writeOrDeleteKey(selectionPaddingKey, value: cleanPadding, currentHost: false)

        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        return spacingCurrentHost && spacingAnyHost && paddingCurrentHost && paddingAnyHost
    }

    /// Resets both `NSStatusItemSpacing` and `NSStatusItemSelectionPadding` back
    /// to macOS system defaults.
    @discardableResult
    static func resetToDefault() -> Bool {
        apply(Configuration(spacing: nil, selectionPadding: nil))
    }

    /// Returns the macOS system menu bar daemons managed by `launchd` KeepAlive
    /// that read `NSStatusItemSpacing` at process launch.
    static func systemMenuBarDaemons(
        isMacOS27OrLater: Bool = MenuBarTrayGeometry.isMacOS27OrLater()
    ) -> [String] {
        if isMacOS27OrLater {
            return ["ControlCenter", "SystemUIServer", "MenuBarAgent"]
        }
        return ["ControlCenter", "SystemUIServer"]
    }

    /// Signals each target macOS system menu bar daemon via `/usr/bin/killall`
    /// so `launchd` respawns it with the updated global spacing preferences.
    ///
    /// Returns the daemon names successfully signaled (`status == 0`).
    @discardableResult
    static func refreshSystemMenuBarDaemons(daemons: [String]? = nil) -> [String] {
        let targets = daemons ?? systemMenuBarDaemons()
        var refreshed: [String] = []
        refreshed.reserveCapacity(targets.count)

        for daemon in targets where !daemon.isEmpty {
            let result = BoundedProcessRunner.run(
                killallPath,
                [daemon],
                timeout: killallTimeout,
                maxOutputBytes: 1024
            )
            if !result.timedOut && result.status == 0 {
                refreshed.append(daemon)
            }
        }

        return refreshed
    }

    /// Applies global spacing preferences, reads back the verified configuration,
    /// optionally refreshes macOS system menu bar daemons and accessory helper
    /// apps, and delivers `ApplyReport` exactly once on the main queue (#923).
    static func applyAndRefresh(
        _ config: Configuration,
        refreshSystemIcons: Bool,
        relaunchAccessoryApps: Bool,
        completion: @escaping @Sendable (ApplyReport) -> Void
    ) {
        let once = OnceBox<ApplyReport>(completion)
        DispatchQueue.global(qos: .utility).async {
            let succeeded = apply(config)
            let verified = readCurrent()
            let refreshedDaemons = (succeeded && refreshSystemIcons)
                ? refreshSystemMenuBarDaemons()
                : []

            if succeeded && relaunchAccessoryApps {
                relaunchSafeMenuBarApps { relaunchedCount in
                    once.finish(
                        with: ApplyReport(
                            succeeded: succeeded,
                            verifiedConfig: verified,
                            refreshedSystemDaemons: refreshedDaemons,
                            relaunchedAppCount: relaunchedCount
                        )
                    )
                }
            } else {
                once.finish(
                    with: ApplyReport(
                        succeeded: succeeded,
                        verifiedConfig: verified,
                        refreshedSystemDaemons: refreshedDaemons,
                        relaunchedAppCount: 0
                    )
                )
            }
        }
    }

    /// Filters running applications down to non-protected, non-Apple menu bar
    /// accessory agents that are safe to relaunch.
    ///
    /// Explicitly uses `continue` (never `break`) when skipping protected or
    /// incompatible processes so later eligible apps are still processed (#1012).
    static func filterRelaunchableApps(
        _ apps: [(bundleID: String, isRegular: Bool, isAgent: Bool)],
        protectedBundleIDs: Set<String> = defaultProtectedBundleIDs
    ) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []

        for app in apps {
            let bundleID = app.bundleID
            if bundleID.isEmpty {
                continue
            }
            if bundleID.hasPrefix("com.apple.") || protectedBundleIDs.contains(bundleID) {
                continue
            }
            if !app.isAgent || app.isRegular {
                continue
            }
            if seen.contains(bundleID) {
                continue
            }
            seen.insert(bundleID)
            result.append(bundleID)
        }

        return result
    }

    /// Gracefully terminates and relaunches eligible non-protected menu bar
    /// accessory apps so macOS reloads their status items with updated spacing.
    ///
    /// Guarantees `completion` is called exactly once on the main queue (#923)
    /// and never aborts the loop on a protected or unresponsive app (#1012).
    static func relaunchSafeMenuBarApps(
        protectedBundleIDs: Set<String> = defaultProtectedBundleIDs,
        completion: @escaping @Sendable (Int) -> Void
    ) {
        let once = CompletionOnce(completion)
        let running = NSWorkspace.shared.runningApplications
        let ownPID = ProcessInfo.processInfo.processIdentifier

        var descriptorList: [(bundleID: String, isRegular: Bool, isAgent: Bool)] = []
        var appByBundleID: [String: (app: NSRunningApplication, url: URL)] = [:]

        for app in running {
            if app.processIdentifier == ownPID || app.isTerminated {
                continue
            }
            guard let bundleID = app.bundleIdentifier, !bundleID.isEmpty else {
                continue
            }
            let isRegular = app.activationPolicy == .regular
            let isAgent = app.activationPolicy == .accessory
            descriptorList.append((bundleID: bundleID, isRegular: isRegular, isAgent: isAgent))
            if appByBundleID[bundleID] == nil, let bundleURL = app.bundleURL {
                appByBundleID[bundleID] = (app: app, url: bundleURL)
            }
        }

        let eligibleBundleIDs = filterRelaunchableApps(descriptorList, protectedBundleIDs: protectedBundleIDs)
        let targets: [(app: NSRunningApplication, url: URL)] = eligibleBundleIDs.compactMap { bundleID in
            appByBundleID[bundleID]
        }

        guard !targets.isEmpty else {
            once.finish(with: 0)
            return
        }

        DispatchQueue.global(qos: .utility).async {
            let group = DispatchGroup()
            let counter = AtomicCounter()

            for target in targets {
                if target.app.isTerminated {
                    continue
                }

                let didRequestTerminate = target.app.terminate()
                if !didRequestTerminate {
                    continue
                }

                let deadline = Date().addingTimeInterval(2.5)
                while !target.app.isTerminated && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.05)
                }

                if !target.app.isTerminated {
                    continue
                }

                group.enter()
                let openConfig = NSWorkspace.OpenConfiguration()
                openConfig.activates = false
                openConfig.hides = true
                NSWorkspace.shared.openApplication(at: target.url, configuration: openConfig) { openedApp, error in
                    if openedApp != nil && error == nil {
                        counter.increment()
                    }
                    group.leave()
                }
            }

            _ = group.wait(timeout: .now() + 6.0)
            once.finish(with: counter.value())
        }
    }

    // MARK: - Private Helpers

    private static func parseInt(_ rawValue: Any?) -> Int? {
        if let intValue = rawValue as? Int {
            return intValue
        }
        if let number = rawValue as? NSNumber {
            return number.intValue
        }
        if let stringValue = rawValue as? String {
            return Int(stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func writeOrDeleteKey(_ key: String, value: Int?, currentHost: Bool) -> Bool {
        let hostPrefix: [String] = currentHost ? ["-currentHost"] : []
        let cfHost = currentHost ? kCFPreferencesCurrentHost : kCFPreferencesAnyHost

        if let value {
            let result = BoundedProcessRunner.run(
                defaultsPath,
                hostPrefix + ["write", "-g", key, "-int", String(value)],
                timeout: commandTimeout,
                maxOutputBytes: 4096
            )
            return !result.timedOut && result.status == 0
        }

        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let existingValue = CFPreferencesCopyValue(
            key as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            cfHost
        )
        if existingValue == nil {
            if !currentHost {
                let anyDomain = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain) ?? [:]
                if anyDomain[key] == nil {
                    return true
                }
            } else {
                return true
            }
        }

        let result = BoundedProcessRunner.run(
            defaultsPath,
            hostPrefix + ["delete", "-g", key],
            timeout: commandTimeout,
            maxOutputBytes: 4096
        )
        if !result.timedOut && result.status == 0 {
            return true
        }

        // `defaults delete` exits with status 1 if the key does not exist in that host domain.
        let outputText = String(data: result.output, encoding: .utf8) ?? ""
        if !result.timedOut
            && (outputText.localizedCaseInsensitiveContains("does not exist")
                || outputText.localizedCaseInsensitiveContains("not found")) {
            return true
        }

        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let remaining = CFPreferencesCopyValue(
            key as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            cfHost
        )
        return !result.timedOut && remaining == nil
    }
}

// MARK: - Concurrency Primitives

private final class OnceBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false
    private let callback: @Sendable (Value) -> Void

    init(_ callback: @escaping @Sendable (Value) -> Void) {
        self.callback = callback
    }

    func finish(with value: Value) {
        lock.lock()
        guard !completed else {
            lock.unlock()
            return
        }
        completed = true
        lock.unlock()

        DispatchQueue.main.async {
            self.callback(value)
        }
    }
}

private typealias CompletionOnce = OnceBox<Int>

private final class AtomicCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    func value() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}
