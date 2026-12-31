// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

// MARK: - Shared Toggle Status Item

/// Shared single-owner wrapper around the primary Menu Bar Tray toggle `NSStatusItem`.
/// Switching between Divider and Organizer backends transfers ownership cleanly so
/// duplicate toggle items never appear in the menu bar.
final class MenuBarTrayToggleItem: NSObject {
    static let shared = MenuBarTrayToggleItem()

    private static let autosaveName = "VorssaintMenuBarTrayToggle"
    private static let maxCustomImageBytes = 4 * 1024 * 1024
    private static let targetIconDimension: CGFloat = 18

    private var ownerToken: UUID?
    private var statusItem: NSStatusItem?
    private var interactionView: ToggleInteractionView?

    private var isHiddenState: Bool = false
    private var style: MenuBarTrayToggleStyle = .chevron
    private var customSymbol: String = ""
    private var customImagePath: String = ""

    var onToggleRequested: (() -> Void)?
    var onSecondaryClick: (() -> Void)?
    var onHoverToggleRequested: (() -> Void)?
    var onScrollToggleRequested: ((CGFloat) -> Void)?

    var buttonFrame: CGRect? {
        guard let button = statusItem?.button,
              let window = button.window else {
            return nil
        }
        let rectInWindow = button.convert(button.bounds, to: nil)
        return window.convertToScreen(rectInWindow)
    }

    var isButtonVisibleOnScreen: Bool {
        guard let button = statusItem?.button,
              let window = button.window else {
            return false
        }
        return window.isVisible && !window.frame.isEmpty
    }

    private override init() {
        super.init()
    }

    func acquire(owner: UUID) {
        ownerToken = owner
        ensureStatusItemInstalled()
        refreshIcon()
    }

    func release(owner: UUID) {
        guard ownerToken == owner else { return }
        ownerToken = nil
        onToggleRequested = nil
        onSecondaryClick = nil
        onHoverToggleRequested = nil
        onScrollToggleRequested = nil
        removeStatusItem()
    }

    func updateHiddenState(_ hidden: Bool, owner: UUID) {
        guard ownerToken == owner else { return }
        isHiddenState = hidden
        refreshIcon()
    }

    func updateStyle(
        _ style: MenuBarTrayToggleStyle,
        customSymbol: String,
        customImagePath: String,
        owner: UUID
    ) {
        guard ownerToken == owner else { return }
        self.style = style
        self.customSymbol = customSymbol
        self.customImagePath = customImagePath
        refreshIcon()
    }

    private func ensureStatusItemInstalled() {
        if statusItem != nil {
            return
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = Self.autosaveName
        item.isVisible = true

        if let button = item.button {
            button.toolTip = "Noctier Menu Bar Tray"
            button.setAccessibilityLabel("Noctier Menu Bar Tray")
            button.imagePosition = .imageOnly

            let overlay = ToggleInteractionView(frame: button.bounds)
            overlay.autoresizingMask = [.width, .height]
            overlay.onLeftClick = { [weak self] in
                self?.onToggleRequested?()
            }
            overlay.onSecondaryClick = { [weak self] in
                self?.onSecondaryClick?()
            }
            overlay.onHover = { [weak self] in
                self?.onHoverToggleRequested?()
            }
            overlay.onScroll = { [weak self] delta in
                self?.onScrollToggleRequested?(delta)
            }
            button.addSubview(overlay)
            interactionView = overlay
        }

        statusItem = item
    }

    private func removeStatusItem() {
        interactionView?.removeFromSuperview()
        interactionView = nil
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func refreshIcon() {
        guard let button = statusItem?.button else { return }
        let image = resolveIconImage()
        image.isTemplate = true
        button.image = image
        button.title = ""
    }

    private func resolveIconImage() -> NSImage {
        let chevronName = isHiddenState ? "chevron.left" : "chevron.right"

        switch style {
        case .chevron:
            return symbolImage(chevronName) ?? fallbackImage()
        case .dots:
            return symbolImage("ellipsis") ?? symbolImage(chevronName) ?? fallbackImage()
        case .lines:
            return symbolImage("line.3.horizontal") ?? symbolImage(chevronName) ?? fallbackImage()
        case .grid:
            return symbolImage("square.grid.2x2") ?? symbolImage(chevronName) ?? fallbackImage()
        case .tray:
            return symbolImage("menubar.rectangle")
                ?? symbolImage("tray")
                ?? symbolImage(chevronName)
                ?? fallbackImage()
        case .customSymbol:
            let trimmed = customSymbol.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, let custom = symbolImage(trimmed) {
                return custom
            }
            return symbolImage(chevronName) ?? fallbackImage()
        case .customImage:
            if let sanitized = Self.loadSanitizedTemplateImage(atPath: customImagePath) {
                return sanitized
            }
            return symbolImage(chevronName) ?? fallbackImage()
        }
    }

    private func symbolImage(_ name: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Menu Bar Tray")
        return image?.withSymbolConfiguration(config) ?? image
    }

    private func fallbackImage() -> NSImage {
        let size = NSSize(width: 14, height: 14)
        let img = NSImage(size: size, flipped: false) { rect in
            NSColor.labelColor.setFill()
            let dot = NSRect(x: rect.midX - 2, y: rect.midY - 2, width: 4, height: 4)
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    /// Loads a user-selected disk image safely, enforcing regular-file and size bounds
    /// and downscaling to standard menu bar template dimensions.
    static func loadSanitizedTemplateImage(atPath rawPath: String) -> NSImage? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let expanded = (trimmed as NSString).expandingTildeInPath
        let resolvedURL = URL(fileURLWithPath: expanded).resolvingSymlinksInPath()
        let fm = FileManager.default

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: resolvedURL.path, isDirectory: &isDir), !isDir.boolValue else {
            return nil
        }

        guard let attrs = try? fm.attributesOfItem(atPath: resolvedURL.path),
              let fileSize = (attrs[.size] as? NSNumber)?.intValue,
              fileSize > 0,
              fileSize <= maxCustomImageBytes else {
            return nil
        }

        guard let source = NSImage(contentsOf: resolvedURL),
              source.size.width > 0,
              source.size.height > 0 else {
            return nil
        }

        let maxDim = max(source.size.width, source.size.height)
        let scale = min(1.0, targetIconDimension / maxDim)
        let fittedSize = NSSize(
            width: max(1, round(source.size.width * scale)),
            height: max(1, round(source.size.height * scale))
        )

        let canvas = NSImage(size: fittedSize, flipped: false) { rect in
            source.draw(
                in: rect,
                from: NSRect(origin: .zero, size: source.size),
                operation: .sourceOver,
                fraction: 1.0
            )
            return true
        }
        canvas.isTemplate = true
        return canvas
    }
}

/// Transparent overlay view installed inside the toggle `NSStatusBarButton` to capture
/// left click, secondary click, hover enter, and scroll wheel gestures cleanly.
private final class ToggleInteractionView: NSView {
    var onLeftClick: (() -> Void)?
    var onSecondaryClick: (() -> Void)?
    var onHover: (() -> Void)?
    var onScroll: ((CGFloat) -> Void)?

    private var trackingArea: NSTrackingArea?
    private var lastHoverFireTime: CFAbsoluteTime = 0
    private let hoverDebounceSeconds: CFTimeInterval = 0.25

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            onSecondaryClick?()
            return
        }
        onLeftClick?()
    }

    override func rightMouseDown(with event: NSEvent) {
        onSecondaryClick?()
    }

    override func otherMouseDown(with event: NSEvent) {
        onSecondaryClick?()
    }

    override func mouseEntered(with event: NSEvent) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastHoverFireTime >= hoverDebounceSeconds else { return }
        lastHoverFireTime = now
        onHover?()
    }

    override func scrollWheel(with event: NSEvent) {
        let delta = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.scrollingDeltaX
        guard abs(delta) > 0.01 else { return }
        onScroll?(delta)
    }
}

// MARK: - Safe CGWindowList Menu Bar Scanner

/// Zero-permission WindowServer scanner for layer-25 status bar items.
enum MenuBarTrayWindowScanner {
    static let maxScannedWindows = 96
    /// Optional provider supplying Vorssaint's own visible Monitor status items
    /// (excluding the Tray toggle and spacers) so users can see and rearrange them.
    static var ownItemCandidateProvider: (() -> [MenuBarTrayItemCatalog.Candidate])?

    /// Scans raw layer-25 menu bar status windows via `CGWindowListCopyWindowInfo`
    /// without requiring Accessibility or Screen Recording permissions.
    static func rawCandidatesViaCGWindowList() -> [MenuBarTrayItemCatalog.Candidate] {
        guard let rawList = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
                as? [[String: Any]] else {
            return []
        }

        let statusLayer = Int(CGWindowLevelForKey(.statusWindow))
        let ownPID = ProcessInfo.processInfo.processIdentifier

        var candidates: [MenuBarTrayItemCatalog.Candidate] = []
        candidates.reserveCapacity(min(rawList.count, maxScannedWindows))

        for entry in rawList {
            if candidates.count >= maxScannedWindows {
                break
            }
            guard let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  layer == statusLayer else {
                continue
            }
            guard let pid = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  pid > 0,
                  pid != ownPID else {
                continue
            }
            guard let windowID = MenuBarTrayGeometry.safeWindowID(entry[kCGWindowNumber as String]) else {
                continue
            }
            guard let frame = windowBounds(from: entry),
                  frame.width > 0,
                  frame.height > 0,
                  frame.height <= 64 else {
                continue
            }

            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            guard alpha > 0 else { continue }

            let runningApp = NSRunningApplication(processIdentifier: pid)
            let bundleID = runningApp?.bundleIdentifier
            let rawOwner = (entry[kCGWindowOwnerName as String] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let localizedName = runningApp?.localizedName?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let ownerName: String
            if let localizedName, !localizedName.isEmpty {
                ownerName = localizedName
            } else if let rawOwner, !rawOwner.isEmpty {
                ownerName = rawOwner
            } else {
                ownerName = "Unknown"
            }

            let rawTitle = (entry[kCGWindowName as String] as? String) ?? ""
            let systemKind = MenuBarTraySystemItemKind.match(
                ownerName: ownerName,
                title: rawTitle,
                bundleIdentifier: bundleID,
                axIdentifier: nil
            )

            candidates.append(
                MenuBarTrayItemCatalog.Candidate(
                    source: .cgWindow,
                    bundleIdentifier: bundleID,
                    ownerName: ownerName,
                    title: rawTitle,
                    axIdentifier: nil,
                    pid: pid,
                    windowID: windowID,
                    frame: frame,
                    systemKind: systemKind
                )
            )
        }

        if let ownCandidates = ownItemCandidateProvider?(), !ownCandidates.isEmpty {
            candidates.append(contentsOf: ownCandidates)
        }

        return candidates
    }

    /// Discovers currently visible menu bar status items using `CGWindowListCopyWindowInfo`
    /// without requiring Accessibility or Screen Recording permissions.
    static func discoverMenuBarWindowsViaCGWindowList(
        savedSections: [String: MenuBarTraySection],
        dividerX: CGFloat? = nil
    ) -> [MenuBarTrayItem] {
        MenuBarTrayItemCatalog.buildCatalog(
            candidates: rawCandidatesViaCGWindowList(),
            savedSections: savedSections,
            dividerX: dividerX
        )
    }

    static func windowBounds(from entry: [String: Any]) -> CGRect? {
        guard let raw = entry[kCGWindowBounds as String] as? [String: Any],
              let x = (raw["X"] as? NSNumber)?.doubleValue,
              let y = (raw["Y"] as? NSNumber)?.doubleValue,
              let width = (raw["Width"] as? NSNumber)?.doubleValue,
              let height = (raw["Height"] as? NSNumber)?.doubleValue else {
            return nil
        }
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

// MARK: - Zero-Permission Divider Backend

/// Zero-permission `MenuBarTrayBackend` using classic 10,000 pt dividers on macOS 14-26
/// and bounded chained spacers (< floor(width/2) - 48, max 6) with clamped-width recovery
/// and overflow guard on macOS 27+.
final class MenuBarTrayDividerBackend: MenuBarTrayBackend {
    private static let hiddenDividerAutosave = "VorssaintMenuBarTrayHiddenDivider"
    private static let alwaysHiddenDividerAutosave = "VorssaintMenuBarTrayAlwaysHiddenDivider"
    private static let boundedSpacerAutosavePrefix = "VorssaintMenuBarTrayDividerSpacer"

    private let ownerToken = UUID()
    private let toggleItem = MenuBarTrayToggleItem.shared
    private let ownsToggleItem: Bool
    private let useBounded27Spacers: Bool

    var onOverflowUnhidden: (() -> Void)?

    private var isStarted: Bool = false
    private(set) var isHidden: Bool = false
    private var alwaysHiddenEnabled: Bool = false

    // Legacy macOS 14-26 divider items.
    private var legacyHiddenDivider: NSStatusItem?
    private var legacyAlwaysHiddenDivider: NSStatusItem?

    // macOS 27+ chained bounded spacer items.
    private var boundedSpacers: [NSStatusItem] = []
    private var lastAppliedPlan: MenuBarTrayGeometry.SpacerPlan?
    private var overflowRetryCount: Int = 0
    private let maxOverflowRetries: Int = 3

    // Notification observers for roomWatch and display/Space changes.
    private var screenObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?

    var effectiveEngine: MenuBarTrayEffectiveEngine {
        useBounded27Spacers ? .dividersBounded27 : .dividersLegacy
    }

    var supportsThreeTierLayout: Bool {
        !useBounded27Spacers
    }

    var supportsItemCatalog: Bool {
        false
    }

    var onToggleRequested: (() -> Void)? {
        didSet {
            if isStarted { toggleItem.onToggleRequested = onToggleRequested }
        }
    }

    var onSecondaryClick: (() -> Void)? {
        didSet {
            if isStarted { toggleItem.onSecondaryClick = onSecondaryClick }
        }
    }

    var onHoverToggleRequested: (() -> Void)? {
        didSet {
            if isStarted { toggleItem.onHoverToggleRequested = onHoverToggleRequested }
        }
    }

    var onScrollToggleRequested: ((CGFloat) -> Void)? {
        didSet {
            if isStarted { toggleItem.onScrollToggleRequested = onScrollToggleRequested }
        }
    }

    var toggleButtonFrame: CGRect? {
        toggleItem.buttonFrame
    }

    init(ownsToggleItem: Bool = true, forceBounded27Mode: Bool? = nil) {
        self.ownsToggleItem = ownsToggleItem
        self.useBounded27Spacers = forceBounded27Mode ?? MenuBarTrayGeometry.isMacOS27OrLater()
    }

    deinit {
        stop()
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        overflowRetryCount = 0

        if ownsToggleItem {
            toggleItem.acquire(owner: ownerToken)
            toggleItem.onToggleRequested = onToggleRequested
            toggleItem.onSecondaryClick = onSecondaryClick
            toggleItem.onHoverToggleRequested = onHoverToggleRequested
            toggleItem.onScrollToggleRequested = onScrollToggleRequested
            toggleItem.updateHiddenState(isHidden, owner: ownerToken)
        }

        if useBounded27Spacers {
            installRoomWatchObservers()
        } else {
            installLegacyDividers()
        }

        applyLayout(animated: false)
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false

        removeRoomWatchObservers()
        removeLegacyDividers()
        removeBoundedSpacers()
        if ownsToggleItem {
            toggleItem.release(owner: ownerToken)
        }
    }

    func setHidden(_ hidden: Bool, animated: Bool) {
        isHidden = hidden
        overflowRetryCount = 0
        guard isStarted else { return }
        if ownsToggleItem {
            toggleItem.updateHiddenState(hidden, owner: ownerToken)
        }
        applyLayout(animated: animated)
    }

    func toggle(animated: Bool) {
        setHidden(!isHidden, animated: animated)
    }

    func setAlwaysHiddenEnabled(_ enabled: Bool) {
        alwaysHiddenEnabled = enabled
        guard isStarted, !useBounded27Spacers else { return }
        if enabled {
            ensureLegacyAlwaysHiddenDivider()
        } else if let item = legacyAlwaysHiddenDivider {
            NSStatusBar.system.removeStatusItem(item)
            legacyAlwaysHiddenDivider = nil
        }
        applyLayout(animated: false)
    }

    func updateToggleStyle(
        _ style: MenuBarTrayToggleStyle,
        customSymbol: String,
        customImagePath: String
    ) {
        toggleItem.updateStyle(
            style,
            customSymbol: customSymbol,
            customImagePath: customImagePath,
            owner: ownerToken
        )
    }

    func discoverItems(savedSections: [String: MenuBarTraySection]) -> [MenuBarTrayItem] {
        MenuBarTrayWindowScanner.discoverMenuBarWindowsViaCGWindowList(
            savedSections: savedSections,
            dividerX: currentDividerScreenX()
        )
    }

    func applySectionAssignments(
        _ assignments: [String: MenuBarTraySection],
        order: [MenuBarTraySection: [String]]
    ) -> Bool {
        // Zero-permission divider mode cannot hide arbitrary bundle IDs programmatically.
        return false
    }

    func activateItem(_ item: MenuBarTrayItem) -> Bool {
        // Zero-permission divider mode does not synthesize Accessibility presses.
        return false
    }

    func resetAfterWake() {
        guard isStarted else { return }
        overflowRetryCount = 0
        lastAppliedPlan = nil
        applyLayout(animated: false)
    }

    // MARK: - Legacy 14-26 Dividers

    private func installLegacyDividers() {
        if legacyHiddenDivider == nil {
            let divider = NSStatusBar.system.statusItem(withLength: 16)
            divider.autosaveName = Self.hiddenDividerAutosave
            divider.isVisible = true
            configureVisibleDividerButton(divider.button, symbol: "|")
            legacyHiddenDivider = divider
        }

        if alwaysHiddenEnabled {
            ensureLegacyAlwaysHiddenDivider()
        }
    }

    private func ensureLegacyAlwaysHiddenDivider() {
        guard legacyAlwaysHiddenDivider == nil else { return }
        let divider = NSStatusBar.system.statusItem(withLength: 18)
        divider.autosaveName = Self.alwaysHiddenDividerAutosave
        divider.isVisible = true
        configureVisibleDividerButton(divider.button, symbol: "‖")
        legacyAlwaysHiddenDivider = divider
    }

    private func removeLegacyDividers() {
        if let hidden = legacyHiddenDivider {
            NSStatusBar.system.removeStatusItem(hidden)
            legacyHiddenDivider = nil
        }
        if let alwaysHidden = legacyAlwaysHiddenDivider {
            NSStatusBar.system.removeStatusItem(alwaysHidden)
            legacyAlwaysHiddenDivider = nil
        }
    }

    private func configureVisibleDividerButton(_ button: NSStatusBarButton?, symbol: String) {
        guard let button else { return }
        button.image = nil
        button.title = symbol
        button.alphaValue = 0.45
        button.isEnabled = false
    }

    private func clearDividerButton(_ button: NSStatusBarButton?) {
        guard let button else { return }
        button.image = nil
        button.title = ""
        button.alphaValue = 0.0
        button.isEnabled = false
    }

    // MARK: - macOS 27+ Bounded Chained Spacers

    private func removeBoundedSpacers() {
        for item in boundedSpacers {
            NSStatusBar.system.removeStatusItem(item)
        }
        boundedSpacers.removeAll()
        lastAppliedPlan = nil
    }

    private func applyLayout(animated: Bool) {
        if useBounded27Spacers {
            applyBounded27Layout()
        } else {
            applyLegacyLayout()
        }
        _ = animated
    }

    private func applyLegacyLayout() {
        if let hidden = legacyHiddenDivider {
            if isHidden {
                clearDividerButton(hidden.button)
                hidden.length = MenuBarTrayGeometry.legacyHiddenDividerWidth
            } else {
                hidden.length = 16
                configureVisibleDividerButton(hidden.button, symbol: "|")
            }
        }

        if let alwaysHidden = legacyAlwaysHiddenDivider {
            if isHidden {
                clearDividerButton(alwaysHidden.button)
                alwaysHidden.length = MenuBarTrayGeometry.legacyHiddenDividerWidth
            } else {
                alwaysHidden.length = 18
                configureVisibleDividerButton(alwaysHidden.button, symbol: "‖")
            }
        }
    }

    private func applyBounded27Layout() {
        guard isHidden else {
            // Keep slot 0 permanently alive at 1 pt so macOS preserves the divider's
            // exact horizontal slot between hidden and always-shown icons across toggles.
            reconcileBoundedSpacerCount(to: 1, perSpacerWidth: 1)
            return
        }

        let screen = activeMenuBarScreen()
        let screenWidth = screen?.frame.width ?? 1440
        let notchWidth = screen.map { MenuBarTrayGeometry.notchWidth(for: $0) } ?? 0
        let dividerX = currentDividerLocalX(on: screen)

        let plan = MenuBarTrayGeometry.boundedSpacerPlan(
            screenWidth: screenWidth,
            notchWidth: notchWidth,
            dividerX: dividerX,
            maxSpacers: MenuBarTrayGeometry.defaultMaxSpacers
        )
        lastAppliedPlan = plan

        reconcileBoundedSpacerCount(to: plan.count, perSpacerWidth: plan.perSpacerWidth)

        // Verify on the next runloop turn that macOS 27 neither clamped a spacer
        // nor evicted the toggle item into system overflow.
        DispatchQueue.main.async { [weak self] in
            self?.verifyBoundedSpacersAfterLayout()
        }
    }

    private func reconcileBoundedSpacerCount(to count: Int, perSpacerWidth: CGFloat) {
        while boundedSpacers.count > count {
            if let extra = boundedSpacers.popLast() {
                NSStatusBar.system.removeStatusItem(extra)
            }
        }

        while boundedSpacers.count < count {
            let index = boundedSpacers.count
            let item = NSStatusBar.system.statusItem(withLength: perSpacerWidth)
            item.autosaveName = "\(Self.boundedSpacerAutosavePrefix)\(index)"
            item.isVisible = true
            clearDividerButton(item.button)
            boundedSpacers.append(item)
        }

        for item in boundedSpacers {
            clearDividerButton(item.button)
            item.length = perSpacerWidth
            item.isVisible = true
        }
    }

    /// Inspects actual rendered spacer widths and toggle visibility on macOS 27+.
    /// Shrinks clamped spacers (`shortenClampedDivider`) and rolls back if the toggle
    /// button is pushed into system overflow (`undoHideIntoSystemOverflow`).
    private func verifyBoundedSpacersAfterLayout() {
        guard isStarted, useBounded27Spacers, isHidden else { return }

        let screen = activeMenuBarScreen()
        let screenFrame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let notchWidth = screen.map { MenuBarTrayGeometry.notchWidth(for: $0) } ?? 0
        let notchRightEdge = notchWidth > 0 ? screenFrame.minX + (screenFrame.width + notchWidth) / 2.0 : screenFrame.minX

        // Check whether macOS pushed our toggle button into system overflow.
        let toggleFrame = toggleItem.buttonFrame
        let toggleLost = !toggleItem.isButtonVisibleOnScreen
            || (toggleFrame != nil && toggleFrame!.maxX <= notchRightEdge)

        if toggleLost {
            undoHideIntoSystemOverflow()
            return
        }

        // Check whether any spacer was clamped narrower than requested by MenuBarAgent.
        var clampedObserved = false
        for spacer in boundedSpacers {
            guard let actualWidth = spacer.button?.window?.frame.width, actualWidth > 0 else {
                clampedObserved = true
                continue
            }
            if actualWidth + 2 < spacer.length {
                let shortened = MenuBarTrayGeometry.shortenClampedWidth(
                    currentWidth: spacer.length,
                    availableWidth: actualWidth,
                    margin: 16
                )
                spacer.length = max(MenuBarTrayGeometry.minimumSpacerWidth, shortened)
                clampedObserved = true
            }
        }

        if clampedObserved && overflowRetryCount < maxOverflowRetries {
            overflowRetryCount += 1
        }
    }

    /// Recovers gracefully if macOS 27 pushes the toggle button into system overflow by
    /// stepping down spacer count/width and finally unhiding if retries are exhausted.
    private func undoHideIntoSystemOverflow() {
        guard isStarted, useBounded27Spacers, isHidden else { return }

        if overflowRetryCount < maxOverflowRetries, boundedSpacers.count > 1 {
            overflowRetryCount += 1
            let reducedCount = max(1, boundedSpacers.count - 1)
            let currentWidth = boundedSpacers.first?.length ?? MenuBarTrayGeometry.minimumSpacerWidth
            let reducedWidth = max(
                MenuBarTrayGeometry.minimumSpacerWidth,
                MenuBarTrayGeometry.shortenClampedWidth(
                    currentWidth: currentWidth,
                    availableWidth: currentWidth,
                    margin: 32
                )
            )
            reconcileBoundedSpacerCount(to: reducedCount, perSpacerWidth: reducedWidth)
            DispatchQueue.main.async { [weak self] in
                self?.verifyBoundedSpacersAfterLayout()
            }
            return
        }

        // Last-resort safeguard: unhide so the toggle button stays accessible.
        removeBoundedSpacers()
        isHidden = false
        if ownsToggleItem {
            toggleItem.updateHiddenState(false, owner: ownerToken)
        }
        onOverflowUnhidden?()
    }

    // MARK: - RoomWatch Observers

    private func installRoomWatchObservers() {
        let nc = NotificationCenter.default
        screenObserver = nc.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleRoomEnvironmentChanged()
        }

        let wnc = NSWorkspace.shared.notificationCenter
        spaceObserver = wnc.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleRoomEnvironmentChanged()
        }
    }

    private func removeRoomWatchObservers() {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        if let observer = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            spaceObserver = nil
        }
    }

    private func handleRoomEnvironmentChanged() {
        guard isStarted, useBounded27Spacers, isHidden else { return }
        overflowRetryCount = 0
        applyBounded27Layout()
    }

    private func activeMenuBarScreen() -> NSScreen? {
        if let frame = toggleItem.buttonFrame {
            let center = NSPoint(x: frame.midX, y: frame.midY)
            if let matching = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                return matching
            }
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func currentDividerScreenX() -> CGFloat? {
        if let frame = legacyHiddenDivider?.button?.window?.frame {
            return frame.minX
        }
        return toggleItem.buttonFrame?.minX
    }

    private func currentDividerLocalX(on screen: NSScreen?) -> CGFloat? {
        guard let screen, let screenX = currentDividerScreenX() else { return nil }
        return screenX - screen.frame.minX
    }
}
