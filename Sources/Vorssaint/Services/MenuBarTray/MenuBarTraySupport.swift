// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CoreGraphics
import Foundation

/// Pure persistence helpers for Menu Bar Tray section assignments and item
/// order (#1040), shared between the runtime service and standalone tests.
enum MenuBarTrayPersistence {
    static func loadSectionAssignments(
        from defaults: UserDefaults = .standard
    ) -> [String: MenuBarTraySection] {
        guard let raw = defaults.string(forKey: DefaultsKey.menuBarTraySectionAssignments),
              !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }

        var result: [String: MenuBarTraySection] = [:]
        result.reserveCapacity(decoded.count)
        for (itemID, sectionRaw) in decoded {
            guard !itemID.isEmpty, let section = MenuBarTraySection(rawValue: sectionRaw) else {
                continue
            }
            result[itemID] = section
        }
        return result
    }

    static func saveSectionAssignments(
        _ map: [String: MenuBarTraySection],
        to defaults: UserDefaults = .standard
    ) {
        var encodedMap: [String: String] = [:]
        encodedMap.reserveCapacity(map.count)
        for (itemID, section) in map where !itemID.isEmpty {
            encodedMap[itemID] = section.rawValue
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(encodedMap),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        defaults.set(json, forKey: DefaultsKey.menuBarTraySectionAssignments)
    }

    static func loadItemOrder(
        from defaults: UserDefaults = .standard
    ) -> [MenuBarTraySection: [String]] {
        guard let raw = defaults.string(forKey: DefaultsKey.menuBarTrayItemOrder),
              !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) else {
            return [:]
        }

        var result: [MenuBarTraySection: [String]] = [:]
        result.reserveCapacity(decoded.count)
        for (sectionRaw, ids) in decoded {
            guard let section = MenuBarTraySection(rawValue: sectionRaw) else {
                continue
            }
            var unique: [String] = []
            var seen = Set<String>()
            unique.reserveCapacity(ids.count)
            for id in ids where !id.isEmpty && seen.insert(id).inserted {
                unique.append(id)
            }
            result[section] = unique
        }
        return result
    }

    static func saveItemOrder(
        _ order: [MenuBarTraySection: [String]],
        to defaults: UserDefaults = .standard
    ) {
        var encodedMap: [String: [String]] = [:]
        encodedMap.reserveCapacity(order.count)
        for (section, ids) in order {
            var unique: [String] = []
            var seen = Set<String>()
            unique.reserveCapacity(ids.count)
            for id in ids where !id.isEmpty && seen.insert(id).inserted {
                unique.append(id)
            }
            encodedMap[section.rawValue] = unique
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(encodedMap),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        defaults.set(json, forKey: DefaultsKey.menuBarTrayItemOrder)
    }
}

/// Pure positioning math for the Floating Ice Bar panel.
enum MenuBarIceBarLayout {
    static func panelOrigin(
        panelSize: CGSize,
        anchorRect: CGRect?,
        location: MenuBarIceBarLocation,
        screenVisibleFrame: CGRect,
        screenFrame: CGRect,
        mouseLocation: CGPoint
    ) -> CGPoint {
        let horizontalMargin: CGFloat = 8
        let verticalOffset: CGFloat = 6

        let rawX: CGFloat
        switch location {
        case .leftOfScreen:
            rawX = screenFrame.minX + horizontalMargin
        case .rightOfScreen:
            rawX = screenFrame.maxX - panelSize.width - horizontalMargin
        case .mousePointer:
            rawX = mouseLocation.x - (panelSize.width / 2.0)
        case .trayIcon:
            if let anchorRect {
                rawX = anchorRect.midX - (panelSize.width / 2.0)
            } else {
                rawX = screenFrame.maxX - panelSize.width - horizontalMargin
            }
        case .dynamic:
            if let anchorRect {
                rawX = anchorRect.midX - (panelSize.width / 2.0)
            } else if mouseLocation.x >= screenFrame.minX && mouseLocation.x <= screenFrame.maxX {
                rawX = mouseLocation.x - (panelSize.width / 2.0)
            } else {
                rawX = screenFrame.midX - (panelSize.width / 2.0)
            }
        }

        let minX = screenFrame.minX + horizontalMargin
        let maxX = max(minX, screenFrame.maxX - panelSize.width - horizontalMargin)
        let clampedX = min(max(rawX, minX), maxX)

        let rawY = screenVisibleFrame.maxY - panelSize.height - verticalOffset
        let minY = screenFrame.minY + horizontalMargin
        let clampedY = max(minY, rawY)

        return CGPoint(x: clampedX, y: clampedY)
    }
}

/// Pure fuzzy/prefix filter for Menu Bar Search.
enum MenuBarSearchFilter {
    static func filter(items: [MenuBarTrayItem], query: String) -> [MenuBarTrayItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return items }
        let needle = trimmed.lowercased()

        var scored: [(item: MenuBarTrayItem, score: Int, index: Int)] = []
        scored.reserveCapacity(items.count)

        for (index, item) in items.enumerated() {
            let score = matchScore(for: item, needle: needle)
            if score > 0 {
                scored.append((item, score, index))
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
}
