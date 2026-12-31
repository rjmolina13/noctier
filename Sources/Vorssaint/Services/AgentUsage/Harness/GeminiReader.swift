// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Reads Gemini CLI session logs (`~/.gemini/tmp/<hash>/chats/session-*.json`
/// and `.jsonl` message lines), extracting user/model turns, token usage,
/// model names, and event timestamps.
struct GeminiReader: AgentHarnessReader {
    var provider: AgentProvider { .gemini }

    func parse(_ line: Data, state: inout AgentLogState, now: Date) -> [AgentLogEntry] {
        guard let json = AgentLogParser.object(line) else { return [] }
        adoptEnvelope(json, into: &state)

        if let messages = json["messages"] as? [[String: Any]] {
            var entries: [AgentLogEntry] = []
            for (index, message) in messages.enumerated() {
                entries.append(contentsOf: parseMessage(message, index: index, state: &state, now: now))
            }
            if let summaryEntry = parseSummaryUsage(json, state: &state, now: now) {
                entries.append(summaryEntry)
            }
            return entries
        }

        if json["type"] != nil || json["role"] != nil {
            return parseMessage(json, index: nil, state: &state, now: now)
        }

        if let summaryEntry = parseSummaryUsage(json, state: &state, now: now) {
            return [summaryEntry]
        }
        return []
    }

    /// Populates session ID from a `session-*.json` or `.jsonl` path when the
    /// log body has not supplied one yet.
    static func adopt(path: String, into state: inout AgentLogState) {
        let url = URL(fileURLWithPath: path)
        if state.session.isEmpty {
            let name = url.deletingPathExtension().lastPathComponent
            if !name.isEmpty { state.session = AgentLogParser.native(name) }
        }
    }

    /// Converts Gemini CLI `tokens`, Gemini API `usageMetadata`, or standard
    /// snake-case token dictionaries into `AgentTokens` (with uncached `input`
    /// and `output` including reasoning/thoughts).
    static func parseTokens(_ dict: [String: Any]) -> AgentTokens {
        if dict["promptTokenCount"] != nil || dict["candidatesTokenCount"] != nil {
            let prompt = AgentLogParser.int(dict["promptTokenCount"])
            let cached = min(prompt, AgentLogParser.int(dict["cachedContentTokenCount"]))
            let candidates = AgentLogParser.int(dict["candidatesTokenCount"])
            let thoughts = AgentLogParser.int(dict["thoughtsTokenCount"])
            return AgentTokens(input: prompt - cached, cacheWrite: 0, cacheRead: cached,
                               output: candidates + thoughts, reasoning: thoughts)
        }

        if dict["input"] != nil || dict["output"] != nil || dict["cached"] != nil || dict["thoughts"] != nil {
            let rawInput = AgentLogParser.int(dict["input"])
            let cached = AgentLogParser.int(dict["cached"])
            let rawOutput = AgentLogParser.int(dict["output"])
            let thoughts = AgentLogParser.int(dict["thoughts"])
            let tool = AgentLogParser.int(dict["tool"])
            let reportedTotal = AgentLogParser.int(dict["total"])
            let cachedIsSeparate = reportedTotal > 0 && rawInput + cached + rawOutput + thoughts + tool == reportedTotal
            let input = cachedIsSeparate ? rawInput : max(0, rawInput - min(rawInput, cached))
            return AgentTokens(input: input, cacheWrite: 0, cacheRead: cached,
                               output: rawOutput + thoughts, reasoning: thoughts)
        }

        let input = AgentLogParser.int(dict["input_tokens"])
        let cacheRead = max(AgentLogParser.int(dict["cache_read_input_tokens"]),
                            AgentLogParser.int(dict["cache_read_tokens"]))
        let cacheWrite = max(AgentLogParser.int(dict["cache_creation_input_tokens"]),
                             AgentLogParser.int(dict["cache_write_tokens"]))
        let rawOutput = AgentLogParser.int(dict["output_tokens"])
        let thoughts = max(AgentLogParser.int(dict["reasoning_tokens"]),
                           AgentLogParser.int(dict["thinking_tokens"]))
        let output = rawOutput >= thoughts ? rawOutput : rawOutput + thoughts
        return AgentTokens(input: input, cacheWrite: cacheWrite, cacheRead: cacheRead,
                           output: output, reasoning: thoughts)
    }

    private func parseMessage(_ message: [String: Any], index: Int?, state: inout AgentLogState,
                              now: Date) -> [AgentLogEntry] {
        adoptEnvelope(message, into: &state)
        let role = ((message["type"] as? String) ?? (message["role"] as? String) ?? "").lowercased()
        let eventDate = eventTimestamp(message)
        let date = eventDate ?? now
        let hasEventTimestamp = eventDate != nil

        switch role {
        case "user":
            state.turnOpen = true
            var entries: [AgentLogEntry] = [.turnBegan(date)]
            if !state.model.isEmpty || !state.project.isEmpty {
                entries.append(.turnContext(model: state.model, project: state.project))
            }
            return entries

        case "gemini", "model", "assistant":
            var entries: [AgentLogEntry] = []
            let toolCalls = message["toolCalls"] as? [[String: Any]] ?? message["tool_calls"] as? [[String: Any]] ?? []
            let hasToolCalls = !toolCalls.isEmpty
            let wasOpen = state.turnOpen
            if !wasOpen {
                state.turnOpen = true
                entries.append(.turnBegan(date))
            } else {
                entries.append(.turnActive(date))
            }
            if !state.model.isEmpty || !state.project.isEmpty {
                entries.append(.turnContext(model: state.model, project: state.project))
            }
            if let usage = extractUsage(message, index: index, state: &state, date: date,
                                        hasEventTimestamp: hasEventTimestamp) {
                state.sawUsageRecords = true
                entries.append(usage)
            }
            let status = (message["status"] as? String ?? "").lowercased()
            if status == "error" || status == "cancelled" || status == "canceled" {
                state.turnOpen = false
                entries.append(.turnEnded(date, completed: false, duration: nil))
            } else if !hasToolCalls {
                state.turnOpen = false
                entries.append(.turnEnded(date, completed: true, duration: nil))
            }
            return entries

        case "error":
            guard state.turnOpen else { return [] }
            state.turnOpen = false
            return [.turnEnded(date, completed: false, duration: nil)]

        case "result":
            var entries: [AgentLogEntry] = []
            if let usage = parseSummaryUsage(message, state: &state, now: date) {
                entries.append(usage)
            }
            if state.turnOpen {
                state.turnOpen = false
                let failed = (message["status"] as? String)?.lowercased() == "error"
                entries.append(.turnEnded(date, completed: !failed, duration: nil))
            }
            return entries

        default:
            return []
        }
    }

    private func extractUsage(_ message: [String: Any], index: Int?, state: inout AgentLogState,
                              date: Date, hasEventTimestamp: Bool) -> AgentLogEntry? {
        guard let rawTokens = (message["tokens"] as? [String: Any])
            ?? (message["usageMetadata"] as? [String: Any])
            ?? (message["usage"] as? [String: Any]) else { return nil }
        let tokens = Self.parseTokens(rawTokens)
        guard tokens.total > 0 else { return nil }
        let id = (message["id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let key: String
        if let id {
            key = "gemini:\(state.session):\(AgentLogParser.native(id))"
        } else if let index {
            key = "gemini:\(state.session):msg:\(index)"
        } else {
            key = "gemini:\(state.session):\(date.timeIntervalSince1970)"
        }
        let billable = AgentBillable(tokens: tokens, hasEventTimestamp: hasEventTimestamp)
        let priced = AgentPricing.cost(billable, model: state.model, at: hasEventTimestamp ? date : nil)
        let record = AgentUsageRecord(provider: .gemini, date: date, model: state.model, project: state.project,
                                      session: state.session, tokens: tokens, cost: priced.cost,
                                      savings: priced.savings)
        return .usage(key: key, record: record, billable: billable)
    }

    private func parseSummaryUsage(_ json: [String: Any], state: inout AgentLogState, now: Date) -> AgentLogEntry? {
        guard !state.sawUsageRecords else { return nil }
        let dict = (json["stats"] as? [String: Any])
            ?? (json["usageMetadata"] as? [String: Any])
            ?? (json["usage"] as? [String: Any])
        guard let dict else { return nil }
        let total = Self.parseTokens(dict)
        guard total.total > 0, total != state.lastTotal, total.total > (state.lastTotal?.total ?? 0) else { return nil }
        let previous = state.lastTotal ?? AgentTokens()
        let delta = AgentTokens(
            input: max(0, total.input - previous.input),
            cacheWrite: max(0, total.cacheWrite - previous.cacheWrite),
            cacheRead: max(0, total.cacheRead - previous.cacheRead),
            output: max(0, total.output - previous.output),
            reasoning: max(0, total.reasoning - previous.reasoning)
        )
        state.lastTotal = total
        guard delta.total > 0 else { return nil }
        let eventDate = eventTimestamp(json)
        let date = eventDate ?? now
        let billable = AgentBillable(tokens: delta, isAggregate: true, hasEventTimestamp: eventDate != nil)
        let priced = AgentPricing.cost(billable, model: state.model, at: eventDate)
        let key = "gemini:\(state.session):total:\(total.total)"
        let record = AgentUsageRecord(provider: .gemini, date: date, model: state.model, project: state.project,
                                      session: state.session, tokens: delta, cost: priced.cost,
                                      savings: priced.savings)
        return .usage(key: key, record: record, billable: billable)
    }

    private func adoptEnvelope(_ json: [String: Any], into state: inout AgentLogState) {
        if let sessionID = (json["sessionId"] as? String) ?? (json["session_id"] as? String), !sessionID.isEmpty {
            state.session = AgentLogParser.native(sessionID)
        }
        if let cwd = (json["cwd"] as? String) ?? (json["workspace"] as? String), !cwd.isEmpty {
            let project = AgentLogParser.projectName(cwd)
            if !project.isEmpty { state.project = project }
        }
        if let rawModel = (json["model"] as? String) ?? (json["modelVersion"] as? String),
           !rawModel.isEmpty, !rawModel.hasPrefix("<") {
            state.model = AgentLogParser.native(rawModel)
        }
    }

    private func eventTimestamp(_ json: [String: Any]) -> Date? {
        for key in ["timestamp", "lastUpdated", "created_at", "startTime"] {
            if let date = AgentLogParser.timestamp(json[key]) { return date }
        }
        return nil
    }
}
