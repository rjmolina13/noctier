// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation

/// Central coordinator for Menu Bar Tray lifecycle, engine selection, item
/// persistence (#1040), Floating Ice Bar, Search picker, hotkeys, and system
/// menu bar spacing (#5287).
final class MenuBarTrayService: ObservableObject {
    static let shared = MenuBarTrayService()

    private static let toggleHotkeyID: UInt32 = 82
    private static let searchHotkeyID: UInt32 = 83
    private static let scrollToggleCooldown: TimeInterval = 0.35

    @Published private(set) var isRunning = false
    @Published private(set) var isHidden = true
    @Published private(set) var effectiveEngine: MenuBarTrayEffectiveEngine = .dividersLegacy
    @Published private(set) var items: [MenuBarTrayItem] = []
    @Published private(set) var conflicts: [MenuBarTrayConflictApp] = []
    @Published private(set) var accessibilityGranted = false
    @Published private(set) var screenRecordingGranted = false
    @Published private(set) var systemSpacingConfig = SystemMenuBarSpacingService.Configuration(
        spacing: nil,
        selectionPadding: nil
    )

    /// Optional navigation hook wired by the app shell to open Menu Bar Tray Settings.
    var onOpenSettingsRequested: (() -> Void)?

    private var backend: MenuBarTrayBackend?
    private var cachedItemsByID: [String: MenuBarTrayItem] = [:]
    private let toggleHotkey = QuickToolHotkey(id: toggleHotkeyID)
    private let searchHotkey = QuickToolHotkey(id: searchHotkeyID)

    private var wakeObserver: NSObjectProtocol?
    private var appSwitchObserver: NSObjectProtocol?
    private var appBecomeActiveObserver: NSObjectProtocol?
    private var globalMouseMonitor: Any?
    private var autoRehideTimer: Timer?
    private var pendingHoverWork: DispatchWorkItem?
    private var pendingSpacingCatalogRefresh: DispatchWorkItem?
    private var lastScrollToggleTime: CFAbsoluteTime = 0

    private init() {
        toggleHotkey.onPress = { [weak self] in
            self?.toggle(animated: true)
        }
        searchHotkey.onPress = { [weak self] in
            self?.toggleSearch()
        }
        refreshPermissionsAndConflicts()
    }

    deinit {
        stop()
    }

    // MARK: - Persistence Helpers (#1040)

    static func loadSectionAssignments(
        from defaults: UserDefaults = .standard
    ) -> [String: MenuBarTraySection] {
        MenuBarTrayPersistence.loadSectionAssignments(from: defaults)
    }

    static func saveSectionAssignments(
        _ map: [String: MenuBarTraySection],
        to defaults: UserDefaults = .standard
    ) {
        MenuBarTrayPersistence.saveSectionAssignments(map, to: defaults)
    }

    static func loadItemOrder(
        from defaults: UserDefaults = .standard
    ) -> [MenuBarTraySection: [String]] {
        MenuBarTrayPersistence.loadItemOrder(from: defaults)
    }

    static func saveItemOrder(
        _ order: [MenuBarTraySection: [String]],
        to defaults: UserDefaults = .standard
    ) {
        MenuBarTrayPersistence.saveItemOrder(order, to: defaults)
    }

    // MARK: - Lifecycle

    func start() {
        syncConfiguration()
    }

    func stop() {
        cancelAutoRehideTimer()
        cancelPendingHover()
        pendingSpacingCatalogRefresh?.cancel()
        pendingSpacingCatalogRefresh = nil
        removeObserversAndMonitors()
        toggleHotkey.unregister()
        searchHotkey.unregister()
        MenuBarIceBarPanel.shared.hide()
        MenuBarSearchPanel.shared.hide()
        MenuBarTrayAutomationService.shared.stop()
        MenuBarAppearanceService.shared.stop()

        backend?.stop()
        backend = nil

        isRunning = false
        isHidden = true
    }

    func syncConfiguration() {
        refreshPermissionsAndConflicts()

        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: DefaultsKey.menuBarTrayEnabled)
        guard enabled else {
            if isRunning || backend != nil {
                stop()
            } else {
                effectiveEngine = selectedFallbackEngine()
            }
            return
        }

        let modeRaw = defaults.string(forKey: DefaultsKey.menuBarTrayEngineMode) ?? MenuBarTrayEngineMode.auto.rawValue
        let mode = MenuBarTrayEngineMode(rawValue: modeRaw) ?? .auto
        let wantOrganizer = (mode == .fullOrganizer || mode == .auto) && accessibilityGranted

        ensureBackend(useOrganizer: wantOrganizer)

        guard let activeBackend = backend else { return }

        wireBackendCallbacks(activeBackend)

        let alwaysHiddenEnabled = defaults.bool(forKey: DefaultsKey.menuBarTrayAlwaysHiddenEnabled)
        activeBackend.setAlwaysHiddenEnabled(alwaysHiddenEnabled)

        let styleRaw = defaults.string(forKey: DefaultsKey.menuBarTrayToggleStyle) ?? MenuBarTrayToggleStyle.chevron.rawValue
        let style = MenuBarTrayToggleStyle(rawValue: styleRaw) ?? .chevron
        let customSymbol = defaults.string(forKey: DefaultsKey.menuBarTrayCustomSymbol) ?? ""
        let customImagePath = defaults.string(forKey: DefaultsKey.menuBarTrayCustomImagePath) ?? ""
        activeBackend.updateToggleStyle(style, customSymbol: customSymbol, customImagePath: customImagePath)

        let assignments = Self.loadSectionAssignments(from: defaults)
        let order = Self.loadItemOrder(from: defaults)

        // Capture full visible catalog before expanding the hiding spacer on startup
        // so hidden items retain accurate metadata in Layout and Floating Ice Bar.
        let wasRunning = isRunning
        if !wasRunning {
            refreshCatalog()
        }

        _ = activeBackend.applySectionAssignments(assignments, order: order)

        if !wasRunning {
            activeBackend.setHidden(true, animated: false)
        }

        installObserversAndMonitors()
        syncHotkeys()

        effectiveEngine = activeBackend.effectiveEngine
        isRunning = true
        isHidden = MenuBarIceBarPanel.shared.isVisible ? false : activeBackend.isHidden

        refreshCatalog()
        MenuBarTrayAutomationService.shared.start()
        MenuBarAppearanceService.shared.start()
    }

    func syncHotkeys() {
        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: DefaultsKey.menuBarTrayEnabled)
        guard enabled else {
            toggleHotkey.unregister()
            searchHotkey.unregister()
            return
        }

        let toggleRaw = defaults.string(forKey: DefaultsKey.menuBarTrayToggleShortcut) ?? ""
        if let shortcut = GlobalShortcut(storageValue: toggleRaw) {
            toggleHotkey.sync(
                enabled: true,
                shortcut: shortcut,
                storageKey: DefaultsKey.menuBarTrayToggleShortcut
            )
        } else {
            toggleHotkey.unregister()
        }

        let searchRaw = defaults.string(forKey: DefaultsKey.menuBarTraySearchShortcut) ?? ""
        if let shortcut = GlobalShortcut(storageValue: searchRaw) {
            searchHotkey.sync(
                enabled: true,
                shortcut: shortcut,
                storageKey: DefaultsKey.menuBarTraySearchShortcut
            )
        } else {
            searchHotkey.unregister()
        }
    }

    // MARK: - Tray Actions

    func toggle(animated: Bool = true) {
        guard let activeBackend = backend else { return }
        cancelPendingHover()
        performHapticIfEnabled()

        let defaults = UserDefaults.standard
        let useIceBar = defaults.bool(forKey: DefaultsKey.menuBarTrayUseIceBar)

        if useIceBar && activeBackend.supportsItemCatalog {
            if MenuBarIceBarPanel.shared.isVisible {
                MenuBarIceBarPanel.shared.hide()
                cancelAutoRehideTimer()
                isHidden = true
                return
            }

            if items.isEmpty {
                refreshCatalog()
            }
            let hiddenItems = items.filter { $0.section == .hidden }
            if !hiddenItems.isEmpty {
                if !activeBackend.isHidden {
                    activeBackend.setHidden(true, animated: false)
                }
                presentIceBar(with: hiddenItems, anchorRect: activeBackend.toggleButtonFrame)
                return
            }
        }

        if MenuBarIceBarPanel.shared.isVisible {
            MenuBarIceBarPanel.shared.hide()
        }

        activeBackend.toggle(animated: animated)
        isHidden = activeBackend.isHidden
        if isHidden {
            cancelAutoRehideTimer()
        } else {
            scheduleAutoRehideIfEnabled()
        }
    }

    func showHiddenItems() {
        guard let activeBackend = backend else { return }
        cancelPendingHover()

        let defaults = UserDefaults.standard
        let useIceBar = defaults.bool(forKey: DefaultsKey.menuBarTrayUseIceBar)
        if useIceBar && activeBackend.supportsItemCatalog {
            if items.isEmpty {
                refreshCatalog()
            }
            let hiddenItems = items.filter { $0.section == .hidden }
            if !hiddenItems.isEmpty {
                if !activeBackend.isHidden {
                    activeBackend.setHidden(true, animated: false)
                }
                presentIceBar(with: hiddenItems, anchorRect: activeBackend.toggleButtonFrame)
                return
            }
        }

        activeBackend.setHidden(false, animated: true)
        isHidden = activeBackend.isHidden
        if !isHidden {
            scheduleAutoRehideIfEnabled()
        }
    }

    func hideItems() {
        cancelPendingHover()
        cancelAutoRehideTimer()

        if MenuBarIceBarPanel.shared.isVisible {
            MenuBarIceBarPanel.shared.hide()
        }

        backend?.setHidden(true, animated: true)
        isHidden = true
    }

    func toggleSearch() {
        if items.isEmpty {
            refreshCatalog()
        }
        let liveCapture = UserDefaults.standard.bool(forKey: DefaultsKey.menuBarTrayIceBarLiveCapture)
        MenuBarSearchPanel.shared.toggle(
            items: items,
            liveCapture: liveCapture,
            onActivate: { [weak self] item in
                self?.activateItem(item)
            }
        )
    }

    func refreshCatalog() {
        let defaults = UserDefaults.standard
        let savedSections = Self.loadSectionAssignments(from: defaults)
        let savedOrder = Self.loadItemOrder(from: defaults)

        var discovered: [MenuBarTrayItem]
        if let activeBackend = backend {
            discovered = activeBackend.discoverItems(savedSections: savedSections)
        } else {
            discovered = MenuBarTrayWindowScanner.discoverMenuBarWindowsViaCGWindowList(
                savedSections: savedSections,
                dividerX: nil
            )
        }

        for item in discovered {
            cachedItemsByID[item.id] = item
        }

        // Hidden items pushed off-screen by the bounded spacer are temporarily absent
        // from on-screen AX hit-testing; preserve them in the catalog as long as their
        // owner app is still running (or they are system items).
        let discoveredIDs = Set(discovered.map(\.id))
        let runningApps = NSWorkspace.shared.runningApplications
        var runningByBundleLower: [String: NSRunningApplication] = [:]
        var runningPIDs = Set<pid_t>()
        for app in runningApps {
            runningPIDs.insert(app.processIdentifier)
            if let bid = app.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
               !bid.isEmpty,
               runningByBundleLower[bid] == nil {
                runningByBundleLower[bid] = app
            }
        }

        for (savedID, savedSection) in savedSections where savedSection == .hidden || savedSection == .alwaysHidden {
            guard !discoveredIDs.contains(savedID) else { continue }
            if var cached = cachedItemsByID[savedID] {
                let stillAlive: Bool
                if cached.isSystemItem {
                    stillAlive = true
                } else if runningPIDs.contains(cached.pid) {
                    stillAlive = true
                } else if let bid = cached.bundleIdentifier?.lowercased(),
                          let liveApp = runningByBundleLower[bid] {
                    stillAlive = true
                    cached = MenuBarTrayItem(
                        id: cached.id,
                        bundleIdentifier: liveApp.bundleIdentifier ?? cached.bundleIdentifier,
                        ownerName: liveApp.localizedName ?? cached.ownerName,
                        title: cached.title,
                        pid: liveApp.processIdentifier,
                        windowID: nil,
                        frame: cached.frame,
                        isSystemItem: false,
                        systemKind: nil,
                        isPinnedByMacOS: false,
                        section: savedSection,
                        displayName: cached.displayName,
                        symbolName: cached.symbolName,
                        axIdentifier: cached.axIdentifier,
                        slotIndex: cached.slotIndex
                    )
                } else {
                    stillAlive = false
                }
                if stillAlive {
                    cached.section = savedSection
                    discovered.append(cached)
                }
            } else if let synthesized = synthesizeOffscreenHiddenItem(
                id: savedID,
                section: savedSection,
                runningByBundleLower: runningByBundleLower
            ) {
                cachedItemsByID[synthesized.id] = synthesized
                discovered.append(synthesized)
            }
        }

        items = Self.sortItems(discovered, using: savedOrder)
    }

    private func synthesizeOffscreenHiddenItem(
        id: String,
        section: MenuBarTraySection,
        runningByBundleLower: [String: NSRunningApplication]
    ) -> MenuBarTrayItem? {
        if id.hasPrefix("system:") {
            let rawKind = String(id.dropFirst("system:".count))
            guard let kind = MenuBarTraySystemItemKind(rawValue: rawKind),
                  !kind.isPinnedByMacOS else {
                return nil
            }
            return MenuBarTrayItem(
                id: id,
                bundleIdentifier: kind.bundleIdentifier,
                ownerName: kind.displayName,
                title: kind.displayName,
                pid: 0,
                windowID: nil,
                frame: .zero,
                isSystemItem: true,
                systemKind: kind,
                isPinnedByMacOS: false,
                section: section,
                displayName: kind.displayName,
                symbolName: kind.symbolName
            )
        }

        guard id.hasPrefix("bundle:") else { return nil }
        let raw = String(id.dropFirst("bundle:".count))
        let withoutSlot = raw.components(separatedBy: "#").first ?? raw
        let parts = withoutSlot.components(separatedBy: "::")
        let bundleLower = (parts.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !bundleLower.isEmpty,
              let runningApp = runningByBundleLower[bundleLower] else {
            return nil
        }

        let ownerName = runningApp.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayOwner = (ownerName?.isEmpty == false) ? ownerName! : (runningApp.bundleIdentifier ?? bundleLower)
        return MenuBarTrayItem(
            id: id,
            bundleIdentifier: runningApp.bundleIdentifier,
            ownerName: displayOwner,
            title: "",
            pid: runningApp.processIdentifier,
            windowID: nil,
            frame: .zero,
            isSystemItem: false,
            systemKind: nil,
            isPinnedByMacOS: false,
            section: section,
            displayName: displayOwner,
            symbolName: "app.fill"
        )
    }

    func refreshPermissionsAndConflicts() {
        let ax = AXIsProcessTrusted()
        let sr = CGPreflightScreenCaptureAccess()
        let detected = MenuBarConflictDetector.detect()
        let spacing = SystemMenuBarSpacingService.readCurrent()

        if accessibilityGranted != ax {
            accessibilityGranted = ax
        }
        if screenRecordingGranted != sr {
            screenRecordingGranted = sr
        }
        if conflicts != detected {
            conflicts = detected
        }
        if systemSpacingConfig != spacing {
            systemSpacingConfig = spacing
        }
    }

    func moveItem(_ item: MenuBarTrayItem, to section: MenuBarTraySection, at index: Int? = nil) {
        guard !item.isPinnedByMacOS else { return }

        let isSameSection = item.section == section
        if isSameSection, let index {
            reorderItem(item, in: section, toIndex: index)
            return
        }

        let defaults = UserDefaults.standard
        var assignments = Self.loadSectionAssignments(from: defaults)
        assignments[item.id] = section

        var order = Self.loadItemOrder(from: defaults)
        for sec in MenuBarTraySection.allCases {
            var ids = items.filter { $0.section == sec && !$0.isPinnedByMacOS }.map(\.id)
            ids.removeAll { $0 == item.id }
            order[sec] = ids
        }

        var targetIDs = order[section] ?? []
        if let index {
            let clampedIndex = min(max(0, index), targetIDs.count)
            targetIDs.insert(item.id, at: clampedIndex)
        } else {
            targetIDs.append(item.id)
        }
        order[section] = targetIDs

        Self.saveSectionAssignments(assignments, to: defaults)
        Self.saveItemOrder(order, to: defaults)

        var updated = items
        if let existingIdx = updated.firstIndex(where: { $0.id == item.id }) {
            updated[existingIdx].section = section
        }
        items = Self.sortItems(updated, using: order, preferSavedOrderIn: nil)

        _ = backend?.applySectionAssignments(assignments, order: order)

        if MenuBarIceBarPanel.shared.isVisible {
            let hiddenItems = items.filter { $0.section == .hidden }
            presentIceBar(with: hiddenItems, anchorRect: backend?.toggleButtonFrame)
        }
    }

    func reorderItem(_ item: MenuBarTrayItem, in section: MenuBarTraySection, toIndex targetIndex: Int) {
        guard !item.isPinnedByMacOS else { return }

        let defaults = UserDefaults.standard
        var assignments = Self.loadSectionAssignments(from: defaults)
        let movedAcrossSections = item.section != section
        if movedAcrossSections {
            assignments[item.id] = section
            Self.saveSectionAssignments(assignments, to: defaults)
        }

        var order = Self.loadItemOrder(from: defaults)
        var nonPinnedIDs = items
            .filter { $0.section == section && !$0.isPinnedByMacOS }
            .map(\.id)
        nonPinnedIDs.removeAll { $0 == item.id }
        let clamped = min(max(0, targetIndex), nonPinnedIDs.count)
        nonPinnedIDs.insert(item.id, at: clamped)
        order[section] = nonPinnedIDs
        Self.saveItemOrder(order, to: defaults)

        var updated = items
        if let existingIdx = updated.firstIndex(where: { $0.id == item.id }) {
            updated[existingIdx].section = section
        }
        items = Self.sortItems(updated, using: order, preferSavedOrderIn: section)

        if movedAcrossSections {
            _ = backend?.applySectionAssignments(assignments, order: order)
        }
        let didDrag = backend?.reorderItems(in: section, orderedIDs: nonPinnedIDs) ?? false
        if didDrag {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                self?.refreshCatalog()
            }
        }
    }

    func moveItemHorizontally(_ item: MenuBarTrayItem, delta: Int) {
        guard !item.isPinnedByMacOS, delta != 0 else { return }
        let movable = items.filter { $0.section == item.section && !$0.isPinnedByMacOS }
        guard let currentIndex = movable.firstIndex(where: { $0.id == item.id }) else { return }
        let nextIndex = min(max(0, currentIndex + delta), max(0, movable.count - 1))
        guard nextIndex != currentIndex else { return }
        reorderItem(item, in: item.section, toIndex: nextIndex)
    }

    func activateItem(_ item: MenuBarTrayItem) {
        _ = backend?.activateItem(item)
    }

    // MARK: - Permissions

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        Permissions.shared.refresh()
        refreshPermissionsAndConflicts()
        if accessibilityGranted {
            syncConfiguration()
        }
    }

    func openAccessibilitySettings() {
        Permissions.shared.openAccessibilitySettings()
    }

    func requestScreenRecordingPermission() {
        _ = CGRequestScreenCaptureAccess()
        Permissions.shared.refresh()
        refreshPermissionsAndConflicts()
    }

    func openScreenRecordingSettings() {
        Permissions.shared.openScreenRecordingSettings()
    }

    // MARK: - System Icon Spacing (#5287)

    func applySystemSpacing(
        spacing: Int?,
        selectionPadding: Int?,
        refreshSystemIcons: Bool = true,
        relaunchApps: Bool,
        completion: ((SystemMenuBarSpacingService.ApplyReport) -> Void)? = nil
    ) {
        let cleanSpacing = SystemMenuBarSpacingService.sanitized(spacing)
        let cleanPadding = SystemMenuBarSpacingService.sanitized(selectionPadding)

        let defaults = UserDefaults.standard
        defaults.set(cleanSpacing ?? -1, forKey: DefaultsKey.menuBarTraySystemSpacing)
        defaults.set(cleanPadding ?? -1, forKey: DefaultsKey.menuBarTraySystemSelectionPadding)

        let config = SystemMenuBarSpacingService.Configuration(
            spacing: cleanSpacing,
            selectionPadding: cleanPadding
        )
        let box = SpacingReportBox(completion)

        SystemMenuBarSpacingService.applyAndRefresh(
            config,
            refreshSystemIcons: refreshSystemIcons,
            relaunchAccessoryApps: relaunchApps
        ) { [weak self] report in
            self?.handleSpacingApplyReport(report, refreshSystemIcons: refreshSystemIcons)
            box.invoke(report)
        }
    }

    func applySystemSpacing(
        spacing: Int?,
        selectionPadding: Int?,
        refreshSystemIcons: Bool = true,
        relaunchApps: Bool,
        completion: @escaping (Bool, Int) -> Void
    ) {
        applySystemSpacing(
            spacing: spacing,
            selectionPadding: selectionPadding,
            refreshSystemIcons: refreshSystemIcons,
            relaunchApps: relaunchApps
        ) { report in
            completion(report.succeeded, report.relaunchedAppCount)
        }
    }

    func resetSystemSpacing(
        refreshSystemIcons: Bool = true,
        relaunchApps: Bool,
        completion: ((SystemMenuBarSpacingService.ApplyReport) -> Void)? = nil
    ) {
        let defaults = UserDefaults.standard
        defaults.set(-1, forKey: DefaultsKey.menuBarTraySystemSpacing)
        defaults.set(-1, forKey: DefaultsKey.menuBarTraySystemSelectionPadding)

        let config = SystemMenuBarSpacingService.Configuration(
            spacing: nil,
            selectionPadding: nil
        )
        let box = SpacingReportBox(completion)

        SystemMenuBarSpacingService.applyAndRefresh(
            config,
            refreshSystemIcons: refreshSystemIcons,
            relaunchAccessoryApps: relaunchApps
        ) { [weak self] report in
            self?.handleSpacingApplyReport(report, refreshSystemIcons: refreshSystemIcons)
            box.invoke(report)
        }
    }

    func resetSystemSpacing(
        refreshSystemIcons: Bool = true,
        relaunchApps: Bool,
        completion: @escaping (Bool, Int) -> Void
    ) {
        resetSystemSpacing(
            refreshSystemIcons: refreshSystemIcons,
            relaunchApps: relaunchApps
        ) { report in
            completion(report.succeeded, report.relaunchedAppCount)
        }
    }

    private func handleSpacingApplyReport(
        _ report: SystemMenuBarSpacingService.ApplyReport,
        refreshSystemIcons: Bool
    ) {
        systemSpacingConfig = report.verifiedConfig
        guard report.succeeded && refreshSystemIcons else { return }

        pendingSpacingCatalogRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingSpacingCatalogRefresh = nil
            self.refreshCatalog()
        }
        pendingSpacingCatalogRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    // MARK: - Automation Hook (Wave C)

    func applyAutomationState(forceExpanded: Bool?, forceIceBar: Bool?) {
        if let forceIceBar {
            if forceIceBar {
                if items.isEmpty {
                    refreshCatalog()
                }
                let hiddenItems = items.filter { $0.section == .hidden }
                presentIceBar(with: hiddenItems, anchorRect: backend?.toggleButtonFrame)
            } else {
                MenuBarIceBarPanel.shared.hide()
                isHidden = backend?.isHidden ?? true
            }
        }

        if let forceExpanded {
            if forceExpanded {
                MenuBarIceBarPanel.shared.hide()
                backend?.setHidden(false, animated: false)
                isHidden = false
            } else {
                MenuBarIceBarPanel.shared.hide()
                backend?.setHidden(true, animated: false)
                isHidden = true
            }
        }
    }

    // MARK: - Private Helpers

    private func selectedFallbackEngine() -> MenuBarTrayEffectiveEngine {
        MenuBarTrayGeometry.isMacOS27OrLater() ? .dividersBounded27 : .dividersLegacy
    }

    private func ensureBackend(useOrganizer: Bool) {
        if useOrganizer {
            if backend is MenuBarTrayOrganizerBackend {
                return
            }
            backend?.stop()
            let organizer = MenuBarTrayOrganizerBackend()
            organizer.start()
            backend = organizer
        } else {
            if backend is MenuBarTrayDividerBackend {
                return
            }
            backend?.stop()
            let divider = MenuBarTrayDividerBackend()
            divider.start()
            backend = divider
        }
    }

    private func wireBackendCallbacks(_ activeBackend: MenuBarTrayBackend) {
        activeBackend.onToggleRequested = { [weak self] in
            self?.toggle(animated: true)
        }
        activeBackend.onSecondaryClick = { [weak self] in
            self?.openTraySettings()
        }
        activeBackend.onHoverToggleRequested = { [weak self] in
            guard !MenuBarTrayAutomationService.shared.lastDecision.suppressTriggers else { return }
            self?.handleHoverEntered()
        }
        activeBackend.onScrollToggleRequested = { [weak self] delta in
            guard !MenuBarTrayAutomationService.shared.lastDecision.suppressTriggers else { return }
            self?.handleScrollGesture(delta: delta)
        }
        if let organizer = activeBackend as? MenuBarTrayOrganizerBackend {
            organizer.onLayoutSynced = { [weak self] in
                self?.refreshCatalog()
            }
        }
    }

    private func presentIceBar(with hiddenItems: [MenuBarTrayItem], anchorRect: CGRect?) {
        let defaults = UserDefaults.standard
        let locationRaw = defaults.string(forKey: DefaultsKey.menuBarTrayIceBarLocation)
            ?? MenuBarIceBarLocation.dynamic.rawValue
        let location = MenuBarIceBarLocation(rawValue: locationRaw) ?? .dynamic
        let liveCapture = defaults.bool(forKey: DefaultsKey.menuBarTrayIceBarLiveCapture)
        let monochrome = defaults.bool(forKey: DefaultsKey.menuBarTrayIceBarMonochrome)

        MenuBarIceBarPanel.shared.onDidClose = { [weak self] in
            guard let self else { return }
            self.cancelAutoRehideTimer()
            self.isHidden = self.backend?.isHidden ?? true
        }

        MenuBarIceBarPanel.shared.show(
            items: hiddenItems,
            anchorRect: anchorRect,
            location: location,
            liveCapture: liveCapture,
            monochrome: monochrome,
            onActivate: { [weak self] item in
                self?.activateItem(item)
            },
            onMoveSection: { [weak self] item, targetSection in
                self?.moveItem(item, to: targetSection)
            },
            onOpenSettings: { [weak self] in
                self?.openTraySettings()
            }
        )

        isHidden = false
        scheduleAutoRehideIfEnabled()
    }

    private func openTraySettings() {
        if let hook = onOpenSettingsRequested {
            hook()
            return
        }
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    private func performHapticIfEnabled() {
        guard UserDefaults.standard.bool(forKey: DefaultsKey.menuBarTrayHaptics) else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    private func handleHoverEntered() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: DefaultsKey.menuBarTrayShowOnHover), isHidden else { return }

        cancelPendingHover()
        let rawDelay = defaults.object(forKey: DefaultsKey.menuBarTrayHoverDelay) as? Double ?? 0.35
        let delay = min(max(0.0, rawDelay), 2.0)

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isRunning, self.isHidden else { return }
            self.pendingHoverWork = nil
            self.showHiddenItems()
        }
        pendingHoverWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelPendingHover() {
        pendingHoverWork?.cancel()
        pendingHoverWork = nil
    }

    private func handleScrollGesture(delta: CGFloat) {
        guard UserDefaults.standard.bool(forKey: DefaultsKey.menuBarTrayShowOnScroll),
              abs(delta) > 0.1 else {
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastScrollToggleTime >= Self.scrollToggleCooldown else { return }
        lastScrollToggleTime = now
        toggle(animated: true)
    }

    private func scheduleAutoRehideIfEnabled() {
        cancelAutoRehideTimer()
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: DefaultsKey.menuBarTrayAutoRehide) else { return }

        let rawDelay = defaults.object(forKey: DefaultsKey.menuBarTrayAutoRehideDelay) as? Double ?? 5.0
        let delay = min(max(1.0, rawDelay), 60.0)

        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            self?.hideItems()
        }
        RunLoop.main.add(timer, forMode: .common)
        autoRehideTimer = timer
    }

    private func cancelAutoRehideTimer() {
        autoRehideTimer?.invalidate()
        autoRehideTimer = nil
    }

    private func installObserversAndMonitors() {
        let wnc = NSWorkspace.shared.notificationCenter

        if wakeObserver == nil {
            wakeObserver = wnc.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                self.backend?.resetAfterWake()
                self.refreshPermissionsAndConflicts()
                self.refreshCatalog()
            }
        }

        if appSwitchObserver == nil {
            appSwitchObserver = wnc.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let self, self.isRunning, !self.isHidden else { return }
                guard UserDefaults.standard.bool(forKey: DefaultsKey.menuBarTrayRehideOnAppSwitch) else {
                    return
                }
                if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                   app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
                    return
                }
                self.hideItems()
            }
        }

        if appBecomeActiveObserver == nil {
            appBecomeActiveObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                let previousAX = self.accessibilityGranted
                self.refreshPermissionsAndConflicts()
                if previousAX != self.accessibilityGranted && self.isRunning {
                    self.syncConfiguration()
                }
            }
        }

        syncGlobalMouseMonitor()
    }

    private func syncGlobalMouseMonitor() {
        let defaults = UserDefaults.standard
        let needsMonitor = defaults.bool(forKey: DefaultsKey.menuBarTrayShowOnClick)
            || defaults.bool(forKey: DefaultsKey.menuBarTrayShowOnDoubleClick)
            || defaults.bool(forKey: DefaultsKey.menuBarTrayRehideOnClickOutside)

        if needsMonitor && globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown]
            ) { [weak self] event in
                DispatchQueue.main.async {
                    self?.handleGlobalLeftMouseDown(clickCount: event.clickCount)
                }
            }
        } else if !needsMonitor, let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
    }

    private func handleGlobalLeftMouseDown(clickCount: Int) {
        guard isRunning else { return }
        let defaults = UserDefaults.standard
        let location = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(location) }) ?? NSScreen.main

        let inMenuBarStrip: Bool
        if let screen {
            let menuBarBottom = screen.visibleFrame.maxY
            inMenuBarStrip = location.y >= menuBarBottom && location.y <= screen.frame.maxY
        } else {
            inMenuBarStrip = false
        }

        if !inMenuBarStrip {
            if !isHidden && defaults.bool(forKey: DefaultsKey.menuBarTrayRehideOnClickOutside) {
                hideItems()
            }
            return
        }

        // Ignore clicks on our own toggle button or the top-right Clock zone.
        if let toggleRect = backend?.toggleButtonFrame, toggleRect.insetBy(dx: -4, dy: -4).contains(location) {
            return
        }
        if let screen, MenuBarClockMonitor.isPointInClockZone(location, screenFrame: screen.frame) {
            return
        }

        if clickCount >= 2 && defaults.bool(forKey: DefaultsKey.menuBarTrayShowOnDoubleClick) {
            toggle(animated: true)
        } else if clickCount == 1 && defaults.bool(forKey: DefaultsKey.menuBarTrayShowOnClick) {
            toggle(animated: true)
        }
    }

    private func removeObserversAndMonitors() {
        let wnc = NSWorkspace.shared.notificationCenter
        if let observer = wakeObserver {
            wnc.removeObserver(observer)
            wakeObserver = nil
        }
        if let observer = appSwitchObserver {
            wnc.removeObserver(observer)
            appSwitchObserver = nil
        }
        if let observer = appBecomeActiveObserver {
            NotificationCenter.default.removeObserver(observer)
            appBecomeActiveObserver = nil
        }
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
    }

    private static func sortItems(
        _ rawItems: [MenuBarTrayItem],
        using order: [MenuBarTraySection: [String]],
        preferSavedOrderIn forcedSection: MenuBarTraySection? = nil
    ) -> [MenuBarTrayItem] {
        var result: [MenuBarTrayItem] = []
        result.reserveCapacity(rawItems.count)

        for section in MenuBarTraySection.allCases {
            let sectionItems = rawItems.filter { $0.section == section }
            let savedIDs = order[section] ?? []
            var rankByID: [String: Int] = [:]
            rankByID.reserveCapacity(savedIDs.count)
            for (idx, id) in savedIDs.enumerated() {
                rankByID[id] = idx
            }

            let useSavedRank = (section != .alwaysShown) || (forcedSection == section)

            let sorted = sectionItems.sorted { lhs, rhs in
                // Pinned macOS items (Control Center, Clock) always stay at the far right
                // matching the real macOS menu bar left-to-right order.
                if lhs.isPinnedByMacOS != rhs.isPinnedByMacOS {
                    return !lhs.isPinnedByMacOS
                }
                if lhs.isPinnedByMacOS && rhs.isPinnedByMacOS {
                    if abs(lhs.frame.minX - rhs.frame.minX) > 0.5 {
                        return lhs.frame.minX < rhs.frame.minX
                    }
                    // Control Center sits left of Clock on macOS.
                    if lhs.systemKind == .controlCenter && rhs.systemKind == .clock { return true }
                    if lhs.systemKind == .clock && rhs.systemKind == .controlCenter { return false }
                }

                if useSavedRank {
                    let leftRank = rankByID[lhs.id] ?? Int.max
                    let rightRank = rankByID[rhs.id] ?? Int.max
                    if leftRank != rightRank {
                        return leftRank < rightRank
                    }
                }

                // Live horizontal screen position keeps the one-line strip synced 1:1 with macOS.
                let lhsHasFrame = !lhs.frame.isEmpty
                let rhsHasFrame = !rhs.frame.isEmpty
                if lhsHasFrame && rhsHasFrame && abs(lhs.frame.minX - rhs.frame.minX) > 0.5 {
                    return lhs.frame.minX < rhs.frame.minX
                }
                if lhsHasFrame != rhsHasFrame {
                    return lhsHasFrame
                }

                let leftRank = rankByID[lhs.id] ?? Int.max
                let rightRank = rankByID[rhs.id] ?? Int.max
                if leftRank != rightRank {
                    return leftRank < rightRank
                }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
            result.append(contentsOf: sorted)
        }

        return result
    }
}

private final class SpacingReportBox: @unchecked Sendable {
    private let callback: ((SystemMenuBarSpacingService.ApplyReport) -> Void)?

    init(_ callback: ((SystemMenuBarSpacingService.ApplyReport) -> Void)?) {
        self.callback = callback
    }

    func invoke(_ report: SystemMenuBarSpacingService.ApplyReport) {
        DispatchQueue.main.async {
            self.callback?(report)
        }
    }
}
