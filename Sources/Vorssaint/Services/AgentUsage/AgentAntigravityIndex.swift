// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SQLite3

/// Read-only index over `<root>/conversation_summaries.db` mapping each
/// conversation ID to its workspace folder name and parent conversation ID.
/// Cached per root path using DB and WAL inode, size, and modification times.
enum AgentAntigravityIndex {
    struct Entry: Equatable, Sendable {
        let workspaceName: String?
        let parentConversationId: String?
    }

    private struct Stamp: Equatable {
        let dbInode: ino_t
        let dbSize: off_t
        let dbSeconds: Int
        let dbNanoseconds: Int
        let hasWAL: Bool
        let walSize: off_t
        let walSeconds: Int
        let walNanoseconds: Int
    }

    private struct CacheEntry {
        let stamp: Stamp
        let map: [String: Entry]
    }

    static let databaseFilename = "conversation_summaries.db"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: CacheEntry] = [:]

    /// Clears cached index snapshots. Intended for tests.
    static func clearCache() {
        lock.withLock { cache.removeAll() }
    }

    /// Returns indexed metadata for `conversationID` under `root`, or `nil`
    /// if the database is absent, unreadable, or lacks a matching row.
    static func entry(for conversationID: String, root: String) -> Entry? {
        guard !conversationID.isEmpty, let map = entries(root: root) else { return nil }
        return map[conversationID]
    }

    /// Loads (or returns the cached) map for `<root>/conversation_summaries.db`.
    /// Returns `nil` when the database is missing or its schema differs.
    static func entries(root: String) -> [String: Entry]? {
        let dbPath = URL(fileURLWithPath: root, isDirectory: true)
            .appendingPathComponent(databaseFilename, isDirectory: false).path
        guard let stamp = currentStamp(dbPath: dbPath) else {
            _ = lock.withLock { cache.removeValue(forKey: dbPath) }
            return nil
        }
        if let cached = lock.withLock({ cache[dbPath] }), cached.stamp == stamp {
            return cached.map
        }
        guard let loaded = load(dbPath: dbPath) else { return nil }
        lock.withLock { cache[dbPath] = CacheEntry(stamp: stamp, map: loaded) }
        return loaded
    }

    /// Extracts a concise workspace folder name from a JSON array of URI or
    /// path strings such as `["file:///Users/example/project"]`.
    static func workspaceName(from urisJSON: String) -> String? {
        guard !urisJSON.isEmpty,
              let data = urisJSON.data(using: .utf8),
              let values = (try? JSONSerialization.jsonObject(with: data)) as? [String] else { return nil }
        for raw in values {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let path: String
            if let url = URL(string: trimmed), url.isFileURL {
                path = url.path
            } else if trimmed.hasPrefix("/") {
                path = trimmed
            } else {
                continue
            }
            guard path != "/" else { continue }
            let name = AgentLogParser.projectName(path)
            if !name.isEmpty, name != "/" { return name }
        }
        return nil
    }

    private static func currentStamp(dbPath: String) -> Stamp? {
        var dbInfo = stat()
        guard stat(dbPath, &dbInfo) == 0, (dbInfo.st_mode & S_IFMT) == S_IFREG else { return nil }
        var walInfo = stat()
        let hasWAL = stat(dbPath + "-wal", &walInfo) == 0 && (walInfo.st_mode & S_IFMT) == S_IFREG
        return Stamp(
            dbInode: dbInfo.st_ino,
            dbSize: dbInfo.st_size,
            dbSeconds: dbInfo.st_mtimespec.tv_sec,
            dbNanoseconds: dbInfo.st_mtimespec.tv_nsec,
            hasWAL: hasWAL,
            walSize: hasWAL ? walInfo.st_size : 0,
            walSeconds: hasWAL ? walInfo.st_mtimespec.tv_sec : 0,
            walNanoseconds: hasWAL ? walInfo.st_mtimespec.tv_nsec : 0
        )
    }

    private static func load(dbPath: String) -> [String: Entry]? {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard AntigravityStepUsage.openReadOnly(path: dbPath, db: &db) else { return nil }
        sqlite3_busy_timeout(db, 200)

        let hasSummaries = tableExists(db, name: "conversation_summaries")
        let hasParentsTable = tableExists(db, name: "conversation_parents")
        guard hasSummaries || hasParentsTable else { return nil }

        var workspaces: [String: String] = [:]
        var parents: [String: String] = [:]

        if hasSummaries {
            let columns = tableColumns(db, name: "conversation_summaries")
            guard columns.contains("conversation_id") else { return nil }
            let workspaceExpr = columns.contains("workspace_uris") ? "workspace_uris" : "''"
            let parentExpr = columns.contains("parent_conversation_id") ? "parent_conversation_id" : "''"
            let query = "SELECT conversation_id, \(workspaceExpr), \(parentExpr) FROM conversation_summaries"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else { return nil }
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = columnText(stmt, 0), !id.isEmpty else { continue }
                let nativeID = AgentLogParser.native(id)
                if let uris = columnText(stmt, 1), let name = workspaceName(from: uris) {
                    workspaces[nativeID] = name
                }
                if let parent = columnText(stmt, 2), !parent.isEmpty, parent != nativeID {
                    parents[nativeID] = AgentLogParser.native(parent)
                }
            }
        }

        if hasParentsTable {
            let columns = tableColumns(db, name: "conversation_parents")
            if columns.contains("conversation_id"), columns.contains("parent_id") {
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(db, "SELECT conversation_id, parent_id FROM conversation_parents", -1, &stmt, nil) == SQLITE_OK {
                    defer { sqlite3_finalize(stmt) }
                    while sqlite3_step(stmt) == SQLITE_ROW {
                        guard let id = columnText(stmt, 0), !id.isEmpty,
                              let parent = columnText(stmt, 1), !parent.isEmpty else { continue }
                        let nativeID = AgentLogParser.native(id)
                        if parents[nativeID] == nil, parent != nativeID {
                            parents[nativeID] = AgentLogParser.native(parent)
                        }
                    }
                }
            }
        }

        var result: [String: Entry] = [:]
        for id in Set(workspaces.keys).union(parents.keys) {
            result[id] = Entry(workspaceName: workspaces[id], parentConversationId: parents[id])
        }
        return result
    }

    private static func tableExists(_ db: OpaquePointer?, name: String) -> Bool {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ? LIMIT 1",
                                 -1, &stmt, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, name, -1, transient)
        return sqlite3_step(stmt) == SQLITE_ROW
    }

    private static func tableColumns(_ db: OpaquePointer?, name: String) -> Set<String> {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT name FROM pragma_table_info(?)", -1, &stmt, nil) == SQLITE_OK else {
            return []
        }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, name, -1, transient)
        var columns: Set<String> = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let col = columnText(stmt, 0) { columns.insert(col) }
        }
        return columns
    }

    private static func columnText(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        sqlite3_column_text(stmt, index).map { String(cString: $0) }
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
}
