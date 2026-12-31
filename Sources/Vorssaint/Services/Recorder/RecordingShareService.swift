// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

enum RecordingShareError: Error {
    case invalidArtifact
    case invalidEndpoint
    case unavailable
    case rejected
    case invalidResponse
    case localStorage
}

@MainActor
final class RecordingShareService: ObservableObject {
    static let shared = RecordingShareService()

    @Published private(set) var records: [RecordingShareRecord] = []

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var expiryRefresh: DispatchWorkItem?
    private var removedRecordIDs = Set<String>()

    private init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        refresh()
    }

    var endpoint: URL {
        RecordingSharingSupport.endpoint(
            bundleIdentifier: Bundle.main.bundleIdentifier,
            developerOverride: UserDefaults.standard.string(
                forKey: DefaultsKey.screenshotSharingDeveloperEndpoint))
    }

    func refresh(now: Date = Date()) {
        guard let stored = try? loadRecords() else {
            records = normalizedRecords(records, now: now)
            scheduleExpiryRefresh(now: now)
            return
        }
        let active = normalizedRecords(stored + records, now: now)
        if active != stored {
            guard (try? saveRecords(active)) != nil else {
                records = active
                scheduleExpiryRefresh(now: now)
                return
            }
        }
        removedRecordIDs.removeAll()
        records = active
        scheduleExpiryRefresh(now: now)
    }

    func createLink(artifact: RecorderExporter.ShareArtifact,
                    duration: RecordingShareDuration) async throws -> RecordingShareRecord {
        defer { artifact.discard() }
        guard UserDefaults.standard.bool(forKey: DefaultsKey.recorderSharingEnabled) else {
            throw RecordingShareError.unavailable
        }
        let file = artifact.fileURL
        guard let values = try? file.resourceValues(
            forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isRegularFile == true,
              values.isSymbolicLink != true,
              let bytes = values.fileSize,
              bytes > 0,
              bytes <= RecordingSharingSupport.maximumUploadBytes
        else { throw RecordingShareError.invalidArtifact }

        // Local-first: save recording to ~/Pictures/Noctier/Captures with zero remote uploads.
        let directory = ScreenshotSharingSupport.localCapturesDirectory
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw RecordingShareError.localStorage
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let shortID = String(UUID().uuidString.prefix(8)).lowercased()
        let ext = file.pathExtension.isEmpty ? "mp4" : file.pathExtension
        let filename = "Noctier-Recording-\(formatter.string(from: Date()))-\(shortID).\(ext)"
        let destination = directory.appendingPathComponent(filename, isDirectory: false)
        do {
            try FileManager.default.copyItem(at: file, to: destination)
        } catch {
            throw RecordingShareError.localStorage
        }

        let record = RecordingShareRecord(
            id: filename,
            endpoint: directory,
            expiresAt: Date().addingTimeInterval(TimeInterval(duration.rawValue)),
            deleteToken: "local"
        )

        removedRecordIDs.remove(record.id)
        let updated = normalizedRecords(((try? loadRecords()) ?? []) + records + [record])
        try? saveRecords(updated)
        records = updated
        scheduleExpiryRefresh()
        NSWorkspace.shared.activateFileViewerSelecting([destination])
        return record
    }

    func delete(_ record: RecordingShareRecord) async throws {
        if record.endpoint.isFileURL {
            try? FileManager.default.removeItem(at: record.url)
        }
        removedRecordIDs.insert(record.id)
        let stored = try? loadRecords()
        let remaining = normalizedRecords((stored ?? []) + records)
        records = remaining
        scheduleExpiryRefresh()
        if stored != nil, (try? saveRecords(remaining)) != nil {
            removedRecordIDs.remove(record.id)
        }
    }

    @discardableResult
    func copy(_ url: URL) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.declareVorssaintSource()
        let text = url.isFileURL ? url.path : url.absoluteString
        return pasteboard.setString(text, forType: .string)
    }

    private var storageDirectory: URL? {
        PrivateFileStore.containerURL?
            .appendingPathComponent("TemporaryRecordingLinks", isDirectory: true)
    }

    private func loadRecords() throws -> [RecordingShareRecord] {
        guard let file = storageDirectory?.appendingPathComponent("records.json") else {
            throw RecordingShareError.localStorage
        }
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        do {
            let data = try Data(contentsOf: file)
            return try decoder.decode([RecordingShareRecord].self, from: data)
        } catch {
            throw RecordingShareError.localStorage
        }
    }

    private func saveRecords(_ records: [RecordingShareRecord]) throws {
        guard let directory = storageDirectory else {
            throw RecordingShareError.localStorage
        }
        guard PrivateFileStore.createDirectory(at: directory),
              let data = try? encoder.encode(records),
              PrivateFileStore.write(data, to: directory.appendingPathComponent("records.json"))
        else { throw RecordingShareError.localStorage }
    }

    private func normalizedRecords(_ candidates: [RecordingShareRecord],
                                   now: Date = Date()) -> [RecordingShareRecord] {
        var byID: [String: RecordingShareRecord] = [:]
        for record in candidates
        where record.expiresAt > now && !removedRecordIDs.contains(record.id) {
            if let existing = byID[record.id], existing.expiresAt >= record.expiresAt {
                continue
            }
            byID[record.id] = record
        }
        return byID.values.sorted { $0.expiresAt < $1.expiresAt }
    }

    private func scheduleExpiryRefresh(now: Date = Date()) {
        expiryRefresh?.cancel()
        expiryRefresh = nil
        guard let expiration = records.first?.expiresAt else { return }
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        expiryRefresh = item
        DispatchQueue.main.asyncAfter(
            deadline: .now() + max(0.1, expiration.timeIntervalSince(now) + 0.1),
            execute: item)
    }
}
