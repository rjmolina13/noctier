// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

/// Unit tests for Menu Bar Tray geometry, conflict detection, popup tracking,
/// search filtering, Ice Bar placement, thumbnail transparency guard, system
/// spacing sanitization, and 18-language localization contracts.
enum MenuBarTrayTests {
    static func run(_ suite: TestSuite) {
        boundedSpacerPlan(suite)
        shortenClampedWidth(suite)
        safeWindowID(suite)
        notchlessFullscreen(suite)
        conflictDetector(suite)
        popupTracker(suite)
        searchPanelFilter(suite)
        iceBarPanelOrigin(suite)
        averageColorGuard(suite)
        systemSpacingService(suite)
        localizationContracts(suite)
    }

    // MARK: - MenuBarTrayGeometry

    private static func boundedSpacerPlan(_ suite: TestSuite) {
        // macOS 27 unnotched display: every spacer strictly below floor(width / 2) - 48.
        let unnotchedWidth: CGFloat = 1920
        let unnotchedLimit = floor(unnotchedWidth / 2.0) - 48.0
        let unnotched = MenuBarTrayGeometry.boundedSpacerPlan(
            screenWidth: unnotchedWidth,
            notchWidth: 0,
            dividerX: 1600
        )
        suite.expect(unnotched.count >= 1 && unnotched.count <= MenuBarTrayGeometry.defaultMaxSpacers,
                     "unnotched spacer plan uses between 1 and 6 spacers (got \(unnotched.count))")
        suite.expect(unnotched.perSpacerWidth < unnotchedLimit && unnotched.perSpacerWidth >= MenuBarTrayGeometry.minimumSpacerWidth,
                     "unnotched per-spacer width stays strictly under floor(width/2)-48 (got \(unnotched.perSpacerWidth) vs \(unnotchedLimit))")
        suite.expectClose(Double(unnotched.totalWidth), Double(unnotched.perSpacerWidth * CGFloat(unnotched.count)),
                          "unnotched totalWidth equals count * perSpacerWidth")

        // Unnotched with nil dividerX covers display span safely without overflowing per-spacer cap.
        let unnotchedNilDivider = MenuBarTrayGeometry.boundedSpacerPlan(
            screenWidth: 2560,
            notchWidth: 0,
            dividerX: nil
        )
        let limit2560 = floor(2560.0 / 2.0) - 48.0
        suite.expect(unnotchedNilDivider.count >= 1 && unnotchedNilDivider.perSpacerWidth < limit2560,
                     "unnotched plan with nil divider stays strictly below half-width cap")

        // macOS 27 notched display: respects both half-width cap and right-of-notch room.
        let notchedWidth: CGFloat = 1512
        let notchWidth: CGFloat = 200
        let notchedHalfLimit = floor(notchedWidth / 2.0) - 48.0
        let rightStripCap = floor((notchedWidth - notchWidth) / 2.0) - 48.0
        let notched = MenuBarTrayGeometry.boundedSpacerPlan(
            screenWidth: notchedWidth,
            notchWidth: notchWidth,
            dividerX: 1200
        )
        suite.expect(notched.count >= 1 && notched.count <= MenuBarTrayGeometry.defaultMaxSpacers,
                     "notched spacer plan stays within spacer count budget")
        suite.expect(notched.perSpacerWidth < notchedHalfLimit && notched.perSpacerWidth <= rightStripCap,
                     "notched per-spacer width respects half-width and right-of-notch caps")

        // Narrow display where half-width margin still allows > 24 pt.
        let narrow800 = MenuBarTrayGeometry.boundedSpacerPlan(
            screenWidth: 800,
            notchWidth: 0,
            dividerX: 640
        )
        suite.expect(narrow800.count >= 1 && narrow800.perSpacerWidth < floor(800.0 / 2.0) - 48.0,
                     "narrow 800 pt display stays strictly below floor(800/2)-48")

        // Ultra-narrow display clamps safely to minimumSpacerWidth (24 pt) without crashing.
        let ultraNarrow = MenuBarTrayGeometry.boundedSpacerPlan(
            screenWidth: 120,
            notchWidth: 0,
            dividerX: 100
        )
        suite.expect(ultraNarrow.count >= 1 && ultraNarrow.perSpacerWidth == MenuBarTrayGeometry.minimumSpacerWidth,
                     "ultra-narrow display clamps spacer width to minimum 24 pt")

        // Degenerate zero-width / zero-budget inputs return empty plan.
        let zeroWidth = MenuBarTrayGeometry.boundedSpacerPlan(screenWidth: 0, notchWidth: 0, dividerX: nil)
        let zeroBudget = MenuBarTrayGeometry.boundedSpacerPlan(screenWidth: 1440, notchWidth: 0, dividerX: 900, maxSpacers: 0)
        suite.expect(zeroWidth.count == 0 && zeroWidth.totalWidth == 0,
                     "zero-width display returns empty spacer plan")
        suite.expect(zeroBudget.count == 0 && zeroBudget.totalWidth == 0,
                     "zero maxSpacers returns empty spacer plan")
    }

    private static func shortenClampedWidth(_ suite: TestSuite) {
        suite.expectClose(
            Double(MenuBarTrayGeometry.shortenClampedWidth(currentWidth: 500, availableWidth: 320, margin: 16)),
            304,
            "clamps oversized width to availableWidth minus margin"
        )
        suite.expectClose(
            Double(MenuBarTrayGeometry.shortenClampedWidth(currentWidth: 120, availableWidth: 320, margin: 16)),
            120,
            "keeps width unchanged when it already fits"
        )
        suite.expectClose(
            Double(MenuBarTrayGeometry.shortenClampedWidth(currentWidth: 100, availableWidth: 10, margin: 16)),
            0,
            "never returns negative width when available space is smaller than margin"
        )
    }

    private static func safeWindowID(_ suite: TestSuite) {
        suite.expect(MenuBarTrayGeometry.safeWindowID(CGWindowID(42)) == 42,
                     "accepts positive CGWindowID")
        suite.expect(MenuBarTrayGeometry.safeWindowID(Int(1024)) == 1024,
                     "accepts valid 32-bit Int")
        suite.expect(MenuBarTrayGeometry.safeWindowID(NSNumber(value: 65535)) == 65535,
                     "accepts valid integer NSNumber")
        suite.expect(MenuBarTrayGeometry.safeWindowID(UInt32.max) == UInt32.max,
                     "accepts maximum 32-bit CGWindowID")

        // Reject macOS 26/27 64-bit proxy identifiers, booleans, floats, zero, negatives, and nil.
        let overflowingInt64 = Int64(UInt32.max) + 1
        let proxyUInt64: UInt64 = (UInt64(1) << 40) | 7
        suite.expect(MenuBarTrayGeometry.safeWindowID(overflowingInt64) == nil,
                     "rejects overflowing Int64 window proxy")
        suite.expect(MenuBarTrayGeometry.safeWindowID(proxyUInt64) == nil,
                     "rejects 64-bit proxy UInt64")
        suite.expect(MenuBarTrayGeometry.safeWindowID(NSNumber(value: overflowingInt64)) == nil,
                     "rejects overflowing NSNumber proxy")
        suite.expect(MenuBarTrayGeometry.safeWindowID(nil) == nil,
                     "rejects nil window ID")
        suite.expect(MenuBarTrayGeometry.safeWindowID(0) == nil,
                     "rejects zero window ID")
        suite.expect(MenuBarTrayGeometry.safeWindowID(-1) == nil,
                     "rejects negative window ID")
        suite.expect(MenuBarTrayGeometry.safeWindowID(NSNumber(value: true)) == nil,
                     "rejects boolean NSNumber")
        suite.expect(MenuBarTrayGeometry.safeWindowID(NSNumber(value: 12.5)) == nil,
                     "rejects floating-point NSNumber")
        suite.expect(MenuBarTrayGeometry.safeWindowID("42") == nil,
                     "rejects string input")
    }

    private static func notchlessFullscreen(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let normalVisible = CGRect(x: 0, y: 0, width: 1920, height: 1055)

        suite.expect(
            MenuBarTrayGeometry.isNotchlessFullscreen(
                screenFrame: screen,
                visibleFrame: screen,
                hasNotch: false,
                frontmostWindowFrame: nil
            ),
            "notchless display with visibleFrame matching screenFrame is fullscreen"
        )
        suite.expect(
            !MenuBarTrayGeometry.isNotchlessFullscreen(
                screenFrame: screen,
                visibleFrame: normalVisible,
                hasNotch: false,
                frontmostWindowFrame: nil
            ),
            "notchless display with visible menu bar is not fullscreen"
        )
        suite.expect(
            MenuBarTrayGeometry.isNotchlessFullscreen(
                screenFrame: screen,
                visibleFrame: normalVisible,
                hasNotch: false,
                frontmostWindowFrame: screen
            ),
            "notchless display covered by fullscreen frontmost window is detected"
        )
        suite.expect(
            !MenuBarTrayGeometry.isNotchlessFullscreen(
                screenFrame: screen,
                visibleFrame: screen,
                hasNotch: true,
                frontmostWindowFrame: screen
            ),
            "notched display returns false for notchless fullscreen check"
        )
    }

    // MARK: - Conflict Detector

    private static func conflictDetector(_ suite: TestSuite) {
        let empty = MenuBarConflictDetector.detect(runningBundleIDs: [])
        suite.expect(empty.isEmpty, "no conflicts detected when no managers are running")

        let detected = MenuBarConflictDetector.detect(runningBundleIDs: [
            "com.apple.Safari",
            "com.surteesstudios.Bartender",
            "com.jordanbaird.Ice",
            "com.stonerl.Thaw",
            "COM.HYPERBOOST.BARBEE"
        ])
        let names = detected.map(\.name)
        suite.expect(names == ["Barbee", "Bartender", "Ice", "Thaw"],
                     "detects running menu bar managers case-insensitively and sorted (got \(names))")
        suite.expect(detected.allSatisfy(\.isRunning),
                     "every detected conflict marks isRunning true")
    }

    // MARK: - Popup Tracker (-25204 Dedup)

    private static func popupTracker(_ suite: TestSuite) {
        var tracker = MenuBarPopupTracker(dedupWindow: 0.75)

        // Successful AXPress returns .succeeded.
        tracker.recordBeforePress(pid: 500, existingWindowIDs: [10], now: 100.0)
        let okOutcome = tracker.evaluatePressResult(
            pid: 500,
            axError: 0,
            currentWindowIDs: [10, 20],
            now: 100.05
        )
        suite.expect(okOutcome == .succeeded, "axError 0 reports .succeeded")

        // -25204 while a new popup window appeared deduplicates instead of failing.
        tracker.recordBeforePress(pid: 501, existingWindowIDs: [30], now: 200.0)
        let dedupNew = tracker.evaluatePressResult(
            pid: 501,
            axError: MenuBarPopupTracker.axErrorCannotComplete,
            currentWindowIDs: [30, 31],
            now: 200.08
        )
        suite.expect(dedupNew == .deduplicatedPopupVisible,
                     "-25204 with newly visible popup window reports .deduplicatedPopupVisible")
        suite.expect(tracker.shouldSuppressDuplicateClick(pid: 501, currentWindowIDs: [30, 31], now: 200.4),
                     "duplicate click is suppressed while popup remains visible within dedup window")
        suite.expect(!tracker.shouldSuppressDuplicateClick(pid: 501, currentWindowIDs: [30, 31], now: 201.5),
                     "duplicate click suppression expires after dedupWindow")

        // -25204 with no new window and no tracked popup fails cleanly.
        tracker.recordBeforePress(pid: 502, existingWindowIDs: [40], now: 300.0)
        let noPopupFail = tracker.evaluatePressResult(
            pid: 502,
            axError: MenuBarPopupTracker.axErrorCannotComplete,
            currentWindowIDs: [40],
            now: 300.05
        )
        suite.expect(noPopupFail == .failed,
                     "-25204 without any visible popup reports .failed")

        tracker.reset()
        suite.expect(!tracker.shouldSuppressDuplicateClick(pid: 501, currentWindowIDs: [30, 31], now: 200.4),
                     "reset clears tracked popup windows")
    }

    // MARK: - Search Filter

    private static func searchPanelFilter(_ suite: TestSuite) {
        let items = [
            makeTestItem(id: "a", bundle: "com.example.cloud", owner: "CloudSync", title: "Status", displayName: "CloudSync"),
            makeTestItem(id: "b", bundle: "com.example.wifi", owner: "Control Center", title: "Wi-Fi", displayName: "Wi-Fi"),
            makeTestItem(id: "c", bundle: "com.example.mywifi", owner: "NetTool", title: "Mini Wi-Fi Monitor", displayName: "Mini Wi-Fi Monitor"),
            makeTestItem(id: "d", bundle: "com.example.writer", owner: "WindowFinder", title: "Tools", displayName: "WindowFinder")
        ]

        let all = MenuBarSearchFilter.filter(items: items, query: "   ")
        suite.expect(all.map(\.id) == ["a", "b", "c", "d"],
                     "empty/whitespace query preserves full list order")

        let wifiMatches = MenuBarSearchFilter.filter(items: items, query: "wi-fi")
        suite.expect(wifiMatches.first?.id == "b",
                     "exact/prefix match ranks ahead of substring match")
        suite.expect(wifiMatches.map(\.id) == ["b", "c"],
                     "case-insensitive query matches both exact and substring items")

        let fuzzy = MenuBarSearchFilter.filter(items: items, query: "wf")
        suite.expect(fuzzy.contains { $0.id == "d" },
                     "subsequence fuzzy match finds WindowFinder for 'wf'")

        let none = MenuBarSearchFilter.filter(items: items, query: "zzzz-no-match")
        suite.expect(none.isEmpty, "non-matching query returns empty list")
    }

    // MARK: - Ice Bar Origin Clamping

    private static func iceBarPanelOrigin(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let size = CGSize(width: 300, height: 42)

        let left = MenuBarIceBarLayout.panelOrigin(
            panelSize: size,
            anchorRect: nil,
            location: .leftOfScreen,
            screenVisibleFrame: visible,
            screenFrame: screen,
            mouseLocation: CGPoint(x: 700, y: 500)
        )
        suite.expectClose(Double(left.x), 8, "leftOfScreen places panel at left 8 pt margin")
        suite.expectClose(Double(left.y), Double(875 - 42 - 6), "panel sits 6 pt below visibleFrame.maxY")

        let right = MenuBarIceBarLayout.panelOrigin(
            panelSize: size,
            anchorRect: nil,
            location: .rightOfScreen,
            screenVisibleFrame: visible,
            screenFrame: screen,
            mouseLocation: CGPoint(x: 700, y: 500)
        )
        suite.expectClose(Double(right.x), Double(1440 - 300 - 8), "rightOfScreen places panel at right 8 pt margin")

        let clampedMouseRight = MenuBarIceBarLayout.panelOrigin(
            panelSize: size,
            anchorRect: nil,
            location: .mousePointer,
            screenVisibleFrame: visible,
            screenFrame: screen,
            mouseLocation: CGPoint(x: 1435, y: 890)
        )
        suite.expectClose(Double(clampedMouseRight.x), Double(1440 - 300 - 8),
                          "mousePointer near right screen edge clamps cleanly inside screen")

        let clampedMouseLeft = MenuBarIceBarLayout.panelOrigin(
            panelSize: size,
            anchorRect: nil,
            location: .mousePointer,
            screenVisibleFrame: visible,
            screenFrame: screen,
            mouseLocation: CGPoint(x: 4, y: 890)
        )
        suite.expectClose(Double(clampedMouseLeft.x), 8,
                          "mousePointer near left screen edge clamps cleanly inside screen")

        let trayAnchor = CGRect(x: 1000, y: 876, width: 24, height: 24)
        let belowTray = MenuBarIceBarLayout.panelOrigin(
            panelSize: size,
            anchorRect: trayAnchor,
            location: .trayIcon,
            screenVisibleFrame: visible,
            screenFrame: screen,
            mouseLocation: CGPoint(x: 100, y: 100)
        )
        suite.expectClose(Double(belowTray.x), Double(trayAnchor.midX - 150),
                          "trayIcon centers panel under anchorRect")
    }

    // MARK: - Capture Average Color (#967)

    private static func averageColorGuard(_ suite: TestSuite) {
        if let transparent = makeSolidCGImage(r: 0, g: 0, b: 0, a: 0) {
            suite.expect(MenuBarTrayCapture.averageColor(of: transparent) == nil,
                         "transparent capture returns nil (#967)")
        } else {
            suite.expect(false, "failed to create transparent test CGImage")
        }

        if let opaque = makeSolidCGImage(r: 64, g: 128, b: 220, a: 255) {
            if let color = MenuBarTrayCapture.averageColor(of: opaque)?.usingColorSpace(.sRGB) {
                suite.expectClose(Double(color.redComponent), 64.0 / 255.0, "opaque red channel", tol: 0.03)
                suite.expectClose(Double(color.greenComponent), 128.0 / 255.0, "opaque green channel", tol: 0.03)
                suite.expectClose(Double(color.blueComponent), 220.0 / 255.0, "opaque blue channel", tol: 0.03)
                suite.expectClose(Double(color.alphaComponent), 1.0, "opaque alpha channel", tol: 0.03)
            } else {
                suite.expect(false, "opaque capture should return a valid sRGB NSColor")
            }
        } else {
            suite.expect(false, "failed to create opaque test CGImage")
        }
    }

    // MARK: - System Spacing Service (#5287, #1012)

    private static func systemSpacingService(_ suite: TestSuite) {
        suite.expect(SystemMenuBarSpacingService.sanitized(nil) == nil, "sanitized(nil) returns nil")
        suite.expect(SystemMenuBarSpacingService.sanitized(-1) == nil, "sanitized(-1) returns nil")
        suite.expect(SystemMenuBarSpacingService.sanitized(-50) == nil, "sanitized(-50) returns nil")
        suite.expect(SystemMenuBarSpacingService.sanitized(0) == 0, "sanitized(0) preserves 0")
        suite.expect(SystemMenuBarSpacingService.sanitized(10) == 10, "sanitized(10) preserves 10")
        suite.expect(SystemMenuBarSpacingService.sanitized(24) == 24, "sanitized(24) preserves upper bound 24")
        suite.expect(SystemMenuBarSpacingService.sanitized(99) == 24, "sanitized(99) clamps to 24")

        // Protected and Apple processes appearing first must use `continue`, never `break` (#1012).
        let candidates: [(bundleID: String, isRegular: Bool, isAgent: Bool)] = [
            (bundleID: "com.apple.controlcenter", isRegular: false, isAgent: true),
            (bundleID: "com.apple.SystemUIServer", isRegular: false, isAgent: true),
            (bundleID: "com.example.RegularApp", isRegular: true, isAgent: false),
            (bundleID: "com.example.FirstAgent", isRegular: false, isAgent: true),
            (bundleID: "com.example.ProtectedTool", isRegular: false, isAgent: true),
            (bundleID: "com.example.SecondAgent", isRegular: false, isAgent: true),
            (bundleID: "com.example.FirstAgent", isRegular: false, isAgent: true),
            (bundleID: "", isRegular: false, isAgent: true)
        ]
        var protected = SystemMenuBarSpacingService.defaultProtectedBundleIDs
        protected.insert("com.example.ProtectedTool")

        let filtered = SystemMenuBarSpacingService.filterRelaunchableApps(
            candidates,
            protectedBundleIDs: protected
        )
        suite.expect(filtered == ["com.example.FirstAgent", "com.example.SecondAgent"],
                     "filterRelaunchableApps skips protected/regular/duplicate entries with continue (#1012) (got \(filtered))")

        // Spacing presets and matching.
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.ultraCompact.configuration
                == SystemMenuBarSpacingService.Configuration(spacing: 2, selectionPadding: 2),
            "ultraCompact preset uses spacing 2, selectionPadding 2"
        )
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.compact.configuration
                == SystemMenuBarSpacingService.Configuration(spacing: 6, selectionPadding: 4),
            "compact preset uses spacing 6, selectionPadding 4"
        )
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.balanced.configuration
                == SystemMenuBarSpacingService.Configuration(spacing: 10, selectionPadding: 6),
            "balanced preset uses spacing 10, selectionPadding 6"
        )
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.macOSDefault.configuration
                == SystemMenuBarSpacingService.Configuration(spacing: nil, selectionPadding: nil),
            "macOSDefault preset uses nil spacing and selectionPadding"
        )
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.matching(
                SystemMenuBarSpacingService.Configuration(spacing: 2, selectionPadding: 2)
            ) == .ultraCompact,
            "SpacingPreset.matching resolves .ultraCompact"
        )
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.matching(
                SystemMenuBarSpacingService.Configuration(spacing: 6, selectionPadding: 4)
            ) == .compact,
            "SpacingPreset.matching resolves .compact"
        )
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.matching(
                SystemMenuBarSpacingService.Configuration(spacing: 10, selectionPadding: 6)
            ) == .balanced,
            "SpacingPreset.matching resolves .balanced"
        )
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.matching(
                SystemMenuBarSpacingService.Configuration(spacing: -1, selectionPadding: nil)
            ) == .macOSDefault,
            "SpacingPreset.matching normalizes negative values to .macOSDefault"
        )
        suite.expect(
            SystemMenuBarSpacingService.SpacingPreset.matching(
                SystemMenuBarSpacingService.Configuration(spacing: 8, selectionPadding: 3)
            ) == nil,
            "SpacingPreset.matching returns nil for custom spacing values"
        )

        // System menu bar daemons by macOS version.
        suite.expect(
            SystemMenuBarSpacingService.systemMenuBarDaemons(isMacOS27OrLater: true)
                == ["ControlCenter", "SystemUIServer", "MenuBarAgent"],
            "macOS 27+ includes MenuBarAgent in system menu bar daemons"
        )
        suite.expect(
            SystemMenuBarSpacingService.systemMenuBarDaemons(isMacOS27OrLater: false)
                == ["ControlCenter", "SystemUIServer"],
            "macOS 14-26 refreshes ControlCenter and SystemUIServer"
        )

        // readCurrent precedence: CurrentHost overrides AnyHost per key, falling back when absent.
        let precedence = SystemMenuBarSpacingService.readCurrent(
            currentHostDomain: [SystemMenuBarSpacingService.spacingKey: 4],
            anyHostDomain: [
                SystemMenuBarSpacingService.spacingKey: 12,
                SystemMenuBarSpacingService.selectionPaddingKey: 6
            ]
        )
        suite.expect(
            precedence == SystemMenuBarSpacingService.Configuration(spacing: 4, selectionPadding: 6),
            "readCurrent gives CurrentHost precedence over AnyHost while falling back for unset keys (got \(precedence))"
        )

        let anyHostOnly = SystemMenuBarSpacingService.readCurrent(
            currentHostDomain: [:],
            anyHostDomain: [
                SystemMenuBarSpacingService.spacingKey: 99,
                SystemMenuBarSpacingService.selectionPaddingKey: -2
            ]
        )
        suite.expect(
            anyHostOnly == SystemMenuBarSpacingService.Configuration(spacing: 24, selectionPadding: nil),
            "readCurrent sanitizes fallback AnyHost values (got \(anyHostOnly))"
        )

        let legacyGlobal = SystemMenuBarSpacingService.readCurrent(
            globalDomain: [
                SystemMenuBarSpacingService.spacingKey: 10,
                SystemMenuBarSpacingService.selectionPaddingKey: 5
            ]
        )
        suite.expect(
            legacyGlobal == SystemMenuBarSpacingService.Configuration(spacing: 10, selectionPadding: 5),
            "readCurrent(globalDomain:) overload remains compatible"
        )
    }

    // MARK: - 18-Locale Strings Contract

    private static func localizationContracts(_ suite: TestSuite) {
        suite.expect(AppLanguage.allCases.count == 18,
                     "AppLanguage covers all 18 locales (got \(AppLanguage.allCases.count))")

        let base = FeatureStrings.menuBarTray(.enUS)
        let baseChildren = Array(Mirror(reflecting: base).children)

        for language in AppLanguage.allCases {
            let strings = FeatureStrings.menuBarTray(language)
            let children = Array(Mirror(reflecting: strings).children)
            suite.expect(children.count == baseChildren.count && !children.isEmpty,
                         "MenuBarTrayStrings for \(language.rawValue) has complete fields")

            for (baseChild, child) in zip(baseChildren, children) {
                guard let label = baseChild.label,
                      let baseValue = baseChild.value as? String,
                      let value = child.value as? String else {
                    continue
                }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                suite.expect(!trimmed.isEmpty,
                             "MenuBarTrayStrings.\(label) for \(language.rawValue) is non-empty")
                suite.expect(!value.contains("\u{2014}"),
                             "MenuBarTrayStrings.\(label) for \(language.rawValue) contains no em dash")
                suite.expect(!value.contains("'"),
                             "MenuBarTrayStrings.\(label) for \(language.rawValue) uses curly apostrophes")

                if language == .fr {
                    let forbiddenFrench = [" ;", " :", " !", " ?", " \u{00BB}", "\u{00AB} "]
                    suite.expect(!forbiddenFrench.contains(where: { value.contains($0) }),
                                 "MenuBarTrayStrings.\(label) for fr obeys non-breaking French punctuation")
                }

                if label.hasSuffix("Format") {
                    let expectedArgs = TestFormat.parse(baseValue)?.arguments
                    let actualArgs = TestFormat.parse(value)?.arguments
                    suite.expect(expectedArgs != nil && expectedArgs == actualArgs,
                                 "MenuBarTrayStrings.\(label) for \(language.rawValue) matches enUS format placeholders")
                }
            }

            let formattedFull = strings.spacingAppliedFull(
                systemBars: 3,
                helperApps: 2,
                locale: language.formattingLocale()
            )
            suite.expect(
                formattedFull.contains("3") && formattedFull.contains("2"),
                "MenuBarTrayStrings.spacingAppliedFull formats both counts for \(language.rawValue)"
            )
            suite.expect(
                !strings.spacingPresetsLabel.isEmpty
                    && !strings.spacingPresetUltraCompact.isEmpty
                    && !strings.spacingPresetCompact.isEmpty
                    && !strings.spacingPresetBalanced.isEmpty
                    && !strings.spacingPresetDefault.isEmpty
                    && !strings.refreshSystemIconsToggle.isEmpty
                    && !strings.refreshSystemIconsCaption.isEmpty
                    && !strings.relaunchAccessoryAppsToggle.isEmpty
                    && !strings.relaunchAccessoryAppsCaption.isEmpty
                    && !strings.relaunchVorssaintButton.isEmpty
                    && !strings.spacingRegularAppsNote.isEmpty,
                "All new universal spacing strings are populated for \(language.rawValue)"
            )
        }
    }

    // MARK: - Test Fixtures

    private static func makeTestItem(
        id: String,
        bundle: String?,
        owner: String,
        title: String,
        displayName: String,
        section: MenuBarTraySection = .hidden
    ) -> MenuBarTrayItem {
        MenuBarTrayItem(
            id: id,
            bundleIdentifier: bundle,
            ownerName: owner,
            title: title,
            pid: 1234,
            windowID: 99,
            frame: CGRect(x: 800, y: 0, width: 24, height: 24),
            isSystemItem: false,
            systemKind: nil,
            isPinnedByMacOS: false,
            section: section,
            displayName: displayName,
            symbolName: "app.fill"
        )
    }

    private static func makeSolidCGImage(r: UInt8, g: UInt8, b: UInt8, a: UInt8) -> CGImage? {
        let dim = 16
        let bytesPerRow = dim * 4
        var buffer = [UInt8](repeating: 0, count: dim * bytesPerRow)
        for offset in stride(from: 0, to: buffer.count, by: 4) {
            buffer[offset] = r
            buffer[offset + 1] = g
            buffer[offset + 2] = b
            buffer[offset + 3] = a
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        return buffer.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: dim,
                      height: dim,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo.rawValue
                  ) else {
                return nil
            }
            return context.makeImage()
        }
    }
}
