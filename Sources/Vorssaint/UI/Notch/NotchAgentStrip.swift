// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The closed island fits the working providers on one side of the camera
/// and the chosen reading on the other.
struct NotchAgentStrip: View {
    @ObservedObject var service: NotchService
    /// Where the island draws it: its own strip as of the last update, or
    /// another display's when the island shows on every display.
    let displayGeometry: NotchGeometry
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchAgentsReadout) private var readout = NotchAgentReadout.elapsed.rawValue
    @AppStorage(DefaultsKey.notchAgentsLimitDisplay) private var display = NotchAgentLimitDisplay.remaining.rawValue
    @AppStorage(DefaultsKey.notchAgentsLimitFocus) private var focus = NotchAgentLimitFocus.mostUsed.rawValue

    private func working(_ live: [AgentLiveSession]) -> [AgentProvider] {
        AgentProvider.allCases.filter { provider in live.contains { $0.provider == provider } }
    }

    var body: some View {
        // The last agent stopping empties the list before the strip has left.
        if let layout = displayGeometry.agentStripLayout {
            NotchStripHold(usage.snapshot.live, shows: !usage.snapshot.live.isEmpty) { strip(live: $0, layout: layout) }
        }
    }

    @ViewBuilder private func strip(live: [AgentLiveSession], layout: NotchAgentStripLayout) -> some View {
        // Resolve layout once per presentation update. The timeline captures
        // these values, so ticking the clock never remeasures the island or
        // walks the preferences for every font, inset and frame.
        let geometry = displayGeometry
        let working = working(live)
        HStack(spacing: 0) {
            Button { service.openActivity(.agents) } label: {
                HStack(spacing: NotchAgentStripLayout.markSpacing) {
                    ForEach(working.prefix(layout.visibleMarks)) { NotchAgentGlyph(provider: $0, size: layout.markSize) }
                }
                .padding(.leading, layout.markInset)
                .frame(width: layout.wings.leading, height: geometry.compactActivityContentHeight,
                       alignment: .leading)
                .contentShape(Rectangle())
            }
            Color.clear.frame(width: geometry.compactActivityCameraGap)
            Button { service.openActivity(.agents) } label: {
                NotchAgentReadoutTimeline(readout: NotchAgentReadout(rawValue: readout) ?? .elapsed) { date in
                    let reading = reading(at: date, live: live)
                    Text(reading.text)
                        .font(.system(size: layout.textSize, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(reading.provider?.tint ?? .white)
                        .opacity(layout.showsReading
                                 ? NotchAgentSupport.limitOpacity(stale: staleSince(at: date, live: live) != nil) : 0)
                        .lineLimit(1)
                        .minimumScaleFactor(NotchAgentStripLayout.minimumTextScale)
                        // A shape change may resize just the header inside a wider activity picker.
                        .onChange(of: NotchAgentSupport.readingShape(reading.text)) { _, _ in
                            DispatchQueue.main.async {
                                service.objectWillChange.send()
                                service.refreshPresentation()
                            }
                        }
                }
                .padding(.leading, layout.textCameraInset)
                .padding(.trailing, layout.textInset)
                .frame(width: layout.wings.trailing, height: geometry.compactActivityContentHeight,
                       alignment: .trailing)
                .clipped()
                .contentShape(Rectangle())
            }
        }
        .frame(height: geometry.compactActivityContentHeight)
        .padding(.horizontal, geometry.compactActivityHorizontalPadding)
        .padding(.top, geometry.compactActivityTopPadding)
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(working.map(\.displayName).joined(separator: ", "))
        .accessibilityValue(FeatureStrings.notchAgents(l10n.language).reading(
            reading(at: Date(), live: live).text, staleSince: staleSince(at: Date(), live: live),
            locale: l10n.language.formattingLocale()))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { service.openActivity(.agents) }
        .accessibilityHint(FeatureStrings.notch(l10n.language).open)
    }

    private func staleSince(at now: Date, live: [AgentLiveSession]) -> Date? {
        var snapshot = usage.snapshot
        snapshot.live = live
        return NotchAgentSupport.staleStripLimit(snapshot, readout: NotchAgentReadout(rawValue: readout) ?? .elapsed,
                                                 focus: NotchAgentLimitFocus(rawValue: focus) ?? .mostUsed,
                                                 claudeAccount: !usage.claudeProfile.isDefault, now: now)
    }

    private func reading(at now: Date, live: [AgentLiveSession]) -> (text: String, provider: AgentProvider?) {
        var snapshot = usage.snapshot
        snapshot.live = live
        return NotchAgentSupport.stripReadingDetails(snapshot, readout: NotchAgentReadout(rawValue: readout) ?? .elapsed,
                                                     display: NotchAgentLimitDisplay(rawValue: display) ?? .remaining,
                                                     focus: NotchAgentLimitFocus(rawValue: focus) ?? .mostUsed, now: now)
    }
}

/// Keep the original one-second cadence for time-dependent readings, but
/// install no clock at all for values updated by the observed usage snapshot.
struct NotchAgentReadoutTimeline<Content: View>: View {
    let readout: NotchAgentReadout
    @ViewBuilder var content: (Date) -> Content

    var body: some View {
        if readout.advancesWithClock {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                content(context.date)
            }
        } else {
            content(.now)
        }
    }
}

/// The resting island's wings: the chosen allowance, by default the one
/// closest to running out, as a ring and a number, or today's API value when
/// no allowance is known.
struct NotchAgentRestingWing: View {
    let leading: Bool
    @ObservedObject private var usage = AgentUsageService.shared
    @AppStorage(DefaultsKey.notchAgentsLimitDisplay) private var display = NotchAgentLimitDisplay.remaining.rawValue
    @AppStorage(DefaultsKey.notchAgentsLimitFocus) private var focus = NotchAgentLimitFocus.mostUsed.rawValue

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            content(now: context.date)
        }
    }

    @ViewBuilder private func content(now: Date) -> some View {
        let snapshot = usage.snapshot
        let limit = NotchAgentSupport.restingLimit(snapshot, focus: NotchAgentLimitFocus(rawValue: focus) ?? .mostUsed, now: now)
        let used = display == NotchAgentLimitDisplay.used.rawValue
        if let limit {
            let tint = agentLimitTint(limit.provider, usedFraction: limit.window.usedFraction)
            // As on its card, a reading that missed its checks shows quieter.
            let opacity = NotchAgentSupport.limitOpacity(
                stale: NotchAgentSupport.staleLimit(snapshot, provider: limit.provider,
                                                    claudeAccount: !usage.claudeProfile.isDefault, now: now) != nil)
            if leading {
                NotchAgentRing(value: used ? limit.window.usedFraction : limit.window.remainingFraction,
                               tint: tint, lineWidth: 2)
                    .frame(width: 11, height: 11)
                    .opacity(opacity)
            } else {
                Text(AgentFormat.percent(used ? limit.window.usedFraction : limit.window.remainingFraction))
                    .font(.system(size: 9, weight: .medium))
                    .opacity(opacity)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        } else if let provider = AgentProvider.allCases.first(where: snapshot.seen.contains) {
            if leading {
                NotchAgentMark(provider: provider, size: 10)
            } else {
                Text(AgentFormat.cost(snapshot, for: .today))
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
    }
}
