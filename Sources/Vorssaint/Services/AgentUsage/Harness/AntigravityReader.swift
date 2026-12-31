// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Reads Antigravity `transcript.jsonl` session logs. A user prompt opens a
/// turn, planner steps record model/token usage (falling back to the sibling
/// conversation SQLite DB when usage is omitted), and final `DONE` planner
/// responses settle via deferred turn settlement so post-`DONE` retries do
/// not spam duplicate finish alerts.
struct AntigravityReader: AgentHarnessReader {
    var provider: AgentProvider { .antigravity }
    let transcriptFile: String?

    init(transcriptFile: String? = nil) {
        self.transcriptFile = transcriptFile
    }

    func parse(_ line: Data, state: inout AgentLogState, now: Date) -> [AgentLogEntry] {
        parse(line, state: &state, now: now, transcriptFile: transcriptFile)
    }

    func parse(_ line: Data, state: inout AgentLogState, now: Date, transcriptFile: String?) -> [AgentLogEntry] {
        guard let envelope = AgentLogObject(line),
              let rawType = envelope.string("type", maxBytes: 96),
              !rawType.isEmpty else { return [] }
        let kind = Self.normalizedType(rawType)
        let date = Self.eventDate(envelope) ?? now
        let hasEventTimestamp = Self.eventDate(envelope) != nil

        Self.adoptInlineMetadata(envelope, into: &state)

        switch kind {
        case "USER_INPUT":
            guard !state.antigravitySubagent else { return [] }
            state.turnOpen = true
            state.antigravityFinalDate = nil
            var entries: [AgentLogEntry] = [.turnBegan(date)]
            if !state.model.isEmpty || !state.project.isEmpty {
                entries.append(.turnContext(model: state.model, project: state.project))
            }
            return entries

        case "PLANNER_RESPONSE":
            return parsePlannerResponse(envelope, line: line, state: &state, date: date,
                                        hasEventTimestamp: hasEventTimestamp, transcriptFile: transcriptFile)

        case "SYSTEM_MESSAGE":
            guard !state.antigravitySubagent, state.turnOpen else { return [] }
            // Keep a deferred DONE settlement intact when a late system message arrives.
            if state.antigravityFinalDate != nil { return [] }
            return [.turnActive(date)]

        case "ERROR_MESSAGE":
            guard !state.antigravitySubagent, state.turnOpen else { return [] }
            if state.antigravityFinalDate != nil { return [] }
            return [.turnSettledDeferred(date, finishes: false)]

        default:
            guard !state.antigravitySubagent, state.turnOpen, state.antigravityFinalDate == nil else { return [] }
            return [.turnActive(date)]
        }
    }

    /// Resolves session ID, workspace name, parent root ID, and optional
    /// inherited model from the transcript path, summary index, and launch JSON.
    static func adopt(path: String, into state: inout AgentLogState) {
        guard let info = conversationInfo(from: path) else { return }
        if state.session.isEmpty {
            state.session = AgentLogParser.native(info.conversationId)
        }
        if let indexed = AgentAntigravityIndex.entry(for: info.conversationId, root: info.root) {
            if let workspace = indexed.workspaceName, !workspace.isEmpty {
                state.project = workspace
                state.antigravityNamedWorkspace = true
            }
            if let parent = indexed.parentConversationId, !parent.isEmpty, parent != info.conversationId {
                state.antigravitySubagent = true
                state.antigravityRoot = parent
            }
        }
        if !state.antigravitySubagent || state.model.isEmpty,
           let launch = AgentAntigravityLaunch.resolve(root: info.root, conversationId: info.conversationId) {
            if !state.antigravitySubagent, let parent = launch.parentConversationId,
               !parent.isEmpty, parent != info.conversationId {
                state.antigravitySubagent = true
                state.antigravityRoot = parent
            }
            if state.model.isEmpty, let model = launch.model, !model.isEmpty {
                state.model = model
            }
        }
    }

    /// Extracts `<root>` and `<conversationId>` from paths shaped like
    /// `<root>/brain/<conversationId>/.system_generated/logs/transcript.jsonl`.
    static func conversationInfo(from path: String) -> (root: String, conversationId: String)? {
        let url = URL(fileURLWithPath: path)
        let components = url.pathComponents
        guard let brainIndex = components.lastIndex(of: "brain"),
              brainIndex >= 1,
              brainIndex + 1 < components.count else { return nil }
        let conversationId = components[brainIndex + 1]
        guard !conversationId.isEmpty, conversationId != ".", conversationId != ".." else { return nil }
        let rootComponents = Array(components[..<brainIndex])
        let root = NSString.path(withComponents: rootComponents)
        guard !root.isEmpty else { return nil }
        return (root: root, conversationId: conversationId)
    }

    private func parsePlannerResponse(_ envelope: AgentLogObject, line: Data, state: inout AgentLogState,
                                      date: Date, hasEventTimestamp: Bool,
                                      transcriptFile: String?) -> [AgentLogEntry] {
        let stepIndex = envelope.unsignedInteger("step_index")
        if let rawModel = envelope.string("model", maxBytes: 256),
           !rawModel.isEmpty, !rawModel.hasPrefix("<") {
            let model = AgentLogParser.native(rawModel)
            if state.antigravityModelDate == nil || date >= state.antigravityModelDate! {
                state.model = model
                state.antigravityModelDate = date
            }
        }

        let status = envelope.string("status", maxBytes: 64)?.uppercased() ?? ""
        let hasToolCalls = envelope.hasItems("tool_calls")
        var entries: [AgentLogEntry] = []

        if !state.antigravitySubagent {
            if status == "CANCELED" || status == "CANCELLED" {
                state.antigravityFinalDate = nil
                let wasOpen = state.turnOpen
                state.turnOpen = false
                if wasOpen {
                    entries.append(.turnEnded(date, completed: false, duration: nil))
                }
            } else if status == "ERROR" {
                if state.turnOpen && state.antigravityFinalDate == nil {
                    entries.append(.turnSettledDeferred(date, finishes: false))
                }
            } else if status == "DONE" && !hasToolCalls {
                let isNewFinal = state.antigravityFinalDate.map { date > $0 } ?? true
                if !state.turnOpen {
                    state.turnOpen = true
                    entries.append(.turnBegan(date))
                }
                if !state.model.isEmpty || !state.project.isEmpty {
                    entries.append(.turnContext(model: state.model, project: state.project))
                }
                if isNewFinal {
                    state.antigravityFinalDate = date
                    entries.append(.turnSettledDeferred(date, finishes: true))
                }
            } else {
                state.antigravityFinalDate = nil
                entries.append(state.turnOpen ? .turnActive(date) : .turnBegan(date))
                state.turnOpen = true
                if !state.model.isEmpty || !state.project.isEmpty {
                    entries.append(.turnContext(model: state.model, project: state.project))
                }
            }
        }

        if let usageEntry = extractUsage(envelope, line: line, state: &state, stepIndex: stepIndex,
                                         date: date, hasEventTimestamp: hasEventTimestamp,
                                         transcriptFile: transcriptFile) {
            // Place usage before a deferred finish so the turn's cost and tokens include this reply.
            if let settleIndex = entries.firstIndex(where: {
                if case .turnSettledDeferred = $0 { return true }
                return false
            }) {
                entries.insert(usageEntry, at: settleIndex)
            } else {
                entries.append(usageEntry)
            }
        }

        return entries
    }

    private func extractUsage(_ envelope: AgentLogObject, line: Data, state: inout AgentLogState,
                              stepIndex: Int?, date: Date, hasEventTimestamp: Bool,
                              transcriptFile: String?) -> AgentLogEntry? {
        if let stepIndex, state.antigravitySeenSteps.contains(stepIndex) { return nil }

        let tokens: AgentTokens?
        if let inline = Self.inlineTokens(envelope) {
            tokens = inline
        } else if let stepIndex, let transcriptFile {
            tokens = AntigravityStepUsage.readTokens(transcriptFile: transcriptFile, stepIndex: stepIndex)
        } else {
            tokens = nil
        }
        guard let tokens, tokens.total > 0 else { return nil }

        if let stepIndex {
            if state.antigravitySeenSteps.count > 2048 {
                let cutoff = max(0, stepIndex - 1024)
                state.antigravitySeenSteps = state.antigravitySeenSteps.filter { $0 >= cutoff }
            }
            state.antigravitySeenSteps.insert(stepIndex)
        }

        let billable = AgentBillable(tokens: tokens, hasEventTimestamp: hasEventTimestamp)
        let priced = AgentPricing.cost(billable, model: state.model, at: hasEventTimestamp ? date : nil)
        let key = stepIndex.map { "antigravity:\(state.session):step:\($0)" }
            ?? "antigravity:\(state.session):\(date.timeIntervalSince1970)"
        let record = AgentUsageRecord(
            provider: .antigravity,
            date: date,
            model: state.model,
            project: state.project,
            session: state.session,
            tokens: tokens,
            cost: priced.cost,
            savings: priced.savings
        )
        return .usage(key: key, record: record, billable: billable)
    }

    private static func inlineTokens(_ envelope: AgentLogObject) -> AgentTokens? {
        let source = envelope.object("usage") ?? envelope
        func count(_ key: String) -> Int {
            min(source.unsignedInteger(key) ?? 0, 1_000_000_000_000)
        }
        let input = count("input_tokens")
        let cacheRead = max(count("cache_read_tokens"), count("cache_read_input_tokens"))
        let cacheWrite = max(count("cache_write_tokens"), count("cache_creation_input_tokens"))
        let output = count("output_tokens")
        let reasoning = max(
            count("thinking_tokens"),
            source.object("output_tokens_details").map { min($0.unsignedInteger("thinking_tokens") ?? 0, 1_000_000_000_000) } ?? 0
        )
        let tokens = AgentTokens(input: input, cacheWrite: cacheWrite, cacheRead: cacheRead,
                                 output: output, reasoning: min(reasoning, output))
        return tokens.total > 0 ? tokens : nil
    }

    private static func adoptInlineMetadata(_ envelope: AgentLogObject, into state: inout AgentLogState) {
        if state.session.isEmpty, let session = envelope.string("conversation_id", maxBytes: 128), !session.isEmpty {
            state.session = AgentLogParser.native(session)
        }
        if !state.antigravitySubagent,
           let parent = envelope.string("parent_conversation_id", maxBytes: 128),
           !parent.isEmpty, parent != state.session {
            state.antigravitySubagent = true
            state.antigravityRoot = AgentLogParser.native(parent)
        }
        if !state.antigravityNamedWorkspace,
           let cwd = envelope.string("cwd", maxBytes: 1024), !cwd.isEmpty {
            let name = AgentLogParser.projectName(cwd)
            if !name.isEmpty { state.project = name }
        }
    }

    private static func normalizedType(_ raw: String) -> String {
        let upper = raw.uppercased()
        let prefix = "CORTEX_STEP_TYPE_"
        return upper.hasPrefix(prefix) ? String(upper.dropFirst(prefix.count)) : upper
    }

    private static func eventDate(_ envelope: AgentLogObject) -> Date? {
        for key in ["created_at", "timestamp", "updated_at"] {
            if let text = envelope.string(key, maxBytes: 64), let date = AgentTimestamp.parse(text) {
                return date
            }
            if let raw = envelope.unsignedInteger(key), let date = AgentLogParser.seconds(raw) {
                return date
            }
        }
        return nil
    }
}
