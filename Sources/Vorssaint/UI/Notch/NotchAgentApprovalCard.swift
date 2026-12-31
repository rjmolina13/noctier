// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Compact Dynamic Island approval card for pending Antigravity shell commands.
struct NotchAgentApprovalCard: View {
    let approval: AntigravityHookServer.PendingApproval
    var pendingCount: Int = 1
    var onDecision: (AntigravityHookServer.ApprovalDecision) -> Void
    var onDismiss: () -> Void

    @ObservedObject private var l10n = L10n.shared
    private var text: AntigravityAgentStrings { FeatureStrings.antigravityAgent(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }

    init(
        approval: AntigravityHookServer.PendingApproval,
        pendingCount: Int = 1,
        onDecision: @escaping (AntigravityHookServer.ApprovalDecision) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.approval = approval
        self.pendingCount = pendingCount
        self.onDecision = onDecision
        self.onDismiss = onDismiss
    }

    init(
        approval: AntigravityHookServer.PendingApproval,
        pendingCount: Int = 1
    ) {
        self.init(
            approval: approval,
            pendingCount: pendingCount,
            onDecision: { decision in
                AntigravityHookServer.shared.respond(approvalID: approval.id, decision: decision)
            },
            onDismiss: {
                AntigravityHookServer.shared.dismissApproval(id: approval.id)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let workspace = approval.workspaceName, !workspace.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "folder")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .accessibilityHidden(true)
                    Text(workspace)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .accessibilityLabel("\(text.workspaceLabel): \(workspace)")
            }
            commandPreview
            statusNotice
            actionBar
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(NotchControlSurface(cornerRadius: 16, interactive: false))
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "terminal")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .accessibilityHidden(true)
            Text(text.approvalTitle)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.94))
                .lineLimit(1)
            Spacer(minLength: 4)
            if pendingCount > 1 {
                Text(text.pendingCount(pendingCount, locale: locale))
                    .font(.system(size: 9.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
    }

    private var commandPreview: some View {
        let displayCommand = approval.command ?? approval.summary
        return Text(displayCommand)
            .font(.system(size: 10.5, weight: .regular, design: .monospaced))
            .foregroundStyle(.white.opacity(0.92))
            .lineLimit(4)
            .multilineTextAlignment(.leading)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityLabel("\(text.commandLabel): \(displayCommand)")
    }

    @ViewBuilder
    private var statusNotice: some View {
        switch approval.status {
        case .waiting:
            EmptyView()
        case .stillWaiting:
            HStack(spacing: 5) {
                Circle()
                    .fill(Color(red: 0.96, green: 0.72, blue: 0.28))
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
                Text(text.stillWaitingInAntigravity)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color(red: 0.98, green: 0.82, blue: 0.48))
                    .lineLimit(1)
            }
        case .handledExternally:
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color(red: 0.62, green: 0.94, blue: 0.72))
                    .accessibilityHidden(true)
                Text(text.handledInAntigravity)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color(red: 0.62, green: 0.94, blue: 0.72))
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var actionBar: some View {
        if approval.status == .handledExternally {
            HStack {
                Spacer(minLength: 0)
                Button(text.dismiss, action: onDismiss)
                    .buttonStyle(NotchButtonStyle(cornerRadius: 7))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        } else {
            HStack(spacing: 6) {
                decisionButton(
                    title: text.deny,
                    symbol: "xmark",
                    foreground: Color(red: 1.0, green: 0.72, blue: 0.72),
                    background: Color(red: 0.62, green: 0.18, blue: 0.18).opacity(0.36)
                ) {
                    onDecision(.deny)
                }

                decisionButton(
                    title: text.askInAntigravity,
                    symbol: "arrow.up.forward.app",
                    foreground: .white.opacity(0.92),
                    background: .white.opacity(0.12)
                ) {
                    onDecision(.ask)
                }

                decisionButton(
                    title: text.allow,
                    symbol: "checkmark",
                    foreground: Color(red: 0.64, green: 0.95, blue: 0.74),
                    background: Color(red: 0.14, green: 0.52, blue: 0.28).opacity(0.36)
                ) {
                    onDecision(.allow)
                }

                if approval.status == .stillWaiting {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(NotchButtonStyle(cornerRadius: 7))
                    .help(text.dismiss)
                    .accessibilityLabel(text.dismiss)
                }
            }
        }
    }

    private func decisionButton(
        title: String,
        symbol: String,
        foreground: Color,
        background: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(background, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 7))
        .accessibilityLabel(title)
    }
}

/// Compact Dynamic Island banner shown when Antigravity calls `ask_question`.
struct NotchAgentQuestionBanner: View {
    let question: AntigravityHookServer.PendingQuestion
    var onDismiss: () -> Void

    @ObservedObject private var l10n = L10n.shared
    private var text: AntigravityAgentStrings { FeatureStrings.antigravityAgent(l10n.language) }

    init(question: AntigravityHookServer.PendingQuestion, onDismiss: @escaping () -> Void) {
        self.question = question
        self.onDismiss = onDismiss
    }

    init(question: AntigravityHookServer.PendingQuestion) {
        self.init(question: question) {
            AntigravityHookServer.shared.dismissQuestion()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "questionmark.bubble")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .accessibilityHidden(true)
                Text(text.questionTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.94))
                    .lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color(red: 0.96, green: 0.72, blue: 0.28))
                        .frame(width: 5, height: 5)
                        .accessibilityHidden(true)
                    Text(text.needsInput)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(red: 0.98, green: 0.84, blue: 0.52))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color(red: 0.58, green: 0.40, blue: 0.08).opacity(0.32),
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 6))
                .help(text.dismiss)
                .accessibilityLabel(text.dismiss)
            }

            Text(question.prompt)
                .font(.system(size: 10.5, weight: .regular))
                .foregroundStyle(.white.opacity(0.90))
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !question.options.isEmpty {
                Text(question.options.prefix(3).joined(separator: " · "))
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(NotchControlSurface(cornerRadius: 14, interactive: false))
    }
}

/// Collapsible in-memory live diff card for recent Antigravity file edit hunks.
struct NotchAgentLiveDiffCard: View {
    let items: [AntigravityDiffItem]
    var onClear: (() -> Void)?

    @ObservedObject private var l10n = L10n.shared
    @State private var expandedIDs: Set<String>

    private var text: AntigravityAgentStrings { FeatureStrings.antigravityAgent(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }

    init(
        items: [AntigravityDiffItem],
        initiallyExpandedIDs: Set<String> = [],
        onClear: (() -> Void)? = nil
    ) {
        self.items = items
        self.onClear = onClear
        _expandedIDs = State(initialValue: initiallyExpandedIDs)
    }

    init(initiallyExpandedIDs: Set<String> = []) {
        self.init(
            items: AntigravityHookServer.shared.recentDiffs,
            initiallyExpandedIDs: initiallyExpandedIDs,
            onClear: { AntigravityHookServer.shared.clearRecentDiffs() }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if items.isEmpty {
                Text(text.liveDiffEmpty)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.68))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 4) {
                    ForEach(items) { item in
                        fileSection(item)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(NotchControlSurface(cornerRadius: 16, interactive: false))
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus.forwardslash.minus")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .accessibilityHidden(true)
            Text(text.liveDiffTitle)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.94))
                .lineLimit(1)
            Text(text.fileCount(items.count, locale: locale))
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.72))
            Spacer(minLength: 4)
            if !items.isEmpty, let onClear {
                Button(text.dismiss, action: onClear)
                    .buttonStyle(NotchButtonStyle(cornerRadius: 6))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
            }
        }
    }

    private func fileSection(_ item: AntigravityDiffItem) -> some View {
        let isExpanded = expandedIDs.contains(item.id)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                if isExpanded {
                    expandedIDs.remove(item.id)
                } else {
                    expandedIDs.insert(item.id)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(width: 10)
                        .accessibilityHidden(true)
                    Text(item.fileName)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    if item.addedLines > 0 {
                        Text(text.diffAdded(item.addedLines, locale: locale))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(red: 0.64, green: 0.95, blue: 0.74))
                    }
                    if item.removedLines > 0 {
                        Text(text.diffRemoved(item.removedLines, locale: locale))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(red: 1.0, green: 0.72, blue: 0.72))
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 6, lifts: false))
            .help(item.filePath)
            .accessibilityLabel("\(item.fileName), \(isExpanded ? text.collapseDiff : text.expandDiff)")

            if isExpanded {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(item.previewLines) { line in
                        diffLineRow(line)
                    }
                    if item.truncated {
                        Text(text.liveDiffTruncated)
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.70))
                            .padding(.horizontal, 6)
                            .padding(.top, 3)
                    }
                }
                .padding(.vertical, 3)
                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
    }

    private func diffLineRow(_ line: AntigravityDiffItem.DiffLine) -> some View {
        let prefix: String
        let textColor: Color
        let rowBackground: Color

        switch line.kind {
        case .added:
            prefix = "+"
            textColor = Color(red: 0.66, green: 0.95, blue: 0.76)
            rowBackground = Color(red: 0.14, green: 0.50, blue: 0.26).opacity(0.24)
        case .removed:
            prefix = "-"
            textColor = Color(red: 1.0, green: 0.72, blue: 0.72)
            rowBackground = Color(red: 0.62, green: 0.18, blue: 0.18).opacity(0.26)
        case .header:
            prefix = ""
            textColor = .white.opacity(0.72)
            rowBackground = .white.opacity(0.06)
        case .context:
            prefix = " "
            textColor = .white.opacity(0.80)
            rowBackground = .clear
        }

        return HStack(alignment: .top, spacing: 4) {
            if !prefix.isEmpty {
                Text(prefix)
                    .frame(width: 10, alignment: .leading)
                    .accessibilityHidden(true)
            }
            Text(line.text.isEmpty ? " " : line.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .font(.system(size: 9.5, weight: .regular, design: .monospaced))
        .foregroundStyle(textColor)
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(rowBackground)
    }
}
