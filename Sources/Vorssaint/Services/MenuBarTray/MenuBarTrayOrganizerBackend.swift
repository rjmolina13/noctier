// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import ObjectiveC

// MARK: - Popup Tracking & Click-Through Deduplication

/// Tracks active popup/menu windows per PID around an `AXPress` action so that
/// `kAXErrorCannotComplete` (-25204) returned while a menu is already open is
/// recognized as success rather than triggering a duplicate synthetic click.
struct MenuBarPopupTracker: Sendable {
    enum PressOutcome: Equatable, Sendable {
        case succeeded
        case deduplicatedPopupVisible
        case failed
    }

    static let axErrorCannotComplete: Int32 = -25204
    static let syntheticClickEventTag: Int64 = 0x1CE_27_C1C

    let dedupWindow: TimeInterval
    private var prePressWindowIDsByPID: [pid_t: Set<CGWindowID>] = [:]
    private var activePopupWindowIDsByPID: [pid_t: Set<CGWindowID>] = [:]
    private var lastPressTimestampsByPID: [pid_t: TimeInterval] = [:]

    init(dedupWindow: TimeInterval = 0.75) {
        self.dedupWindow = dedupWindow
    }

    mutating func recordBeforePress(
        pid: pid_t,
        existingWindowIDs: Set<CGWindowID>,
        now: TimeInterval = CFAbsoluteTimeGetCurrent()
    ) {
        prePressWindowIDsByPID[pid] = existingWindowIDs
        lastPressTimestampsByPID[pid] = now
    }

    mutating func evaluatePressResult(
        pid: pid_t,
        axError: Int32,
        currentWindowIDs: Set<CGWindowID>,
        now: TimeInterval = CFAbsoluteTimeGetCurrent()
    ) -> PressOutcome {
        let before = prePressWindowIDsByPID[pid] ?? []
        let newlyVisible = currentWindowIDs.subtracting(before)
        if !newlyVisible.isEmpty {
            activePopupWindowIDsByPID[pid] = newlyVisible
            lastPressTimestampsByPID[pid] = now
        }

        if axError == 0 {
            return .succeeded
        }

        if axError == Self.axErrorCannotComplete {
            if !newlyVisible.isEmpty {
                return .deduplicatedPopupVisible
            }
            if shouldSuppressDuplicateClick(pid: pid, currentWindowIDs: currentWindowIDs, now: now) {
                return .deduplicatedPopupVisible
            }
        }

        return .failed
    }

    func shouldSuppressDuplicateClick(
        pid: pid_t,
        currentWindowIDs: Set<CGWindowID>,
        now: TimeInterval = CFAbsoluteTimeGetCurrent()
    ) -> Bool {
        guard let lastTime = lastPressTimestampsByPID[pid],
              now - lastTime <= dedupWindow else {
            return false
        }
        guard let trackedPopups = activePopupWindowIDsByPID[pid], !trackedPopups.isEmpty else {
            return false
        }
        return !trackedPopups.isDisjoint(with: currentWindowIDs)
    }

    mutating func reset() {
        prePressWindowIDsByPID.removeAll()
        activePopupWindowIDsByPID.removeAll()
        lastPressTimestampsByPID.removeAll()
    }
}

// MARK: - Clock / Notification Center Hover Monitor

/// Lightweight pointer monitor active only while a `MenuBarClientCore` assessment
/// assertion is held. Temporarily suspends the assertion when the user hovers the
/// top-right Clock / Notification Center zone so clicking Clock works normally,
/// then restores it after a 0.6 s settle delay once the pointer leaves.
final class MenuBarClockMonitor {
    static let clockZoneWidth: CGFloat = 140
    static let clockZoneHeight: CGFloat = 38
    static let restoreSettleDelay: TimeInterval = 0.6

    var onSuspendRequested: (() -> Void)?
    var onRestoreRequested: (() -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var isMonitoring: Bool = false
    private var isSuspendedForClock: Bool = false
    private var pendingRestoreWork: DispatchWorkItem?

    deinit {
        stop()
    }

    /// Pure geometry test for whether a Cocoa screen-space pointer location sits
    /// inside the top-right Clock / Notification Center hover zone.
    static func isPointInClockZone(_ point: CGPoint, screenFrame: CGRect) -> Bool {
        guard !screenFrame.isEmpty else { return false }
        let inHorizontalZone = point.x >= screenFrame.maxX - clockZoneWidth && point.x <= screenFrame.maxX
        let inVerticalZone = point.y >= screenFrame.maxY - clockZoneHeight && point.y <= screenFrame.maxY
        return inHorizontalZone && inVerticalZone
    }

    func start() {
        guard !isMonitoring else { return }
        isMonitoring = true

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            self?.evaluatePointerLocation(NSEvent.mouseLocation)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.evaluatePointerLocation(NSEvent.mouseLocation)
            return event
        }
    }

    func stop() {
        guard isMonitoring else { return }
        isMonitoring = false
        pendingRestoreWork?.cancel()
        pendingRestoreWork = nil
        isSuspendedForClock = false

        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
            globalMonitor = nil
        }
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }

    private func evaluatePointerLocation(_ point: CGPoint) {
        let inZone = NSScreen.screens.contains { screen in
            Self.isPointInClockZone(point, screenFrame: screen.frame)
        }

        if inZone {
            pendingRestoreWork?.cancel()
            pendingRestoreWork = nil
            if !isSuspendedForClock {
                isSuspendedForClock = true
                onSuspendRequested?()
            }
        } else if isSuspendedForClock && pendingRestoreWork == nil {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingRestoreWork = nil
                if self.isSuspendedForClock {
                    self.isSuspendedForClock = false
                    self.onRestoreRequested?()
                }
            }
            pendingRestoreWork = work
            DispatchQueue.main.asyncAfter(
                deadline: .now() + Self.restoreSettleDelay,
                execute: work
            )
        }
    }
}

// MARK: - Pure-Swift dlopen MenuBarClientCore Bridge

/// Dynamic pure-Swift bridge to macOS 27's private `MenuBarClientCore` framework.
/// Uses `dlopen` and `objc_msgSend` with runtime selector verification so it never
/// links private symbols at compile time and gracefully falls back if unavailable.
final class MenuBarClientCoreBridge {
    private static let frameworkPath =
        "/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore"
    private static let assertionOverlapSeconds: TimeInterval = 0.12
    private static let maxBackoffSeconds: TimeInterval = 30.0

    private var frameworkHandle: UnsafeMutableRawPointer?
    private var configClass: AnyClass?
    private var assertionClass: AnyClass?
    private var msgSendSymbol: UnsafeMutableRawPointer?

    private var activeAssertion: AnyObject?
    private var retiredAssertions: [UUID: AnyObject] = [:]
    private var currentAllowedSystemItems: [Int]?
    private var currentAllowedBundleIdentifiers: [String]?

    private var consecutiveFailures: Int = 0
    private var nextRetryDate: Date?

    private var menuBarAgentPID: pid_t?
    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?

    var onAgentRestarted: (() -> Void)?

    private(set) var isAvailable: Bool = false

    init() {
        loadFrameworkIfSupported()
    }

    deinit {
        stopWatchingMenuBarAgent()
        invalidateAll()
        if let handle = frameworkHandle {
            dlclose(handle)
            frameworkHandle = nil
        }
    }

    var hasActiveAssertion: Bool {
        activeAssertion != nil
    }

    func startWatchingMenuBarAgent() {
        guard launchObserver == nil else { return }
        menuBarAgentPID = findMenuBarAgentPID()

        let wnc = NSWorkspace.shared.notificationCenter
        launchObserver = wnc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleWorkspaceProcessEvent(notification)
        }
        terminateObserver = wnc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleWorkspaceProcessEvent(notification)
        }
    }

    func stopWatchingMenuBarAgent() {
        if let observer = launchObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            launchObserver = nil
        }
        if let observer = terminateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            terminateObserver = nil
        }
    }

    /// Applies an updated visibility allowlist using macOS 27's live-verified
    /// `MBAssessmentModeConfiguration` and `MBAssessmentModeAssertion` ABI.
    /// When replacing an existing assertion, activates the new assertion first and
    /// invalidates the previous one after 120 ms to eliminate menu bar flicker.
    @discardableResult
    func applyVisibility(
        allowedSystemItems: [Int],
        allowedBundleIdentifiers: [String]
    ) -> Bool {
        guard isAvailable else { return false }

        if let nextRetryDate, Date() < nextRetryDate {
            return false
        }

        guard let newAssertion = createAndActivateAssertion(
            allowedSystemItems: allowedSystemItems,
            allowedBundleIdentifiers: allowedBundleIdentifiers
        ) else {
            recordFailure()
            return false
        }

        consecutiveFailures = 0
        nextRetryDate = nil
        currentAllowedSystemItems = allowedSystemItems
        currentAllowedBundleIdentifiers = allowedBundleIdentifiers

        let previousAssertion = activeAssertion
        activeAssertion = newAssertion

        if let previousAssertion {
            let retirementID = UUID()
            retiredAssertions[retirementID] = previousAssertion
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.assertionOverlapSeconds) { [weak self] in
                guard let self, let old = self.retiredAssertions.removeValue(forKey: retirementID) else {
                    return
                }
                self.invalidateAssertion(old)
            }
        }

        return true
    }

    /// Convenience wrapper that computes the allowlist complement of `bundles` from
    /// currently running apps alongside all manageable Control Center items (`0...8`).
    @discardableResult
    func applyHiddenBundles(_ bundles: Set<String>) -> Bool {
        guard isAvailable else { return false }

        if bundles.isEmpty {
            invalidateAll(clearSaved: true)
            return true
        }

        let normalizedHidden = Set(bundles.map { $0.lowercased() })
        var allowedSet = Set<String>()
        for app in NSWorkspace.shared.runningApplications {
            guard let bundleID = app.bundleIdentifier, !bundleID.isEmpty else { continue }
            if !normalizedHidden.contains(bundleID.lowercased()) {
                allowedSet.insert(bundleID)
            }
        }
        if let ownBundle = Bundle.main.bundleIdentifier, !ownBundle.isEmpty {
            allowedSet.insert(ownBundle)
        }

        return applyVisibility(
            allowedSystemItems: Array(0...8),
            allowedBundleIdentifiers: Array(allowedSet).sorted()
        )
    }

    func invalidateAll(clearSaved: Bool = false) {
        if clearSaved {
            currentAllowedSystemItems = nil
            currentAllowedBundleIdentifiers = nil
        }
        if let active = activeAssertion {
            activeAssertion = nil
            invalidateAssertion(active)
        }
        if !retiredAssertions.isEmpty {
            let pending = Array(retiredAssertions.values)
            retiredAssertions.removeAll()
            for assertion in pending {
                invalidateAssertion(assertion)
            }
        }
    }

    /// Resets failure/backoff state after system wake and re-establishes the assertion
    /// if a visibility configuration was active.
    func resetAfterWake() {
        consecutiveFailures = 0
        nextRetryDate = nil
        menuBarAgentPID = findMenuBarAgentPID()
        let savedSystemItems = currentAllowedSystemItems
        let savedBundles = currentAllowedBundleIdentifiers
        invalidateAll()
        if let savedSystemItems, let savedBundles {
            _ = applyVisibility(
                allowedSystemItems: savedSystemItems,
                allowedBundleIdentifiers: savedBundles
            )
        }
    }

    // MARK: - Private Runtime Binding

    private func loadFrameworkIfSupported() {
        guard MenuBarTrayGeometry.isMacOS27OrLater() else {
            isAvailable = false
            return
        }

        guard let mainHandle = dlopen(nil, RTLD_LAZY),
              let sendSym = dlsym(mainHandle, "objc_msgSend") else {
            isAvailable = false
            return
        }
        msgSendSymbol = sendSym

        guard let handle = dlopen(Self.frameworkPath, RTLD_LAZY | RTLD_LOCAL) else {
            isAvailable = false
            return
        }
        frameworkHandle = handle

        guard let cfgCls = NSClassFromString("MBAssessmentModeConfiguration"),
              let assertCls = NSClassFromString("MBAssessmentModeAssertion") else {
            isAvailable = false
            return
        }

        configClass = cfgCls
        assertionClass = assertCls

        let hasConfigInit = class_getInstanceMethod(
            cfgCls,
            NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
        ) != nil
        let hasAssertInit = class_getInstanceMethod(
            assertCls,
            NSSelectorFromString("init")
        ) != nil
        let hasActivate = class_getInstanceMethod(
            assertCls,
            NSSelectorFromString("activateWithConfiguration:completionHandler:")
        ) != nil
        let hasInvalidate = class_getInstanceMethod(
            assertCls,
            NSSelectorFromString("invalidate")
        ) != nil

        isAvailable = hasConfigInit && hasAssertInit && hasActivate && hasInvalidate
    }

    private func createAndActivateAssertion(
        allowedSystemItems: [Int],
        allowedBundleIdentifiers: [String]
    ) -> AnyObject? {
        guard let cfgCls = configClass,
              let assertCls = assertionClass else {
            return nil
        }

        let nsSystemItems = allowedSystemItems.map { NSNumber(value: $0) } as NSArray
        let nsBundleIdentifiers = allowedBundleIdentifiers as NSArray

        guard let config = allocAndInitConfiguration(
            cfgCls,
            allowedSystemItems: nsSystemItems,
            allowedBundleIdentifiers: nsBundleIdentifiers
        ) else {
            return nil
        }

        guard let assertion = allocInit(assertCls) else {
            return nil
        }

        guard activateAssertion(assertion, configuration: config) else {
            return nil
        }
        return assertion
    }

    private func allocAndInitConfiguration(
        _ cls: AnyClass,
        allowedSystemItems: NSArray,
        allowedBundleIdentifiers: NSArray
    ) -> AnyObject? {
        guard let sym = msgSendSymbol else { return nil }
        typealias AllocFn = @convention(c) (AnyClass, Selector) -> UnsafeMutableRawPointer?
        typealias InitFn = @convention(c) (
            UnsafeMutableRawPointer,
            Selector,
            NSArray,
            NSArray
        ) -> Unmanaged<AnyObject>?
        let allocFn = unsafeBitCast(sym, to: AllocFn.self)
        let initFn = unsafeBitCast(sym, to: InitFn.self)
        guard let rawAllocated = allocFn(cls, NSSelectorFromString("alloc")) else {
            return nil
        }
        let sel = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
        return initFn(rawAllocated, sel, allowedSystemItems, allowedBundleIdentifiers)?.takeRetainedValue()
    }

    private func activateAssertion(_ assertion: AnyObject, configuration: AnyObject) -> Bool {
        guard let sym = msgSendSymbol,
              let nsObject = assertion as? NSObject else {
            return false
        }

        let sel = NSSelectorFromString("activateWithConfiguration:completionHandler:")
        guard nsObject.responds(to: sel) else {
            return false
        }

        typealias ActivateFn = @convention(c) (
            AnyObject,
            Selector,
            AnyObject,
            @escaping @convention(block) (NSError?) -> Void
        ) -> Void
        let fn = unsafeBitCast(sym, to: ActivateFn.self)
        let assertionObjectID = ObjectIdentifier(assertion)

        let completion: @convention(block) (NSError?) -> Void = { [weak self] error in
            guard let error else { return }
            _ = error
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.recordFailure()
                if let current = self.activeAssertion,
                   ObjectIdentifier(current) == assertionObjectID {
                    self.activeAssertion = nil
                    self.invalidateAssertion(current)
                }
            }
        }

        fn(assertion, sel, configuration, completion)
        return true
    }

    private func invalidateAssertion(_ assertion: AnyObject) {
        guard let nsObject = assertion as? NSObject else { return }
        let sel = NSSelectorFromString("invalidate")
        if nsObject.responds(to: sel) {
            invokeVoid(assertion, selector: sel)
        }
    }

    private func allocInit(_ cls: AnyClass) -> AnyObject? {
        guard let sym = msgSendSymbol else { return nil }
        typealias AllocFn = @convention(c) (AnyClass, Selector) -> UnsafeMutableRawPointer?
        typealias InitFn = @convention(c) (UnsafeMutableRawPointer, Selector) -> Unmanaged<AnyObject>?
        let allocFn = unsafeBitCast(sym, to: AllocFn.self)
        let initFn = unsafeBitCast(sym, to: InitFn.self)
        guard let rawAllocated = allocFn(cls, NSSelectorFromString("alloc")) else {
            return nil
        }
        return initFn(rawAllocated, NSSelectorFromString("init"))?.takeRetainedValue()
    }

    private func invokeVoid(_ target: AnyObject, selector: Selector) {
        guard let sym = msgSendSymbol else { return }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Void
        let fn = unsafeBitCast(sym, to: Fn.self)
        fn(target, selector)
    }

    private func recordFailure() {
        consecutiveFailures += 1
        let exponent = min(5, consecutiveFailures - 1)
        let delay = min(Self.maxBackoffSeconds, pow(2.0, Double(exponent)))
        nextRetryDate = Date().addingTimeInterval(delay)
    }

    private func handleWorkspaceProcessEvent(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           !isMenuBarAgentApp(app) {
            return
        }

        let currentPID = findMenuBarAgentPID()
        guard currentPID != menuBarAgentPID else { return }
        menuBarAgentPID = currentPID

        if currentPID != nil {
            consecutiveFailures = 0
            nextRetryDate = nil
            let savedSystemItems = currentAllowedSystemItems
            let savedBundles = currentAllowedBundleIdentifiers
            invalidateAll()
            if let savedSystemItems, let savedBundles {
                _ = applyVisibility(
                    allowedSystemItems: savedSystemItems,
                    allowedBundleIdentifiers: savedBundles
                )
            }
            onAgentRestarted?()
        }
    }

    private func findMenuBarAgentPID() -> pid_t? {
        NSWorkspace.shared.runningApplications.first(where: isMenuBarAgentApp)?.processIdentifier
    }

    private func isMenuBarAgentApp(_ app: NSRunningApplication) -> Bool {
        if app.bundleIdentifier == "com.apple.MenuBarAgent" {
            return true
        }
        if app.localizedName == "MenuBarAgent" {
            return true
        }
        if let execName = app.executableURL?.lastPathComponent, execName == "MenuBarAgent" {
            return true
        }
        return false
    }
}

// MARK: - Full Organizer Backend

/// Full Organizer `MenuBarTrayBackend` for macOS 27 (permanent bounded hiding spacers +
/// bounded in-process AX catalog + automatic Cmd-drag section placement, preserving 100%
/// of stock macOS menu bar items) and macOS 14-26 (Accessibility catalog + Cmd-drag reorder).
final class MenuBarTrayOrganizerBackend: MenuBarTrayBackend {
    private static let axMessagingTimeoutSeconds: Float = 0.15
    private static let maxAXNodes: Int = 1024
    private static let maxCGWindows: Int = 96
    private static let maxAXPositionProbes: Int = 96
    private static let axPositionProbeStep: CGFloat = 12.0
    private static let unresponsiveBackoffSeconds: TimeInterval = 10.0
    private static let failedLookupTTLSeconds: TimeInterval = 30.0
    private static let dragStepCount: Int = 10
    private static let hiddenSpacerAutosave = "VorssaintMenuBarTrayOrgHiddenSpacer"
    private static let alwaysHiddenSpacerAutosave = "VorssaintMenuBarTrayOrgAlwaysHiddenSpacer"
    private static let collapsedSpacerWidth: CGFloat = 1.0
    private static let maxOverflowRetries: Int = 3

    private let ownerToken = UUID()
    private let toggleItem = MenuBarTrayToggleItem.shared
    private let bridge = MenuBarClientCoreBridge()
    private let clockMonitor = MenuBarClockMonitor()

    // Permanent bounded spacers positioned immediately left of the toggle button.
    // Keeping them alive at length 1 when expanded preserves their exact slot
    // between Always Shown and Hidden icons without activating macOS Assessment Mode.
    private var hiddenSpacerItem: NSStatusItem?
    private var alwaysHiddenSpacerItem: NSStatusItem?
    private var overflowRetryCount: Int = 0

    // Fallback bounded divider backend used only when Accessibility is unavailable.
    private var fallbackDividerBackend: MenuBarTrayDividerBackend?

    private var isStarted: Bool = false
    private(set) var isHidden: Bool = false
    private var alwaysHiddenEnabled: Bool = false

    private var sectionAssignments: [String: MenuBarTraySection] = [:]
    private var sectionOrders: [MenuBarTraySection: [String]] = [:]
    private var lastDiscoveredItems: [MenuBarTrayItem] = []

    // Bounded in-process AX discovery state.
    private var unresponsivePIDs: [pid_t: Date] = [:]
    private var failedLookupExpiry: [String: Date] = [:]
    private var popupTracker = MenuBarPopupTracker()

    private var temporarilySuspendedForClock: Bool = false
    private var temporarilySuspendedForActivation: Bool = false
    private var isSyncingAcrossDivider: Bool = false
    private var pendingDividerSyncWork: DispatchWorkItem?
    private var wakeObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?

    var onLayoutSynced: (() -> Void)?

    var effectiveEngine: MenuBarTrayEffectiveEngine {
        if MenuBarTrayGeometry.isMacOS27OrLater() {
            return AXIsProcessTrusted() ? .organizer27 : .dividersBounded27
        }
        return AXIsProcessTrusted() ? .organizerLegacy : .dividersLegacy
    }

    var supportsThreeTierLayout: Bool {
        true
    }

    var supportsItemCatalog: Bool {
        true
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

    init() {
        clockMonitor.onSuspendRequested = { [weak self] in
            self?.handleClockZoneSuspend()
        }
        clockMonitor.onRestoreRequested = { [weak self] in
            self?.handleClockZoneRestore()
        }
        bridge.onAgentRestarted = { [weak self] in
            self?.reapplyCurrentVisibility()
        }
    }

    deinit {
        stop()
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        overflowRetryCount = 0

        // Never hold an Apple Assessment Mode assertion — macOS 27's Assessment Mode
        // unconditionally hides Fast User Switching, Now Playing, and Screenshot Toolbar.
        bridge.invalidateAll(clearSaved: true)
        clockMonitor.stop()

        toggleItem.acquire(owner: ownerToken)
        toggleItem.onToggleRequested = onToggleRequested
        toggleItem.onSecondaryClick = onSecondaryClick
        toggleItem.onHoverToggleRequested = onHoverToggleRequested
        toggleItem.onScrollToggleRequested = onScrollToggleRequested
        toggleItem.updateHiddenState(isHidden, owner: ownerToken)

        // Create the permanent hidden spacer immediately AFTER acquiring toggleItem
        // so macOS spawns it to the LEFT of the toggle button.
        installPermanentSpacers()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.resetAfterWake()
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.overflowRetryCount = 0
            _ = self?.reapplyCurrentVisibility()
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.overflowRetryCount = 0
            _ = self?.reapplyCurrentVisibility()
        }

        reapplyCurrentVisibility()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false

        pendingDividerSyncWork?.cancel()
        pendingDividerSyncWork = nil
        isSyncingAcrossDivider = false

        clockMonitor.stop()
        bridge.stopWatchingMenuBarAgent()
        bridge.invalidateAll(clearSaved: true)

        if let observer = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            wakeObserver = nil
        }
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        if let observer = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            spaceObserver = nil
        }

        removePermanentSpacers()

        if let fallback = fallbackDividerBackend {
            fallback.stop()
            fallbackDividerBackend = nil
        }

        popupTracker.reset()
        toggleItem.release(owner: ownerToken)
    }

    func setHidden(_ hidden: Bool, animated: Bool) {
        isHidden = hidden
        overflowRetryCount = 0
        guard isStarted else { return }
        toggleItem.updateHiddenState(hidden, owner: ownerToken)
        _ = animated
        _ = reapplyCurrentVisibility()
    }

    func toggle(animated: Bool) {
        setHidden(!isHidden, animated: animated)
    }

    func setAlwaysHiddenEnabled(_ enabled: Bool) {
        alwaysHiddenEnabled = enabled
        guard isStarted else { return }
        if enabled {
            ensureAlwaysHiddenSpacerInstalled()
        } else if let spacer = alwaysHiddenSpacerItem {
            NSStatusBar.system.removeStatusItem(spacer)
            alwaysHiddenSpacerItem = nil
        }
        _ = reapplyCurrentVisibility()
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

    // MARK: - Bounded In-Process AX + WindowServer Discovery

    func discoverItems(savedSections: [String: MenuBarTraySection]) -> [MenuBarTrayItem] {
        pruneExpiredBackoffs()

        let ownPID = ProcessInfo.processInfo.processIdentifier
        var rawCandidates: [MenuBarTrayItemCatalog.Candidate] = []
        var orderedPIDs: [pid_t] = []
        var seenPIDs = Set<pid_t>()

        // 1. Safe CGWindowList layer-25 scan (capped at maxCGWindows).
        let windowCandidates = MenuBarTrayWindowScanner.rawCandidatesViaCGWindowList()
        for candidate in windowCandidates.prefix(Self.maxCGWindows) {
            rawCandidates.append(candidate)
            if candidate.pid > 0, candidate.pid != ownPID, seenPIDs.insert(candidate.pid).inserted {
                orderedPIDs.append(candidate.pid)
            }
        }

        // 2. Bounded in-process AX enrichment when Accessibility permission is granted.
        if AXIsProcessTrusted() {
            var remainingAXBudget = Self.maxAXNodes

            // Fine-grained AX position probe across the menu bar strip (avoiding notch dead zone).
            probeMenuBarViaAXPositions(
                candidates: &rawCandidates,
                remainingBudget: &remainingAXBudget
            )

            // Append priority macOS menu bar agents and all running accessory/regular GUI apps
            // so multi-icon apps and MenuBarAgent-proxied system items are always discovered.
            let prioritySystemBundles: Set<String> = [
                "com.apple.controlcenter",
                "com.apple.menubaragent",
                "com.apple.systemuiserver",
                "com.apple.spotlight",
                "com.apple.siri",
                "com.apple.textinputmenuagent",
                "com.apple.textinputswitcher"
            ]
            let prioritySystemNames: Set<String> = [
                "control center",
                "controlcenter",
                "menubaragent",
                "systemuiserver",
                "spotlight",
                "siri",
                "textinputmenuagent",
                "textinputswitcher"
            ]

            let runningApps = NSWorkspace.shared.runningApplications
            for app in runningApps {
                let pid = app.processIdentifier
                guard pid > 0, pid != ownPID else { continue }
                let bundle = app.bundleIdentifier?.lowercased() ?? ""
                let name = app.localizedName?.lowercased() ?? ""
                let execName = app.executableURL?.lastPathComponent.lowercased() ?? ""
                if prioritySystemBundles.contains(bundle)
                    || prioritySystemNames.contains(name)
                    || prioritySystemNames.contains(execName) {
                    if seenPIDs.insert(pid).inserted {
                        orderedPIDs.append(pid)
                    }
                }
            }

            for app in runningApps {
                let pid = app.processIdentifier
                guard pid > 0, pid != ownPID else { continue }
                if app.activationPolicy == .accessory || app.activationPolicy == .regular {
                    if seenPIDs.insert(pid).inserted {
                        orderedPIDs.append(pid)
                    }
                }
            }

            // Enumerate extras menu bar children per discovered/running PID.
            for pid in orderedPIDs {
                if remainingAXBudget <= 0 { break }
                if isPIDInBackoff(pid) { continue }
                enumerateAXExtrasMenuBar(
                    forPID: pid,
                    candidates: &rawCandidates,
                    remainingBudget: &remainingAXBudget
                )
            }
        }

        // 3. Deduplicate spatially, resolve MenuBarAgent proxies, and preserve multi-icon apps.
        let dividerBoundaryX = currentDividerBoundaryX()
        let sorted = MenuBarTrayItemCatalog.buildCatalog(
            candidates: rawCandidates,
            savedSections: savedSections,
            dividerX: dividerBoundaryX
        )

        lastDiscoveredItems = sorted
        return sorted
    }

    // MARK: - Section Assignments & Minimal-Move Reorder

    func applySectionAssignments(
        _ assignments: [String: MenuBarTraySection],
        order: [MenuBarTraySection: [String]]
    ) -> Bool {
        let previousAssignments = sectionAssignments
        sectionAssignments = assignments
        sectionOrders = order

        guard isStarted else { return false }

        // Detect whether any item moved across the visible/hidden boundary or needs placement.
        let boundaryChanged = hasCrossDividerWork(
            previous: previousAssignments,
            updated: assignments
        )

        if boundaryChanged && AXIsProcessTrusted() {
            scheduleDividerSync(for: assignments)
            return true
        }

        return reapplyCurrentVisibility()
    }

    func reorderItems(in section: MenuBarTraySection, orderedIDs: [String]) -> Bool {
        sectionOrders[section] = orderedIDs
        guard AXIsProcessTrusted() else { return false }
        return applyMinimalDragReorder(targetOrder: orderedIDs)
    }

    // MARK: - Click-Through Activation with Popup Deduplication

    func activateItem(_ item: MenuBarTrayItem) -> Bool {
        // Temporarily reveal hidden items if needed so the target is reachable on screen.
        let needsTemporaryReveal = isHidden && item.section != .alwaysShown
        var resolvedItem = item
        if needsTemporaryReveal {
            temporarilySuspendedForActivation = true
            _ = reapplyCurrentVisibility()
            RunLoop.current.run(until: Date().addingTimeInterval(0.22))
            let refreshed = discoverItems(savedSections: sectionAssignments)
            if let match = refreshed.first(where: { $0.id == item.id }) {
                resolvedItem = match
            }
        }

        defer {
            if needsTemporaryReveal {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { [weak self] in
                    guard let self else { return }
                    self.temporarilySuspendedForActivation = false
                    _ = self.reapplyCurrentVisibility()
                }
            }
        }

        let beforePopups = currentPopupWindowIDs(forPID: resolvedItem.pid)
        popupTracker.recordBeforePress(pid: resolvedItem.pid, existingWindowIDs: beforePopups)

        // Try Accessibility AXPress first when trusted and PID is responsive.
        if AXIsProcessTrusted(), !isPIDInBackoff(resolvedItem.pid),
           let axElement = findAXMenuBarElement(for: resolvedItem) {
            AXUIElementSetMessagingTimeout(axElement, Self.axMessagingTimeoutSeconds)
            let err = AXUIElementPerformAction(axElement, kAXPressAction as CFString)
            let afterPopups = currentPopupWindowIDs(forPID: resolvedItem.pid)
            let outcome = popupTracker.evaluatePressResult(
                pid: resolvedItem.pid,
                axError: err.rawValue,
                currentWindowIDs: afterPopups
            )

            switch outcome {
            case .succeeded, .deduplicatedPopupVisible:
                return true
            case .failed:
                if err == .cannotComplete {
                    markPIDUnresponsive(resolvedItem.pid)
                }
            }
        }

        // Before falling back to a synthetic click, verify no popup is already visible.
        let currentPopups = currentPopupWindowIDs(forPID: resolvedItem.pid)
        if popupTracker.shouldSuppressDuplicateClick(pid: resolvedItem.pid, currentWindowIDs: currentPopups) {
            return true
        }

        // Synthetic tagged click fallback for system items or valid menu bar frames.
        guard !resolvedItem.frame.isEmpty else { return false }
        let clickPoint = CGPoint(x: resolvedItem.frame.midX, y: resolvedItem.frame.midY)
        return postTaggedSyntheticClick(at: clickPoint)
    }

    func resetAfterWake() {
        unresponsivePIDs.removeAll()
        failedLookupExpiry.removeAll()
        popupTracker.reset()
        overflowRetryCount = 0
        temporarilySuspendedForClock = false
        temporarilySuspendedForActivation = false

        bridge.invalidateAll(clearSaved: true)
        clockMonitor.stop()
        _ = reapplyCurrentVisibility()
    }

    // MARK: - Permanent Bounded Spacer Visibility (Zero Assessment Mode)

    private func installPermanentSpacers() {
        if hiddenSpacerItem == nil {
            let spacer = NSStatusBar.system.statusItem(withLength: Self.collapsedSpacerWidth)
            spacer.autosaveName = Self.hiddenSpacerAutosave
            spacer.isVisible = true
            configureInvisibleSpacerButton(spacer.button)
            hiddenSpacerItem = spacer
        }
        if alwaysHiddenEnabled {
            ensureAlwaysHiddenSpacerInstalled()
        }
    }

    private func ensureAlwaysHiddenSpacerInstalled() {
        guard alwaysHiddenSpacerItem == nil else { return }
        let spacer = NSStatusBar.system.statusItem(withLength: Self.collapsedSpacerWidth)
        spacer.autosaveName = Self.alwaysHiddenSpacerAutosave
        spacer.isVisible = true
        configureInvisibleSpacerButton(spacer.button)
        alwaysHiddenSpacerItem = spacer
    }

    private func removePermanentSpacers() {
        if let spacer = hiddenSpacerItem {
            NSStatusBar.system.removeStatusItem(spacer)
            hiddenSpacerItem = nil
        }
        if let spacer = alwaysHiddenSpacerItem {
            NSStatusBar.system.removeStatusItem(spacer)
            alwaysHiddenSpacerItem = nil
        }
    }

    private func configureInvisibleSpacerButton(_ button: NSStatusBarButton?) {
        guard let button else { return }
        button.image = nil
        button.title = ""
        button.alphaValue = 0.0
        button.isEnabled = false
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

    private func currentDividerBoundaryX() -> CGFloat? {
        if let spacerFrame = hiddenSpacerItem?.button?.window?.frame, !spacerFrame.isEmpty {
            return spacerFrame.minX
        }
        return toggleItem.buttonFrame?.minX
    }

    private func boundedExpandedSpacerWidth() -> CGFloat {
        if !MenuBarTrayGeometry.isMacOS27OrLater() {
            return MenuBarTrayGeometry.legacyHiddenDividerWidth
        }
        let screenWidth = activeMenuBarScreen()?.frame.width ?? 1440
        // Apple's macOS 27 MenuBarAgent caps single items at half screen width;
        // leaving a 60 pt margin guarantees the spacer pushes everything to its
        // left into overflow while keeping the toggle and all stock icons right of it intact.
        return max(MenuBarTrayGeometry.minimumSpacerWidth, floor(screenWidth / 2.0) - 60.0)
    }

    private func hasAnyAssignedHiddenItem() -> Bool {
        if sectionAssignments.values.contains(.hidden) || sectionAssignments.values.contains(.alwaysHidden) {
            return true
        }
        return lastDiscoveredItems.contains { $0.section == .hidden || $0.section == .alwaysHidden }
    }

    private func hasAnyAssignedAlwaysHiddenItem() -> Bool {
        if sectionAssignments.values.contains(.alwaysHidden) {
            return true
        }
        return lastDiscoveredItems.contains { $0.section == .alwaysHidden }
    }

    @discardableResult
    private func reapplyCurrentVisibility() -> Bool {
        guard isStarted else { return false }

        // Ensure Apple Assessment Mode is never active so stock macOS icons
        // (Fast User Switching, Now Playing, Screenshot Toolbar) never disappear.
        if bridge.hasActiveAssertion {
            bridge.invalidateAll(clearSaved: true)
        }
        clockMonitor.stop()

        installPermanentSpacers()

        let suspended = temporarilySuspendedForClock
            || temporarilySuspendedForActivation
            || isSyncingAcrossDivider

        let expandHidden = !suspended && isHidden && hasAnyAssignedHiddenItem()
        let expandAlwaysHidden = !suspended && alwaysHiddenEnabled && hasAnyAssignedAlwaysHiddenItem()

        let expandedWidth = boundedExpandedSpacerWidth()

        if let spacer = hiddenSpacerItem {
            configureInvisibleSpacerButton(spacer.button)
            spacer.length = expandHidden ? expandedWidth : Self.collapsedSpacerWidth
            spacer.isVisible = true
        }

        if let alwaysSpacer = alwaysHiddenSpacerItem {
            configureInvisibleSpacerButton(alwaysSpacer.button)
            alwaysSpacer.length = expandAlwaysHidden ? expandedWidth : Self.collapsedSpacerWidth
            alwaysSpacer.isVisible = true
        }

        if expandHidden || expandAlwaysHidden {
            DispatchQueue.main.async { [weak self] in
                self?.verifySpacerSafety()
            }
        }

        return true
    }

    private func verifySpacerSafety() {
        guard isStarted, !isSyncingAcrossDivider, !temporarilySuspendedForActivation else { return }

        let screen = activeMenuBarScreen()
        let screenFrame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let notchWidth = screen.map { MenuBarTrayGeometry.notchWidth(for: $0) } ?? 0
        let notchRightEdge = notchWidth > 0
            ? screenFrame.minX + (screenFrame.width + notchWidth) / 2.0
            : screenFrame.minX

        let toggleFrame = toggleItem.buttonFrame
        let toggleLost = !toggleItem.isButtonVisibleOnScreen
            || (toggleFrame != nil && toggleFrame!.maxX <= notchRightEdge)

        guard toggleLost else {
            overflowRetryCount = 0
            return
        }

        guard let spacer = hiddenSpacerItem else { return }
        if overflowRetryCount < Self.maxOverflowRetries {
            overflowRetryCount += 1
            let shrunk = max(
                MenuBarTrayGeometry.minimumSpacerWidth,
                floor(spacer.length * 0.65)
            )
            spacer.length = shrunk
            DispatchQueue.main.async { [weak self] in
                self?.verifySpacerSafety()
            }
            return
        }

        // Last-resort safety: collapse spacer so toggle never disappears into overflow.
        spacer.length = Self.collapsedSpacerWidth
    }

    private func hasCrossDividerWork(
        previous: [String: MenuBarTraySection],
        updated: [String: MenuBarTraySection]
    ) -> Bool {
        if previous != updated {
            return true
        }
        guard let boundaryX = currentDividerBoundaryX() else { return false }
        for item in lastDiscoveredItems where !item.isPinnedByMacOS && !item.frame.isEmpty {
            let section = updated[item.id] ?? item.section
            if (section == .hidden || section == .alwaysHidden) && item.frame.midX > boundaryX + 2 {
                return true
            }
            if section == .alwaysShown && item.frame.midX < boundaryX - 2 {
                return true
            }
        }
        return false
    }

    private func scheduleDividerSync(for assignments: [String: MenuBarTraySection]) {
        pendingDividerSyncWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.performDividerSync(for: assignments)
        }
        pendingDividerSyncWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    private func performDividerSync(for assignments: [String: MenuBarTraySection]) {
        pendingDividerSyncWork = nil
        guard isStarted, AXIsProcessTrusted() else {
            _ = reapplyCurrentVisibility()
            return
        }
        // Never hijack the mouse while the user is actively holding a mouse button.
        guard NSEvent.pressedMouseButtons == 0 else {
            scheduleDividerSync(for: assignments)
            return
        }

        isSyncingAcrossDivider = true

        // 1. Temporarily collapse spacers so hidden items come back on screen with live frames.
        let wasExpanded = (hiddenSpacerItem?.length ?? 1) > 4
            || (alwaysHiddenSpacerItem?.length ?? 1) > 4
        hiddenSpacerItem?.length = Self.collapsedSpacerWidth
        alwaysHiddenSpacerItem?.length = Self.collapsedSpacerWidth

        let settleDelay: TimeInterval = wasExpanded ? 0.25 : 0.05
        DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) { [weak self] in
            guard let self, self.isStarted else { return }
            self.finishDividerSync(for: assignments)
        }
    }

    private func finishDividerSync(for assignments: [String: MenuBarTraySection]) {
        defer {
            isSyncingAcrossDivider = false
            _ = reapplyCurrentVisibility()
            onLayoutSynced?()
        }

        guard NSEvent.pressedMouseButtons == 0 else { return }

        // 2. Ensure hiddenSpacer sits strictly to the LEFT of toggleItem before moving icons.
        if let toggleFrame = toggleItem.buttonFrame,
           let spacer = hiddenSpacerItem,
           let spacerFrame = spacer.button?.window?.frame,
           !toggleFrame.isEmpty,
           !spacerFrame.isEmpty,
           spacerFrame.minX > toggleFrame.minX + 2 {
            spacer.length = 18
            RunLoop.current.run(until: Date().addingTimeInterval(0.08))
            if let liveSpacerFrame = spacer.button?.window?.frame, !liveSpacerFrame.isEmpty {
                let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? 0
                let quartzY = max(14, primaryMaxY - liveSpacerFrame.midY)
                let targetPt = CGPoint(x: max(20, toggleFrame.minX - 24), y: quartzY)
                _ = performTaggedCommandDrag(
                    from: CGPoint(x: liveSpacerFrame.midX, y: quartzY),
                    to: targetPt
                )
                RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            }
            spacer.length = Self.collapsedSpacerWidth
            RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        }

        guard let toggleFrame = toggleItem.buttonFrame, !toggleFrame.isEmpty else { return }
        let spacerMinX = hiddenSpacerItem?.button?.window?.frame.minX ?? toggleFrame.minX
        let boundaryMinX = min(spacerMinX, toggleFrame.minX)

        // 3. Re-discover live items while spacer is collapsed.
        let liveItems = discoverItems(savedSections: assignments)

        // Move items assigned to Hidden/AlwaysHidden that are currently RIGHT of the divider.
        let toHide = liveItems.filter { item in
            guard !item.isPinnedByMacOS,
                  item.axIdentifier?.hasPrefix("vorssaint:monitor") != true,
                  !item.frame.isEmpty,
                  item.frame.width < 320 else {
                return false
            }
            let target = assignments[item.id] ?? item.section
            return (target == .hidden || target == .alwaysHidden) && item.frame.midX > boundaryMinX + 2
        }

        // Move items assigned to AlwaysShown that are currently LEFT of the divider.
        let toShow = liveItems.filter { item in
            guard !item.isPinnedByMacOS,
                  item.axIdentifier?.hasPrefix("vorssaint:monitor") != true,
                  !item.frame.isEmpty,
                  item.frame.width < 320 else {
                return false
            }
            let target = assignments[item.id] ?? item.section
            return target == .alwaysShown && item.frame.midX < boundaryMinX - 2
        }

        guard !toHide.isEmpty || !toShow.isEmpty else { return }

        let originalCursor = CGEvent(source: nil)?.location
        CGAssociateMouseAndMouseCursorPosition(0)
        defer {
            if let originalCursor {
                CGWarpMouseCursorPosition(originalCursor)
            }
            CGAssociateMouseAndMouseCursorPosition(1)
        }

        for item in toHide {
            let liveSpacerX = hiddenSpacerItem?.button?.window?.frame.minX ?? boundaryMinX
            let destX = max(20, min(liveSpacerX, toggleFrame.minX) - 24)
            _ = performTaggedCommandDrag(
                from: CGPoint(x: item.frame.midX, y: item.frame.midY),
                to: CGPoint(x: destX, y: item.frame.midY)
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.16))
        }

        for item in toShow {
            let liveToggleFrame = toggleItem.buttonFrame ?? toggleFrame
            let destX = liveToggleFrame.maxX + 18
            _ = performTaggedCommandDrag(
                from: CGPoint(x: item.frame.midX, y: item.frame.midY),
                to: CGPoint(x: destX, y: item.frame.midY)
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.16))
        }

        // Refresh catalog snapshot with updated positions before spacer re-expands.
        _ = discoverItems(savedSections: assignments)
    }

    private struct VisibilityComputation {
        let allowedSystemItems: [Int]
        let allowedBundleIdentifiers: [String]
        let requiresAssertion: Bool
    }

    private func shouldHideSection(_ section: MenuBarTraySection) -> Bool {
        switch section {
        case .alwaysShown:
            return false
        case .hidden:
            return isHidden
        case .alwaysHidden:
            return alwaysHiddenEnabled || isHidden
        }
    }

    /// Stock macOS system menu bar bundle identifiers that macOS 27's
    /// `MenuBarAgent` hosts as background/XPC agents outside
    /// `NSWorkspace.shared.runningApplications`. Keeping them in the
    /// `MBAssessmentModeConfiguration` allowlist prevents Apple's stock icons
    /// (Screen Capture, Now Playing, Timer, Weather, AirDrop, Spotlight, Siri,
    /// Input Source, Time Machine, etc.) from vanishing when third-party icons
    /// are hidden.
    static let stockMacOSSystemBundleIdentifiers: [String] = [
        "com.apple.systemuiserver",
        "com.apple.Spotlight",
        "com.apple.Siri",
        "com.apple.screencaptureui",
        "com.apple.MediaRemoteUIService",
        "com.apple.weather.menu",
        "com.apple.ClockAngel",
        "com.apple.Sharing.AirDropUI",
        "com.apple.InCallService",
        "com.apple.musicrecognition.mac",
        "com.apple.printcenter",
        "com.apple.chrono.WidgetRenderer-Activities",
        "com.apple.TextInputMenuAgent",
        "com.apple.TextInputSwitcher",
        "com.apple.UserSwitcher",
        "com.apple.menuextra.TimeMachine",
        "com.apple.menuextra.vpn"
    ]

    private func computeAllowedVisibility() -> VisibilityComputation {
        // 1. Compute allowed manageable Control Center system item indices (0...8).
        var hiddenSystemIndices = Set<Int>()
        for kind in MenuBarTraySystemItemKind.allCases {
            guard let index = kind.controlCenterIndex else { continue }
            let canonicalID = "system:\(kind.rawValue)"
            var effectiveSection = sectionAssignments[canonicalID]
            if effectiveSection == nil,
               let discovered = lastDiscoveredItems.first(where: { $0.systemKind == kind }) {
                effectiveSection = sectionAssignments[discovered.id] ?? discovered.section
            }
            if let effectiveSection, shouldHideSection(effectiveSection) {
                hiddenSystemIndices.insert(index)
            }
        }

        let allManageableIndices = Array(0...8)
        let allowedSystemItems = allManageableIndices.filter { !hiddenSystemIndices.contains($0) }

        // 2. Compute bundle-level visibility across running apps, discovered multi-icon items,
        //    and persisted assignments. A multi-icon app stays allowed if ANY of its icons
        //    is currently visible so an Always Shown sibling is never lost.
        var canonicalBundleByLower: [String: String] = [:]
        var hasVisibleIconByLowerBundle: [String: Bool] = [:]
        var hasHiddenIconByLowerBundle: [String: Bool] = [:]

        func registerKnownBundle(_ bundleID: String?) {
            guard let raw = bundleID?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return
            }
            let lower = raw.lowercased()
            if canonicalBundleByLower[lower] == nil {
                canonicalBundleByLower[lower] = raw
            }
        }

        let ownBundleLower = Bundle.main.bundleIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        registerKnownBundle(Bundle.main.bundleIdentifier)

        for app in NSWorkspace.shared.runningApplications {
            registerKnownBundle(app.bundleIdentifier)
        }
        for systemBundle in Self.stockMacOSSystemBundleIdentifiers {
            registerKnownBundle(systemBundle)
        }
        if hiddenSystemIndices.isEmpty {
            registerKnownBundle("com.apple.controlcenter")
        }

        var accountedAssignmentIDs = Set<String>()
        for item in lastDiscoveredItems {
            accountedAssignmentIDs.insert(item.id)
            guard let bundleID = item.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !bundleID.isEmpty else {
                continue
            }
            let lower = bundleID.lowercased()
            registerKnownBundle(bundleID)
            if lower == "com.apple.controlcenter" || lower == "com.apple.menubaragent" {
                continue
            }

            let effectiveSection: MenuBarTraySection = item.isPinnedByMacOS
                ? .alwaysShown
                : (sectionAssignments[item.id] ?? item.section)

            if shouldHideSection(effectiveSection) {
                hasHiddenIconByLowerBundle[lower] = true
            } else {
                hasVisibleIconByLowerBundle[lower] = true
            }
        }

        for (itemID, section) in sectionAssignments where !accountedAssignmentIDs.contains(itemID) {
            let resolvedBundle: String?
            if itemID.hasPrefix("bundle:") {
                let raw = String(itemID.dropFirst("bundle:".count))
                let withoutSlot = raw.components(separatedBy: "#").first ?? raw
                let withoutSub = withoutSlot.components(separatedBy: "::").first ?? withoutSlot
                resolvedBundle = withoutSub.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if itemID.hasPrefix("system:") {
                let rawKind = String(itemID.dropFirst("system:".count))
                if let kind = MenuBarTraySystemItemKind(rawValue: rawKind),
                   kind.controlCenterIndex == nil,
                   !kind.isPinnedByMacOS {
                    resolvedBundle = kind.bundleIdentifier
                } else {
                    resolvedBundle = nil
                }
            } else {
                resolvedBundle = nil
            }

            guard let bundleID = resolvedBundle, !bundleID.isEmpty else { continue }
            let lower = bundleID.lowercased()
            if lower == "com.apple.controlcenter" || lower == "com.apple.menubaragent" {
                continue
            }
            registerKnownBundle(bundleID)

            if shouldHideSection(section) {
                hasHiddenIconByLowerBundle[lower] = true
            } else {
                hasVisibleIconByLowerBundle[lower] = true
            }
        }

        var hiddenBundleLowers = Set<String>()
        for (lower, hasHidden) in hasHiddenIconByLowerBundle where hasHidden {
            if lower == ownBundleLower { continue }
            if hasVisibleIconByLowerBundle[lower] == true { continue }
            hiddenBundleLowers.insert(lower)
        }

        var allowedBundles: [String] = []
        allowedBundles.reserveCapacity(canonicalBundleByLower.count)
        for (lower, canonical) in canonicalBundleByLower {
            if lower == "com.apple.menubaragent" {
                continue
            }
            if lower == "com.apple.controlcenter" && !hiddenSystemIndices.isEmpty {
                continue
            }
            if !hiddenBundleLowers.contains(lower) {
                allowedBundles.append(canonical)
            }
        }
        allowedBundles.sort()

        let requiresAssertion = !hiddenSystemIndices.isEmpty || !hiddenBundleLowers.isEmpty
        return VisibilityComputation(
            allowedSystemItems: allowedSystemItems,
            allowedBundleIdentifiers: allowedBundles,
            requiresAssertion: requiresAssertion
        )
    }

    private func handleClockZoneSuspend() {
        temporarilySuspendedForClock = true
        bridge.invalidateAll()
    }

    private func handleClockZoneRestore() {
        temporarilySuspendedForClock = false
        _ = reapplyCurrentVisibility()
    }

    private func ensureFallbackDividerStarted() {
        if fallbackDividerBackend == nil {
            let fallback = MenuBarTrayDividerBackend(ownsToggleItem: false)
            fallback.onOverflowUnhidden = { [weak self] in
                guard let self else { return }
                self.isHidden = false
                self.toggleItem.updateHiddenState(false, owner: self.ownerToken)
            }
            fallback.start()
            fallback.setAlwaysHiddenEnabled(alwaysHiddenEnabled)
            fallbackDividerBackend = fallback
        }
    }

    // MARK: - Bounded AX Discovery Helpers

    private func probeMenuBarViaAXPositions(
        candidates: inout [MenuBarTrayItemCatalog.Candidate],
        remainingBudget: inout Int
    ) {
        guard remainingBudget > 0, let screen = NSScreen.main ?? NSScreen.screens.first else {
            return
        }

        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, Self.axMessagingTimeoutSeconds)

        let screenFrame = screen.frame
        let screenWidth = screenFrame.width
        let notchWidth = MenuBarTrayGeometry.notchWidth(for: screen)
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? screenFrame.maxY
        let quartzTopY = primaryMaxY - screenFrame.maxY
        let probeYs: [Float] = [Float(quartzTopY + 14.0), Float(quartzTopY + 20.0)]

        var probeXs: [CGFloat] = []
        probeXs.reserveCapacity(Self.maxAXPositionProbes)

        let leftStop: CGFloat
        if notchWidth > 0 {
            leftStop = screenFrame.minX + (screenWidth + notchWidth) / 2.0 + 6.0
        } else {
            leftStop = screenFrame.minX + screenWidth * 0.35
        }

        var x = screenFrame.maxX - 10.0
        while x > leftStop && probeXs.count < Self.maxAXPositionProbes {
            probeXs.append(x)
            x -= Self.axPositionProbeStep
        }

        for probeY in probeYs {
            for probeX in probeXs {
                if remainingBudget <= 0 { break }
                remainingAXDecrement(&remainingBudget)

                var elementRef: AXUIElement?
                let err = AXUIElementCopyElementAtPosition(
                    systemWide,
                    Float(probeX),
                    probeY,
                    &elementRef
                )
                guard err == .success, let element = elementRef else { continue }
                ingestAXMenuBarElement(element, candidates: &candidates)
            }
        }
    }

    private func enumerateAXExtrasMenuBar(
        forPID pid: pid_t,
        candidates: inout [MenuBarTrayItemCatalog.Candidate],
        remainingBudget: inout Int
    ) {
        guard remainingBudget > 0 else { return }

        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, Self.axMessagingTimeoutSeconds)
        remainingAXDecrement(&remainingBudget)

        var extrasValue: CFTypeRef?
        let extrasErr = AXUIElementCopyAttributeValue(
            appElement,
            "AXExtrasMenuBar" as CFString,
            &extrasValue
        )
        if extrasErr == .cannotComplete {
            markPIDUnresponsive(pid)
            return
        }
        guard extrasErr == .success, let extrasRef = extrasValue,
              CFGetTypeID(extrasRef) == AXUIElementGetTypeID() else {
            return
        }

        let extrasBar = unsafeBitCast(extrasRef, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(extrasBar, Self.axMessagingTimeoutSeconds)
        remainingAXDecrement(&remainingBudget)

        var childrenValue: CFTypeRef?
        let childrenErr = AXUIElementCopyAttributeValue(
            extrasBar,
            kAXChildrenAttribute as CFString,
            &childrenValue
        )
        if childrenErr == .cannotComplete {
            markPIDUnresponsive(pid)
            return
        }
        guard childrenErr == .success, let children = childrenValue as? [AXUIElement] else {
            return
        }

        for child in children {
            if remainingBudget <= 0 { break }
            remainingAXDecrement(&remainingBudget)
            ingestAXMenuBarElement(child, candidates: &candidates)
        }
    }

    private func ingestAXMenuBarElement(
        _ element: AXUIElement,
        candidates: inout [MenuBarTrayItemCatalog.Candidate]
    ) {
        AXUIElementSetMessagingTimeout(element, Self.axMessagingTimeoutSeconds)

        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success,
              pid > 0,
              pid != ProcessInfo.processInfo.processIdentifier else {
            return
        }

        // Reject full-width AXMenuBar containers and anonymous AXWindow hit-test overlays.
        let axRole = readAXString(element, attribute: kAXRoleAttribute as CFString)
        if let axRole, axRole != "AXMenuBarItem" && axRole != "AXButton" {
            return
        }

        let frame = readAXFrame(element) ?? .zero
        guard frame.width > 0,
              frame.width <= 420,
              frame.minX > 1,
              frame.height > 0,
              frame.height <= 64 else {
            return
        }

        let runningApp = NSRunningApplication(processIdentifier: pid)
        let bundleID = runningApp?.bundleIdentifier
        let ownerName = runningApp?.localizedName ?? "Unknown"

        let axTitle = readAXString(element, attribute: kAXTitleAttribute as CFString)
        let axDesc = readAXString(element, attribute: kAXDescriptionAttribute as CFString)
        let axID = readAXString(element, attribute: "AXIdentifier" as CFString)
        let axHelp = readAXString(element, attribute: kAXHelpAttribute as CFString)
        let title = axTitle ?? axDesc ?? axHelp ?? ""

        let systemKind = MenuBarTraySystemItemKind.match(
            ownerName: ownerName,
            title: title,
            bundleIdentifier: bundleID,
            axIdentifier: axID
        )

        candidates.append(
            MenuBarTrayItemCatalog.Candidate(
                source: .accessibility,
                bundleIdentifier: bundleID,
                ownerName: ownerName,
                title: title,
                axIdentifier: axID,
                pid: pid,
                windowID: nil,
                frame: frame,
                systemKind: systemKind
            )
        )
    }

    private func findAXMenuBarElement(for item: MenuBarTrayItem) -> AXUIElement? {
        if isLookupInFailedCache(item.id) {
            return nil
        }

        var candidatePIDs: [pid_t] = []
        var seenPIDs = Set<pid_t>()

        func appendPID(_ pid: pid_t) {
            guard pid > 0, !isPIDInBackoff(pid), seenPIDs.insert(pid).inserted else { return }
            candidatePIDs.append(pid)
        }

        appendPID(item.pid)
        if item.isSystemItem {
            for app in NSWorkspace.shared.runningApplications {
                let bundle = app.bundleIdentifier?.lowercased() ?? ""
                let name = app.localizedName?.lowercased() ?? ""
                let execName = app.executableURL?.lastPathComponent.lowercased() ?? ""
                if bundle == "com.apple.controlcenter"
                    || bundle == "com.apple.menubaragent"
                    || name == "control center"
                    || name == "controlcenter"
                    || name == "menubaragent"
                    || execName == "menubaragent" {
                    appendPID(app.processIdentifier)
                }
            }
        }

        struct ChildCandidate {
            let pid: pid_t
            let element: AXUIElement
            let axIdentifier: String?
            let frame: CGRect?
        }

        var collected: [ChildCandidate] = []
        for pid in candidatePIDs {
            let appElement = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(appElement, Self.axMessagingTimeoutSeconds)

            var extrasValue: CFTypeRef?
            let err = AXUIElementCopyAttributeValue(appElement, "AXExtrasMenuBar" as CFString, &extrasValue)
            if err == .cannotComplete {
                markPIDUnresponsive(pid)
                continue
            }
            guard err == .success, let extrasRef = extrasValue,
                  CFGetTypeID(extrasRef) == AXUIElementGetTypeID() else {
                continue
            }

            let extrasBar = unsafeBitCast(extrasRef, to: AXUIElement.self)
            AXUIElementSetMessagingTimeout(extrasBar, Self.axMessagingTimeoutSeconds)

            var childrenValue: CFTypeRef?
            guard AXUIElementCopyAttributeValue(extrasBar, kAXChildrenAttribute as CFString, &childrenValue) == .success,
                  let children = childrenValue as? [AXUIElement] else {
                continue
            }

            for child in children.prefix(64) {
                AXUIElementSetMessagingTimeout(child, Self.axMessagingTimeoutSeconds)
                let childAXID = readAXString(child, attribute: "AXIdentifier" as CFString)
                let childFrame = readAXFrame(child)
                collected.append(
                    ChildCandidate(
                        pid: pid,
                        element: child,
                        axIdentifier: childAXID,
                        frame: childFrame
                    )
                )
            }
        }

        guard !collected.isEmpty else {
            recordFailedLookup(item.id)
            return nil
        }

        // Priority 1: Exact non-empty axIdentifier match (tie-break by closest frame.midX).
        if let targetAXID = item.axIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
           !targetAXID.isEmpty {
            let exactMatches = collected.filter {
                $0.axIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) == targetAXID
            }
            if !exactMatches.isEmpty {
                if !item.frame.isEmpty {
                    let bestExact = exactMatches.min { lhs, rhs in
                        let lhsDist = lhs.frame.map { abs($0.midX - item.frame.midX) } ?? .greatestFiniteMagnitude
                        let rhsDist = rhs.frame.map { abs($0.midX - item.frame.midX) } ?? .greatestFiniteMagnitude
                        return lhsDist < rhsDist
                    }
                    if let bestExact { return bestExact.element }
                }
                return exactMatches[0].element
            }
        }

        // Priority 2: Closest frame.midX within 12.0 pt.
        if !item.frame.isEmpty {
            var bestClose: ChildCandidate?
            var bestDelta: CGFloat = 12.0
            for candidate in collected {
                guard let childFrame = candidate.frame, !childFrame.isEmpty else { continue }
                let delta = abs(childFrame.midX - item.frame.midX)
                if delta <= bestDelta {
                    bestDelta = delta
                    bestClose = candidate
                }
            }
            if let bestClose {
                return bestClose.element
            }
        }

        // Priority 3: Sorted-left-to-right slotIndex fallback.
        let ownPIDMatches = collected.filter { $0.pid == item.pid }
        let pool = ownPIDMatches.isEmpty ? collected : ownPIDMatches
        let sortedPool = pool.sorted { lhs, rhs in
            let lhsX = lhs.frame?.minX ?? .greatestFiniteMagnitude
            let rhsX = rhs.frame?.minX ?? .greatestFiniteMagnitude
            return lhsX < rhsX
        }

        if item.slotIndex >= 0 && item.slotIndex < sortedPool.count {
            return sortedPool[item.slotIndex].element
        }
        return sortedPool.first?.element
    }

    private func readAXString(_ element: AXUIElement, attribute: CFString) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let text = value as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return text
    }

    private func readAXFrame(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posVal = posRef,
              let sizeVal = sizeRef,
              CFGetTypeID(posVal) == AXValueGetTypeID(),
              CFGetTypeID(sizeVal) == AXValueGetTypeID() else {
            return nil
        }

        var origin = CGPoint.zero
        var size = CGSize.zero
        let gotPos = AXValueGetValue(unsafeBitCast(posVal, to: AXValue.self), .cgPoint, &origin)
        let gotSize = AXValueGetValue(unsafeBitCast(sizeVal, to: AXValue.self), .cgSize, &size)
        guard gotPos && gotSize else { return nil }
        return CGRect(origin: origin, size: size)
    }

    // MARK: - Guarded Cmd-Drag Reordering

    private func applyMinimalDragReorder(targetOrder: [String]) -> Bool {
        guard AXIsProcessTrusted(), targetOrder.count > 1 else { return false }

        let targetSet = Set(targetOrder)
        let currentItems = lastDiscoveredItems.filter {
            !$0.isPinnedByMacOS && !$0.frame.isEmpty && targetSet.contains($0.id)
        }
        let currentOrder = currentItems.map(\.id)
        let moves = MenuBarMovePlanner.planMoves(current: currentOrder, target: targetOrder)
        guard !moves.isEmpty else { return false }

        let frameByID = Dictionary(
            currentItems.map { ($0.id, $0.frame) },
            uniquingKeysWith: { first, _ in first }
        )

        let originalCursor = CGEvent(source: nil)?.location
        CGAssociateMouseAndMouseCursorPosition(0)
        defer {
            if let originalCursor {
                CGWarpMouseCursorPosition(originalCursor)
            }
            CGAssociateMouseAndMouseCursorPosition(1)
        }

        var movedAny = false
        for step in moves {
            guard let sourceFrame = frameByID[step.item] else { continue }
            let startPoint = CGPoint(x: sourceFrame.midX, y: sourceFrame.midY)

            let destinationPoint: CGPoint
            if let anchorID = step.before, let anchorFrame = frameByID[anchorID] {
                destinationPoint = CGPoint(x: max(8, anchorFrame.minX - 6), y: anchorFrame.midY)
            } else if let rightmost = currentItems.last?.frame {
                destinationPoint = CGPoint(x: rightmost.maxX + 6, y: rightmost.midY)
            } else {
                continue
            }

            if performTaggedCommandDrag(from: startPoint, to: destinationPoint) {
                movedAny = true
            }
        }

        return movedAny
    }

    private func performTaggedCommandDrag(from start: CGPoint, to end: CGPoint) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }

        guard let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true),
              let mouseDown = CGEvent(
                mouseEventSource: source,
                mouseType: .leftMouseDown,
                mouseCursorPosition: start,
                mouseButton: .left
              ),
              let mouseUp = CGEvent(
                mouseEventSource: source,
                mouseType: .leftMouseUp,
                mouseCursorPosition: end,
                mouseButton: .left
              ),
              let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false) else {
            return false
        }

        cmdDown.flags = .maskCommand
        mouseDown.flags = .maskCommand
        mouseDown.setIntegerValueField(.eventSourceUserData, value: MenuBarPopupTracker.syntheticClickEventTag)
        mouseUp.flags = .maskCommand
        mouseUp.setIntegerValueField(.eventSourceUserData, value: MenuBarPopupTracker.syntheticClickEventTag)

        CGWarpMouseCursorPosition(start)
        usleep(35_000)
        cmdDown.post(tap: .cghidEventTap)
        usleep(25_000)
        mouseDown.post(tap: .cghidEventTap)
        usleep(35_000)

        for step in 1...Self.dragStepCount {
            let t = CGFloat(step) / CGFloat(Self.dragStepCount)
            let point = CGPoint(
                x: start.x + (end.x - start.x) * t,
                y: start.y + (end.y - start.y) * t
            )
            if let drag = CGEvent(
                mouseEventSource: source,
                mouseType: .leftMouseDragged,
                mouseCursorPosition: point,
                mouseButton: .left
            ) {
                drag.flags = .maskCommand
                drag.setIntegerValueField(.eventSourceUserData, value: MenuBarPopupTracker.syntheticClickEventTag)
                drag.post(tap: .cghidEventTap)
            }
            usleep(18_000)
        }

        usleep(35_000)
        mouseUp.post(tap: .cghidEventTap)
        usleep(25_000)
        cmdUp.post(tap: .cghidEventTap)
        return true
    }

    private func postTaggedSyntheticClick(at point: CGPoint) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(
                mouseEventSource: source,
                mouseType: .leftMouseDown,
                mouseCursorPosition: point,
                mouseButton: .left
              ),
              let up = CGEvent(
                mouseEventSource: source,
                mouseType: .leftMouseUp,
                mouseCursorPosition: point,
                mouseButton: .left
              ) else {
            return false
        }

        down.setIntegerValueField(.eventSourceUserData, value: MenuBarPopupTracker.syntheticClickEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: MenuBarPopupTracker.syntheticClickEventTag)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    // MARK: - Window & Backoff Helpers

    private func currentPopupWindowIDs(forPID pid: pid_t) -> Set<CGWindowID> {
        guard let rawList = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
                as? [[String: Any]] else {
            return []
        }

        let statusLayer = Int(CGWindowLevelForKey(.statusWindow))
        var result = Set<CGWindowID>()
        for entry in rawList {
            guard let ownerPID = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  ownerPID == pid else {
                continue
            }
            guard let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  layer >= statusLayer else {
                continue
            }
            guard let frame = MenuBarTrayWindowScanner.windowBounds(from: entry),
                  frame.height > 44 else {
                continue
            }
            if let windowID = MenuBarTrayGeometry.safeWindowID(entry[kCGWindowNumber as String]) {
                result.insert(windowID)
            }
        }
        return result
    }

    private func isPIDInBackoff(_ pid: pid_t) -> Bool {
        guard let expiry = unresponsivePIDs[pid] else { return false }
        if Date() >= expiry {
            unresponsivePIDs.removeValue(forKey: pid)
            return false
        }
        return true
    }

    private func markPIDUnresponsive(_ pid: pid_t) {
        unresponsivePIDs[pid] = Date().addingTimeInterval(Self.unresponsiveBackoffSeconds)
    }

    private func isLookupInFailedCache(_ itemID: String) -> Bool {
        guard let expiry = failedLookupExpiry[itemID] else { return false }
        if Date() >= expiry {
            failedLookupExpiry.removeValue(forKey: itemID)
            return false
        }
        return true
    }

    private func recordFailedLookup(_ itemID: String) {
        failedLookupExpiry[itemID] = Date().addingTimeInterval(Self.failedLookupTTLSeconds)
    }

    private func pruneExpiredBackoffs() {
        let now = Date()
        unresponsivePIDs = unresponsivePIDs.filter { $0.value > now }
        failedLookupExpiry = failedLookupExpiry.filter { $0.value > now }
    }

    private func remainingAXDecrement(_ budget: inout Int) {
        budget = max(0, budget - 1)
    }
}
