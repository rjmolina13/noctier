// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Native Vorssaint Settings section for Antigravity hooks, approvals,
/// live in-memory diffs, and CLI quota relay configuration.
struct AntigravityHookSettings: View {
    @AppStorage(DefaultsKey.notchAgentsAntigravityHooks) private var hooksEnabled = false
    @AppStorage(DefaultsKey.notchAgentsAntigravityApprovals) private var approvalsEnabled = true
    @AppStorage(DefaultsKey.notchAgentsAntigravityQuestionAlert) private var questionAlertEnabled = true
    @AppStorage(DefaultsKey.notchAgentsAntigravityStatusLine) private var statusLineEnabled = false
    @AppStorage(DefaultsKey.notchAgentsAntigravityLiveDiffs) private var liveDiffsEnabled = true
    @AppStorage(DefaultsKey.notchAgentsAntigravityQuotaPolling) private var quotaPollingEnabled = false

    @ObservedObject private var server = AntigravityHookServer.shared
    @ObservedObject private var l10n = L10n.shared

    @State private var hookStatus: AntigravityHookServer.HookInstallStatus = .notInstalled
    @State private var statusLineInstalled = false
    @State private var activePreview: AntigravityHookServer.HookConfigPreview?
    @State private var errorMessage: String?

    private var text: AntigravityAgentStrings { FeatureStrings.antigravityAgent(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(text.sectionTitle)
                    .font(.subheadline.weight(.medium))
                Text(text.sectionDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            hookStatusRow

            if case .legacyTimeout = hookStatus {
                Text(text.statusLegacyTimeoutCaption)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let lastError = errorMessage ?? server.lastError {
                Text(text.statusError(lastError, locale: locale))
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                switch hookStatus {
                case .notInstalled:
                    Button(text.installHook) { openHookPreview(remove: false) }
                    Button(text.previewHook) { openHookPreview(remove: false) }
                case .installed:
                    Button(text.previewHook) { openHookPreview(remove: false) }
                    Button(text.removeHook) { openHookPreview(remove: true) }
                case .legacyTimeout:
                    Button(text.updateHook) { openHookPreview(remove: false) }
                    Button(text.removeHook) { openHookPreview(remove: true) }
                }
            }

            Divider()

            SettingsRow(symbol: "bolt.horizontal.circle", title: text.hooksToggle, caption: text.hooksCaption) {
                Toggle(text.hooksToggle, isOn: $hooksEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            SettingsRow(symbol: "checkmark.shield", title: text.approvalsToggle, caption: text.approvalsCaption) {
                Toggle(text.approvalsToggle, isOn: $approvalsEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            .disabled(!hooksEnabled)
            .opacity(hooksEnabled ? 1 : 0.5)

            SettingsRow(symbol: "questionmark.bubble", title: text.questionAlertToggle, caption: text.questionAlertCaption) {
                Toggle(text.questionAlertToggle, isOn: $questionAlertEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            .disabled(!hooksEnabled)
            .opacity(hooksEnabled ? 1 : 0.5)

            SettingsRow(symbol: "plus.forwardslash.minus", title: text.liveDiffsToggle, caption: text.liveDiffsCaption) {
                Toggle(text.liveDiffsToggle, isOn: $liveDiffsEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            .disabled(!hooksEnabled)
            .opacity(hooksEnabled ? 1 : 0.5)

            Divider()

            SettingsRow(symbol: "gauge.with.dots.needle.33percent", title: text.statusLineToggle, caption: text.statusLineCaption) {
                Toggle(text.statusLineToggle, isOn: $statusLineEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    statusBadge(
                        label: statusLineInstalled ? text.statusLineInstalled : text.statusLineNotInstalled,
                        symbol: statusLineInstalled ? "checkmark.circle.fill" : "info.circle",
                        tint: statusLineInstalled ? .green : .secondary
                    )
                    Spacer(minLength: 8)
                    if statusLineInstalled {
                        Button(text.statusLineRemove) { openStatusLinePreview(remove: true) }
                            .controlSize(.small)
                    } else {
                        Button(text.statusLineInstall) { openStatusLinePreview(remove: false) }
                            .controlSize(.small)
                    }
                }
                Text(text.statusLineStackNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, settingsRowTextInset)

            SettingsRow(symbol: "clock.arrow.circlepath", title: text.quotaPollingToggle, caption: text.quotaPollingCaption) {
                Toggle(text.quotaPollingToggle, isOn: $quotaPollingEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
        .onAppear { refreshStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshStatus()
        }
        .onChange(of: hooksEnabled) { _, _ in
            server.syncRunningState()
        }
        .onChange(of: statusLineEnabled) { _, _ in
            server.syncRunningState()
        }
        .sheet(item: $activePreview) { preview in
            AntigravityHookPreviewSheet(
                preview: preview,
                strings: text,
                onConfirm: { apply(preview) },
                onCancel: { activePreview = nil }
            )
        }
    }

    private var hookStatusRow: some View {
        let info: (label: String, symbol: String, tint: Color)
        switch hookStatus {
        case .installed:
            info = (text.statusInstalled, "checkmark.circle.fill", .green)
        case .notInstalled:
            info = (text.statusNotInstalled, "info.circle", .secondary)
        case .legacyTimeout:
            info = (text.statusLegacyTimeout, "exclamationmark.triangle.fill", .orange)
        }
        return HStack(spacing: 8) {
            statusBadge(label: info.label, symbol: info.symbol, tint: info.tint)
            Spacer(minLength: 0)
        }
    }

    private func statusBadge(label: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func refreshStatus() {
        hookStatus = server.hookInstallStatus()
        statusLineInstalled = server.isStatusLineInstalled()
    }

    private func openHookPreview(remove: Bool) {
        errorMessage = nil
        do {
            activePreview = remove ? try server.previewHookRemove() : try server.previewHookInstall()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func openStatusLinePreview(remove: Bool) {
        errorMessage = nil
        do {
            activePreview = remove ? try server.previewStatusLineRemove() : try server.previewStatusLineInstall()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ preview: AntigravityHookServer.HookConfigPreview) {
        errorMessage = nil
        do {
            switch preview.target {
            case .hooks:
                try server.applyHookPreview(preview)
            case .statusLine:
                try server.applyStatusLinePreview(preview)
            }
            activePreview = nil
            refreshStatus()
            server.syncRunningState()
        } catch AntigravityHookServer.HookConfigError.fingerprintMismatch {
            activePreview = nil
            errorMessage = text.previewFingerprintMismatch
        } catch {
            activePreview = nil
            errorMessage = error.localizedDescription
        }
    }
}

private struct AntigravityHookPreviewSheet: View {
    let preview: AntigravityHookServer.HookConfigPreview
    let strings: AntigravityAgentStrings
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(preview.target == .hooks ? strings.previewTitle : strings.previewStatusLineTitle)
                .font(.headline)

            HStack(spacing: 6) {
                Text(strings.previewPathLabel + ":")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(preview.fileURL.path)
                    .font(.caption.monospaced())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if !preview.hasChanges {
                Text(strings.previewNoChanges)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                HStack(alignment: .top, spacing: 10) {
                    jsonPane(title: strings.previewBeforeLabel, content: preview.beforeText)
                    jsonPane(title: strings.previewAfterLabel, content: preview.afterText)
                }
                .frame(minHeight: 240, maxHeight: 340)
            }

            Text(strings.previewBackupNote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer(minLength: 0)
                Button(strings.previewCancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(preview.isRemoval ? strings.previewConfirmRemove : strings.previewConfirmInstall, action: onConfirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!preview.hasChanges)
            }
        }
        .padding(18)
        .frame(minWidth: 640, idealWidth: 720, minHeight: 380)
    }

    private func jsonPane(title: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView([.vertical, .horizontal]) {
                Text(content)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(8)
            }
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.75)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
