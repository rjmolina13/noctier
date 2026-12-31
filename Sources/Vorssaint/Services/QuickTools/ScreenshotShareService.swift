// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

enum ScreenshotShareError: Error {
    case invalidImage
    case invalidEndpoint
    case unavailable
    case rejected
    case invalidResponse
    case localStorage
}

@MainActor
final class ScreenshotShareService: ObservableObject {
    static let shared = ScreenshotShareService()

    @Published private(set) var records: [ScreenshotShareRecord] = []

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
        ScreenshotSharingSupport.endpoint(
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

    func createLink(pngData: Data,
                    duration: ScreenshotShareDuration) async throws -> ScreenshotShareRecord {
        guard AppFeature.screenshot.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.screenshotSharingEnabled) else {
            throw ScreenshotShareError.unavailable
        }
        guard !pngData.isEmpty,
              pngData.count <= ScreenshotSharingSupport.maximumUploadBytes,
              pngData.starts(with: [137, 80, 78, 71, 13, 10, 26, 10])
        else { throw ScreenshotShareError.invalidImage }

        // Local-first: save directly to ~/Pictures/Noctier/Captures with zero remote uploads.
        let directory = ScreenshotSharingSupport.localCapturesDirectory
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw ScreenshotShareError.localStorage
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let shortID = String(UUID().uuidString.prefix(8)).lowercased()
        let filename = "Noctier-Screenshot-\(formatter.string(from: Date()))-\(shortID).png"
        let destination = directory.appendingPathComponent(filename, isDirectory: false)
        do {
            try pngData.write(to: destination, options: .atomic)
        } catch {
            throw ScreenshotShareError.localStorage
        }

        let record = ScreenshotShareRecord(
            id: filename,
            endpoint: directory,
            expiresAt: Date().addingTimeInterval(TimeInterval(duration.rawValue)),
            deleteToken: "local"
        )

        removedRecordIDs.remove(record.id)
        let updated = normalizedRecords(((try? loadRecords()) ?? []) + records + [record])
        do {
            try saveRecords(updated)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw ScreenshotShareError.localStorage
        }
        records = updated
        scheduleExpiryRefresh()
        revealSavedCapture(destination)
        return record
    }

    private func revealSavedCapture(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func delete(_ record: ScreenshotShareRecord) async throws {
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
            .appendingPathComponent("TemporaryScreenshotLinks", isDirectory: true)
    }

    private func loadRecords() throws -> [ScreenshotShareRecord] {
        guard let file = storageDirectory?.appendingPathComponent("records.json") else {
            throw ScreenshotShareError.localStorage
        }
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        do {
            let data = try Data(contentsOf: file)
            return try decoder.decode([ScreenshotShareRecord].self, from: data)
        } catch {
            throw ScreenshotShareError.localStorage
        }
    }

    private func saveRecords(_ records: [ScreenshotShareRecord]) throws {
        guard let directory = storageDirectory else {
            throw ScreenshotShareError.localStorage
        }
        guard PrivateFileStore.createDirectory(at: directory),
              let data = try? encoder.encode(records),
              PrivateFileStore.write(data, to: directory.appendingPathComponent("records.json"))
        else { throw ScreenshotShareError.localStorage }
    }

    private func normalizedRecords(_ candidates: [ScreenshotShareRecord],
                                   now: Date = Date()) -> [ScreenshotShareRecord] {
        var byID: [String: ScreenshotShareRecord] = [:]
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
