// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI

/// Instant keyboard-driven searchable menu bar item picker panel.
final class MenuBarSearchPanel: NSObject {
    static let shared = MenuBarSearchPanel()

    private(set) var isVisible: Bool = false

    private var panel: SearchFloatingPanel?
    private var model: MenuBarSearchPanelModel?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var captureTask: Task<Void, Never>?

    private static let panelWidth: CGFloat = 440
    private static let panelHeight: CGFloat = 340

    private override init() {
        super.init()
    }

    /// Toggles the searchable menu bar picker open or closed.
    func toggle(items: [MenuBarTrayItem],
                liveCapture: Bool,
                onActivate: @escaping (MenuBarTrayItem) -> Void) {
        if isVisible {
            hide()
        } else {
            show(items: items, liveCapture: liveCapture, onActivate: onActivate)
        }
    }

    /// Presents the searchable picker centered below the menu bar on the active display.
    func show(items: [MenuBarTrayItem],
              liveCapture: Bool,
              onActivate: @escaping (MenuBarTrayItem) -> Void) {
        tearDownMonitorsAndTasks()

        let initialIcons = MenuBarTrayCapture.captureBatch(
            items: items,
            liveCaptureEnabled: liveCapture,
            monochrome: false
        )

        let searchModel = MenuBarSearchPanelModel(
            items: items,
            icons: initialIcons,
            liveCapture: liveCapture,
            onActivate: { [weak self] selected in
                self?.hide()
                onActivate(selected)
            }
        )
        self.model = searchModel

        let rootView = MenuBarSearchContentView(model: searchModel)
        let hostingView = NSHostingView(rootView: rootView)

        let screen = activeScreen()
        let screenFrame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)

        let size = CGSize(
            width: min(Self.panelWidth, max(280, screenFrame.width - 32)),
            height: min(Self.panelHeight, max(200, visibleFrame.height - 64))
        )
        let x = screenFrame.midX - (size.width / 2.0)
        let rawY = visibleFrame.maxY - size.height - 44
        let y = max(visibleFrame.minY + 16, rawY)
        let frame = CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)

        let floatingPanel = ensurePanel(frame: frame)
        floatingPanel.onEscape = { [weak self] in self?.hide() }
        floatingPanel.contentView = hostingView
        floatingPanel.setFrame(frame, display: true)

        NSApp.activate()
        floatingPanel.makeKeyAndOrderFront(nil)

        isVisible = true
        installMonitors()

        if liveCapture {
            captureTask = Task { @MainActor [weak self, weak searchModel] in
                let captured = await MenuBarTrayCapture.captureLiveThumbnailsAsync(
                    for: items,
                    monochrome: false
                )
                guard !Task.isCancelled else { return }
                guard let self, self.isVisible, let searchModel, !captured.isEmpty else { return }
                searchModel.mergeIcons(captured)
            }
        }
    }

    /// Closes the search picker, removes event monitors, cancels capture work,
    /// and frees transient capture images.
    func hide() {
        tearDownMonitorsAndTasks()

        panel?.orderOut(nil)
        panel?.contentView = nil
        model = nil
        MenuBarTrayCapture.clearTransientCaptures()
        isVisible = false
    }

    /// Pure deterministic filter supporting case-insensitive prefix, substring,
    /// and subsequence fuzzy matching across `displayName`, `ownerName`, `title`,
    /// and `bundleIdentifier`, prioritizing prefix matches.
    static func filter(items: [MenuBarTrayItem], query: String) -> [MenuBarTrayItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return items }

        let needle = trimmed.lowercased()
        var scored: [(item: MenuBarTrayItem, score: Int, index: Int)] = []
        scored.reserveCapacity(items.count)

        for (index, item) in items.enumerated() {
            let score = matchScore(for: item, needle: needle)
            if score > 0 {
                scored.append((item: item, score: score, index: index))
            }
        }

        scored.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.index < rhs.index
        }

        return scored.map(\.item)
    }

    // MARK: - Scoring Helpers

    private static func matchScore(for item: MenuBarTrayItem, needle: String) -> Int {
        let fields: [(text: String, weight: Int)] = [
            (item.displayName.lowercased(), 40),
            (item.ownerName.lowercased(), 30),
            (item.title.lowercased(), 20),
            ((item.bundleIdentifier ?? "").lowercased(), 10)
        ]

        var best = 0
        for field in fields where !field.text.isEmpty {
            let score: Int
            if field.text == needle {
                score = 400 + field.weight
            } else if field.text.hasPrefix(needle) {
                score = 300 + field.weight
            } else if field.text.contains(needle) {
                score = 200 + field.weight
            } else if let spanPenalty = fuzzySubsequencePenalty(haystack: field.text, needle: needle) {
                score = max(1, 100 + field.weight - spanPenalty)
            } else {
                score = 0
            }
            if score > best {
                best = score
            }
        }
        return best
    }

    private static func fuzzySubsequencePenalty(haystack: String, needle: String) -> Int? {
        var haystackIndex = haystack.startIndex
        var needleIndex = needle.startIndex
        var firstMatchOffset: Int?
        var lastMatchOffset = 0
        var currentOffset = 0

        while haystackIndex < haystack.endIndex && needleIndex < needle.endIndex {
            if haystack[haystackIndex] == needle[needleIndex] {
                if firstMatchOffset == nil {
                    firstMatchOffset = currentOffset
                }
                lastMatchOffset = currentOffset
                needleIndex = needle.index(after: needleIndex)
            }
            haystackIndex = haystack.index(after: haystackIndex)
            currentOffset += 1
        }

        guard needleIndex == needle.endIndex, let start = firstMatchOffset else {
            return nil
        }

        let span = max(0, (lastMatchOffset - start + 1) - needle.count)
        return min(80, span)
    }

    // MARK: - Private Window & Event Management

    private func ensurePanel(frame: CGRect) -> SearchFloatingPanel {
        if let existing = panel {
            return existing
        }
        let created = SearchFloatingPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        created.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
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

    private func activeScreen() -> NSScreen? {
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
            if let eventWindow = event.window, eventWindow === panel {
                return event
            }
            if event.window == nil && panel.frame.contains(NSEvent.mouseLocation) {
                return event
            }
            self.hide()
            return event
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible, let model = self.model else {
                return event
            }
            switch event.keyCode {
            case 53: // Escape
                self.hide()
                return nil
            case 126: // Up arrow
                model.moveSelection(delta: -1)
                return nil
            case 125: // Down arrow
                model.moveSelection(delta: 1)
                return nil
            case 36, 76: // Return / Keypad Enter
                model.activateSelected()
                return nil
            default:
                return event
            }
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

private final class SearchFloatingPanel: OverlayPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

// MARK: - SwiftUI State & View

private final class MenuBarSearchPanelModel: ObservableObject {
    @Published var query: String = "" {
        didSet {
            recomputeFiltered()
        }
    }
    @Published private(set) var filteredItems: [MenuBarTrayItem]
    @Published var selectedIndex: Int = 0
    @Published var icons: [String: NSImage]

    let allItems: [MenuBarTrayItem]
    let liveCapture: Bool
    private let onActivate: (MenuBarTrayItem) -> Void

    init(items: [MenuBarTrayItem],
         icons: [String: NSImage],
         liveCapture: Bool,
         onActivate: @escaping (MenuBarTrayItem) -> Void) {
        self.allItems = items
        self.filteredItems = items
        self.icons = icons
        self.liveCapture = liveCapture
        self.onActivate = onActivate
    }

    func recomputeFiltered() {
        filteredItems = MenuBarSearchPanel.filter(items: allItems, query: query)
        if filteredItems.isEmpty {
            selectedIndex = 0
        } else {
            selectedIndex = min(max(0, selectedIndex), filteredItems.count - 1)
        }
    }

    func moveSelection(delta: Int) {
        guard !filteredItems.isEmpty else {
            selectedIndex = 0
            return
        }
        let next = selectedIndex + delta
        selectedIndex = min(max(0, next), filteredItems.count - 1)
    }

    func activateSelected() {
        guard filteredItems.indices.contains(selectedIndex) else { return }
        onActivate(filteredItems[selectedIndex])
    }

    func activate(_ item: MenuBarTrayItem) {
        onActivate(item)
    }

    func mergeIcons(_ updates: [String: NSImage]) {
        for (id, image) in updates {
            icons[id] = image
        }
    }
}

private struct MenuBarSearchContentView: View {
    @ObservedObject var model: MenuBarSearchPanelModel
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var searchFocused: Bool
    @State private var hoveredID: String?

    var body: some View {
        VStack(spacing: 0) {
            searchHeader

            Rectangle()
                .fill(PanelSurface.border(for: colorScheme))
                .frame(height: 1)

            resultsArea
        }
        .background(searchSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PanelSurface.border(for: colorScheme), lineWidth: 1)
        )
        .onAppear {
            DispatchQueue.main.async {
                searchFocused = true
            }
        }
    }

    private var searchHeader: some View {
        let strings = FeatureStrings.menuBarTray(l10n.language)
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(strings.searchPlaceholder, text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(.primary)
                .focused($searchFocused)

            if !model.query.isEmpty {
                Button {
                    model.query = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    @ViewBuilder
    private var resultsArea: some View {
        let strings = FeatureStrings.menuBarTray(l10n.language)
        if model.filteredItems.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "menubar.rectangle")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(.secondary)
                Text(strings.searchEmpty)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(20)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(model.filteredItems.enumerated()), id: \.element.id) { index, item in
                            resultRow(for: item, index: index, isSelected: index == model.selectedIndex)
                                .id(item.id)
                        }
                    }
                    .padding(6)
                }
                .onChange(of: model.selectedIndex) { _, newIndex in
                    guard model.filteredItems.indices.contains(newIndex) else { return }
                    let targetID = model.filteredItems[newIndex].id
                    withAnimation(.easeOut(duration: 0.10)) {
                        proxy.scrollTo(targetID, anchor: .center)
                    }
                }
            }
        }
    }

    private func resultRow(for item: MenuBarTrayItem, index: Int, isSelected: Bool) -> some View {
        let icon = model.icons[item.id] ?? MenuBarTrayCapture.icon(
            for: item,
            liveCaptureEnabled: model.liveCapture,
            monochrome: false
        )
        let showSubtitle = !item.ownerName.isEmpty
            && item.ownerName.caseInsensitiveCompare(item.displayName) != .orderedSame

        return Button {
            model.selectedIndex = index
            model.activate(item)
        } label: {
            HStack(spacing: 10) {
                Image(nsImage: icon)
                    .interpolation(.high)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 18, height: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.displayName)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if showSubtitle {
                        Text(item.ownerName)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                sectionBadge(for: item.section)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(rowBackground(isSelected: isSelected, isHovered: hoveredID == item.id))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.65) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredID = item.id
                model.selectedIndex = index
            } else if hoveredID == item.id {
                hoveredID = nil
            }
        }
    }

    private func rowBackground(isSelected: Bool, isHovered: Bool) -> Color {
        if isSelected {
            return colorScheme == .light
                ? Color.accentColor.opacity(0.16)
                : Color.accentColor.opacity(0.28)
        }
        if isHovered {
            return colorScheme == .light
                ? Color.black.opacity(0.06)
                : Color.white.opacity(0.09)
        }
        return Color.clear
    }

    private func sectionBadge(for section: MenuBarTraySection) -> some View {
        let strings = FeatureStrings.menuBarTray(l10n.language)
        let label: String
        let foreground: Color
        let fill: Color

        switch section {
        case .alwaysShown:
            label = strings.sectionAlwaysShown
            foreground = PanelMetricColor.green(for: colorScheme)
            fill = foreground.opacity(colorScheme == .light ? 0.14 : 0.20)
        case .hidden:
            label = strings.sectionHidden
            foreground = PanelMetricColor.orange(for: colorScheme)
            fill = foreground.opacity(colorScheme == .light ? 0.14 : 0.20)
        case .alwaysHidden:
            label = strings.sectionAlwaysHidden
            foreground = colorScheme == .light ? Color(white: 0.28) : Color(white: 0.82)
            fill = colorScheme == .light ? Color.black.opacity(0.08) : Color.white.opacity(0.12)
        }

        return Text(label)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
            )
    }

    @ViewBuilder
    private var searchSurface: some View {
#if compiler(>=6.2)
        if #available(macOS 26.0, *), LiquidGlassSupport.isSupported, !reduceTransparency {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.clear)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(PanelSurface.baseFill(for: colorScheme).opacity(colorScheme == .light ? 0.42 : 0.50))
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
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(colorScheme == .light ? Color(nsColor: .windowBackgroundColor) : Color(white: 0.14))
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(PanelSurface.baseFill(for: colorScheme).opacity(colorScheme == .light ? 0.62 : 0.72))
            }
        }
    }
}
