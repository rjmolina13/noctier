// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modifications Copyright (C) 2026 Noctier Contributors

import AppKit
import Foundation

enum FeedbackKind: String, Codable, CaseIterable {
    case bug
    case feature
}

struct FeedbackDiagnostics: Codable {
    let appVersion: String
    let appBuild: String
    let macOS: String
    let macModel: String?
    let language: String
    let isBeta: Bool
    let updateChannel: String

    static func current() -> FeedbackDiagnostics {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let isBeta = AppInfo.isBeta
        let channel = AppInfo.isDeveloperBuild ? "developer" : (isBeta ? "beta" : (UpdateService.shared.includeBetaUpdates ? "beta-opt-in" : "stable"))
        return FeedbackDiagnostics(
            appVersion: AppInfo.version,
            appBuild: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0",
            macOS: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)",
            macModel: modelIdentifier,
            language: L10n.shared.language.rawValue,
            isBeta: isBeta,
            updateChannel: channel
        )
    }

    var macOSDropdownValue: String {
        let major = Int(macOS.split(separator: ".").first ?? "") ?? 0
        switch major {
        case 27...: return "macOS 27 (Golden Gate)"
        case 26: return "macOS 26 (Tahoe)"
        case 15: return "macOS 15 (Sequoia)"
        default: return "macOS 14 (Sonoma)"
        }
    }

    private static let modelIdentifier: String? = {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }()
}

enum FeedbackError: Error {
    case unavailable
    case rateLimited
    case rejected
    case invalidResponse
}

enum FeedbackIssueSupport {
    static let issuesNewBaseURL = URL(string: "https://github.com/rjmolina13/noctier/issues/new")!

    static var issueCapturesDirectory: URL {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures", isDirectory: true)
        return pictures
            .appendingPathComponent("Noctier", isDirectory: true)
            .appendingPathComponent("Issues", isDirectory: true)
    }

    static func issueURL(kind: FeedbackKind,
                         message: String,
                         diagnostics: FeedbackDiagnostics?,
                         attachmentPath: String?) -> URL? {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.utf16.count >= 10, trimmed.utf16.count <= 2_000 else { return nil }

        guard var components = URLComponents(url: issuesNewBaseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }

        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        let summary = firstLine.count > 72 ? String(firstLine.prefix(72)) + "…" : firstLine
        let attachmentNote: String? = attachmentPath.map { path in
            "Local capture saved at:\n`\(path)`\n\n<!-- Drag and drop the file opened in Finder here before submitting -->"
        }

        var items: [URLQueryItem] = []
        switch kind {
        case .bug:
            items.append(URLQueryItem(name: "template", value: "bug_report.yml"))
            items.append(URLQueryItem(name: "title", value: "[Bug]: \(summary)"))
            items.append(URLQueryItem(name: "description", value: trimmed))
            if let attachmentNote {
                items.append(URLQueryItem(name: "screenshots", value: attachmentNote))
            }
            if let diagnostics {
                items.append(URLQueryItem(name: "noctier_version",
                                          value: "\(diagnostics.appVersion) (\(diagnostics.appBuild))"))
                items.append(URLQueryItem(name: "macos_version", value: diagnostics.macOSDropdownValue))
                items.append(URLQueryItem(name: "language", value: diagnostics.language))
                if let model = diagnostics.macModel {
                    items.append(URLQueryItem(name: "hardware", value: "\(model) · macOS \(diagnostics.macOS)"))
                }
            }
        case .feature:
            items.append(URLQueryItem(name: "template", value: "feature_request.yml"))
            items.append(URLQueryItem(name: "title", value: "[Feature]: \(summary)"))
            items.append(URLQueryItem(name: "problem", value: trimmed))
            if let attachmentNote {
                items.append(URLQueryItem(name: "mockups", value: attachmentNote))
            }
        }
        components.queryItems = items
        return components.url
    }
}

@MainActor
final class FeedbackService {
    static let shared = FeedbackService()

    private init() {}

    /// Local-first handoff: builds a pre-filled GitHub issue URL on rjmolina13/noctier,
    /// opens it in the user's browser, and reveals any attached local screenshot/recording
    /// in Finder so it can be dragged directly into the issue editor.
    func submit(kind: FeedbackKind,
                message: String,
                diagnostics: FeedbackDiagnostics?,
                attachmentURL: URL? = nil) async throws {
        guard let url = FeedbackIssueSupport.issueURL(
            kind: kind,
            message: message,
            diagnostics: diagnostics,
            attachmentPath: attachmentURL?.path
        ) else {
            throw FeedbackError.rejected
        }
        guard NSWorkspace.shared.open(url) else {
            throw FeedbackError.unavailable
        }
        if let attachmentURL, FileManager.default.fileExists(atPath: attachmentURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([attachmentURL])
        }
    }

    func captureLocalAttachment(recording: Bool) async -> URL? {
        let dir = FeedbackIssueSupport.issueCapturesDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let ext = recording ? "mp4" : "png"
        let prefix = recording ? "Noctier-Issue-Recording" : "Noctier-Issue-Screenshot"
        let fileURL = dir.appendingPathComponent("\(prefix)-\(formatter.string(from: Date())).\(ext)")

        let args = recording
            ? ["-v", "-i", fileURL.path]
            : ["-i", "-o", fileURL.path]

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                proc.arguments = args
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    let exists = FileManager.default.fileExists(atPath: fileURL.path)
                    let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int) ?? 0
                    continuation.resume(returning: (proc.terminationStatus == 0 && exists && size > 0) ? fileURL : nil)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
