// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import CoreGraphics
import Foundation

/// Runtime coordinator for Menu Bar Appearance overlays, bottom screen corner masks (#960),
/// fullscreen hiding (#975), zero-capture wallpaper change tracking (#1037), and optional
/// right-click toggle on empty menu bar space (#893).
final class MenuBarAppearanceService: ObservableObject {
    static let shared = MenuBarAppearanceService()

    @Published private(set) var isActive = false
    @Published private(set) var lastWallpaperSignature = ""

    private var barPanels: [CGDirectDisplayID: MenuBarOverlayPanel] = [:]
    private var cornerPanels: [CGDirectDisplayID: MenuBarScreenCornerOverlay] = [:]

    private var isStarted = false
    private var wasToggledOffByRightClick = false

    private var screenParamsObserver: NSObjectProtocol?
    private var activeSpaceObserver: NSObjectProtocol?
    private var activeAppObserver: NSObjectProtocol?
    private var themeObserver: NSObjectProtocol?
    private var defaultsObserver: NSObjectProtocol?
    private var rightClickMonitor: Any?

    private init() {}

    deinit {
        stop()
    }

    func start() {
        isStarted = true
        installObserversIfNeeded()
        syncConfiguration()
    }

    func stop() {
        isStarted = false
        wasToggledOffByRightClick = false
        removeObservers()
        removeRightClickMonitor()
        tearDownAllPanels()
        isActive = false
    }

    func syncConfiguration() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in
                self?.syncConfiguration()
            }
            return
        }

        let config = MenuBarAppearanceConfig.load()
        if config.enabled {
            wasToggledOffByRightClick = false
        }

        let shouldObserve = isStarted || config.hasVisibleStyling || config.rightClickToggle
        if shouldObserve {
            installObserversIfNeeded()
        } else {
            removeObservers()
        }

        syncRightClickMonitor(config: config)
        refreshWallpaperSignature()

        guard config.hasVisibleStyling else {
            tearDownAllPanels()
            if isActive {
                isActive = false
            }
            return
        }

        let screens = NSScreen.screens
        let separateSpaces = NSScreen.screensHaveSeparateSpaces
        let frontmostWindowFrame = frontmostActiveAppWindowFrame()

        var activeDisplayIDs = Set<CGDirectDisplayID>()
        var anyPanelVisible = false

        for screen in screens {
            let displayID = MenuBarTrayGeometry.safeDisplayID(for: screen)
            activeDisplayIDs.insert(displayID)

            let notchWidth = MenuBarTrayGeometry.notchWidth(for: screen)
            let isFullscreen = isDisplayInFullscreen(
                screen: screen,
                hasNotch: notchWidth > 0,
                frontmostWindowFrame: frontmostWindowFrame
            )

            let visible = MenuBarAppearanceSupport.shouldShowOverlay(
                config: config,
                isFullscreen: isFullscreen,
                screensHaveSeparateSpaces: separateSpaces
            )

            guard visible else {
                barPanels[displayID]?.orderOut(nil)
                cornerPanels[displayID]?.orderOut(nil)
                continue
            }

            let geometry = MenuBarOverlayGeometry.compute(
                screenFrame: screen.frame,
                visibleFrame: screen.visibleFrame,
                notchWidth: notchWidth,
                shape: config.shape,
                cornerRadius: CGFloat(config.cornerRadius),
                screenCorners: config.screenCorners,
                screenCornerRadius: CGFloat(config.screenCornerRadius)
            )

            let hasBarVisual = config.tintEnabled || config.borderEnabled || config.shadowEnabled || config.shape != .none
            if hasBarVisual {
                let panel = barPanels[displayID] ?? {
                    let created = MenuBarOverlayPanel()
                    barPanels[displayID] = created
                    return created
                }()
                panel.apply(config: config, geometry: geometry)
                anyPanelVisible = true
            } else {
                barPanels[displayID]?.orderOut(nil)
            }

            if config.screenCorners, geometry.bottomLeftCorner != nil, geometry.bottomRightCorner != nil {
                let cornerPanel = cornerPanels[displayID] ?? {
                    let created = MenuBarScreenCornerOverlay()
                    cornerPanels[displayID] = created
                    return created
                }()
                cornerPanel.apply(bottomLeft: geometry.bottomLeftCorner, bottomRight: geometry.bottomRightCorner)
                anyPanelVisible = true
            } else {
                cornerPanels[displayID]?.orderOut(nil)
            }
        }

        // Prune panels for disconnected displays (#956/#922).
        for existingID in Array(barPanels.keys) where !activeDisplayIDs.contains(existingID) {
            barPanels[existingID]?.orderOut(nil)
            barPanels[existingID]?.close()
            barPanels.removeValue(forKey: existingID)
        }
        for existingID in Array(cornerPanels.keys) where !activeDisplayIDs.contains(existingID) {
            cornerPanels[existingID]?.orderOut(nil)
            cornerPanels[existingID]?.close()
            cornerPanels.removeValue(forKey: existingID)
        }

        if isActive != anyPanelVisible {
            isActive = anyPanelVisible
        }
    }

    // MARK: - Observers & Cheap Wallpaper Signature (#1037)

    private func installObserversIfNeeded() {
        if screenParamsObserver == nil {
            screenParamsObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.syncConfiguration()
            }
        }

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        if activeSpaceObserver == nil {
            activeSpaceObserver = workspaceCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.syncConfiguration()
            }
        }

        if activeAppObserver == nil {
            activeAppObserver = workspaceCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.syncConfiguration()
            }
        }

        if themeObserver == nil {
            themeObserver = DistributedNotificationCenter.default().addObserver(
                forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.syncConfiguration()
            }
        }

        if defaultsObserver == nil {
            defaultsObserver = DefaultsChangeObserver.observe { [weak self] in
                self?.syncConfiguration()
            }
        }
    }

    private func removeObservers() {
        if let observer = screenParamsObserver {
            NotificationCenter.default.removeObserver(observer)
            screenParamsObserver = nil
        }
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        if let observer = activeSpaceObserver {
            workspaceCenter.removeObserver(observer)
            activeSpaceObserver = nil
        }
        if let observer = activeAppObserver {
            workspaceCenter.removeObserver(observer)
            activeAppObserver = nil
        }
        if let observer = themeObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            themeObserver = nil
        }
        if let observer = defaultsObserver {
            NotificationCenter.default.removeObserver(observer)
            defaultsObserver = nil
        }
    }

    private func refreshWallpaperSignature() {
        let isDark = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let primaryScreen = NSScreen.main ?? NSScreen.screens.first
        let imageURL = primaryScreen.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
        let modifiedAt: Date?
        if let path = imageURL?.path,
           let attrs = try? FileManager.default.attributesOfItem(atPath: path) {
            modifiedAt = attrs[.modificationDate] as? Date
        } else {
            modifiedAt = nil
        }

        let signature = MenuBarWallpaperSignature.signature(
            imageURL: imageURL,
            modifiedAt: modifiedAt,
            isDarkAppearance: isDark
        )
        if lastWallpaperSignature != signature {
            lastWallpaperSignature = signature
        }
    }

    // MARK: - Fullscreen Detection (#975)

    private func isDisplayInFullscreen(
        screen: NSScreen,
        hasNotch: Bool,
        frontmostWindowFrame: CGRect?
    ) -> Bool {
        if !hasNotch {
            return MenuBarTrayGeometry.isNotchlessFullscreen(
                screenFrame: screen.frame,
                visibleFrame: screen.visibleFrame,
                hasNotch: false,
                frontmostWindowFrame: frontmostWindowFrame
            )
        }

        if let frontmost = frontmostWindowFrame,
           !frontmost.isEmpty,
           frontmost.insetBy(dx: -1, dy: -1).contains(screen.frame) {
            return true
        }

        let topHidden = abs(screen.frame.maxY - screen.visibleFrame.maxY) < 1.0
        let heightMatches = abs(screen.frame.height - screen.visibleFrame.height) < 1.0
        let widthMatches = abs(screen.frame.width - screen.visibleFrame.width) < 1.0
        return topHidden && heightMatches && widthMatches
    }

    private func frontmostActiveAppWindowFrame() -> CGRect? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }
        let frontPID = frontApp.processIdentifier
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return nil
        }

        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? NSScreen.main?.frame.maxY ?? 0
        for entry in windowList {
            guard let pidNumber = entry[kCGWindowOwnerPID as String] as? NSNumber,
                  pidNumber.int32Value == frontPID,
                  let layerNumber = entry[kCGWindowLayer as String] as? NSNumber,
                  layerNumber.intValue == 0,
                  let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let quartzBounds = CGRect(dictionaryRepresentation: boundsDict),
                  quartzBounds.width > 100,
                  quartzBounds.height > 100 else {
                continue
            }

            let cocoaY = primaryMaxY - quartzBounds.maxY
            return CGRect(
                x: quartzBounds.minX,
                y: cocoaY,
                width: quartzBounds.width,
                height: quartzBounds.height
            )
        }
        return nil
    }

    // MARK: - Right-Click Empty Menu Bar Toggle (#893)

    private func syncRightClickMonitor(config: MenuBarAppearanceConfig) {
        let shouldInstall = config.rightClickToggle && (config.enabled || isActive || wasToggledOffByRightClick)

        if shouldInstall && rightClickMonitor == nil {
            rightClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.rightMouseDown]
            ) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.handleGlobalRightMouseDown()
                }
            }
        } else if !shouldInstall {
            removeRightClickMonitor()
        }
    }

    private func removeRightClickMonitor() {
        if let monitor = rightClickMonitor {
            NSEvent.removeMonitor(monitor)
            rightClickMonitor = nil
        }
    }

    private func handleGlobalRightMouseDown() {
        let config = MenuBarAppearanceConfig.load()
        guard config.rightClickToggle else {
            removeRightClickMonitor()
            return
        }

        let location = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(location) }) else {
            return
        }

        let notchWidth = MenuBarTrayGeometry.notchWidth(for: screen)
        let occupied = statusBarItemFrames(on: screen)
        guard MenuBarAppearanceSupport.isEmptyMenuBarRightClick(
            location: location,
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            notchWidth: notchWidth,
            occupiedFrames: occupied
        ) else {
            return
        }

        let nextEnabled = !config.enabled
        wasToggledOffByRightClick = !nextEnabled
        UserDefaults.standard.set(nextEnabled, forKey: DefaultsKey.menuBarTrayAppearanceEnabled)
        syncConfiguration()
    }

    private func statusBarItemFrames(on screen: NSScreen) -> [CGRect] {
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        let statusLayer = Int(CGWindowLevelForKey(.statusWindow))
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        var frames: [CGRect] = []

        for entry in windowList {
            guard let layerNumber = entry[kCGWindowLayer as String] as? NSNumber,
                  layerNumber.intValue == statusLayer,
                  let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let quartzBounds = CGRect(dictionaryRepresentation: boundsDict),
                  quartzBounds.width > 0,
                  quartzBounds.height > 0,
                  quartzBounds.width < screen.frame.width * 0.5 else {
                continue
            }

            let cocoaRect = CGRect(
                x: quartzBounds.minX,
                y: primaryMaxY - quartzBounds.maxY,
                width: quartzBounds.width,
                height: quartzBounds.height
            )
            if screen.frame.intersects(cocoaRect) {
                frames.append(cocoaRect)
            }
        }
        return frames
    }

    // MARK: - Panel Cleanup

    private func tearDownAllPanels() {
        for panel in barPanels.values {
            panel.orderOut(nil)
            panel.close()
        }
        barPanels.removeAll()

        for panel in cornerPanels.values {
            panel.orderOut(nil)
            panel.close()
        }
        cornerPanels.removeAll()
    }
}
