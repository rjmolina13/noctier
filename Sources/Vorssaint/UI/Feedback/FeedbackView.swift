// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modifications Copyright (C) 2026 Noctier Contributors

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct FeedbackView: View {
    let onClose: () -> Void

    @ObservedObject private var l10n = L10n.shared
    @State private var kind: FeedbackKind
    @State private var message = ""
    @State private var includeDiagnostics = true
    @State private var attachmentURL: URL?
    @State private var isCapturing = false
    @State private var isSending = false
    @State private var wasSent = false
    @State private var copiedPath = false
    @State private var errorMessage: String?

    private let diagnostics = FeedbackDiagnostics.current()

    init(initialKind: FeedbackKind = .bug, initialAttachment: URL? = nil, onClose: @escaping () -> Void) {
        _kind = State(initialValue: initialKind)
        _attachmentURL = State(initialValue: initialAttachment)
        self.onClose = onClose
    }

    private var strings: FeedbackStrings { FeatureStrings.feedback(l10n.language) }
    private var count: Int { message.utf16.count }
    private var canSend: Bool {
        let trimmedCount = message.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count
        return trimmedCount >= 10 && count <= 2_000 && !isSending && !isCapturing
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if wasSent {
                sentView
            } else {
                form
            }
        }
        .frame(width: 620, height: 680)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                .font(.title2)
                .foregroundStyle(.tint)
            Text(strings.windowTitle)
                .font(.title2.weight(.semibold))
            Spacer()
            Button(strings.done, action: onClose)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    private var form: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("", selection: $kind) {
                        Text(strings.bugTitle).tag(FeedbackKind.bug)
                        Text(strings.featureTitle).tag(FeedbackKind.feature)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(strings.messageLabel)
                            .font(.headline)
                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $message)
                                .font(.body)
                                .scrollContentBackground(.hidden)
                                .padding(6)
                            if message.isEmpty {
                                Text(kind == .bug ? strings.bugPlaceholder : strings.featurePlaceholder)
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 11)
                                    .padding(.top, 6)
                                    .allowsHitTesting(false)
                            }
                        }
                        .frame(minHeight: 135)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 9))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(.separator, lineWidth: 1)
                        }
                        Text(String(format: strings.charactersFormat, count))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(count > 2_000 ? .red : .secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    // Local screenshot / screen recording capture for GitHub issue upload
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Local screenshot or recording (optional)", systemImage: "paperclip")
                            .font(.headline)
                        HStack(spacing: 10) {
                            Button {
                                capture(recording: false)
                            } label: {
                                Label("Capture Screenshot", systemImage: "camera")
                            }
                            .disabled(isCapturing)

                            Button {
                                capture(recording: true)
                            } label: {
                                Label("Record Screen", systemImage: "record.circle")
                            }
                            .disabled(isCapturing)

                            Button {
                                pickLocalFile()
                            } label: {
                                Label("Choose File…", systemImage: "folder")
                            }
                            .disabled(isCapturing)
                        }

                        if let attachmentURL {
                            HStack(spacing: 8) {
                                Image(systemName: attachmentURL.pathExtension.lowercased() == "mp4" ? "film" : "photo")
                                    .foregroundStyle(.secondary)
                                Text(attachmentURL.path)
                                    .font(.caption.monospaced())
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .textSelection(.enabled)
                                Spacer()
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([attachmentURL])
                                } label: {
                                    Image(systemName: "folder")
                                }
                                .buttonStyle(.borderless)
                                .help("Reveal in Finder")

                                Button {
                                    self.attachmentURL = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.borderless)
                                .help("Remove attachment")
                            }
                            .padding(8)
                            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Toggle(strings.includeDiagnostics, isOn: $includeDiagnostics)
                        Text(strings.includeDiagnosticsCaption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Label("Opens a pre-filled GitHub issue on rjmolina13/noctier", systemImage: "arrow.up.right.square")
                            .font(.headline)
                        Label("Nothing is uploaded to any third-party server. Captures stay local on your Mac so you can drag and drop them into GitHub.", systemImage: "hand.raised")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if includeDiagnostics {
                            diagnosticsPreview
                                .padding(.leading, 4)
                        }
                    }
                    .padding(14)
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(24)
            }

            Divider()
            HStack(spacing: 12) {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
                Spacer()
                if isCapturing {
                    ProgressView()
                        .controlSize(.small)
                    Text("Capturing…")
                        .foregroundStyle(.secondary)
                }
                Button("Open GitHub Issue") { send() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!canSend)
                    .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .onChange(of: message) { oldValue, newValue in
            if newValue.utf16.count > 2_000 {
                var limited = ""
                var units = 0
                for character in newValue {
                    let piece = String(character)
                    let pieceUnits = piece.utf16.count
                    if units + pieceUnits > 2_000 { break }
                    limited.append(contentsOf: piece)
                    units += pieceUnits
                }
                message = limited.isEmpty ? oldValue : limited
            }
            if errorMessage != nil { errorMessage = nil }
        }
    }

    private var diagnosticsPreview: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
            diagnosticRow("Noctier", "\(diagnostics.appVersion) (\(diagnostics.appBuild))")
            diagnosticRow("macOS", diagnostics.macOS)
            if let model = diagnostics.macModel { diagnosticRow("Mac", model) }
            diagnosticRow(l10n.s.languageLabel, diagnostics.language)
            diagnosticRow(l10n.s.betaBadgeLabel, diagnostics.isBeta ? "✓" : "○")
            diagnosticRow(strings.diagnosticsChannelLabel,
                          diagnostics.updateChannel.replacingOccurrences(of: "-", with: " ").capitalized)
        }
        .font(.caption.monospaced())
        .foregroundStyle(.secondary)
    }

    private func diagnosticRow(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.tertiary)
            Text(value).textSelection(.enabled)
        }
    }

    private var sentView: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54))
                .foregroundStyle(.green)
            Text("GitHub issue page opened")
                .font(.title2.weight(.semibold))
            if let attachmentURL {
                Text("Upload your local capture by dragging this file from Finder into the Screenshots / Recordings box on GitHub:")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                Text(attachmentURL.path)
                    .font(.caption.monospaced())
                    .padding(10)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                    .textSelection(.enabled)
                HStack(spacing: 10) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([attachmentURL])
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                    Button {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(attachmentURL.path, forType: .string)
                        copiedPath = true
                    } label: {
                        Label(copiedPath ? "Path Copied" : "Copy File Path", systemImage: "doc.on.doc")
                    }
                }
            } else {
                Text("Review the pre-filled template in your browser and submit the issue on rjmolina13/noctier.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            Button(strings.done, action: onClose)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private func capture(recording: Bool) {
        isCapturing = true
        errorMessage = nil
        Task {
            let captured = await FeedbackService.shared.captureLocalAttachment(recording: recording)
            if let captured {
                attachmentURL = captured
            }
            isCapturing = false
        }
    }

    private func pickLocalFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .gif, .mpeg4Movie, .quickTimeMovie]
        if panel.runModal() == .OK, let url = panel.url {
            attachmentURL = url
        }
    }

    private func send() {
        guard canSend else { return }
        isSending = true
        errorMessage = nil
        Task {
            do {
                try await FeedbackService.shared.submit(
                    kind: kind,
                    message: message,
                    diagnostics: includeDiagnostics ? diagnostics : nil,
                    attachmentURL: attachmentURL
                )
                wasSent = true
                message = ""
            } catch {
                errorMessage = strings.genericError
            }
            isSending = false
        }
    }
}
