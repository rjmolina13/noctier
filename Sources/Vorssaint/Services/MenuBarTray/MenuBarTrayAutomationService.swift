// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import CoreGraphics
import Foundation
import IOKit.ps

/// Runtime observer that tracks displays, fullscreen state, frontmost app,
/// wake recovery (#295), power source, and Focus status, then applies resolved
/// automation decisions to `MenuBarTrayService`.
final class MenuBarTrayAutomationService: ObservableObject {
    static let shared = MenuBarTrayAutomationService()

    @Published private(set) var lastDecision = MenuBarTrayAutomationDecision(
        forceExpanded: nil,
        forceIceBar: nil,
        suppressTriggers: false,
        matchedRuleReason: nil
    )

    private var isRunning = false
    private var screenObserver: NSObjectProtocol?
    private var appActivateObserver: NSObjectProtocol?
    private var spaceChangeObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var powerRunLoopSource: CFRunLoopSource?
    private var pendingEvaluationWork: DispatchWorkItem?

    private init() {}

    deinit {
        stop()
    }

    func start() {
        guard !isRunning else {
            evaluateNow()
            return
        }
        isRunning = true
        installObservers()
        evaluateNow()
    }

    func stop() {
        pendingEvaluationWork?.cancel()
        pendingEvaluationWork = nil
        removeObservers()
        isRunning = false

        let cleared = MenuBarTrayAutomationDecision(
            forceExpanded: nil,
            forceIceBar: nil,
            suppressTriggers: false,
            matchedRuleReason: nil
        )
        if lastDecision != cleared {
            lastDecision = cleared
        }
        MenuBarTrayService.shared.applyAutomationState(forceExpanded: nil, forceIceBar: nil)
    }

    func evaluateNow() {
        let config = MenuBarTrayAutomationConfig.load(from: .standard)
        let env = captureEnvironmentSnapshot()
        let decision = MenuBarTrayAutomationEvaluator.evaluate(config: config, env: env)

        if lastDecision != decision {
            lastDecision = decision
        }

        MenuBarTrayService.shared.applyAutomationState(
            forceExpanded: decision.forceExpanded,
            forceIceBar: decision.forceIceBar
        )
    }

    /// Captures a display profile descriptor for the screen currently owning the menu bar.
    func currentDisplayIdentity() -> (id: String, name: String, hasNotch: Bool) {
        let screen = NSScreen.withMenuBar ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else {
            return (MenuBarTrayAutomationEvaluator.builtInDisplayKey, "Built-in Display", false)
        }
        let hasNotch = MenuBarTrayGeometry.notchWidth(for: screen) > 0
        let numericID = MenuBarTrayGeometry.safeDisplayID(for: screen)
        let key = CGDisplayIsBuiltin(numericID) != 0
            ? MenuBarTrayAutomationEvaluator.builtInDisplayKey
            : String(numericID)
        let name = screen.localizedName.trimmingCharacters(in: .whitespacesAndNewlines)
        return (key, name.isEmpty ? key : name, hasNotch)
    }

    // MARK: - Observers

    private func installObservers() {
        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter

        if screenObserver == nil {
            screenObserver = nc.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleEvaluation(after: 0.25)
            }
        }

        if appActivateObserver == nil {
            appActivateObserver = wnc.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleEvaluation(after: 0.05)
            }
        }

        if spaceChangeObserver == nil {
            spaceChangeObserver = wnc.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleEvaluation(after: 0.1)
            }
        }

        if wakeObserver == nil {
            wakeObserver = wnc.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleEvaluation(after: 0.5)
            }
        }

        if powerRunLoopSource == nil {
            let context = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
            let source = IOPSNotificationCreateRunLoopSource({ context in
                guard let context else { return }
                let service = Unmanaged<MenuBarTrayAutomationService>.fromOpaque(context).takeUnretainedValue()
                service.scheduleEvaluation(after: 0.1)
            }, context)?.takeRetainedValue()
            if let source {
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
                powerRunLoopSource = source
            }
        }
    }

    private func removeObservers() {
        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter

        if let observer = screenObserver {
            nc.removeObserver(observer)
            screenObserver = nil
        }
        if let observer = appActivateObserver {
            wnc.removeObserver(observer)
            appActivateObserver = nil
        }
        if let observer = spaceChangeObserver {
            wnc.removeObserver(observer)
            spaceChangeObserver = nil
        }
        if let observer = wakeObserver {
            wnc.removeObserver(observer)
            wakeObserver = nil
        }
        if let source = powerRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            powerRunLoopSource = nil
        }
    }

    private func scheduleEvaluation(after delay: TimeInterval) {
        pendingEvaluationWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isRunning else { return }
            self.pendingEvaluationWork = nil
            self.evaluateNow()
        }
        pendingEvaluationWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Environment Sampling

    private func captureEnvironmentSnapshot() -> MenuBarTrayEnvironmentSnapshot {
        let screen = NSScreen.withMenuBar ?? NSScreen.main ?? NSScreen.screens.first
        let separateSpaces = NSScreen.screensHaveSeparateSpaces

        let displayIDString: String
        let displayWidth: CGFloat
        let hasNotch: Bool
        let isFullscreen: Bool

        if let screen {
            let numericID = MenuBarTrayGeometry.safeDisplayID(for: screen)
            displayIDString = CGDisplayIsBuiltin(numericID) != 0
                ? MenuBarTrayAutomationEvaluator.builtInDisplayKey
                : String(numericID)
            displayWidth = screen.frame.width
            hasNotch = MenuBarTrayGeometry.notchWidth(for: screen) > 0
            isFullscreen = detectFullscreen(
                on: screen,
                displayID: numericID,
                hasNotch: hasNotch,
                separateSpaces: separateSpaces
            )
        } else {
            displayIDString = MenuBarTrayAutomationEvaluator.builtInDisplayKey
            displayWidth = 0
            hasNotch = false
            isFullscreen = false
        }

        let frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let onBattery = Self.readIsOnBattery()
        let focusActive = Self.readFocusActive()

        return MenuBarTrayEnvironmentSnapshot(
            displayID: displayIDString,
            displayWidth: displayWidth,
            hasNotch: hasNotch,
            isFullscreen: isFullscreen,
            screensHaveSeparateSpaces: separateSpaces,
            frontmostBundleID: frontmostBundleID,
            isOnBattery: onBattery,
            isFocusActive: focusActive
        )
    }

    private func detectFullscreen(
        on screen: NSScreen,
        displayID: CGDirectDisplayID,
        hasNotch: Bool,
        separateSpaces: Bool
    ) -> Bool {
        if let topology = SpaceWindowBridge.topology(),
           topology.isFullscreen(on: displayID, separateSpaces: separateSpaces) {
            return true
        }
        return MenuBarTrayGeometry.isNotchlessFullscreen(
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            hasNotch: hasNotch,
            frontmostWindowFrame: nil
        )
    }

    private static func readIsOnBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() else {
            return false
        }
        let sources = list as [CFTypeRef]
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
                    as? [String: Any],
                  let state = description[kIOPSPowerSourceStateKey] as? String else {
                continue
            }
            if state == kIOPSBatteryPowerValue {
                return true
            }
        }
        return false
    }

    private static func readFocusActive() -> Bool {
        let assertionsURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")
        guard FileManager.default.isReadableFile(atPath: assertionsURL.path),
              let data = try? Data(contentsOf: assertionsURL) else {
            return false
        }
        return MenuBarTrayAutomationEvaluator.isFocusDNDActive(assertionsData: data)
    }
}
