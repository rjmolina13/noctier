// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Compact Menu Panel card showing live working AI agents, tightest plan
/// allowance bars across providers with limits, and today's API spend total.
struct AgentsPanelSection: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @Environment(\.colorScheme) private var colorScheme
    var collapsible = true

    @AppStorage(DefaultsKey.notchAgentsLimitDisplay) private var limitDisplayRaw = NotchAgentLimitDisplay.remaining.rawValue
    @AppStorage(DefaultsKey.notchAgentsLimitFocus) private var limitFocusRaw = NotchAgentLimitFocus.mostUsed.rawValue
    @AppStorage(DefaultsKey.notchAgentsClaude) private var showClaude = true
    @AppStorage(DefaultsKey.notchAgentsCodex) private var showCodex = true
    @AppStorage(DefaultsKey.notchAgentsOpenCode) private var showOpenCode = true
    @AppStorage(DefaultsKey.notchAgentsCopilot) private var showCopilot = true
    @AppStorage(DefaultsKey.notchAgentsCursor) private var showCursor = true

    private var agentStrings: NotchAgentStrings { FeatureStrings.notchAgents(l10n.language) }
    private var antigravityStrings: AntigravityAgentStrings { FeatureStrings.antigravityAgent(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }
    private var limitDisplay: NotchAgentLimitDisplay {
        NotchAgentLimitDisplay(rawValue: limitDisplayRaw) ?? .remaining
    }
    private var limitFocus: NotchAgentLimitFocus {
        NotchAgentLimitFocus(rawValue: limitFocusRaw) ?? .mostUsed
    }

    private var enabledProviders: [AgentProvider] {
        _ = (showClaude, showCodex, showOpenCode, showCopilot, showCursor)
        return NotchAgentSupport.providers()
    }

    private var liveSessions: [AgentLiveSession] {
        let providers = Set(enabledProviders)
        return usage.snapshot.live.filter { providers.contains($0.provider) }
    }

    private func limitEntries(at now: Date) -> [(provider: AgentProvider, window: AgentLimitWindow)] {
        let providers = enabledProviders.filter(\.reportsLimits)
        return providers.compactMap { provider in
            guard let window = NotchAgentSupport.focusedLimit(usage.snapshot.limits[provider],
                                                              focus: limitFocus,
                                                              now: now) else {
                return nil
            }
            return (provider: provider, window: window)
        }
        .sorted {
            if $0.window.usedPercent != $1.window.usedPercent {
                return $0.window.usedPercent > $1.window.usedPercent
            }
            return $0.provider.rawValue < $1.provider.rawValue
        }
    }

    var body: some View {
        PanelSection(.agents, title: agentStrings.title, collapsible: collapsible) {
            VStack(alignment: .leading, spacing: 10) {
                liveBlock
                if !limitEntries(at: Date()).isEmpty {
                    Divider()
                    limitsBlock
                }
                Divider()
                spendBlock
                Divider()
                actionsRow
            }
            .panelCard()
        }
        .onAppear {
            if NotchAgentSupport.isEnabled() {
                usage.pageDidAppear(preview: false)
            }
        }
        .onDisappear {
            if NotchAgentSupport.isEnabled() {
                usage.pageDidDisappear()
            }
        }
    }

    // MARK: Live agents

    @ViewBuilder
    private var liveBlock: some View {
        let sessions = liveSessions
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                subsectionLabel(agentStrings.liveCard)
                Spacer(minLength: 0)
                if sessions.isEmpty {
                    Text(agentStrings.idle)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                } else {
                    Text("\(sessions.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(PanelMetricColor.green(for: colorScheme))
                }
            }
            if sessions.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(width: 14)
                    Text(usage.snapshot.loaded ? agentStrings.noSession : agentStrings.loading)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .help(antigravityStrings.menuPanelSectionTitle)
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(sessions.prefix(4)) { session in
                            liveSessionRow(session, now: context.date)
                        }
                        if sessions.count > 4 {
                            Text("+\(sessions.count - 4)")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
    }

    private func liveSessionRow(_ session: AgentLiveSession, now: Date) -> some View {
        let title = session.project.isEmpty ? session.provider.displayName : session.project
        let details = liveSessionDetails(session)
        let elapsed = AgentFormat.clock(now.timeIntervalSince(session.started))
        return HStack(spacing: 8) {
            NotchAgentGlyph(provider: session.provider, size: 10, working: true)
                .frame(width: 16, height: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.84))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !details.isEmpty {
                    Text(details)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(elapsed)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(session.provider.tint)
        }
    }

    private func liveSessionDetails(_ session: AgentLiveSession) -> String {
        let model = AgentPricing.displayName(session.model)
        let outputTokens = session.tokens.output > 0
            ? agentStrings.written(AgentFormat.tokens(session.tokens.output, locale: locale))
            : ""
        let cost = session.cost > 0 ? AgentFormat.cost(session.cost, locale: locale) : ""
        return [model, outputTokens, cost].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Allowance limits

    private var limitsBlock: some View {
        let now = Date()
        let entries = limitEntries(at: now)
        return VStack(alignment: .leading, spacing: 6) {
            subsectionLabel(agentStrings.limitsCard)
            ForEach(entries.prefix(3), id: \.provider.id) { entry in
                limitRow(provider: entry.provider, window: entry.window, now: now)
            }
        }
    }

    private func limitRow(provider: AgentProvider, window: AgentLimitWindow, now: Date) -> some View {
        let fraction = limitDisplay == .remaining ? window.remainingFraction : window.usedFraction
        let share = NotchAgentSupport.limitShare(window, display: limitDisplay, text: agentStrings)
        let tint = limitBarColor(usedFraction: window.usedFraction)
        let reset = AgentLimitSupport.displayedReset(window, now: now).map { date in
            AgentFormat.duration(max(60, date.timeIntervalSince(now)), locale: locale, units: 1)
        }
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                NotchAgentMark(provider: provider, size: 10)
                    .frame(width: 14, height: 14)
                Text(provider.displayName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let reset, !reset.isEmpty {
                    Text(reset)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(share)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint)
            }
            UsageBar(fraction: fraction, tint: tint)
        }
    }

    private func limitBarColor(usedFraction: Double) -> Color {
        if usedFraction >= 0.95 { return PanelMetricColor.red(for: colorScheme) }
        if usedFraction >= 0.80 { return PanelMetricColor.orange(for: colorScheme) }
        if usedFraction >= 0.60 { return PanelMetricColor.yellow(for: colorScheme) }
        return PanelMetricColor.green(for: colorScheme)
    }

    // MARK: Today's spend

    private var spendBlock: some View {
        let todayUsage = usage.snapshot.usage(.today)
        let spendText = AgentFormat.cost(usage.snapshot, for: .today, locale: locale)
        let tokenCount = AgentFormat.tokens(todayUsage.total.tokens.total, locale: locale)
        var captionParts = [agentStrings.tokens(tokenCount)]
        if let cacheRate = todayUsage.total.tokens.cacheHitRate, cacheRate > 0 {
            captionParts.append(agentStrings.cached(AgentFormat.percent(cacheRate, locale: locale)))
        }
        return HStack(spacing: 8) {
            Image(systemName: "dollarsign.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(PanelMetricColor.mint(for: colorScheme))
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(agentStrings.spendCard) · \(agentStrings.today)")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.74))
                Text(captionParts.joined(separator: " · "))
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(spendText)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .frame(minWidth: 44, alignment: .trailing)
        }
        .help(usage.snapshot.hasPartialCost(.today) ? agentStrings.partialCostNote : agentStrings.valueNote)
    }

    // MARK: Actions

    private var actionsRow: some View {
        HStack(spacing: 8) {
            if NotchAgentSupport.isEnabled() {
                Button {
                    NotchService.shared.open(.agents)
                } label: {
                    Label(FeatureStrings.notch(l10n.language).title, systemImage: "sparkles")
                        .font(.system(size: 10.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(PanelSurface.controlFill(for: colorScheme))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            Button {
                NotchService.shared.openSettings(showing: .agents)
            } label: {
                Label(l10n.s.panelSettings, systemImage: "gearshape")
                    .font(.system(size: 10.5, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(PanelSurface.controlFill(for: colorScheme))
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(antigravityStrings.menuPanelSectionTitle)
        }
    }

    private func subsectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
    }
}
