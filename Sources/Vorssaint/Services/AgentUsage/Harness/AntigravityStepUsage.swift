// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SQLite3

/// Reads per-step token counts from Antigravity's local SQLite conversation
/// databases (`conversations/<conversationId>.db`) when `transcript.jsonl`
/// omits usage counters on a `PLANNER_RESPONSE` line.
enum AntigravityStepUsage {
    private static let maxMetadataBytes = 65_536
    private static let maxTokenCount = 1_000_000_000_000
    private static let plannerResponseStepType = 15
    private static let rootNames: Set<String> = ["antigravity", "antigravity-cli", "antigravity-ide"]

    /// Resolves `<root>/conversations/<conversationId>.db` from a transcript
    /// path such as `<root>/brain/<conversationId>/.system_generated/logs/transcript.jsonl`.
    static func databaseURL(transcriptFile: String) -> URL? {
        guard let info = AntigravityReader.conversationInfo(from: transcriptFile) else { return nil }
        let rootURL = URL(fileURLWithPath: info.root, isDirectory: true)
        let rootName = rootURL.lastPathComponent
        let conversationsURL = rootURL.appendingPathComponent("conversations", isDirectory: true)
        var isDirectory: ObjCBool = false
        let hasConversationsDir = FileManager.default.fileExists(atPath: conversationsURL.path, isDirectory: &isDirectory)
            && isDirectory.boolValue
        guard rootNames.contains(rootName) || hasConversationsDir else { return nil }
        guard isSafeConversationID(info.conversationId) else { return nil }
        return conversationsURL.appendingPathComponent("\(info.conversationId).db", isDirectory: false)
    }

    /// Reads token usage for `stepIndex` from the conversation DB paired with
    /// `transcriptFile`. Returns `nil` when the DB is absent, locked, or lacks
    /// valid metadata for that step.
    static func readTokens(transcriptFile: String, stepIndex: Int) -> AgentTokens? {
        guard stepIndex >= 0, let url = databaseURL(transcriptFile: transcriptFile) else { return nil }
        return readTokens(databaseURL: url, stepIndex: stepIndex)
    }

    /// Reads token usage for `stepIndex` from an explicit conversation DB URL.
    static func readTokens(databaseURL: URL, stepIndex: Int) -> AgentTokens? {
        guard stepIndex >= 0 else { return nil }
        let path = databaseURL.path
        var info = stat()
        guard stat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return nil }

        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard openReadOnly(path: path, db: &db) else { return nil }
        sqlite3_busy_timeout(db, 200)

        let query = "SELECT metadata FROM steps WHERE idx = ? AND step_type = ? AND length(metadata) <= ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int64(stmt, 1, Int64(stepIndex))
        sqlite3_bind_int64(stmt, 2, Int64(plannerResponseStepType))
        sqlite3_bind_int64(stmt, 3, Int64(maxMetadataBytes))
        guard sqlite3_step(stmt) == SQLITE_ROW,
              sqlite3_column_type(stmt, 0) == SQLITE_BLOB,
              let pointer = sqlite3_column_blob(stmt, 0) else { return nil }
        let length = Int(sqlite3_column_bytes(stmt, 0))
        guard length > 0, length <= maxMetadataBytes else { return nil }
        let data = Data(bytes: pointer, count: length)
        return decodeStepMetadata(data)
    }

    /// Decodes protobuf `steps.metadata` extracting field 9 (length-delimited
    /// usage submessage): field 2 = input, field 3 = output (verified against
    /// fields 9 + 10 when both are present), field 4 = cacheWrite, field 5 = cacheRead.
    static func decodeStepMetadata(_ data: Data) -> AgentTokens? {
        guard !data.isEmpty, data.count <= maxMetadataBytes else { return nil }
        return data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return nil }
            let buffer = UnsafeBufferPointer(start: base.assumingMemoryBound(to: UInt8.self), count: raw.count)
            var index = 0
            while index < buffer.count {
                guard let tag = readVarint(buffer, index: &index) else { return nil }
                let fieldNumber = tag >> 3
                let wireType = tag & 0x07
                guard fieldNumber > 0 else { return nil }
                if fieldNumber == 9, wireType == 2 {
                    guard let subrange = readLengthDelimited(buffer, index: &index) else { return nil }
                    if let tokens = decodeUsageSubmessage(buffer, range: subrange) {
                        return tokens
                    }
                    continue
                }
                guard skipField(buffer, wireType: wireType, index: &index) else { return nil }
            }
            return nil
        }
    }

    private static func decodeUsageSubmessage(_ buffer: UnsafeBufferPointer<UInt8>, range: Range<Int>) -> AgentTokens? {
        var input: UInt64 = 0
        var output: UInt64 = 0
        var cacheWrite: UInt64 = 0
        var cacheRead: UInt64 = 0
        var partA: UInt64 = 0
        var partB: UInt64 = 0
        var hasPartA = false
        var hasPartB = false

        var index = range.lowerBound
        while index < range.upperBound {
            guard let tag = readVarint(buffer, index: &index, limit: range.upperBound) else { return nil }
            let fieldNumber = tag >> 3
            let wireType = tag & 0x07
            guard fieldNumber > 0 else { return nil }
            if wireType == 0 {
                guard let value = readVarint(buffer, index: &index, limit: range.upperBound) else { return nil }
                switch fieldNumber {
                case 2: input = value
                case 3: output = value
                case 4: cacheWrite = value
                case 5: cacheRead = value
                case 9:
                    partA = value
                    hasPartA = true
                case 10:
                    partB = value
                    hasPartB = true
                default: break
                }
            } else {
                guard skipField(buffer, wireType: wireType, index: &index, limit: range.upperBound) else { return nil }
            }
        }

        if hasPartA && hasPartB {
            let (sum, overflow) = partA.addingReportingOverflow(partB)
            guard !overflow else { return nil }
            if output == 0 {
                output = sum
            } else if output != sum {
                return nil
            }
        }

        let tokens = AgentTokens(
            input: clamp(input),
            cacheWrite: clamp(cacheWrite),
            cacheRead: clamp(cacheRead),
            output: clamp(output),
            reasoning: 0
        )
        return tokens.total > 0 ? tokens : nil
    }

    private static func readVarint(_ buffer: UnsafeBufferPointer<UInt8>, index: inout Int, limit: Int? = nil) -> UInt64? {
        let end = limit ?? buffer.count
        var value: UInt64 = 0
        var shift: UInt64 = 0
        for _ in 0..<10 {
            guard index < end else { return nil }
            let byte = buffer[index]
            index += 1
            if shift == 63 && byte > 1 { return nil }
            value |= UInt64(byte & 0x7F) << shift
            if (byte & 0x80) == 0 { return value }
            shift += 7
        }
        return nil
    }

    private static func readLengthDelimited(_ buffer: UnsafeBufferPointer<UInt8>, index: inout Int,
                                            limit: Int? = nil) -> Range<Int>? {
        let end = limit ?? buffer.count
        guard let length = readVarint(buffer, index: &index, limit: end),
              length <= UInt64(end - index) else { return nil }
        let start = index
        let finish = start + Int(length)
        index = finish
        return start..<finish
    }

    private static func skipField(_ buffer: UnsafeBufferPointer<UInt8>, wireType: UInt64, index: inout Int,
                                  limit: Int? = nil) -> Bool {
        let end = limit ?? buffer.count
        switch wireType {
        case 0:
            return readVarint(buffer, index: &index, limit: end) != nil
        case 1:
            guard end - index >= 8 else { return false }
            index += 8
            return true
        case 2:
            return readLengthDelimited(buffer, index: &index, limit: end) != nil
        case 5:
            guard end - index >= 4 else { return false }
            index += 4
            return true
        default:
            return false
        }
    }

    private static func clamp(_ value: UInt64) -> Int {
        Int(min(value, UInt64(maxTokenCount)))
    }

    private static func isSafeConversationID(_ id: String) -> Bool {
        !id.isEmpty && id != "." && id != ".." && !id.contains("/") && !id.contains("\\")
    }

    static func openReadOnly(path: String, db: inout OpaquePointer?) -> Bool {
        var wal = stat()
        let hasWAL = stat(path + "-wal", &wal) == 0
        if !hasWAL, let uri = immutableURI(path: path) {
            let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_URI
            if sqlite3_open_v2(uri, &db, flags, nil) == SQLITE_OK {
                return true
            }
            sqlite3_close(db)
            db = nil
        }
        return sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK
    }

    private static func immutableURI(path: String) -> String? {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "?#%")
        guard let encoded = path.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return "file:\(encoded)?mode=ro&immutable=1"
    }
}
