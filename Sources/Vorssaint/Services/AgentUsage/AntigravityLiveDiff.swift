// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Bounded, in-memory diff item extracted from an Antigravity file edit tool call.
/// Never persisted to disk.
struct AntigravityDiffItem: Identifiable, Equatable, Sendable {
    struct DiffLine: Identifiable, Equatable, Sendable {
        enum Kind: String, Equatable, Sendable {
            case context
            case added
            case removed
            case header
        }

        let id: Int
        let kind: Kind
        let oldLineNumber: Int?
        let newLineNumber: Int?
        let text: String
    }

    let id: String
    let fileName: String
    let filePath: String
    let addedLines: Int
    let removedLines: Int
    let previewLines: [DiffLine]
    let truncated: Bool
}

/// Pure bounded diff extractor for Antigravity file edit tool calls.
enum AntigravityLiveDiff {
    static let maxFileBytes = 256 * 1024
    static let maxTotalBytes = 512 * 1024
    static let maxPreviewLines = 60
    static let contextLineRadius = 2
    private static let maxLCSCells = 250_000

    static let supportedTools: Set<String> = [
        "write_to_file",
        "replace_file_content",
        "multi_replace_file_content",
        "write_file",
        "edit_file"
    ]

    /// Extracts an in-memory diff preview for a supported tool call.
    /// `existingTotalBytes` tracks bytes currently held by retained diff previews
    /// so total retained memory stays bounded at `maxTotalBytes`.
    static func extract(
        toolName: String,
        args: [String: Any],
        id: String = UUID().uuidString,
        existingTotalBytes: Int = 0,
        readExistingFile: ((String) -> String?)? = nil
    ) -> AntigravityDiffItem? {
        guard supportedTools.contains(toolName) else { return nil }
        guard let filePath = firstString(in: args, keys: ["TargetFile", "Path", "FilePath"]),
              !filePath.isEmpty else {
            return nil
        }

        let remainingBudget = max(0, maxTotalBytes - existingTotalBytes)
        guard remainingBudget > 0 else { return nil }
        let effectiveCap = min(maxFileBytes, remainingBudget)
        let fileName = URL(fileURLWithPath: filePath).lastPathComponent

        var truncated = false
        var addedTotal = 0
        var removedTotal = 0
        var preview: [AntigravityDiffItem.DiffLine] = []
        var nextLineID = 0

        func appendPreview(kind: AntigravityDiffItem.DiffLine.Kind, oldNo: Int? = nil, newNo: Int? = nil, text: String) {
            if preview.count >= maxPreviewLines {
                truncated = true
                return
            }
            let clampedText: String
            if text.utf8.count > 400 {
                clampedText = truncateUTF8(text, maxBytes: 400).text
                truncated = true
            } else {
                clampedText = text
            }
            preview.append(
                AntigravityDiffItem.DiffLine(
                    id: nextLineID,
                    kind: kind,
                    oldLineNumber: oldNo,
                    newLineNumber: newNo,
                    text: clampedText
                )
            )
            nextLineID += 1
        }

        let chunks = extractChunks(toolName: toolName, args: args)
        if !chunks.isEmpty {
            var usedBytes = 0
            for chunk in chunks {
                if usedBytes >= effectiveCap {
                    truncated = true
                    break
                }
                let budgetLeft = effectiveCap - usedBytes
                let targetResult = truncateUTF8(chunk.target, maxBytes: budgetLeft)
                if targetResult.truncated { truncated = true }
                usedBytes += targetResult.text.utf8.count

                let replaceBudget = max(0, effectiveCap - usedBytes)
                let replaceResult = truncateUTF8(chunk.replacement, maxBytes: replaceBudget)
                if replaceResult.truncated { truncated = true }
                usedBytes += replaceResult.text.utf8.count

                let oldLines = splitLines(targetResult.text)
                let newLines = splitLines(replaceResult.text)
                let diff = computeDiff(
                    oldLines: oldLines,
                    newLines: newLines,
                    startOld: chunk.startLine ?? 1,
                    startNew: chunk.startLine ?? 1
                )
                addedTotal += diff.added
                removedTotal += diff.removed

                if chunks.count > 1 || chunk.startLine != nil {
                    let start = chunk.startLine ?? 1
                    appendPreview(
                        kind: .header,
                        text: "@@ -\(start),\(oldLines.count) +\(start),\(newLines.count) @@"
                    )
                }
                for line in diff.lines {
                    appendPreview(kind: line.kind, oldNo: line.oldLineNumber, newNo: line.newLineNumber, text: line.text)
                }
            }
        } else if let rawContent = firstString(in: args, keys: ["CodeContent", "Content"]) {
            let appendMode = (args["Append"] as? Bool) == true
            if appendMode {
                let capped = truncateUTF8(rawContent, maxBytes: effectiveCap)
                if capped.truncated { truncated = true }
                let newLines = splitLines(capped.text)
                addedTotal = newLines.count
                for (offset, text) in newLines.enumerated() {
                    appendPreview(kind: .added, newNo: offset + 1, text: text)
                }
            } else {
                let reader = readExistingFile ?? defaultReadFile
                let existingRaw = reader(filePath) ?? ""
                let oldCapped = truncateUTF8(existingRaw, maxBytes: effectiveCap / 2)
                if oldCapped.truncated { truncated = true }

                let newBudget = max(0, effectiveCap - oldCapped.text.utf8.count)
                let newCapped = truncateUTF8(rawContent, maxBytes: newBudget)
                if newCapped.truncated { truncated = true }

                let oldLines = splitLines(oldCapped.text)
                let newLines = splitLines(newCapped.text)
                let diff = computeDiff(oldLines: oldLines, newLines: newLines, startOld: 1, startNew: 1)
                addedTotal = diff.added
                removedTotal = diff.removed
                for line in diff.lines {
                    appendPreview(kind: line.kind, oldNo: line.oldLineNumber, newNo: line.newLineNumber, text: line.text)
                }
            }
        } else {
            return nil
        }

        guard addedTotal > 0 || removedTotal > 0 || !preview.isEmpty else {
            return nil
        }

        return AntigravityDiffItem(
            id: id,
            fileName: fileName,
            filePath: filePath,
            addedLines: addedTotal,
            removedLines: removedTotal,
            previewLines: preview,
            truncated: truncated
        )
    }

    static func approximateByteSize(_ item: AntigravityDiffItem) -> Int {
        var bytes = item.id.utf8.count + item.fileName.utf8.count + item.filePath.utf8.count
        for line in item.previewLines {
            bytes += line.text.utf8.count + 16
        }
        return bytes
    }

    // MARK: - Argument Parsing

    private struct Chunk {
        let target: String
        let replacement: String
        let startLine: Int?
    }

    private static func extractChunks(toolName: String, args: [String: Any]) -> [Chunk] {
        var chunks: [Chunk] = []

        if let rawChunks = args["ReplacementChunks"] as? [[String: Any]] {
            for entry in rawChunks {
                let target = firstString(in: entry, keys: ["TargetContent", "Target"]) ?? ""
                let replacement = firstString(in: entry, keys: ["ReplacementContent", "Replacement"]) ?? ""
                let startLine = entry["StartLine"] as? Int
                if !target.isEmpty || !replacement.isEmpty {
                    chunks.append(Chunk(target: target, replacement: replacement, startLine: startLine))
                }
            }
            if !chunks.isEmpty { return chunks }
        }

        if let rawEdits = args["Edits"] as? [[String: Any]] {
            for entry in rawEdits {
                let target = firstString(in: entry, keys: ["TargetContent", "Target"]) ?? ""
                let replacement = firstString(in: entry, keys: ["ReplacementContent", "Replacement"]) ?? ""
                let startLine = entry["StartLine"] as? Int
                if !target.isEmpty || !replacement.isEmpty {
                    chunks.append(Chunk(target: target, replacement: replacement, startLine: startLine))
                }
            }
            if !chunks.isEmpty { return chunks }
        }

        if toolName == "replace_file_content" || toolName == "edit_file" || toolName == "multi_replace_file_content" {
            let target = firstString(in: args, keys: ["TargetContent", "Target"])
            let replacement = firstString(in: args, keys: ["ReplacementContent", "Replacement"])
            if target != nil || replacement != nil {
                chunks.append(
                    Chunk(
                        target: target ?? "",
                        replacement: replacement ?? "",
                        startLine: args["StartLine"] as? Int
                    )
                )
            }
        }

        return chunks
    }

    private static func firstString(in dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let value = dict[key] as? String { return value }
        }
        return nil
    }

    // MARK: - Bounded File Reading & UTF-8 Truncation

    private static func defaultReadFile(_ path: String) -> String? {
        let url = URL(fileURLWithPath: path)
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true,
              values.isSymbolicLink != true,
              let handle = try? FileHandle(forReadingFrom: url) else {
            return nil
        }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maxFileBytes + 1) else { return nil }
        let slice = data.count > maxFileBytes ? data.prefix(maxFileBytes) : data
        return String(decoding: slice, as: UTF8.self)
    }

    private static func truncateUTF8(_ input: String, maxBytes: Int) -> (text: String, truncated: Bool) {
        if maxBytes <= 0 { return ("", !input.isEmpty) }
        let utf8 = input.utf8
        if utf8.count <= maxBytes { return (input, false) }
        var end = utf8.index(utf8.startIndex, offsetBy: maxBytes)
        while end > utf8.startIndex && (utf8[end] & 0xC0) == 0x80 {
            end = utf8.index(before: end)
        }
        let prefix = String(decoding: utf8[..<end], as: UTF8.self)
        return (prefix, true)
    }

    private static func splitLines(_ input: String) -> [String] {
        guard !input.isEmpty else { return [] }
        var lines = input.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    // MARK: - Bounded Line Diff

    private struct DiffResult {
        let lines: [AntigravityDiffItem.DiffLine]
        let added: Int
        let removed: Int
    }

    private static func computeDiff(
        oldLines: [String],
        newLines: [String],
        startOld: Int,
        startNew: Int
    ) -> DiffResult {
        if oldLines.isEmpty {
            let lines = newLines.enumerated().map { offset, text in
                AntigravityDiffItem.DiffLine(id: offset, kind: .added, oldLineNumber: nil, newLineNumber: startNew + offset, text: text)
            }
            return DiffResult(lines: lines, added: newLines.count, removed: 0)
        }
        if newLines.isEmpty {
            let lines = oldLines.enumerated().map { offset, text in
                AntigravityDiffItem.DiffLine(id: offset, kind: .removed, oldLineNumber: startOld + offset, newLineNumber: nil, text: text)
            }
            return DiffResult(lines: lines, added: 0, removed: oldLines.count)
        }

        // Trim matching prefix and suffix before running DP to stay fast and tight.
        var prefix = 0
        let minCount = min(oldLines.count, newLines.count)
        while prefix < minCount && oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }
        var oldEnd = oldLines.count
        var newEnd = newLines.count
        while oldEnd > prefix && newEnd > prefix && oldLines[oldEnd - 1] == newLines[newEnd - 1] {
            oldEnd -= 1
            newEnd -= 1
        }

        let midOld = Array(oldLines[prefix..<oldEnd])
        let midNew = Array(newLines[prefix..<newEnd])
        let midOldStart = startOld + prefix
        let midNewStart = startNew + prefix

        var raw: [AntigravityDiffItem.DiffLine] = []
        var added = 0
        var removed = 0
        var id = 0

        let leadStart = max(0, prefix - contextLineRadius)
        for index in leadStart..<prefix {
            raw.append(.init(id: id, kind: .context, oldLineNumber: startOld + index, newLineNumber: startNew + index, text: oldLines[index]))
            id += 1
        }

        if midOld.isEmpty && midNew.isEmpty {
            return DiffResult(lines: [], added: 0, removed: 0)
        }

        if midOld.count * midNew.count <= maxLCSCells {
            let rows = midOld.count
            let cols = midNew.count
            var table = Array(repeating: Array(repeating: 0, count: cols + 1), count: rows + 1)
            if rows > 0 && cols > 0 {
                for r in stride(from: rows - 1, through: 0, by: -1) {
                    for c in stride(from: cols - 1, through: 0, by: -1) {
                        if midOld[r] == midNew[c] {
                            table[r][c] = table[r + 1][c + 1] + 1
                        } else {
                            table[r][c] = max(table[r + 1][c], table[r][c + 1])
                        }
                    }
                }
            }
            var r = 0
            var c = 0
            while r < rows || c < cols {
                if r < rows && c < cols && midOld[r] == midNew[c] {
                    raw.append(.init(id: id, kind: .context, oldLineNumber: midOldStart + r, newLineNumber: midNewStart + c, text: midOld[r]))
                    r += 1
                    c += 1
                } else if r < rows && (c == cols || table[r + 1][c] >= table[r][c + 1]) {
                    raw.append(.init(id: id, kind: .removed, oldLineNumber: midOldStart + r, newLineNumber: nil, text: midOld[r]))
                    removed += 1
                    r += 1
                } else {
                    raw.append(.init(id: id, kind: .added, oldLineNumber: nil, newLineNumber: midNewStart + c, text: midNew[c]))
                    added += 1
                    c += 1
                }
                id += 1
            }
        } else {
            for (offset, text) in midOld.enumerated() {
                raw.append(.init(id: id, kind: .removed, oldLineNumber: midOldStart + offset, newLineNumber: nil, text: text))
                removed += 1
                id += 1
            }
            for (offset, text) in midNew.enumerated() {
                raw.append(.init(id: id, kind: .added, oldLineNumber: nil, newLineNumber: midNewStart + offset, text: text))
                added += 1
                id += 1
            }
        }

        let tailEnd = min(oldLines.count, oldEnd + contextLineRadius)
        for index in oldEnd..<tailEnd {
            let offsetFromEnd = index - oldEnd
            raw.append(.init(id: id, kind: .context, oldLineNumber: startOld + index, newLineNumber: startNew + newEnd + offsetFromEnd, text: oldLines[index]))
            id += 1
        }

        return DiffResult(lines: filterContext(raw), added: added, removed: removed)
    }

    /// Keeps only lines within `contextLineRadius` of a change line.
    private static func filterContext(_ lines: [AntigravityDiffItem.DiffLine]) -> [AntigravityDiffItem.DiffLine] {
        guard !lines.isEmpty else { return [] }
        var keep = Array(repeating: false, count: lines.count)
        for index in lines.indices where lines[index].kind == .added || lines[index].kind == .removed {
            let low = max(0, index - contextLineRadius)
            let high = min(lines.count - 1, index + contextLineRadius)
            for slot in low...high { keep[slot] = true }
        }
        return lines.enumerated().compactMap { keep[$0.offset] ? $0.element : nil }
    }
}
