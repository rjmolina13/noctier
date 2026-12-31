// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation

/// Visibility tier for an item managed by the Menu Bar Tray.
enum MenuBarTraySection: String, CaseIterable, Codable, Sendable {
    case alwaysShown
    case hidden
    case alwaysHidden
}

/// User-selected engine preference for managing menu bar items.
enum MenuBarTrayEngineMode: String, CaseIterable, Codable, Sendable {
    case auto
    case dividersOnly
    case fullOrganizer
}

/// Concrete runtime engine currently active on this macOS version and permission level.
enum MenuBarTrayEffectiveEngine: String, Equatable, Sendable {
    case dividersLegacy
    case dividersBounded27
    case organizer27
    case organizerLegacy
}

/// Positioning policy for the secondary menu bar popup ("Ice Bar").
enum MenuBarIceBarLocation: String, CaseIterable, Codable, Sendable {
    case dynamic
    case leftOfScreen
    case rightOfScreen
    case mousePointer
    case trayIcon
}

/// Visual glyph style for the primary Menu Bar Tray toggle status item.
enum MenuBarTrayToggleStyle: String, CaseIterable, Codable, Sendable {
    case chevron
    case dots
    case lines
    case grid
    case tray
    case customSymbol
    case customImage
}

/// Built-in macOS Control Center and menu bar system items.
enum MenuBarTraySystemItemKind: String, CaseIterable, Codable, Sendable {
    // Manageable Control Center system items (indices 0...8).
    case wifi
    case bluetooth
    case sound
    case battery
    case keyboardBrightness
    case display
    case screenMirroring
    case focus
    case nowPlaying

    // Additional recognized macOS system items.
    case userSwitcher
    case screenCapture
    case spotlight
    case siri
    case timeMachine
    case inputSource
    case vpn
    case accessibilityShortcuts
    case hearing
    case stageManager
    case screenTime

    // Pinned macOS system items that cannot be hidden or reordered by third-party tools.
    case clock
    case controlCenter

    var isPinnedByMacOS: Bool {
        switch self {
        case .clock, .controlCenter:
            return true
        case .wifi, .bluetooth, .sound, .battery, .keyboardBrightness,
             .display, .screenMirroring, .focus, .nowPlaying,
             .userSwitcher, .screenCapture, .spotlight, .siri, .timeMachine, .inputSource,
             .vpn, .accessibilityShortcuts, .hearing, .stageManager, .screenTime:
            return false
        }
    }

    var controlCenterIndex: Int? {
        switch self {
        case .wifi: return 0
        case .bluetooth: return 1
        case .sound: return 2
        case .battery: return 3
        case .keyboardBrightness: return 4
        case .display: return 5
        case .screenMirroring: return 6
        case .focus: return 7
        case .nowPlaying: return 8
        case .userSwitcher, .screenCapture, .spotlight, .siri, .timeMachine, .inputSource,
             .vpn, .accessibilityShortcuts, .hearing, .stageManager, .screenTime,
             .clock, .controlCenter:
            return nil
        }
    }

    var symbolName: String {
        switch self {
        case .wifi: return "wifi"
        case .bluetooth: return "antenna.radiowaves.left.and.right"
        case .sound: return "speaker.wave.2.fill"
        case .battery: return "battery.100"
        case .keyboardBrightness: return "light.max"
        case .display: return "sun.max"
        case .screenMirroring: return "rectangle.on.rectangle"
        case .focus: return "moon.fill"
        case .nowPlaying: return "play.circle"
        case .userSwitcher: return "person.crop.circle"
        case .screenCapture: return "camera.viewfinder"
        case .spotlight: return "magnifyingglass"
        case .siri: return "sparkles"
        case .timeMachine: return "clock.arrow.circlepath"
        case .inputSource: return "globe"
        case .vpn: return "network.badge.shield.half.filled"
        case .accessibilityShortcuts: return "accessibility"
        case .hearing: return "ear"
        case .stageManager: return "squares.leading.rectangle"
        case .screenTime: return "hourglass"
        case .clock: return "clock"
        case .controlCenter: return "switch.2"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .screenCapture:
            return "com.apple.screenshot.launcher"
        case .spotlight:
            return "com.apple.Spotlight"
        case .siri:
            return "com.apple.Siri"
        case .timeMachine, .vpn:
            return "com.apple.systemuiserver"
        case .inputSource:
            return "com.apple.TextInputMenuAgent"
        case .wifi, .bluetooth, .sound, .battery, .keyboardBrightness,
             .display, .screenMirroring, .focus, .nowPlaying,
             .userSwitcher, .accessibilityShortcuts, .hearing,
             .stageManager, .screenTime, .clock, .controlCenter:
            return "com.apple.controlcenter"
        }
    }

    var displayName: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .bluetooth: return "Bluetooth"
        case .sound: return "Sound"
        case .battery: return "Battery"
        case .keyboardBrightness: return "Keyboard Brightness"
        case .display: return "Display"
        case .screenMirroring: return "Screen Mirroring"
        case .focus: return "Focus"
        case .nowPlaying: return "Now Playing"
        case .userSwitcher: return "Fast User Switching"
        case .screenCapture: return "Screenshot Toolbar"
        case .spotlight: return "Spotlight"
        case .siri: return "Siri"
        case .timeMachine: return "Time Machine"
        case .inputSource: return "Input Source"
        case .vpn: return "VPN"
        case .accessibilityShortcuts: return "Accessibility"
        case .hearing: return "Hearing"
        case .stageManager: return "Stage Manager"
        case .screenTime: return "Screen Time"
        case .clock: return "Clock"
        case .controlCenter: return "Control Center"
        }
    }

    /// Matches a window or accessibility item owned by macOS Control Center / SystemUIServer /
    /// MenuBarAgent or standalone macOS menu bar agents to its canonical system item kind.
    /// Returns `nil` for third-party applications.
    static func match(
        ownerName: String,
        title: String,
        bundleIdentifier: String?,
        axIdentifier: String? = nil
    ) -> MenuBarTraySystemItemKind? {
        let normalizedBundle = bundleIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let normalizedOwner = ownerName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let systemBundles: Set<String> = [
            "com.apple.controlcenter",
            "com.apple.systemuiserver",
            "com.apple.menubaragent",
            "com.apple.screenshot.launcher",
            "com.apple.screencaptureui",
            "com.apple.spotlight",
            "com.apple.siri",
            "com.apple.textinputmenuagent",
            "com.apple.textinputswitcher"
        ]
        let systemOwners: Set<String> = [
            "control center",
            "controlcenter",
            "systemuiserver",
            "menubaragent",
            "menu bar agent",
            "screenshot",
            "screencaptureui",
            "spotlight",
            "siri",
            "textinputmenuagent",
            "textinputswitcher"
        ]

        let isSystemOwner: Bool
        if let normalizedBundle, !normalizedBundle.isEmpty {
            isSystemOwner = systemBundles.contains(normalizedBundle)
        } else {
            isSystemOwner = systemOwners.contains(normalizedOwner)
        }

        guard isSystemOwner else { return nil }

        // Direct bundle or owner identification for dedicated standalone macOS menu bar agents.
        if let normalizedBundle, !normalizedBundle.isEmpty {
            switch normalizedBundle {
            case "com.apple.screenshot.launcher", "com.apple.screencaptureui":
                return .screenCapture
            case "com.apple.spotlight":
                return .spotlight
            case "com.apple.siri":
                return .siri
            case "com.apple.textinputmenuagent", "com.apple.textinputswitcher":
                return .inputSource
            default:
                break
            }
        } else {
            switch normalizedOwner {
            case "screenshot", "screencaptureui":
                return .screenCapture
            case "spotlight":
                return .spotlight
            case "siri":
                return .siri
            case "textinputmenuagent", "textinputswitcher":
                return .inputSource
            default:
                break
            }
        }

        func compactNormalize(_ value: String?) -> String {
            guard let value else { return "" }
            return value
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: "\u{2010}", with: "")
                .replacingOccurrences(of: "\u{2011}", with: "")
                .replacingOccurrences(of: "\u{2012}", with: "")
                .replacingOccurrences(of: "\u{2013}", with: "")
                .replacingOccurrences(of: "_", with: "")
                .replacingOccurrences(of: " ", with: "")
        }

        let compactTitle = compactNormalize(title)
        let compactAX = compactNormalize(axIdentifier)
        let surfaces = [compactTitle, compactAX].filter { !$0.isEmpty }
        guard !surfaces.isEmpty else {
            return nil
        }

        let rawTokens: Set<String> = {
            var tokens = Set<String>()
            for raw in [title, axIdentifier ?? ""] {
                let parts = raw.lowercased().split { !$0.isLetter && !$0.isNumber }
                for part in parts {
                    tokens.insert(String(part))
                }
            }
            return tokens
        }()

        func containsAny(_ needles: [String]) -> Bool {
            for surface in surfaces {
                for needle in needles where surface.contains(needle) {
                    return true
                }
            }
            return false
        }

        if containsAny(["timemachine", "backup"]) {
            return .timeMachine
        }
        if containsAny(["clock", "datetime", "dateandtime"]) {
            return .clock
        }
        if containsAny(["wifi", "airport"]) {
            return .wifi
        }
        if containsAny(["bluetooth"]) {
            return .bluetooth
        }
        if containsAny(["sound", "audio", "volume"]) {
            return .sound
        }
        if containsAny(["battery", "power"]) {
            return .battery
        }
        if containsAny(["keyboardbrightness", "keyboardbacklight"]) {
            return .keyboardBrightness
        }
        if containsAny(["screenshot", "screencapture"]) {
            return .screenCapture
        }
        if containsAny(["screenmirroring", "airplay"]) {
            return .screenMirroring
        }
        if containsAny(["screentime"]) {
            return .screenTime
        }
        if containsAny(["stagemanager"]) {
            return .stageManager
        }
        if containsAny(["display", "brightness"]) {
            return .display
        }
        if containsAny(["focus", "donotdisturb"])
            || surfaces.contains("dnd")
            || rawTokens.contains("dnd") {
            return .focus
        }
        if containsAny(["nowplaying"]) {
            return .nowPlaying
        }
        if containsAny(["spotlight"]) {
            return .spotlight
        }
        if containsAny(["siri"]) {
            return .siri
        }
        if containsAny(["textinput", "inputsource", "keyboardlayout"]) {
            return .inputSource
        }
        if containsAny(["vpn"]) {
            return .vpn
        }
        if containsAny(["accessibility"]) {
            return .accessibilityShortcuts
        }
        if containsAny(["hearing"]) {
            return .hearing
        }
        if containsAny(["userswitcher", "fastuserswitching", "account", "user"]) {
            return .userSwitcher
        }
        if containsAny(["bentobox", "controlcenter"]) {
            return .controlCenter
        }

        return nil
    }
}

/// Snapshot model representing one status item discovered in the macOS menu bar.
struct MenuBarTrayItem: Identifiable, Equatable, Hashable, Codable, Sendable {
    let id: String
    let bundleIdentifier: String?
    let ownerName: String
    let title: String
    let axIdentifier: String?
    let slotIndex: Int
    let pid: pid_t
    let windowID: CGWindowID?
    let frame: CGRect
    let isSystemItem: Bool
    let systemKind: MenuBarTraySystemItemKind?
    let isPinnedByMacOS: Bool
    var section: MenuBarTraySection
    var displayName: String
    var symbolName: String

    private enum CodingKeys: String, CodingKey {
        case id
        case bundleIdentifier
        case ownerName
        case title
        case axIdentifier
        case slotIndex
        case pid
        case windowID
        case frame
        case isSystemItem
        case systemKind
        case isPinnedByMacOS
        case section
        case displayName
        case symbolName
    }

    init(
        id: String,
        bundleIdentifier: String?,
        ownerName: String,
        title: String,
        pid: pid_t,
        windowID: CGWindowID?,
        frame: CGRect,
        isSystemItem: Bool,
        systemKind: MenuBarTraySystemItemKind?,
        isPinnedByMacOS: Bool,
        section: MenuBarTraySection,
        displayName: String,
        symbolName: String,
        axIdentifier: String? = nil,
        slotIndex: Int = 0
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.ownerName = ownerName
        self.title = title
        self.axIdentifier = axIdentifier
        self.slotIndex = slotIndex
        self.pid = pid
        self.windowID = windowID
        self.frame = frame
        self.isSystemItem = isSystemItem
        self.systemKind = systemKind
        self.isPinnedByMacOS = isPinnedByMacOS
        self.section = section
        self.displayName = displayName
        self.symbolName = symbolName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        ownerName = try container.decode(String.self, forKey: .ownerName)
        title = try container.decode(String.self, forKey: .title)
        axIdentifier = try container.decodeIfPresent(String.self, forKey: .axIdentifier)
        slotIndex = try container.decodeIfPresent(Int.self, forKey: .slotIndex) ?? 0
        pid = try container.decode(pid_t.self, forKey: .pid)
        windowID = try container.decodeIfPresent(CGWindowID.self, forKey: .windowID)
        frame = try container.decode(CGRect.self, forKey: .frame)
        isSystemItem = try container.decode(Bool.self, forKey: .isSystemItem)
        systemKind = try container.decodeIfPresent(MenuBarTraySystemItemKind.self, forKey: .systemKind)
        isPinnedByMacOS = try container.decode(Bool.self, forKey: .isPinnedByMacOS)
        section = try container.decode(MenuBarTraySection.self, forKey: .section)
        displayName = try container.decode(String.self, forKey: .displayName)
        symbolName = try container.decode(String.self, forKey: .symbolName)
    }

    /// Produces a deterministic identifier that remains stable across app relaunches and PID changes.
    static func stableID(
        bundleIdentifier: String?,
        ownerName: String,
        title: String,
        systemKind: MenuBarTraySystemItemKind?
    ) -> String {
        if let systemKind {
            return "system:\(systemKind.rawValue)"
        }

        let cleanBundle = bundleIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let cleanOwner = ownerName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let cleanTitle = title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let base: String
        if let cleanBundle, !cleanBundle.isEmpty {
            base = "bundle:\(cleanBundle)"
        } else if !cleanOwner.isEmpty {
            base = "owner:\(cleanOwner)"
        } else {
            base = "owner:unknown"
        }

        if cleanTitle.isEmpty || cleanTitle == cleanOwner || cleanTitle == cleanBundle {
            return base
        }
        return "\(base)::\(cleanTitle)"
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(bundleIdentifier)
        hasher.combine(ownerName)
        hasher.combine(title)
        hasher.combine(axIdentifier)
        hasher.combine(slotIndex)
        hasher.combine(pid)
        hasher.combine(windowID)
        hasher.combine(frame.origin.x)
        hasher.combine(frame.origin.y)
        hasher.combine(frame.size.width)
        hasher.combine(frame.size.height)
        hasher.combine(isSystemItem)
        hasher.combine(systemKind)
        hasher.combine(isPinnedByMacOS)
        hasher.combine(section)
        hasher.combine(displayName)
        hasher.combine(symbolName)
    }
}

/// Pure, deterministic deduplication and multi-icon catalog builder combining
/// WindowServer (`CGWindowList`) and Accessibility (`AXExtrasMenuBar`) candidates.
enum MenuBarTrayItemCatalog {
    enum CandidateSource: Int, Equatable, Sendable {
        case cgWindow = 0
        case accessibility = 1
    }

    struct Candidate: Equatable, Sendable {
        let source: CandidateSource
        let bundleIdentifier: String?
        let ownerName: String
        let title: String
        let axIdentifier: String?
        let pid: pid_t
        let windowID: CGWindowID?
        let frame: CGRect
        let systemKind: MenuBarTraySystemItemKind?

        init(
            source: CandidateSource,
            bundleIdentifier: String?,
            ownerName: String,
            title: String,
            axIdentifier: String?,
            pid: pid_t,
            windowID: CGWindowID?,
            frame: CGRect,
            systemKind: MenuBarTraySystemItemKind?
        ) {
            self.source = source
            self.bundleIdentifier = bundleIdentifier
            self.ownerName = ownerName
            self.title = title
            self.axIdentifier = axIdentifier
            self.pid = pid
            self.windowID = windowID
            self.frame = frame
            self.systemKind = systemKind
        }
    }

    private struct MergedEntry {
        var bundleIdentifier: String?
        var ownerName: String
        var title: String
        var axIdentifier: String?
        var pid: pid_t
        var windowID: CGWindowID?
        var frame: CGRect
        var hasAXFrame: Bool
        var systemKind: MenuBarTraySystemItemKind?
        var isProxy: Bool
    }

    /// Returns `true` when a candidate is an anonymous macOS menu bar host/proxy window
    /// (`MenuBarAgent`, `ControlCenter`, or `SystemUIServer`) with no title and no matched system kind.
    static func isAnonymousSystemProxy(
        bundleIdentifier: String?,
        ownerName: String,
        title: String,
        systemKind: MenuBarTraySystemItemKind?
    ) -> Bool {
        guard systemKind == nil else { return false }
        guard title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }

        let normalizedBundle = bundleIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        let normalizedOwner = ownerName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let isProxyBundle = normalizedBundle == "com.apple.menubaragent"
            || normalizedBundle == "com.apple.controlcenter"
            || normalizedBundle == "com.apple.systemuiserver"
        let isProxyOwner = normalizedOwner == "menubaragent"
            || normalizedOwner == "menu bar agent"
            || normalizedOwner == "controlcenter"
            || normalizedOwner == "control center"
            || normalizedOwner == "systemuiserver"

        return isProxyBundle || (normalizedBundle.isEmpty && isProxyOwner)
    }

    /// Deduplicates CGWindow + Accessibility candidates spatially, resolves anonymous
    /// `MenuBarAgent`/`ControlCenter` proxy duplicates, and disambiguates multi-icon apps
    /// without ever collapsing distinct icons at different X positions.
    static func buildCatalog(
        candidates: [Candidate],
        savedSections: [String: MenuBarTraySection],
        dividerX: CGFloat?
    ) -> [MenuBarTrayItem] {
        // 1. Filter out degenerate frames.
        let validCandidates = candidates.filter { candidate in
            let f = candidate.frame
            return f.origin.x.isFinite
                && f.origin.y.isFinite
                && f.size.width.isFinite
                && f.size.height.isFinite
                && f.width > 0
                && f.height > 0
                && f.height <= 64
        }
        guard !validCandidates.isEmpty else { return [] }

        // 2. Sort richer candidates first so AX / identified records anchor spatial clusters.
        let prioritized = validCandidates.sorted { lhs, rhs in
            let lhsScore = richnessScore(of: lhs)
            let rhsScore = richnessScore(of: rhs)
            if lhsScore != rhsScore {
                return lhsScore > rhsScore
            }
            if abs(lhs.frame.minX - rhs.frame.minX) > 0.5 {
                return lhs.frame.minX < rhs.frame.minX
            }
            if lhs.pid != rhs.pid {
                return lhs.pid < rhs.pid
            }
            return (lhs.windowID ?? 0) < (rhs.windowID ?? 0)
        }

        // Spatial merge into unique physical icons.
        var clusters: [MergedEntry] = []
        clusters.reserveCapacity(prioritized.count)

        for candidate in prioritized {
            let candidateProxy = isAnonymousSystemProxy(
                bundleIdentifier: candidate.bundleIdentifier,
                ownerName: candidate.ownerName,
                title: candidate.title,
                systemKind: candidate.systemKind
            )

            var bestClusterIndex: Int?
            var bestDelta = CGFloat.greatestFiniteMagnitude
            for index in clusters.indices {
                if canSpatiallyMerge(clusters[index], with: candidate, candidateIsProxy: candidateProxy) {
                    let delta = abs(clusters[index].frame.midX - candidate.frame.midX)
                    if delta < bestDelta {
                        bestDelta = delta
                        bestClusterIndex = index
                    }
                }
            }

            if let targetIndex = bestClusterIndex {
                merge(candidate: candidate, candidateIsProxy: candidateProxy, into: &clusters[targetIndex])
            } else {
                clusters.append(
                    MergedEntry(
                        bundleIdentifier: candidate.bundleIdentifier,
                        ownerName: candidate.ownerName,
                        title: candidate.title,
                        axIdentifier: normalizedNonEmpty(candidate.axIdentifier),
                        pid: candidate.pid,
                        windowID: candidate.windowID,
                        frame: candidate.frame,
                        hasAXFrame: candidate.source == .accessibility && !candidate.frame.isEmpty,
                        systemKind: candidate.systemKind,
                        isProxy: candidateProxy
                    )
                )
            }
        }

        // 3. Sort physical icons left-to-right for deterministic grouping and ordinals.
        let orderedIcons = clusters.sorted { lhs, rhs in
            if abs(lhs.frame.minX - rhs.frame.minX) > 0.5 {
                return lhs.frame.minX < rhs.frame.minX
            }
            if lhs.ownerName != rhs.ownerName {
                return lhs.ownerName < rhs.ownerName
            }
            if lhs.title != rhs.title {
                return lhs.title < rhs.title
            }
            return (lhs.windowID ?? 0) < (rhs.windowID ?? 0)
        }

        // Group physical icons by baseID preserving left-to-right order within each group.
        var groupedIndicesByBaseID: [String: [Int]] = [:]
        var baseIDs: [String] = []
        baseIDs.reserveCapacity(orderedIcons.count)

        for (index, icon) in orderedIcons.enumerated() {
            let baseID: String
            if let axID = icon.axIdentifier, axID.hasPrefix("vorssaint:monitor") {
                baseID = axID
            } else {
                baseID = MenuBarTrayItem.stableID(
                    bundleIdentifier: icon.bundleIdentifier,
                    ownerName: icon.ownerName,
                    title: icon.title,
                    systemKind: icon.systemKind
                )
            }
            baseIDs.append(baseID)
            groupedIndicesByBaseID[baseID, default: []].append(index)
        }

        // Precompute whether each multi-icon group has unique non-empty axIdentifier slugs.
        var groupUsesUniqueAXSlug: [String: Bool] = [:]
        var slugByIconIndex: [Int: String] = [:]
        for (baseID, indices) in groupedIndicesByBaseID where indices.count >= 2 {
            var slugs: [String] = []
            slugs.reserveCapacity(indices.count)
            var allValid = true
            for iconIdx in indices {
                guard let rawAX = normalizedNonEmpty(orderedIcons[iconIdx].axIdentifier) else {
                    allValid = false
                    break
                }
                let slug = slugifyAXIdentifier(rawAX)
                guard !slug.isEmpty else {
                    allValid = false
                    break
                }
                slugs.append(slug)
            }
            if allValid && Set(slugs).count == indices.count {
                groupUsesUniqueAXSlug[baseID] = true
                for (offset, iconIdx) in indices.enumerated() {
                    slugByIconIndex[iconIdx] = slugs[offset]
                }
            } else {
                groupUsesUniqueAXSlug[baseID] = false
            }
        }

        // Construct final MenuBarTrayItem snapshots.
        var result: [MenuBarTrayItem] = []
        result.reserveCapacity(orderedIcons.count)

        for (iconIdx, icon) in orderedIcons.enumerated() {
            let baseID = baseIDs[iconIdx]
            let groupIndices = groupedIndicesByBaseID[baseID] ?? [iconIdx]
            let idxInGroup = groupIndices.firstIndex(of: iconIdx) ?? 0
            let isStillProxy = isAnonymousSystemProxy(
                bundleIdentifier: icon.bundleIdentifier,
                ownerName: icon.ownerName,
                title: icon.title,
                systemKind: icon.systemKind
            )

            let cleanOwner = icon.ownerName.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayOwner = cleanOwner.isEmpty ? "Unknown" : cleanOwner
            let cleanTitle = icon.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanBundle = icon.bundleIdentifier?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() ?? ""
            let distinctTitle: String
            if !cleanTitle.isEmpty
                && cleanTitle.lowercased() != displayOwner.lowercased()
                && cleanTitle.lowercased() != cleanBundle {
                distinctTitle = cleanTitle
            } else {
                distinctTitle = ""
            }

            let finalID: String
            let slotIndex: Int
            let displayName: String

            let isVorssaintMonitor = icon.axIdentifier?.hasPrefix("vorssaint:monitor") == true
            let isHostedSystemControl = isSystemHost(
                bundleIdentifier: icon.bundleIdentifier,
                ownerName: icon.ownerName
            )
            if groupIndices.count == 1 {
                finalID = baseID
                slotIndex = 0
                if isVorssaintMonitor {
                    displayName = cleanTitle.isEmpty ? "Noctier Monitor" : cleanTitle
                } else if let systemKind = icon.systemKind {
                    displayName = systemKind.displayName
                } else if isStillProxy {
                    displayName = "System Item (1)"
                } else if isHostedSystemControl && !distinctTitle.isEmpty {
                    displayName = distinctTitle
                } else if !distinctTitle.isEmpty {
                    displayName = "\(displayOwner) (\(distinctTitle))"
                } else {
                    displayName = displayOwner
                }
            } else {
                slotIndex = idxInGroup
                if groupUsesUniqueAXSlug[baseID] == true, let slug = slugByIconIndex[iconIdx] {
                    finalID = "\(baseID)::\(slug)"
                    if let systemKind = icon.systemKind {
                        displayName = "\(systemKind.displayName) (\(idxInGroup + 1))"
                    } else if isStillProxy {
                        displayName = "System Item (\(idxInGroup + 1))"
                    } else if let rawAX = icon.axIdentifier, let humanLabel = humanReadableAXLabel(rawAX) {
                        displayName = "\(displayOwner) (\(humanLabel))"
                    } else {
                        displayName = "\(displayOwner) (\(idxInGroup + 1))"
                    }
                } else {
                    finalID = "\(baseID)#\(idxInGroup + 1)"
                    if let systemKind = icon.systemKind {
                        displayName = "\(systemKind.displayName) (\(idxInGroup + 1))"
                    } else if isStillProxy {
                        displayName = "System Item (\(idxInGroup + 1))"
                    } else {
                        displayName = "\(displayOwner) (\(idxInGroup + 1))"
                    }
                }
            }

            let isPinned = icon.systemKind?.isPinnedByMacOS ?? false
            let section: MenuBarTraySection
            if isPinned {
                section = .alwaysShown
            } else if let saved = savedSections[finalID] {
                section = saved
            } else if idxInGroup == 0, let legacySaved = savedSections[baseID] {
                section = legacySaved
            } else if let dividerX, icon.frame.midX < dividerX {
                section = .hidden
            } else {
                section = .alwaysShown
            }

            let isSystem = icon.systemKind != nil
                || isStillProxy
                || cleanBundle.hasPrefix("com.apple.")
            let symbolName: String
            if isVorssaintMonitor {
                symbolName = "chart.xyaxis.line"
            } else if let systemKind = icon.systemKind {
                symbolName = systemKind.symbolName
            } else if isStillProxy {
                symbolName = "menubar.rectangle"
            } else {
                symbolName = "app.fill"
            }

            result.append(
                MenuBarTrayItem(
                    id: finalID,
                    bundleIdentifier: icon.bundleIdentifier,
                    ownerName: displayOwner,
                    title: icon.title,
                    pid: icon.pid,
                    windowID: icon.windowID,
                    frame: icon.frame,
                    isSystemItem: isSystem,
                    systemKind: icon.systemKind,
                    isPinnedByMacOS: isPinned,
                    section: section,
                    displayName: displayName,
                    symbolName: symbolName,
                    axIdentifier: icon.axIdentifier,
                    slotIndex: slotIndex
                )
            )
        }

        return result.sorted { lhs, rhs in
            if abs(lhs.frame.minX - rhs.frame.minX) > 0.5 {
                return lhs.frame.minX < rhs.frame.minX
            }
            return lhs.id < rhs.id
        }
    }

    // MARK: - Private Catalog Helpers

    private static func richnessScore(of candidate: Candidate) -> Int {
        let isProxy = isAnonymousSystemProxy(
            bundleIdentifier: candidate.bundleIdentifier,
            ownerName: candidate.ownerName,
            title: candidate.title,
            systemKind: candidate.systemKind
        )
        var score = 0
        if !isProxy { score += 1_000 }
        if candidate.systemKind != nil { score += 500 }
        if candidate.source == .accessibility { score += 200 }
        if normalizedNonEmpty(candidate.axIdentifier) != nil { score += 100 }
        if !candidate.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { score += 50 }
        if let bundle = normalizedNonEmpty(candidate.bundleIdentifier)?.lowercased(),
           bundle != "com.apple.menubaragent" {
            score += 25
        }
        if candidate.windowID != nil { score += 10 }
        return score
    }

    private static func isSystemHost(bundleIdentifier: String?, ownerName: String) -> Bool {
        let bundle = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if bundle == "com.apple.menubaragent" || bundle == "com.apple.controlcenter" {
            return true
        }
        if bundle.isEmpty {
            let owner = ownerName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return owner == "menubaragent"
                || owner == "menu bar agent"
                || owner == "controlcenter"
                || owner == "control center"
        }
        return false
    }

    private static func canSpatiallyMerge(
        _ entry: MergedEntry,
        with candidate: Candidate,
        candidateIsProxy: Bool
    ) -> Bool {
        guard abs(entry.frame.midX - candidate.frame.midX) <= 6.0 else {
            return false
        }
        if let k1 = entry.systemKind, let k2 = candidate.systemKind, k1 != k2 {
            return false
        }
        if entry.pid == candidate.pid {
            return true
        }
        if let b1 = normalizedNonEmpty(entry.bundleIdentifier)?.lowercased(),
           let b2 = normalizedNonEmpty(candidate.bundleIdentifier)?.lowercased(),
           b1 == b2 {
            return true
        }
        if entry.isProxy || candidateIsProxy {
            return true
        }
        if isSystemHost(bundleIdentifier: entry.bundleIdentifier, ownerName: entry.ownerName)
            || isSystemHost(bundleIdentifier: candidate.bundleIdentifier, ownerName: candidate.ownerName) {
            return true
        }
        return false
    }

    private static func merge(
        candidate: Candidate,
        candidateIsProxy: Bool,
        into entry: inout MergedEntry
    ) {
        let candidateAXID = normalizedNonEmpty(candidate.axIdentifier)
        let mergedWindowID = entry.windowID ?? candidate.windowID

        if entry.isProxy && !candidateIsProxy {
            let preferredFrame: CGRect
            let preferredHasAX: Bool
            if candidate.source == .accessibility && !candidate.frame.isEmpty {
                preferredFrame = candidate.frame
                preferredHasAX = true
            } else if entry.hasAXFrame && !entry.frame.isEmpty {
                preferredFrame = entry.frame
                preferredHasAX = true
            } else {
                preferredFrame = candidate.frame
                preferredHasAX = candidate.source == .accessibility
            }

            entry = MergedEntry(
                bundleIdentifier: candidate.bundleIdentifier,
                ownerName: candidate.ownerName,
                title: candidate.title,
                axIdentifier: candidateAXID ?? entry.axIdentifier,
                pid: candidate.pid,
                windowID: candidate.windowID ?? mergedWindowID,
                frame: preferredFrame,
                hasAXFrame: preferredHasAX,
                systemKind: candidate.systemKind ?? entry.systemKind,
                isProxy: false
            )
            return
        }

        entry.windowID = mergedWindowID

        if !entry.hasAXFrame && candidate.source == .accessibility && !candidate.frame.isEmpty {
            entry.frame = candidate.frame
            entry.hasAXFrame = true
        }

        if !candidateIsProxy {
            if normalizedNonEmpty(entry.bundleIdentifier) == nil,
               let candBundle = normalizedNonEmpty(candidate.bundleIdentifier) {
                entry.bundleIdentifier = candBundle
            }
            if entry.ownerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || entry.ownerName == "Unknown" {
                let candOwner = candidate.ownerName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !candOwner.isEmpty {
                    entry.ownerName = candOwner
                }
            }
            if entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let candTitle = candidate.title.trimmingCharacters(in: .whitespacesAndNewlines)
                if !candTitle.isEmpty {
                    entry.title = candTitle
                }
            }
        }

        if entry.axIdentifier == nil, let candidateAXID {
            entry.axIdentifier = candidateAXID
        }

        if entry.systemKind == nil {
            entry.systemKind = candidate.systemKind ?? MenuBarTraySystemItemKind.match(
                ownerName: entry.ownerName,
                title: entry.title,
                bundleIdentifier: entry.bundleIdentifier,
                axIdentifier: entry.axIdentifier
            )
        }

        entry.isProxy = isAnonymousSystemProxy(
            bundleIdentifier: entry.bundleIdentifier,
            ownerName: entry.ownerName,
            title: entry.title,
            systemKind: entry.systemKind
        )
    }

    private static func normalizedNonEmpty(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func slugifyAXIdentifier(_ raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var slug = ""
        slug.reserveCapacity(lower.count)
        var lastWasDash = false
        for scalar in lower.unicodeScalars {
            let isAllowed = (scalar.value >= 97 && scalar.value <= 122)
                || (scalar.value >= 48 && scalar.value <= 57)
                || scalar == "."
                || scalar == "_"
            if isAllowed {
                slug.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash && !slug.isEmpty {
                slug.append("-")
                lastWasDash = true
            }
        }
        while slug.hasSuffix("-") {
            slug.removeLast()
        }
        return slug
    }

    private static func humanReadableAXLabel(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("item-")
            || lower.hasPrefix("_ns:")
            || lower.hasPrefix("nsstatusitem")
            || lower.hasPrefix("com.apple.") {
            return nil
        }
        if UUID(uuidString: trimmed) != nil {
            return nil
        }
        if trimmed.allSatisfy({ $0.isNumber || $0 == "-" || $0 == "_" }) {
            return nil
        }
        return trimmed
    }
}

/// Another menu bar manager detected on the system that may conflict with Menu Bar Tray.
struct MenuBarTrayConflictApp: Identifiable, Equatable, Sendable {
    let id: String
    let bundleIdentifier: String
    let name: String
    let isRunning: Bool

    init(bundleIdentifier: String, name: String, isRunning: Bool) {
        self.id = bundleIdentifier
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.isRunning = isRunning
    }

    init(id: String, bundleIdentifier: String, name: String, isRunning: Bool) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.isRunning = isRunning
    }
}

/// Unified interface implemented by both the zero-permission Divider backend and the Full Organizer backend.
protocol MenuBarTrayBackend: AnyObject {
    var effectiveEngine: MenuBarTrayEffectiveEngine { get }
    var isHidden: Bool { get }
    var supportsThreeTierLayout: Bool { get }
    var supportsItemCatalog: Bool { get }
    var onToggleRequested: (() -> Void)? { get set }
    var onSecondaryClick: (() -> Void)? { get set }
    var onHoverToggleRequested: (() -> Void)? { get set }
    var onScrollToggleRequested: ((CGFloat) -> Void)? { get set }
    var toggleButtonFrame: CGRect? { get }

    func start()
    func stop()
    func setHidden(_ hidden: Bool, animated: Bool)
    func toggle(animated: Bool)
    func setAlwaysHiddenEnabled(_ enabled: Bool)
    func updateToggleStyle(_ style: MenuBarTrayToggleStyle, customSymbol: String, customImagePath: String)
    func discoverItems(savedSections: [String: MenuBarTraySection]) -> [MenuBarTrayItem]
    func applySectionAssignments(
        _ assignments: [String: MenuBarTraySection],
        order: [MenuBarTraySection: [String]]
    ) -> Bool
    func reorderItems(in section: MenuBarTraySection, orderedIDs: [String]) -> Bool
    func activateItem(_ item: MenuBarTrayItem) -> Bool
    func resetAfterWake()
}

extension MenuBarTrayBackend {
    func reorderItems(in section: MenuBarTraySection, orderedIDs: [String]) -> Bool {
        false
    }
}

/// Longest Increasing Subsequence (LIS) minimal-move planner for reordering menu bar items
/// with the fewest possible drag operations.
enum MenuBarMovePlanner {
    struct MoveStep: Equatable, Sendable {
        let item: String
        let before: String?
    }

    /// Computes a minimal sequence of single-item moves that transforms the relative order of
    /// shared items in `current` into `target`. Items present in only one list are ignored.
    static func planMoves(current: [String], target: [String]) -> [MoveStep] {
        var currentUnique: [String] = []
        var currentSet = Set<String>()
        currentUnique.reserveCapacity(current.count)
        for item in current where currentSet.insert(item).inserted {
            currentUnique.append(item)
        }

        var desired: [String] = []
        var desiredSet = Set<String>()
        desired.reserveCapacity(target.count)
        for item in target where currentSet.contains(item) && desiredSet.insert(item).inserted {
            desired.append(item)
        }

        guard desired.count > 1 else { return [] }

        let existing = currentUnique.filter { desiredSet.contains($0) }
        if existing == desired {
            return []
        }

        var targetRank: [String: Int] = [:]
        targetRank.reserveCapacity(desired.count)
        for (index, item) in desired.enumerated() {
            targetRank[item] = index
        }

        let ranks = existing.compactMap { targetRank[$0] }
        let lisIndices = longestIncreasingSubsequenceIndices(ranks)
        var keepSet = Set<String>()
        keepSet.reserveCapacity(lisIndices.count)
        for idx in lisIndices {
            keepSet.insert(existing[idx])
        }

        // Emitting moves from right to left guarantees the anchor (`desired[i + 1]`)
        // is already in its final relative position before `desired[i]` is placed ahead of it.
        var moves: [MoveStep] = []
        moves.reserveCapacity(desired.count - keepSet.count)
        for index in stride(from: desired.count - 1, through: 0, by: -1) {
            let item = desired[index]
            if keepSet.contains(item) {
                continue
            }
            let anchor: String? = (index + 1 < desired.count) ? desired[index + 1] : nil
            moves.append(MoveStep(item: item, before: anchor))
        }

        return moves
    }

    private static func longestIncreasingSubsequenceIndices(_ values: [Int]) -> [Int] {
        guard !values.isEmpty else { return [] }

        var tailIndices: [Int] = []
        tailIndices.reserveCapacity(values.count)
        var predecessor = Array(repeating: -1, count: values.count)

        for i in values.indices {
            let value = values[i]
            var low = 0
            var high = tailIndices.count
            while low < high {
                let mid = (low + high) / 2
                if values[tailIndices[mid]] < value {
                    low = mid + 1
                } else {
                    high = mid
                }
            }

            if low > 0 {
                predecessor[i] = tailIndices[low - 1]
            }
            if low == tailIndices.count {
                tailIndices.append(i)
            } else {
                tailIndices[low] = i
            }
        }

        var result: [Int] = []
        result.reserveCapacity(tailIndices.count)
        var cursor = tailIndices.last ?? -1
        while cursor >= 0 {
            result.append(cursor)
            cursor = predecessor[cursor]
        }
        result.reverse()
        return result
    }
}

/// Detects other running menu bar manager utilities that can conflict with status item layout.
enum MenuBarConflictDetector {
    private struct KnownConflict {
        let bundleIdentifier: String
        let name: String
    }

    private static let knownManagers: [KnownConflict] = [
        KnownConflict(bundleIdentifier: "com.surteesstudios.Bartender", name: "Bartender"),
        KnownConflict(bundleIdentifier: "com.jordanbaird.Ice", name: "Ice"),
        KnownConflict(bundleIdentifier: "com.teddychan.Ice", name: "Ice 2"),
        KnownConflict(bundleIdentifier: "com.cavaldos.Ice", name: "Ice 2"),
        KnownConflict(bundleIdentifier: "com.stonerl.Thaw", name: "Thaw"),
        KnownConflict(bundleIdentifier: "com.dwarvesv.minimalbar", name: "Hidden Bar"),
        KnownConflict(bundleIdentifier: "com.mortennn.Dozer", name: "Dozer"),
        KnownConflict(bundleIdentifier: "com.hyperboost.Barbee", name: "Barbee")
    ]

    static func detect(runningBundleIDs: Set<String>? = nil) -> [MenuBarTrayConflictApp] {
        let activeIDs: Set<String>
        if let runningBundleIDs {
            activeIDs = Set(runningBundleIDs.map { $0.lowercased() })
        } else {
            let bundleIDs = NSWorkspace.shared.runningApplications.compactMap {
                $0.bundleIdentifier?.lowercased()
            }
            activeIDs = Set(bundleIDs)
        }

        let matches = knownManagers.compactMap { manager -> MenuBarTrayConflictApp? in
            guard activeIDs.contains(manager.bundleIdentifier.lowercased()) else { return nil }
            return MenuBarTrayConflictApp(
                bundleIdentifier: manager.bundleIdentifier,
                name: manager.name,
                isRunning: true
            )
        }

        return matches.sorted { lhs, rhs in
            if lhs.name != rhs.name {
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            return lhs.bundleIdentifier < rhs.bundleIdentifier
        }
    }
}

/// Pure display geometry, macOS 27 bounded-spacer math, and safe WindowServer cast helpers.
enum MenuBarTrayGeometry {
    static let minimumSpacerWidth: CGFloat = 24
    static let halfWidthSafetyMargin: CGFloat = 48
    static let defaultMaxSpacers: Int = 6
    static let legacyHiddenDividerWidth: CGFloat = 10_000

    struct SpacerPlan: Equatable, Sendable {
        let count: Int
        let perSpacerWidth: CGFloat
        let totalWidth: CGFloat
    }

    /// Returns `true` on macOS 27.0 and later, where `MenuBarAgent` evicts single status items
    /// exceeding half display width and exposes `MenuBarClientCore`.
    static func isMacOS27OrLater(
        version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> Bool {
        version.majorVersion >= 27
    }

    /// Plans a bounded chain of `NSStatusItem` spacers for macOS 27+ so each individual spacer
    /// stays strictly below `floor(screenWidth / 2) - 48` (clamped to `>= 24`) and respects
    /// right-of-notch room on notched displays without triggering system overflow eviction.
    static func boundedSpacerPlan(
        screenWidth: CGFloat,
        notchWidth: CGFloat,
        dividerX: CGFloat?,
        maxSpacers: Int = 6
    ) -> SpacerPlan {
        guard screenWidth > 0, maxSpacers > 0 else {
            return SpacerPlan(count: 0, perSpacerWidth: 0, totalWidth: 0)
        }

        let clampedNotch = max(0, min(notchWidth, screenWidth * 0.5))
        let halfLimit = floor(screenWidth / 2.0) - halfWidthSafetyMargin
        let strictPerSpacerMax: CGFloat
        if halfLimit > minimumSpacerWidth {
            strictPerSpacerMax = floor(halfLimit - 1.0)
        } else {
            strictPerSpacerMax = minimumSpacerWidth
        }

        let perSpacerCap: CGFloat
        let desiredTotalSpan: CGFloat

        if clampedNotch > 0 {
            let rightStripWidth = max(minimumSpacerWidth, floor((screenWidth - clampedNotch) / 2.0))
            let notchSafeCap = max(minimumSpacerWidth, rightStripWidth - halfWidthSafetyMargin)
            perSpacerCap = min(strictPerSpacerMax, notchSafeCap)

            let notchRightEdge = (screenWidth + clampedNotch) / 2.0
            if let dividerX {
                let clampedDividerX = min(max(0, dividerX), screenWidth)
                if clampedDividerX > notchRightEdge + minimumSpacerWidth {
                    desiredTotalSpan = floor(clampedDividerX - notchRightEdge)
                } else {
                    desiredTotalSpan = perSpacerCap
                }
            } else {
                desiredTotalSpan = max(minimumSpacerWidth, rightStripWidth - minimumSpacerWidth)
            }
        } else {
            perSpacerCap = strictPerSpacerMax
            if let dividerX {
                let clampedDividerX = min(max(minimumSpacerWidth, dividerX), screenWidth)
                desiredTotalSpan = floor(clampedDividerX)
            } else {
                desiredTotalSpan = floor(screenWidth)
            }
        }

        let maxReach = perSpacerCap * CGFloat(maxSpacers)
        let clampedTotalTarget = min(max(minimumSpacerWidth, desiredTotalSpan), maxReach)
        let neededCount = max(1, min(maxSpacers, Int(ceil(clampedTotalTarget / perSpacerCap))))
        let rawPerSpacer = floor(clampedTotalTarget / CGFloat(neededCount))
        let perSpacerWidth = min(perSpacerCap, max(minimumSpacerWidth, rawPerSpacer))
        let totalWidth = perSpacerWidth * CGFloat(neededCount)

        return SpacerPlan(
            count: neededCount,
            perSpacerWidth: perSpacerWidth,
            totalWidth: totalWidth
        )
    }

    /// Computes a shortened divider or spacer width when macOS clamps the available menu bar room.
    static func shortenClampedWidth(
        currentWidth: CGFloat,
        availableWidth: CGFloat,
        margin: CGFloat = 16
    ) -> CGFloat {
        let safeMargin = max(0, margin)
        let maxFit = max(0, floor(availableWidth - safeMargin))
        return max(0, min(currentWidth, maxFit))
    }

    /// Safely converts a `CGWindowListCopyWindowInfo` window number to `CGWindowID` (`UInt32`),
    /// rejecting macOS 26/27 64-bit proxy identifiers, booleans, floats, and zero/negative values.
    static func safeWindowID(_ rawValue: Any?) -> CGWindowID? {
        guard let rawValue else { return nil }
        if rawValue is Bool { return nil }
        if let number = rawValue as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() || CFNumberIsFloatType(number) {
                return nil
            }
        }

        if let id = rawValue as? CGWindowID {
            return id > 0 ? id : nil
        }
        if let value = rawValue as? Int {
            guard value > 0, let exact = CGWindowID(exactly: value) else { return nil }
            return exact
        }
        if let value = rawValue as? Int64 {
            guard value > 0, let exact = CGWindowID(exactly: value) else { return nil }
            return exact
        }
        if let value = rawValue as? UInt {
            guard value > 0, let exact = CGWindowID(exactly: value) else { return nil }
            return exact
        }
        if let value = rawValue as? UInt64 {
            guard value > 0, let exact = CGWindowID(exactly: value) else { return nil }
            return exact
        }
        if let number = rawValue as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return nil
            }
            if CFNumberIsFloatType(number) {
                return nil
            }
            let signed = number.int64Value
            guard signed > 0, let exact = CGWindowID(exactly: signed) else { return nil }
            return exact
        }
        return nil
    }

    /// Safely extracts the `CGDirectDisplayID` for an `NSScreen`, falling back to `CGMainDisplayID()`.
    static func safeDisplayID(for screen: NSScreen) -> CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        if let raw = screen.deviceDescription[key],
           let exact = safeWindowID(raw) {
            return CGDirectDisplayID(exact)
        }
        return CGMainDisplayID()
    }

    /// Detects whether a notchless display is currently covered by a fullscreen app or Space,
    /// where the top menu bar strip is hidden and overlays should yield.
    static func isNotchlessFullscreen(
        screenFrame: CGRect,
        visibleFrame: CGRect,
        hasNotch: Bool,
        frontmostWindowFrame: CGRect?
    ) -> Bool {
        guard !hasNotch, !screenFrame.isEmpty else { return false }

        if let frontmost = frontmostWindowFrame {
            guard !frontmost.isEmpty else { return false }
            return frontmost.insetBy(dx: -1, dy: -1).contains(screenFrame)
        }

        let topHidden = abs(screenFrame.maxY - visibleFrame.maxY) < 1.0
        let heightMatches = abs(screenFrame.height - visibleFrame.height) < 1.0
        let widthMatches = abs(screenFrame.width - visibleFrame.width) < 1.0
        return topHidden && heightMatches && widthMatches
    }

    /// Computes the horizontal camera housing cutout width for a display, or `0` on notchless screens.
    static func notchWidth(for screen: NSScreen) -> CGFloat {
        guard let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea,
              !left.isEmpty, !right.isEmpty else {
            return 0
        }
        let gap = right.minX - left.maxX
        return max(0, gap)
    }
}
