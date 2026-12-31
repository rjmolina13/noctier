// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI

/// Floating secondary bar ("Ice Bar") positioned cleanly below the macOS menu bar
/// to display hidden menu bar items on demand.
final class MenuBarIceBarPanel: NSObject {
    static let shared = MenuBarIceBarPanel()

    private(set) var isVisible: Bool = false
    var onDidClose: (() -> Void)?

    private var panel: IceBarFloatingPanel?
    private var model: IceBarPanelModel?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var captureTask: Task<Void, Never>?

    private override init() {
        super.init()
    }

    /// Presents the Ice Bar below the menu bar at the requested location.
    func show(items: [MenuBarTrayItem],
              anchorRect: CGRect?,
              location: MenuBarIceBarLocation,
              liveCapture: Bool,
              monochrome: Bool,
              onActivate: @escaping (MenuBarTrayItem) -> Void,
              onMoveSection: @escaping (MenuBarTrayItem, MenuBarTraySection) -> Void,
              onOpenSettings: @escaping () -> Void) {
        tearDownMonitorsAndTasks()

        let initialIcons = MenuBarTrayCapture.captureBatch(
            items: items,
            liveCaptureEnabled: liveCapture,
            monochrome: monochrome
        )

        let panelModel = IceBarPanelModel(
            items: items,
            icons: initialIcons,
            liveCapture: liveCapture,
            monochrome: monochrome
        )
        self.model = panelModel

        let rootView = IceBarContentView(
            model: panelModel,
            onActivate: { [weak self] item in
                self?.hide()
                onActivate(item)
            },
            onMoveSection: { item, targetSection in
                onMoveSection(item, targetSection)
            },
            onOpenSettings: { [weak self] in
                self?.hide()
                onOpenSettings()
            }
        )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.layoutSubtreeIfNeeded()

        let screen = targetScreen(anchorRect: anchorRect, location: location)
        let screenFrame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
        let maxWidth = max(240, min(screenFrame.width - 16, 480))

        let fitting = hostingView.fittingSize
        let panelSize = CGSize(
            width: min(max(fitting.width, 160), maxWidth),
            height: max(fitting.height, 42)
        )

        let origin = Self.panelOrigin(
            panelSize: panelSize,
            anchorRect: anchorRect,
            location: location,
            screenVisibleFrame: visibleFrame,
            screenFrame: screenFrame,
            mouseLocation: NSEvent.mouseLocation
        )

        let floatingPanel = ensurePanel(frame: CGRect(origin: origin, size: panelSize))
        floatingPanel.onEscape = { [weak self] in self?.hide() }
        floatingPanel.contentView = hostingView
        floatingPanel.setFrame(CGRect(origin: origin, size: panelSize), display: true)
        floatingPanel.orderFrontRegardless()

        isVisible = true
        installMonitors()

        if liveCapture {
            captureTask = Task { @MainActor [weak self, weak panelModel] in
                let captured = await MenuBarTrayCapture.captureLiveThumbnailsAsync(
                    for: items,
                    monochrome: monochrome
                )
                guard !Task.isCancelled else { return }
                guard let self, self.isVisible, let panelModel, !captured.isEmpty else { return }
                panelModel.mergeIcons(captured)
            }
        }
    }

    /// Closes the Ice Bar, removes monitors, cancels capture work, and releases
    /// transient capture buffers.
    func hide() {
        let wasVisible = isVisible
        tearDownMonitorsAndTasks()

        panel?.orderOut(nil)
        panel?.contentView = nil
        model = nil
        MenuBarTrayCapture.clearTransientCaptures()
        isVisible = false

        if wasVisible {
            onDidClose?()
        }
    }

    /// Computes the clamped screen origin for the Ice Bar directly below the menu bar.
    ///
    /// Pure helper for deterministic layout and unit testing. Clamps horizontally
    /// within `screenFrame` using an 8 pt margin and places the bar 6 pt below
    /// `screenVisibleFrame.maxY`.
    static func panelOrigin(panelSize: CGSize,
                            anchorRect: CGRect?,
                            location: MenuBarIceBarLocation,
                            screenVisibleFrame: CGRect,
                            screenFrame: CGRect,
                            mouseLocation: CGPoint) -> CGPoint {
        MenuBarIceBarLayout.panelOrigin(
            panelSize: panelSize,
            anchorRect: anchorRect,
            location: location,
            screenVisibleFrame: screenVisibleFrame,
            screenFrame: screenFrame,
            mouseLocation: mouseLocation
        )
    }

    // MARK: - Private Window & Event Management

    private func ensurePanel(frame: CGRect) -> IceBarFloatingPanel {
        if let existing = panel {
            return existing
        }
        let created = IceBarFloatingPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        created.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = true
        created.hidesOnDeactivate = false
        created.isMovable = false
        created.isReleasedWhenClosed = false
        self.panel = created
        return created
    }

    private func targetScreen(anchorRect: CGRect?, location: MenuBarIceBarLocation) -> NSScreen? {
        if location == .mousePointer {
            let mouse = NSEvent.mouseLocation
            if let match = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
                return match
            }
        }
        if let anchorRect {
            let anchorCenter = CGPoint(x: anchorRect.midX, y: anchorRect.midY)
            if let match = NSScreen.screens.first(where: { $0.frame.contains(anchorCenter) }) {
                return match
            }
        }
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private func installMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.hide()
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self, self.isVisible, let panel = self.panel else {
                return event
            }
            if let eventWindow = event.window {
                // Keep open when clicking inside the Ice Bar or its active context menu.
                if eventWindow === panel || eventWindow.level == .popUpMenu {
                    return event
                }
            } else if panel.frame.contains(NSEvent.mouseLocation) {
                return event
            }
            self.hide()
            return event
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            if event.keyCode == 53 { // Escape
                self.hide()
                return nil
            }
            return event
        }
    }

    private func tearDownMonitorsAndTasks() {
        captureTask?.cancel()
        captureTask = nil

        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
    }
}

// MARK: - Private Panel Subclass

private final class IceBarFloatingPanel: OverlayPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

// MARK: - SwiftUI State & Content

private final class IceBarPanelModel: ObservableObject {
    @Published var items: [MenuBarTrayItem]
    @Published var icons: [String: NSImage]
    let liveCapture: Bool
    let monochrome: Bool

    init(items: [MenuBarTrayItem],
         icons: [String: NSImage],
         liveCapture: Bool,
         monochrome: Bool) {
        self.items = items
        self.icons = icons
        self.liveCapture = liveCapture
        self.monochrome = monochrome
    }

    func mergeIcons(_ updates: [String: NSImage]) {
        for (id, image) in updates {
            icons[id] = image
        }
    }
}

private struct IceBarContentView: View {
    @ObservedObject var model: IceBarPanelModel
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let onActivate: (MenuBarTrayItem) -> Void
    let onMoveSection: (MenuBarTrayItem, MenuBarTraySection) -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        let strings = FeatureStrings.menuBarTray(l10n.language)
        HStack(spacing: 6) {
            if model.items.isEmpty {
                emptyState(emptyText: strings.iceBarEmpty)
            } else {
                itemStrip
            }

            Rectangle()
                .fill(PanelSurface.border(for: colorScheme))
                .frame(width: 1, height: 18)

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(IceBarButtonStyle())
            .help(strings.openSettings)
            .accessibilityLabel(strings.openSettings)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 42)
        .background(iceBarSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PanelSurface.border(for: colorScheme), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(strings.iceBarTitle)
    }

    @ViewBuilder
    private func emptyState(emptyText: String) -> some View {
        HStack(spacing: 8) {
            Text(emptyText)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var itemStrip: some View {
        let strip = HStack(spacing: 4) {
            ForEach(model.items, id: \.id) { item in
                itemButton(for: item)
            }
        }

        if model.items.count > 12 {
            ScrollView(.horizontal, showsIndicators: false) {
                strip
            }
            .frame(maxWidth: 416)
        } else {
            strip
        }
    }

    private func itemButton(for item: MenuBarTrayItem) -> some View {
        let strings = FeatureStrings.menuBarTray(l10n.language)
        let image = model.icons[item.id] ?? MenuBarTrayCapture.icon(
            for: item,
            liveCaptureEnabled: model.liveCapture,
            monochrome: model.monochrome
        )

        return Button {
            onActivate(item)
        } label: {
            Image(nsImage: image)
                .interpolation(.high)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)
                .frame(width: 30, height: 30)
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(IceBarButtonStyle())
        .help(item.displayName)
        .accessibilityLabel(item.displayName)
        .contextMenu {
            if item.isPinnedByMacOS {
                Text(strings.pinnedByMacOS)
            }

            Button(strings.moveToAlwaysShown) {
                onMoveSection(item, .alwaysShown)
            }
            .disabled(item.isPinnedByMacOS || item.section == .alwaysShown)

            Button(strings.moveToHidden) {
                onMoveSection(item, .hidden)
            }
            .disabled(item.isPinnedByMacOS || item.section == .hidden)

            Button(strings.moveToAlwaysHidden) {
                onMoveSection(item, .alwaysHidden)
            }
            .disabled(item.isPinnedByMacOS || item.section == .alwaysHidden)

            Divider()

            Button(strings.openSettings) {
                onOpenSettings()
            }
        }
    }

    @ViewBuilder
    private var iceBarSurface: some View {
#if compiler(>=6.2)
        if #available(macOS 26.0, *), LiquidGlassSupport.isSupported, !reduceTransparency {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.clear)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(PanelSurface.baseFill(for: colorScheme).opacity(colorScheme == .light ? 0.30 : 0.42))
                )
        } else {
            fallbackSurface
        }
#else
        fallbackSurface
#endif
    }

    private var fallbackSurface: some View {
        ZStack {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(colorScheme == .light ? Color(nsColor: .windowBackgroundColor) : Color(white: 0.14))
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(PanelSurface.baseFill(for: colorScheme).opacity(colorScheme == .light ? 0.55 : 0.65))
            }
        }
    }
}

private struct IceBarButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(backgroundFill(isPressed: configuration.isPressed))
            )
            .onHover { hovering in
                isHovered = hovering
            }
    }

    private func backgroundFill(isPressed: Bool) -> Color {
        if isPressed {
            return colorScheme == .light ? Color.black.opacity(0.14) : Color.white.opacity(0.20)
        }
        if isHovered {
            return colorScheme == .light ? Color.black.opacity(0.08) : Color.white.opacity(0.12)
        }
        return Color.clear
    }
}
