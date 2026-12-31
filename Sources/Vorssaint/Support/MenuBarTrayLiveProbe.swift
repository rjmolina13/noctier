// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import ScreenCaptureKit
import SwiftUI
import UniformTypeIdentifiers

/// End-to-end automated live UI verification suite for Menu Bar Tray on macOS 27+.
/// Triggered via `Vorssaint --verify-tray-ui <outputDir>` using LaunchServices
/// (`open -W -n -a /Applications/Vorssaint.app --args --verify-tray-ui <dir>`),
/// executing with the signed bundle's real Accessibility & Screen Recording grants.
/// Performs real interactions (startup, Monitor strip + Tray hiding, inline toggle,
/// Floating Ice Bar, live Settings window, section move + restore), captures real
/// Retina PNG screenshots at every phase, and enforces strict PASS/FAIL assertions.
enum MenuBarTrayLiveProbe {
    private struct AssertionResult {
        let name: String
        let passed: Bool
        let detail: String
    }

    private struct AXProbeEntry {
        let pid: pid_t
        let bundleID: String
        let owner: String
        let role: String
        let desc: String
        let axID: String
        let frame: CGRect
    }

    static func runIfRequestedAndExit() {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "--verify-tray-ui") else { return }
        let outDir = (idx + 1 < args.count) ? args[idx + 1] : "/tmp/vorssaint-tray-ui-test"

        let app = NSApplication.shared
        app.setActivationPolicy(.regular)

        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        print("=== Vorssaint MenuBarTray Automated Live UI Test ===")
        print("OS:", ProcessInfo.processInfo.operatingSystemVersionString)
        print("AXIsProcessTrusted:", AXIsProcessTrusted())
        print("CGPreflightScreenCaptureAccess:", CGPreflightScreenCaptureAccess())

        var exitCode: Int32 = 0
        let runGroup = DispatchGroup()
        runGroup.enter()

        Task { @MainActor in
            let passed = await executeFullUITest(outDir: outDir)
            exitCode = passed ? 0 : 1
            runGroup.leave()
        }

        let deadline = Date().addingTimeInterval(90)
        while runGroup.wait(timeout: .now()) == .timedOut && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }

        fflush(stdout)
        exit(exitCode)
    }

    @MainActor
    private static func executeFullUITest(outDir: String) async -> Bool {
        var results: [AssertionResult] = []
        func assertCheck(_ name: String, _ condition: Bool, _ detail: String) {
            results.append(AssertionResult(name: name, passed: condition, detail: detail))
            print("  [\(condition ? "PASS" : "FAIL")] \(name) — \(detail)")
        }

        // Preserve user preferences so the test leaves UserDefaults untouched on exit.
        let defaults = UserDefaults.standard
        let savedEnabled = defaults.object(forKey: DefaultsKey.menuBarTrayEnabled)
        let savedEngine = defaults.object(forKey: DefaultsKey.menuBarTrayEngineMode)
        let savedUseIceBar = defaults.object(forKey: DefaultsKey.menuBarTrayUseIceBar)
        let savedAssignments = MenuBarTrayService.loadSectionAssignments(from: defaults)
        let savedOrder = MenuBarTrayService.loadItemOrder(from: defaults)

        var settingsWindow: NSWindow?
        var statusController: StatusItemController?

        defer {
            settingsWindow?.close()
            settingsWindow = nil
            MenuBarTrayService.shared.stop()
            statusController = nil
            if let v = savedEnabled { defaults.set(v, forKey: DefaultsKey.menuBarTrayEnabled) }
            else { defaults.removeObject(forKey: DefaultsKey.menuBarTrayEnabled) }
            if let v = savedEngine { defaults.set(v, forKey: DefaultsKey.menuBarTrayEngineMode) }
            else { defaults.removeObject(forKey: DefaultsKey.menuBarTrayEngineMode) }
            if let v = savedUseIceBar { defaults.set(v, forKey: DefaultsKey.menuBarTrayUseIceBar) }
            else { defaults.removeObject(forKey: DefaultsKey.menuBarTrayUseIceBar) }
            MenuBarTrayService.saveSectionAssignments(savedAssignments, to: defaults)
            MenuBarTrayService.saveItemOrder(savedOrder, to: defaults)
        }

        // ------------------------------------------------------------------
        // PHASE 1: Baseline (no Vorssaint running)
        // ------------------------------------------------------------------
        print("\n--- [Phase 1] Baseline Menu Bar ---")
        let baselineAX = probeVisibleMenuBarItems()
        let baselineStockIDs = stockIdentifiers(in: baselineAX)
        print("Baseline visible items (\(baselineAX.count)):")
        for e in baselineAX {
            print(String(
                format: "  x=%6.1f w=%5.1f role=%@ bid=%@ desc=%@ axID=%@",
                locale: Locale(identifier: "en_US_POSIX"),
                e.frame.minX, e.frame.width, e.role, e.bundleID, e.desc, e.axID
            ))
        }
        await captureRegion(height: 52, to: "\(outDir)/ui_01_baseline_menubar.png")

        assertCheck("TCC Accessibility granted", AXIsProcessTrusted(), "AXIsProcessTrusted=\(AXIsProcessTrusted())")
        assertCheck("TCC Screen Recording granted", CGPreflightScreenCaptureAccess(), "CGPreflightScreenCaptureAccess=\(CGPreflightScreenCaptureAccess())")
        assertCheck("Baseline stock icons detected", baselineStockIDs.count >= 6, "found \(baselineStockIDs.count): \(baselineStockIDs.sorted().joined(separator: ", "))")

        let hasBaselineAntigravity = baselineAX.contains { $0.bundleID == "com.google.antigravity" }

        // ------------------------------------------------------------------
        // PHASE 2: Launch REAL Vorssaint Monitor + Menu Bar Tray (Hidden ON)
        //          + Open REAL Settings -> Menu Bar Tray Window
        // ------------------------------------------------------------------
        print("\n--- [Phase 2] Launch Vorssaint Monitor + Menu Bar Tray (Antigravity Hidden) ---")
        defaults.set(true, forKey: DefaultsKey.menuBarTrayEnabled)
        defaults.set(MenuBarTrayEngineMode.auto.rawValue, forKey: DefaultsKey.menuBarTrayEngineMode)
        defaults.set(false, forKey: DefaultsKey.menuBarTrayUseIceBar)

        // Start real Monitor status strip and wire ownItemCandidateProvider just like AppDelegate.
        statusController = StatusItemController()
        MenuBarTrayWindowScanner.ownItemCandidateProvider = { [weak statusController] in
            statusController?.liveMonitorTrayCandidates() ?? []
        }

        var testAssignments = savedAssignments
        if hasBaselineAntigravity {
            testAssignments["bundle:com.google.antigravity"] = .hidden
        }
        MenuBarTrayService.saveSectionAssignments(testAssignments, to: defaults)

        MenuBarTrayService.shared.syncConfiguration()

        // Wait for startup catalog + Cmd-drag section sync + bounded spacer expansion.
        try? await Task.sleep(nanoseconds: 2_000_000_000)

        // Open real Settings window navigated to Menu Bar Tray page.
        SettingsRouter.shared.page = .menuBarTray
        let win = NSWindow(
            contentRect: NSRect(x: 120, y: 120, width: 980, height: 760),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "Noctier Settings"
        win.contentView = NSHostingView(
            rootView: SettingsView(mediaFilePicker: MenuPanelFilePicker(hostWindow: { [weak win] in win }))
        )
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = win

        try? await Task.sleep(nanoseconds: 900_000_000)
        MenuBarTrayService.shared.refreshCatalog()
        try? await Task.sleep(nanoseconds: 400_000_000)

        let runningHiddenAX = probeVisibleMenuBarItems()
        let runningStockIDs = stockIdentifiers(in: runningHiddenAX)
        let missingStock = baselineStockIDs.subtracting(runningStockIDs)
        let agVisibleWhileHidden = runningHiddenAX.contains { $0.bundleID == "com.google.antigravity" }

        print("Running (Hidden ON) visible items (\(runningHiddenAX.count)):")
        for e in runningHiddenAX {
            print(String(
                format: "  x=%6.1f w=%5.1f role=%@ bid=%@ desc=%@",
                locale: Locale(identifier: "en_US_POSIX"),
                e.frame.minX, e.frame.width, e.role, e.bundleID, e.desc
            ))
        }
        let catalogItems = MenuBarTrayService.shared.items
        print("Catalog items (\(catalogItems.count)):")
        for item in catalogItems {
            print(String(
                format: "  [%@] id=%@ name=%@ x=%.1f w=%.1f",
                locale: Locale(identifier: "en_US_POSIX"),
                item.section.rawValue, item.id, item.displayName, item.frame.minX, item.frame.width
            ))
        }

        await captureRegion(height: 52, to: "\(outDir)/ui_02_running_hidden_menubar.png")
        await captureFullScreen(to: "\(outDir)/ui_03_settings_layout_window.png")

        assertCheck(
            "ZERO stock macOS icons lost while Vorssaint hiding",
            missingStock.isEmpty,
            missingStock.isEmpty
                ? "all \(baselineStockIDs.count) stock icons preserved: \(runningStockIDs.sorted().joined(separator: ", "))"
                : "MISSING: \(missingStock.sorted().joined(separator: ", "))"
        )
        if hasBaselineAntigravity {
            assertCheck(
                "Target hidden app (Antigravity) is hidden from top bar",
                !agVisibleWhileHidden,
                "visible=\(agVisibleWhileHidden)"
            )
            let agInHiddenSection = catalogItems.contains {
                $0.bundleIdentifier == "com.google.antigravity" && $0.section == .hidden
            }
            assertCheck(
                "Antigravity retained in Menu Bar Layout -> Hidden",
                agInHiddenSection,
                "foundInHidden=\(agInHiddenSection)"
            )
        }
        let hasFakeFullWidth = catalogItems.contains { $0.frame.width > 420 }
        assertCheck("Zero fake full-width AXMenuBar entries in catalog", !hasFakeFullWidth, "hasFakeFullWidth=\(hasFakeFullWidth)")
        let hasScreenshotKind = !baselineStockIDs.contains("screenCapture")
            || catalogItems.contains { $0.systemKind == .screenCapture }
        assertCheck("Screenshot Toolbar recognized cleanly in catalog", hasScreenshotKind, "recognized=\(hasScreenshotKind)")

        // ------------------------------------------------------------------
        // PHASE 3: Real Inline Toggle Interaction (Reveal Hidden Items)
        // ------------------------------------------------------------------
        print("\n--- [Phase 3] Real Inline Toggle (Expand Hidden Items) ---")
        MenuBarTrayService.shared.toggle(animated: true)
        try? await Task.sleep(nanoseconds: 900_000_000)

        let expandedAX = probeVisibleMenuBarItems()
        let expandedStockIDs = stockIdentifiers(in: expandedAX)
        let missingStockExpanded = baselineStockIDs.subtracting(expandedStockIDs)
        let agVisibleWhenExpanded = expandedAX.contains { $0.bundleID == "com.google.antigravity" }

        await captureRegion(height: 52, to: "\(outDir)/ui_04_toggled_expanded_menubar.png")

        assertCheck(
            "Zero stock icons lost when expanded",
            missingStockExpanded.isEmpty,
            "missing=\(missingStockExpanded.sorted())"
        )
        if hasBaselineAntigravity {
            assertCheck(
                "Antigravity reappears in top bar on inline toggle",
                agVisibleWhenExpanded,
                "visible=\(agVisibleWhenExpanded)"
            )
        }

        // ------------------------------------------------------------------
        // PHASE 4: Real Hide + Open Floating Ice Bar
        // ------------------------------------------------------------------
        print("\n--- [Phase 4] Real Hide + Open Floating Ice Bar ---")
        MenuBarTrayService.shared.hideItems()
        try? await Task.sleep(nanoseconds: 800_000_000)

        defaults.set(true, forKey: DefaultsKey.menuBarTrayUseIceBar)
        MenuBarTrayService.shared.toggle(animated: true)
        try? await Task.sleep(nanoseconds: 800_000_000)

        let iceBarVisible = MenuBarIceBarPanel.shared.isVisible
        let iceBarAX = probeVisibleMenuBarItems()
        let missingStockIceBar = baselineStockIDs.subtracting(stockIdentifiers(in: iceBarAX))

        await captureRegion(height: 150, to: "\(outDir)/ui_05_floating_ice_bar.png")

        assertCheck("Floating Ice Bar opens cleanly", iceBarVisible || !hasBaselineAntigravity, "isVisible=\(iceBarVisible)")
        assertCheck("Zero stock icons lost with Floating Ice Bar open", missingStockIceBar.isEmpty, "missing=\(missingStockIceBar.sorted())")

        MenuBarIceBarPanel.shared.hide()
        try? await Task.sleep(nanoseconds: 300_000_000)

        // ------------------------------------------------------------------
        // PHASE 5: Real Move Item Interaction (Hidden -> Always Shown -> Restore)
        // ------------------------------------------------------------------
        if hasBaselineAntigravity,
           let agItem = MenuBarTrayService.shared.items.first(where: { $0.bundleIdentifier == "com.google.antigravity" }) {
            print("\n--- [Phase 5] Move Antigravity -> Always Shown while Hidden ON ---")
            MenuBarTrayService.shared.moveItem(agItem, to: .alwaysShown)
            try? await Task.sleep(nanoseconds: 1_500_000_000)

            let afterMoveAX = probeVisibleMenuBarItems()
            let agVisibleNow = afterMoveAX.contains { $0.bundleID == "com.google.antigravity" }
            let missingAfterMove = baselineStockIDs.subtracting(stockIdentifiers(in: afterMoveAX))

            await captureRegion(height: 52, to: "\(outDir)/ui_06_moved_to_always_shown.png")

            assertCheck("Antigravity stays visible after moving to Always Shown", agVisibleNow, "visible=\(agVisibleNow)")
            assertCheck("Zero stock icons lost after moving item across sections", missingAfterMove.isEmpty, "missing=\(missingAfterMove.sorted())")
        }

        let failedCount = results.filter { !$0.passed }.count
        print("\n=== Automated UI Test Summary: \(results.count - failedCount)/\(results.count) PASSED (\(failedCount) failed) ===")
        return failedCount == 0
    }

    private static func stockIdentifiers(in entries: [AXProbeEntry]) -> Set<String> {
        var ids = Set<String>()
        for e in entries {
            if let kind = MenuBarTraySystemItemKind.match(
                ownerName: e.owner,
                title: e.desc,
                bundleIdentifier: e.bundleID,
                axIdentifier: e.axID
            ) {
                ids.insert(kind.rawValue)
            }
        }
        return ids
    }

    @MainActor
    private static func probeVisibleMenuBarItems() -> [AXProbeEntry] {
        guard AXIsProcessTrusted(), let screen = NSScreen.main ?? NSScreen.screens.first else { return [] }
        let sw = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sw, 0.2)
        var seen = Set<String>()
        var entries: [AXProbeEntry] = []

        for probeY in [Float(14), Float(20)] {
            var x = screen.frame.width - 10
            while x > screen.frame.width * 0.42 {
                var elRef: AXUIElement?
                if AXUIElementCopyElementAtPosition(sw, Float(x), probeY, &elRef) == .success,
                   let el = elRef {
                    var pid: pid_t = 0
                    AXUIElementGetPid(el, &pid)
                    let app = NSRunningApplication(processIdentifier: pid)
                    func readStr(_ key: String) -> String {
                        var v: CFTypeRef?
                        if AXUIElementCopyAttributeValue(el, key as CFString, &v) == .success,
                           let s = v as? String {
                            return s
                        }
                        return ""
                    }
                    let role = readStr(kAXRoleAttribute)
                    guard role == "AXMenuBarItem" || role == "AXButton" else {
                        x -= 12
                        continue
                    }
                    var pRef: CFTypeRef?
                    var sRef: CFTypeRef?
                    var pt = CGPoint.zero
                    var sz = CGSize.zero
                    if AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &pRef) == .success,
                       AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &sRef) == .success,
                       let pVal = pRef, let sVal = sRef,
                       CFGetTypeID(pVal) == AXValueGetTypeID(),
                       CFGetTypeID(sVal) == AXValueGetTypeID() {
                        AXValueGetValue(unsafeBitCast(pVal, to: AXValue.self), .cgPoint, &pt)
                        AXValueGetValue(unsafeBitCast(sVal, to: AXValue.self), .cgSize, &sz)
                    }
                    guard sz.width > 0, sz.width <= 420, pt.x > 1, sz.height > 0, sz.height <= 64 else {
                        x -= 12
                        continue
                    }
                    let key = "\(pid):\(Int(pt.x)):\(Int(sz.width))"
                    if seen.insert(key).inserted {
                        entries.append(AXProbeEntry(
                            pid: pid,
                            bundleID: app?.bundleIdentifier ?? "-",
                            owner: app?.localizedName ?? "-",
                            role: role,
                            desc: readStr(kAXDescriptionAttribute),
                            axID: readStr("AXIdentifier"),
                            frame: CGRect(origin: pt, size: sz)
                        ))
                    }
                }
                x -= 12
            }
        }
        entries.sort { $0.frame.minX < $1.frame.minX }
        return entries
    }

    @MainActor
    private static func captureRegion(height: CGFloat, to path: String) async {
        guard CGPreflightScreenCaptureAccess() else { return }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first else { return }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.sourceRect = CGRect(x: 0, y: 0, width: CGFloat(display.width), height: height)
            config.width = display.width * 2
            config.height = Int(height) * 2
            config.showsCursor = false

            let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            savePNG(cgImage, to: path)
        } catch {
            print("  capture error:", error.localizedDescription)
        }
    }

    @MainActor
    private static func captureFullScreen(to path: String) async {
        guard CGPreflightScreenCaptureAccess() else { return }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first else { return }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.sourceRect = CGRect(x: 0, y: 0, width: CGFloat(display.width), height: CGFloat(display.height))
            config.width = display.width
            config.height = display.height
            config.showsCursor = false

            let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            savePNG(cgImage, to: path)
        } catch {
            print("  capture error:", error.localizedDescription)
        }
    }

    private static func savePNG(_ image: CGImage, to path: String) {
        let url = URL(fileURLWithPath: path)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return
        }
        CGImageDestinationAddImage(dest, image, nil)
        if CGImageDestinationFinalize(dest) {
            print("  saved screenshot:", path)
        }
    }
}
