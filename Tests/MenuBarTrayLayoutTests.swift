// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// Unit tests for MenuBarMovePlanner (LIS minimal moves), MenuBarTrayService
/// section/order JSON persistence (#1040), MenuBarTraySystemItemKind matching,
/// and MenuBarTrayItem.stableID determinism.
enum MenuBarTrayLayoutTests {
    static func run(_ suite: TestSuite) {
        movePlanner(suite)
        persistenceRoundTrip(suite)
        systemItemMatching(suite)
        stableIDDeterminism(suite)
        itemCatalogMultiIconAndSpatialMerge(suite)
    }

    // MARK: - MenuBarMovePlanner (LIS Minimal Moves)

    private static func movePlanner(_ suite: TestSuite) {
        // Already ordered -> 0 moves.
        let ordered = MenuBarMovePlanner.planMoves(
            current: ["a", "b", "c", "d"],
            target: ["a", "b", "c", "d"]
        )
        suite.expect(ordered.isEmpty, "already ordered items require 0 moves")

        // Empty and single-item lists -> 0 moves.
        suite.expect(MenuBarMovePlanner.planMoves(current: [], target: []).isEmpty,
                     "empty lists require 0 moves")
        suite.expect(MenuBarMovePlanner.planMoves(current: ["only"], target: ["only"]).isEmpty,
                     "single item requires 0 moves")

        // Single move: move "d" ahead of "b" while LIS ["a", "b", "c", "e"] stays anchored.
        let singleCurrent = ["a", "b", "c", "d", "e"]
        let singleTarget = ["a", "d", "b", "c", "e"]
        let singleMoves = MenuBarMovePlanner.planMoves(current: singleCurrent, target: singleTarget)
        suite.expect(singleMoves.count == 1 && singleMoves.first == MenuBarMovePlanner.MoveStep(item: "d", before: "b"),
                     "LIS minimal planner emits exactly 1 move for single out-of-place item (got \(singleMoves))")
        suite.expect(applyMoves(singleCurrent, moves: singleMoves) == singleTarget,
                     "applying single move reproduces exact target order")

        // Reverse order [a, b, c, d] -> [d, c, b, a] requires N - 1 = 3 moves.
        let revCurrent = ["a", "b", "c", "d"]
        let revTarget = ["d", "c", "b", "a"]
        let revMoves = MenuBarMovePlanner.planMoves(current: revCurrent, target: revTarget)
        suite.expect(revMoves.count == 3,
                     "reversing 4 items requires exactly 3 moves (got \(revMoves.count))")
        suite.expect(applyMoves(revCurrent, moves: revMoves) == revTarget,
                     "applying reverse moves reproduces exact reversed order")

        // Multi-displacement LIS check: LIS of [3, 1, 2, 5, 4] in target [1, 2, 3, 4, 5] has length 3 -> 2 moves.
        let lisCurrent = ["3", "1", "2", "5", "4"]
        let lisTarget = ["1", "2", "3", "4", "5"]
        let lisMoves = MenuBarMovePlanner.planMoves(current: lisCurrent, target: lisTarget)
        suite.expect(lisMoves.count == 2,
                     "LIS minimal planner emits 2 moves when 3 of 5 items form an increasing subsequence (got \(lisMoves.count))")
        suite.expect(applyMoves(lisCurrent, moves: lisMoves) == lisTarget,
                     "applying LIS moves reproduces target order")

        // Duplicates and unknown items in either list are ignored cleanly.
        let noisyCurrent = ["x", "a", "b", "a", "c", "unknownCurrent"]
        let noisyTarget = ["unknownTarget", "c", "a", "c", "b"]
        let noisyMoves = MenuBarMovePlanner.planMoves(current: noisyCurrent, target: noisyTarget)
        let sharedCurrent = ["a", "b", "c"]
        let sharedTarget = ["c", "a", "b"]
        suite.expect(noisyMoves.count == 1,
                     "duplicates and unknown items are stripped before LIS planning (got \(noisyMoves.count))")
        suite.expect(applyMoves(sharedCurrent, moves: noisyMoves) == sharedTarget,
                     "moves from noisy inputs transform shared items to target order")
    }

    private static func applyMoves(
        _ initial: [String],
        moves: [MenuBarMovePlanner.MoveStep]
    ) -> [String] {
        var list = initial
        for step in moves {
            guard let fromIdx = list.firstIndex(of: step.item) else { continue }
            list.remove(at: fromIdx)
            if let anchor = step.before, let anchorIdx = list.firstIndex(of: anchor) {
                list.insert(step.item, at: anchorIdx)
            } else {
                list.append(step.item)
            }
        }
        return list
    }

    // MARK: - Section & Order Persistence (#1040)

    private static func persistenceRoundTrip(_ suite: TestSuite) {
        let suiteName = "com.noctier.tests.menubartray.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            suite.expect(false, "could not create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Empty defaults return empty maps.
        suite.expect(MenuBarTrayPersistence.loadSectionAssignments(from: defaults).isEmpty,
                     "empty defaults load empty section assignments")
        suite.expect(MenuBarTrayPersistence.loadItemOrder(from: defaults).isEmpty,
                     "empty defaults load empty item order")

        // Round-trip all 3 sections (#1040).
        let assignments: [String: MenuBarTraySection] = [
            "system:wifi": .alwaysShown,
            "bundle:com.example.dropbox": .hidden,
            "bundle:com.example.vpn": .alwaysHidden
        ]
        MenuBarTrayPersistence.saveSectionAssignments(assignments, to: defaults)
        let loadedAssignments = MenuBarTrayPersistence.loadSectionAssignments(from: defaults)
        suite.expect(loadedAssignments == assignments,
                     "section assignments round-trip identically across restart")

        let order: [MenuBarTraySection: [String]] = [
            .alwaysShown: ["system:wifi", "system:battery", "system:wifi"],
            .hidden: ["bundle:com.example.dropbox", "bundle:com.example.slack"],
            .alwaysHidden: ["bundle:com.example.vpn"]
        ]
        MenuBarTrayPersistence.saveItemOrder(order, to: defaults)
        let loadedOrder = MenuBarTrayPersistence.loadItemOrder(from: defaults)
        suite.expect(loadedOrder[.alwaysShown] == ["system:wifi", "system:battery"],
                     "item order round-trips and deduplicates duplicate IDs")
        suite.expect(loadedOrder[.hidden] == ["bundle:com.example.dropbox", "bundle:com.example.slack"],
                     "hidden section item order persists across restart")
        suite.expect(loadedOrder[.alwaysHidden] == ["bundle:com.example.vpn"],
                     "alwaysHidden section item order persists across restart")

        // Corrupt JSON and invalid section names fail safely without throwing.
        defaults.set("{not valid json", forKey: DefaultsKey.menuBarTraySectionAssignments)
        defaults.set("{\"invalidSection\":[\"a\"],\"hidden\":[\"b\",\"\"]}", forKey: DefaultsKey.menuBarTrayItemOrder)
        suite.expect(MenuBarTrayPersistence.loadSectionAssignments(from: defaults).isEmpty,
                     "corrupt section assignments JSON falls back to empty dictionary")
        suite.expect(MenuBarTrayPersistence.loadItemOrder(from: defaults) == [.hidden: ["b"]],
                     "invalid sections and empty IDs are filtered during item order load")
    }

    // MARK: - System Item Kind Matching

    private static func systemItemMatching(_ suite: TestSuite) {
        let manageableCases: [(title: String, expected: MenuBarTraySystemItemKind, index: Int)] = [
            ("Wi-Fi", .wifi, 0),
            ("Bluetooth", .bluetooth, 1),
            ("Sound", .sound, 2),
            ("Battery", .battery, 3),
            ("KeyboardBrightness", .keyboardBrightness, 4),
            ("Display", .display, 5),
            ("ScreenMirroring", .screenMirroring, 6),
            ("FocusModes", .focus, 7),
            ("NowPlaying", .nowPlaying, 8)
        ]

        for entry in manageableCases {
            let matched = MenuBarTraySystemItemKind.match(
                ownerName: "Control Center",
                title: entry.title,
                bundleIdentifier: "com.apple.controlcenter"
            )
            suite.expect(matched == entry.expected,
                         "Control Center '\(entry.title)' matches .\(entry.expected.rawValue)")
            suite.expect(matched?.controlCenterIndex == entry.index,
                         ".\(entry.expected.rawValue) has controlCenterIndex \(entry.index)")
            suite.expect(matched?.isPinnedByMacOS == false,
                         ".\(entry.expected.rawValue) is manageable and not pinned by macOS")
        }

        // Pinned macOS items: Clock and Control Center.
        let clock = MenuBarTraySystemItemKind.match(
            ownerName: "Control Center",
            title: "Clock",
            bundleIdentifier: "com.apple.controlcenter"
        )
        let controlCenter = MenuBarTraySystemItemKind.match(
            ownerName: "Control Center",
            title: "BentoBox",
            bundleIdentifier: "com.apple.controlcenter"
        )
        suite.expect(clock == .clock && clock?.isPinnedByMacOS == true && clock?.controlCenterIndex == nil,
                     "Clock matches .clock and is pinned by macOS")
        suite.expect(controlCenter == .controlCenter && controlCenter?.isPinnedByMacOS == true && controlCenter?.controlCenterIndex == nil,
                     "BentoBox matches .controlCenter and is pinned by macOS")

        // Additional macOS system items (Control Center / SystemUIServer / Spotlight / Siri).
        let extendedCases: [(owner: String, title: String, bundle: String?, axID: String?, expected: MenuBarTraySystemItemKind)] = [
            ("Control Center", "UserSwitcher", "com.apple.controlcenter", nil, .userSwitcher),
            ("Spotlight", "Spotlight", "com.apple.Spotlight", nil, .spotlight),
            ("SystemUIServer", "Siri", "com.apple.systemuiserver", nil, .siri),
            ("SystemUIServer", "Time Machine", "com.apple.systemuiserver", nil, .timeMachine),
            ("TextInputMenuAgent", "Input Source", "com.apple.TextInputMenuAgent", nil, .inputSource),
            ("SystemUIServer", "VPN", "com.apple.systemuiserver", nil, .vpn),
            ("Control Center", "AccessibilityShortcuts", "com.apple.controlcenter", nil, .accessibilityShortcuts),
            ("Control Center", "Hearing", "com.apple.controlcenter", nil, .hearing),
            ("Control Center", "StageManager", "com.apple.controlcenter", nil, .stageManager),
            ("Control Center", "ScreenTime", "com.apple.controlcenter", nil, .screenTime),
            ("MenuBarAgent", "Screenshot Toolbar", "com.apple.MenuBarAgent", ":com.apple.screenshot.launcher:com.apple.controls.screenshot:com.apple.controls.screenshot.screenshot-toolbar:42D75CDB-A286-4384-B644-AD7702808E56", .screenCapture),
            ("Screenshot", "", "com.apple.screenshot.launcher", nil, .screenCapture),
            // AX identifier matching when window/element title is blank or localized.
            ("Control Center", "", "com.apple.controlcenter", "com.apple.menuextra.wifi", .wifi),
            ("Control Center", "", "com.apple.controlcenter", "com.apple.menuextra.bluetooth", .bluetooth),
            ("Control Center", "", "com.apple.controlcenter", "com.apple.menuextra.battery", .battery),
            ("Control Center", "", "com.apple.controlcenter", "com.apple.menuextra.sound", .sound),
            ("Control Center", "", "com.apple.controlcenter", "com.apple.menuextra.clock", .clock),
            ("Control Center", "", "com.apple.controlcenter", "com.apple.menuextra.controlcenter", .controlCenter),
            ("SystemUIServer", "", "com.apple.systemuiserver", "com.apple.menuextra.vpn", .vpn),
            ("SystemUIServer", "", "com.apple.systemuiserver", "com.apple.menuextra.timemachine", .timeMachine)
        ]

        for entry in extendedCases {
            let matched = MenuBarTraySystemItemKind.match(
                ownerName: entry.owner,
                title: entry.title,
                bundleIdentifier: entry.bundle,
                axIdentifier: entry.axID
            )
            suite.expect(
                matched == entry.expected,
                "system item (\(entry.owner), title:'\(entry.title)', ax:'\(entry.axID ?? "")') matches .\(entry.expected.rawValue) (got \(String(describing: matched)))"
            )
        }

        // Third-party apps never match system item kinds even with matching window titles.
        let thirdParty = MenuBarTraySystemItemKind.match(
            ownerName: "ClockApp",
            title: "Clock",
            bundleIdentifier: "com.thirdparty.clock",
            axIdentifier: "com.thirdparty.clock.item"
        )
        suite.expect(thirdParty == nil, "third-party bundle never matches system item kind")
    }

    // MARK: - Stable ID Determinism

    private static func stableIDDeterminism(_ suite: TestSuite) {
        let wifiID = MenuBarTrayItem.stableID(
            bundleIdentifier: "com.apple.controlcenter",
            ownerName: "Control Center",
            title: "Wi-Fi",
            systemKind: .wifi
        )
        suite.expect(wifiID == "system:wifi", "system item stableID uses canonical system prefix")

        let appID1 = MenuBarTrayItem.stableID(
            bundleIdentifier: "com.Example.SyncApp",
            ownerName: "SyncApp",
            title: "SyncApp",
            systemKind: nil
        )
        let appID2 = MenuBarTrayItem.stableID(
            bundleIdentifier: "  com.example.syncapp  ",
            ownerName: "SyncApp",
            title: "",
            systemKind: nil
        )
        suite.expect(appID1 == "bundle:com.example.syncapp" && appID1 == appID2,
                     "stableID normalizes casing/whitespace and omits redundant owner-matching title")

        let multiItemA = MenuBarTrayItem.stableID(
            bundleIdentifier: "com.example.stats",
            ownerName: "Stats",
            title: "CPU",
            systemKind: nil
        )
        let multiItemB = MenuBarTrayItem.stableID(
            bundleIdentifier: "com.example.stats",
            ownerName: "Stats",
            title: "Memory",
            systemKind: nil
        )
        suite.expect(multiItemA != multiItemB && multiItemA == "bundle:com.example.stats::cpu",
                     "multiple status items from one app get distinct deterministic stableIDs")

        let ownerFallback = MenuBarTrayItem.stableID(
            bundleIdentifier: nil,
            ownerName: "HelperDaemon",
            title: "Tray",
            systemKind: nil
        )
        suite.expect(ownerFallback == "owner:helperdaemon::tray",
                     "missing bundle identifier falls back cleanly to owner name")
    }

    // MARK: - Multi-Icon Catalog & Spatial Merge

    private static func itemCatalogMultiIconAndSpatialMerge(_ suite: TestSuite) {
        // Anonymous proxy detection sanity check.
        suite.expect(
            MenuBarTrayItemCatalog.isAnonymousSystemProxy(
                bundleIdentifier: "com.apple.MenuBarAgent",
                ownerName: "MenuBarAgent",
                title: "",
                systemKind: nil
            ),
            "untitled MenuBarAgent window with nil systemKind is classified as anonymous system proxy"
        )
        suite.expect(
            !MenuBarTrayItemCatalog.isAnonymousSystemProxy(
                bundleIdentifier: "com.apple.controlcenter",
                ownerName: "Control Center",
                title: "Wi-Fi",
                systemKind: .wifi
            ),
            "identified Control Center Wi-Fi item is not an anonymous system proxy"
        )

        // 1. Multi-icon app with 2 unnamed icons at different X positions -> 2 distinct items (#1, #2).
        let unnamedMultiCandidates: [MenuBarTrayItemCatalog.Candidate] = [
            MenuBarTrayItemCatalog.Candidate(
                source: .cgWindow,
                bundleIdentifier: "com.example.multi",
                ownerName: "MultiTool",
                title: "",
                axIdentifier: nil,
                pid: 4100,
                windowID: 701,
                frame: CGRect(x: 920, y: 0, width: 24, height: 24),
                systemKind: nil
            ),
            MenuBarTrayItemCatalog.Candidate(
                source: .cgWindow,
                bundleIdentifier: "com.example.multi",
                ownerName: "MultiTool",
                title: "",
                axIdentifier: nil,
                pid: 4100,
                windowID: 702,
                frame: CGRect(x: 960, y: 0, width: 24, height: 24),
                systemKind: nil
            )
        ]
        let unnamedItems = MenuBarTrayItemCatalog.buildCatalog(
            candidates: unnamedMultiCandidates,
            savedSections: [:],
            dividerX: nil
        )
        suite.expect(
            unnamedItems.count == 2,
            "multi-icon app with 2 unnamed icons produces 2 distinct catalog items (got \(unnamedItems.count))"
        )
        let unnamedIDs = Set(unnamedItems.map(\.id))
        suite.expect(
            unnamedIDs == ["bundle:com.example.multi#1", "bundle:com.example.multi#2"],
            "unnamed multi-icon items receive deterministic #1/#2 IDs (got \(unnamedIDs))"
        )
        let unnamedWindowIDs = Set(unnamedItems.compactMap(\.windowID))
        suite.expect(
            unnamedWindowIDs == [701, 702],
            "unnamed multi-icon items preserve both distinct CGWindowIDs (got \(unnamedWindowIDs))"
        )
        let unnamedXPositions = Set(unnamedItems.map { Int($0.frame.minX) })
        suite.expect(
            unnamedXPositions == [920, 960],
            "unnamed multi-icon items preserve both distinct X frames (got \(unnamedXPositions))"
        )

        // 2. Multi-icon app with 2 differently titled/identified icons -> 2 distinct items & labels.
        let titledMultiCandidates: [MenuBarTrayItemCatalog.Candidate] = [
            MenuBarTrayItemCatalog.Candidate(
                source: .accessibility,
                bundleIdentifier: "com.example.stats",
                ownerName: "Stats",
                title: "CPU",
                axIdentifier: "stats.cpu",
                pid: 4200,
                windowID: 801,
                frame: CGRect(x: 840, y: 0, width: 28, height: 24),
                systemKind: nil
            ),
            MenuBarTrayItemCatalog.Candidate(
                source: .accessibility,
                bundleIdentifier: "com.example.stats",
                ownerName: "Stats",
                title: "Memory",
                axIdentifier: "stats.memory",
                pid: 4200,
                windowID: 802,
                frame: CGRect(x: 874, y: 0, width: 28, height: 24),
                systemKind: nil
            )
        ]
        let titledItems = MenuBarTrayItemCatalog.buildCatalog(
            candidates: titledMultiCandidates,
            savedSections: [:],
            dividerX: nil
        )
        suite.expect(
            titledItems.count == 2,
            "multi-icon app with 2 distinct titles produces 2 items (got \(titledItems.count))"
        )
        suite.expect(
            Set(titledItems.map(\.id)).count == 2,
            "differently titled multi-icon items have distinct IDs"
        )
        suite.expect(
            Set(titledItems.map(\.displayName)).count == 2,
            "differently titled multi-icon items have distinct display names"
        )

        // 3. Spatial merge: anonymous MenuBarAgent CGWindow at x=1100 + AX Wi-Fi at x=1102
        //    collapses into ONE system:wifi item preserving windowID and zero MenuBarAgent duplicates.
        let spatialMergeCandidates: [MenuBarTrayItemCatalog.Candidate] = [
            MenuBarTrayItemCatalog.Candidate(
                source: .cgWindow,
                bundleIdentifier: "com.apple.MenuBarAgent",
                ownerName: "MenuBarAgent",
                title: "",
                axIdentifier: nil,
                pid: 500,
                windowID: 910,
                frame: CGRect(x: 1100, y: 0, width: 24, height: 24),
                systemKind: nil
            ),
            MenuBarTrayItemCatalog.Candidate(
                source: .accessibility,
                bundleIdentifier: "com.apple.controlcenter",
                ownerName: "Control Center",
                title: "Wi-Fi",
                axIdentifier: "com.apple.menuextra.wifi",
                pid: 501,
                windowID: nil,
                frame: CGRect(x: 1102, y: 0, width: 24, height: 24),
                systemKind: .wifi
            )
        ]
        let mergedItems = MenuBarTrayItemCatalog.buildCatalog(
            candidates: spatialMergeCandidates,
            savedSections: [:],
            dividerX: nil
        )
        suite.expect(
            mergedItems.count == 1,
            "anonymous MenuBarAgent CGWindow and adjacent AX Wi-Fi collapse into 1 item (got \(mergedItems.count))"
        )
        suite.expect(
            mergedItems.first?.id == "system:wifi",
            "spatially merged item resolves canonical system:wifi ID (got \(String(describing: mergedItems.first?.id)))"
        )
        suite.expect(
            mergedItems.first?.windowID == 910,
            "spatially merged item preserves CGWindowID from MenuBarAgent window (got \(String(describing: mergedItems.first?.windowID)))"
        )
        suite.expect(
            !mergedItems.contains(where: { $0.displayName.localizedCaseInsensitiveContains("menubaragent") }),
            "spatially merged catalog contains zero MenuBarAgent duplicate entries"
        )

        // 4. Legacy single-icon saved preference migration for multi-icon apps:
        //    saved "bundle:com.example.multi": .hidden applies to slot 0 while slot 1 defaults to .alwaysShown.
        let legacyMigrated = MenuBarTrayItemCatalog.buildCatalog(
            candidates: unnamedMultiCandidates,
            savedSections: ["bundle:com.example.multi": .hidden],
            dividerX: nil
        )
        let slot0 = legacyMigrated.first { $0.id == "bundle:com.example.multi#1" }
        let slot1 = legacyMigrated.first { $0.id == "bundle:com.example.multi#2" }
        suite.expect(
            slot0?.section == .hidden && slot1?.section == .alwaysShown,
            "legacy saved bundle preference applies to slot 0 while slot 1 defaults to .alwaysShown"
        )

        let explicitSlotSaved = MenuBarTrayItemCatalog.buildCatalog(
            candidates: unnamedMultiCandidates,
            savedSections: [
                "bundle:com.example.multi": .hidden,
                "bundle:com.example.multi#2": .alwaysHidden
            ],
            dividerX: nil
        )
        let explicitSlot1 = explicitSlotSaved.first { $0.id == "bundle:com.example.multi#2" }
        suite.expect(
            explicitSlot1?.section == .alwaysHidden,
            "explicit #2 saved preference overrides default for slot 1"
        )

        // 5. Unicode non-breaking hyphen (U+2011) in Apple's "Wi-Fi, connected, 3 bars" title matches .wifi.
        suite.expect(
            MenuBarTraySystemItemKind.match(
                ownerName: "MenuBarAgent",
                title: "Wi\u{2011}Fi, connected, 3 bars",
                bundleIdentifier: "com.apple.MenuBarAgent"
            ) == .wifi,
            "Wi-Fi with Unicode non-breaking hyphen (U+2011) resolves to .wifi"
        )

        // 6. Vorssaint Monitor candidate preserves its exact ID, displayName, symbol, and live X order.
        let monitorAndSystem = MenuBarTrayItemCatalog.buildCatalog(
            candidates: [
                MenuBarTrayItemCatalog.Candidate(
                    source: .accessibility,
                    bundleIdentifier: "com.noctier.app",
                    ownerName: "Noctier",
                    title: "Noctier Monitor",
                    axIdentifier: "vorssaint:monitor",
                    pid: 555,
                    windowID: 777,
                    frame: CGRect(x: 920, y: 0, width: 180, height: 24),
                    systemKind: nil
                ),
                MenuBarTrayItemCatalog.Candidate(
                    source: .accessibility,
                    bundleIdentifier: "com.apple.controlcenter",
                    ownerName: "Control Center",
                    title: "Battery",
                    axIdentifier: nil,
                    pid: 100,
                    windowID: 778,
                    frame: CGRect(x: 1120, y: 0, width: 28, height: 24),
                    systemKind: .battery
                )
            ],
            savedSections: [:],
            dividerX: nil
        )
        suite.expect(
            monitorAndSystem.count == 2
                && monitorAndSystem[0].id == "vorssaint:monitor"
                && monitorAndSystem[0].displayName == "Noctier Monitor"
                && monitorAndSystem[0].symbolName == "chart.xyaxis.line"
                && !monitorAndSystem[0].isPinnedByMacOS
                && monitorAndSystem[1].id == "system:battery",
            "Noctier Monitor item appears at its live horizontal position and is rearrangeable"
        )
    }
}
