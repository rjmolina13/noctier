// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Tests for Antigravity protobuf step metadata decoding, AntigravityReader,
/// GeminiReader, AgentAntigravityServer, and KeepAwake agent automation support.
enum AntigravityAgentTests {
    static func run(_ suite: TestSuite) {
        stepUsageProtobuf(suite)
        antigravityReader(suite)
        geminiReader(suite)
        antigravityServer(suite)
        keepAwakeAgentHolding(suite)
    }

    // MARK: Protobuf Helpers

    private static func encodeVarint(_ value: UInt64) -> Data {
        var data = Data()
        var current = value
        while true {
            var byte = UInt8(current & 0x7F)
            current >>= 7
            if current != 0 {
                byte |= 0x80
            }
            data.append(byte)
            if current == 0 { break }
        }
        return data
    }

    private static func encodeVarintField(_ field: Int, value: UInt64) -> Data {
        var data = encodeVarint(UInt64((field << 3) | 0))
        data.append(encodeVarint(value))
        return data
    }

    private static func encodeLengthDelimited(_ field: Int, payload: Data) -> Data {
        var data = encodeVarint(UInt64((field << 3) | 2))
        data.append(encodeVarint(UInt64(payload.count)))
        data.append(payload)
        return data
    }

    // MARK: AntigravityStepUsage

    private static func stepUsageProtobuf(_ suite: TestSuite) {
        // Synthetic protobuf StepMetadata with field 9 (usage submessage):
        // field 2 = input, field 3 = output, field 4 = cacheWrite, field 5 = cacheRead.
        var usageMsg = Data()
        usageMsg.append(encodeVarintField(2, value: 1_250))  // input
        usageMsg.append(encodeVarintField(3, value: 420))    // output
        usageMsg.append(encodeVarintField(4, value: 310))    // cacheWrite
        usageMsg.append(encodeVarintField(5, value: 8_900))  // cacheRead

        var stepMetadata = Data()
        stepMetadata.append(encodeLengthDelimited(9, payload: usageMsg))

        if let decoded = AntigravityStepUsage.decodeStepMetadata(stepMetadata) {
            suite.expect(decoded.input == 1_250
                            && decoded.output == 420
                            && decoded.cacheWrite == 310
                            && decoded.cacheRead == 8_900,
                         "decodeStepMetadata decodes input, output, cacheWrite, and cacheRead from field 9")
        } else {
            suite.expect(false, "decodeStepMetadata should decode valid synthetic field 9 wire bytes")
        }

        // Fields 9 + 10 output verification succeeds when matching and rejects mismatch.
        var partsMatch = usageMsg
        partsMatch.append(encodeVarintField(9, value: 300))
        partsMatch.append(encodeVarintField(10, value: 120))
        suite.expect(AntigravityStepUsage.decodeStepMetadata(encodeLengthDelimited(9, payload: partsMatch))?.output == 420,
                     "decodeStepMetadata accepts consistent field 9 + 10 output sum")

        var partsMismatch = usageMsg
        partsMismatch.append(encodeVarintField(9, value: 300))
        partsMismatch.append(encodeVarintField(10, value: 999))
        suite.expect(AntigravityStepUsage.decodeStepMetadata(encodeLengthDelimited(9, payload: partsMismatch)) == nil,
                     "decodeStepMetadata rejects inconsistent field 9 + 10 output sum")

        // Empty, truncated, and invalid wire inputs must fail safely without crashing.
        suite.expect(AntigravityStepUsage.decodeStepMetadata(Data()) == nil,
                     "empty protobuf data returns nil")
        suite.expect(AntigravityStepUsage.decodeStepMetadata(Data([0x4A, 0x20, 0x08, 0x01])) == nil,
                     "truncated length-delimited field 9 returns nil safely")
        suite.expect(AntigravityStepUsage.decodeStepMetadata(Data([0x4F, 0x01, 0x02])) == nil,
                     "invalid protobuf wire type returns nil safely")
        suite.expect(AntigravityStepUsage.decodeStepMetadata(Data(repeating: 0x80, count: 16)) == nil,
                     "unterminated varint returns nil safely")
    }

    // MARK: AntigravityReader

    private static func antigravityReader(_ suite: TestSuite) {
        let reader = AntigravityReader()
        let base = AgentTimestamp.parse("2026-12-29T06:00:00Z") ?? Date()
        var state = AgentLogState()
        let store = AgentUsageStore()
        store.reportsTransitions = true

        // 1. USER_INPUT opens a turn.
        let userInput = Data("""
        {"type":"USER_INPUT","created_at":"2026-12-29T06:00:00Z","conversation_id":"agy-s1","cwd":"/Users/me/code/vorssaint"}
        """.utf8)
        let userEntries = reader.parse(userInput, state: &state, now: base)
        suite.expect(userEntries.contains { if case .turnBegan = $0 { return true }; return false },
                     "Antigravity USER_INPUT opens a turn")
        let userEvents = store.apply(userEntries, file: "transcript.jsonl", provider: reader.provider,
                                     tracksTurns: true, modified: base, now: base)
        suite.expect(userEvents.isEmpty && !store.turns.isEmpty,
                     "Antigravity USER_INPUT registers an active turn without finishing")

        // 2. PLANNER_RESPONSE (in progress) records token usage and keeps turn open.
        let t1 = base.addingTimeInterval(5)
        let plannerStep = Data("""
        {"type":"PLANNER_RESPONSE","step_index":1,"created_at":"2026-12-29T06:00:05Z","conversation_id":"agy-s1",\
        "model":"gemini-2.5-pro","status":"RUNNING","tool_calls":[{"name":"read_file"}],\
        "usage":{"input_tokens":600,"output_tokens":100,"cache_read_tokens":2000,"cache_write_tokens":50}}
        """.utf8)
        let stepEntries = reader.parse(plannerStep, state: &state, now: t1)
        let stepEvents = store.apply(stepEntries, file: "transcript.jsonl", provider: reader.provider,
                                     tracksTurns: true, modified: t1, now: t1)
        suite.expect(stepEvents.isEmpty,
                     "intermediate Antigravity PLANNER_RESPONSE keeps turn active without finishing")

        // 3. PLANNER_RESPONSE with status DONE defers settlement via .turnSettledDeferred.
        let t2 = base.addingTimeInterval(8)
        let doneStep = Data("""
        {"type":"PLANNER_RESPONSE","step_index":2,"created_at":"2026-12-29T06:00:08Z","conversation_id":"agy-s1",\
        "model":"gemini-2.5-pro","status":"DONE",\
        "usage":{"input_tokens":400,"output_tokens":150,"cache_read_tokens":2000,"cache_write_tokens":100}}
        """.utf8)
        let doneEntries = reader.parse(doneStep, state: &state, now: t2)
        suite.expect(doneEntries.contains {
            if case .turnSettledDeferred(_, finishes: true) = $0 { return true }
            return false
        }, "Antigravity DONE emits .turnSettledDeferred for deferred settlement")
        let doneEvents = store.apply(doneEntries, file: "transcript.jsonl", provider: reader.provider,
                                     tracksTurns: true, modified: t2, now: t2)
        suite.expect(doneEvents.isEmpty,
                     "Antigravity DONE defers turn completion rather than finishing immediately")

        // 4. SYSTEM_MESSAGE after DONE continues without emitting a duplicate finish.
        let t3 = base.addingTimeInterval(10)
        let systemMessage = Data("""
        {"type":"SYSTEM_MESSAGE","created_at":"2026-12-29T06:00:10Z","conversation_id":"agy-s1"}
        """.utf8)
        let sysEntries = reader.parse(systemMessage, state: &state, now: t3)
        let sysEvents = store.apply(sysEntries, file: "transcript.jsonl", provider: reader.provider,
                                    tracksTurns: true, modified: t3, now: t3)
        suite.expect(sysEntries.isEmpty && sysEvents.isEmpty,
                     "Antigravity SYSTEM_MESSAGE after DONE produces no duplicate finish")

        // 5. Token accounting across both steps.
        let total = store.records.reduce(AgentTokens()) { acc, record in
            var next = acc
            next += record.tokens
            return next
        }
        suite.expect(total.input == 1000 && total.output == 250 && total.cacheRead == 4000 && total.cacheWrite == 150,
                     "AntigravityReader accounts input, output, cacheRead, and cacheWrite tokens")
    }

    // MARK: GeminiReader

    private static func geminiReader(_ suite: TestSuite) {
        let reader = GeminiReader()
        let now = AgentTimestamp.parse("2026-12-29T06:10:00Z") ?? Date()
        var state = AgentLogState()

        let chatJSON = Data("""
        {
          "sessionId": "gem-session-1",
          "projectHash": "abc123",
          "startTime": "2026-12-29T06:05:00Z",
          "lastUpdated": "2026-12-29T06:10:00Z",
          "messages": [
            {
              "id": "m1",
              "timestamp": "2026-12-29T06:05:00Z",
              "type": "user",
              "content": "Inspect build"
            },
            {
              "id": "m2",
              "timestamp": "2026-12-29T06:05:12Z",
              "type": "gemini",
              "model": "gemini-2.5-pro",
              "tokens": {
                "input": 2400,
                "output": 510,
                "cached": 1800,
                "thoughts": 190,
                "total": 4900
              }
            }
          ]
        }
        """.utf8)

        let entries = reader.parse(chatJSON, state: &state, now: now)
        let usageRecords: [AgentUsageRecord] = entries.compactMap { entry in
            if case .usage(_, let record, _) = entry { return record }
            return nil
        }
        suite.expect(usageRecords.count == 1,
                     "GeminiReader extracts usage record from Gemini CLI chat JSON")
        if let record = usageRecords.first {
            suite.expect(record.model == "gemini-2.5-pro"
                            && record.tokens.input == 2400
                            && record.tokens.cacheRead == 1800
                            && record.tokens.reasoning == 190
                            && record.tokens.output == 700,
                         "GeminiReader preserves model, input, cached, thoughts, and combined output tokens")
        }

        suite.expect(reader.parse(Data("not-json".utf8), state: &state, now: now).isEmpty,
                     "GeminiReader ignores malformed JSON safely")
    }

    // MARK: AgentAntigravityServer

    private static func antigravityServer(_ suite: TestSuite) {
        let v110 = AgentAntigravityServer.parseVersion("1.1.10")
        let v111 = AgentAntigravityServer.parseVersion("agy 1.1.11 (build 42)")
        let v200 = AgentAntigravityServer.parseVersion("2.0.0")
        let vInvalid = AgentAntigravityServer.parseVersion("unknown")

        suite.expect(v110?.major == 1 && v110?.minor == 1 && v110?.patch == 10
                        && v111?.patch == 11 && v200?.major == 2 && vInvalid == nil,
                     "parseVersion parses semver tuples and rejects non-version strings")
        suite.expect(!AgentAntigravityServer.supportsUsage(version: "1.1.10")
                        && AgentAntigravityServer.supportsUsage(version: "1.1.11")
                        && AgentAntigravityServer.supportsUsage(version: "2.0.0"),
                     "supportsUsage requires version 1.1.11 or newer")

        let now = AgentTimestamp.parse("2026-12-29T06:00:00Z") ?? Date()
        let jsonOutput = """
        {
          "plan": "pro",
          "groups": [
            {
              "name": "Gemini",
              "buckets": [
                { "id": "5h", "window": "session", "used_percent": 34.5, "reset_time": "2026-12-29T11:00:00Z" },
                { "id": "weekly", "window": "weekly", "used_percent": 12.0, "reset_time": "2027-01-04T00:00:00Z" }
              ]
            }
          ]
        }
        """
        switch AgentAntigravityServer.parseUsageOutput(Data(jsonOutput.utf8), now: now) {
        case .success(let summary):
            suite.expect(summary.plan?.name == "pro"
                            && summary.limits.windows.count == 2
                            && summary.limits.windows.first?.kind == .session
                            && summary.limits.windows.last?.kind == .weekly,
                         "parseUsageOutput parses structured JSON plan and quota windows")
            suite.expectClose(summary.limits.windows.first?.usedPercent ?? -1, 34.5,
                              "parseUsageOutput preserves JSON used_percent")
        case .failure(let error):
            suite.expect(false, "parseUsageOutput should parse JSON usage output, got \(error)")
        }

        let plainTextOutput = """
        Gemini Models\t5-hour used\t42%\t2026-12-29T11:00:00Z
        Claude & GPT\tWeekly used\t18%\t2027-01-04T00:00:00Z
        """
        switch AgentAntigravityServer.parseUsageOutput(Data(plainTextOutput.utf8), now: now) {
        case .success(let summary):
            suite.expect(summary.limits.windows.count == 2
                            && summary.limits.windows.first?.kind == .session
                            && summary.limits.windows.last?.kind == .weekly,
                         "parseUsageOutput parses plain text TSV usage windows")
            suite.expectClose(summary.limits.windows.first?.usedPercent ?? -1, 42.0,
                              "parseUsageOutput preserves plain text percentage")
        case .failure(let error):
            suite.expect(false, "parseUsageOutput should parse plain text usage output, got \(error)")
        }

        if case .failure(.unreadable) = AgentAntigravityServer.parseUsageOutput(Data(), now: now) {
            suite.expect(true, "empty usage output returns .unreadable")
        } else {
            suite.expect(false, "empty usage output should return .unreadable")
        }
    }

    // MARK: KeepAwakeAutomationSupport (#3001)

    private static func keepAwakeAgentHolding(_ suite: TestSuite) {
        suite.expect(!KeepAwakeAutomationSupport.shouldHoldForActiveAgents(
            waitForAgentsEnabled: false, liveAgentCount: 2),
                     "disabled wait-for-agents setting does not hold Mac awake")
        suite.expect(!KeepAwakeAutomationSupport.shouldHoldForActiveAgents(
            waitForAgentsEnabled: true, liveAgentCount: 0),
                     "zero live agents do not hold Mac awake")
        suite.expect(KeepAwakeAutomationSupport.shouldHoldForActiveAgents(
            waitForAgentsEnabled: true, liveAgentCount: 1),
                     "one or more live agents hold Mac awake when enabled")

        suite.expect(KeepAwakeAutomationSupport.waitingStatusText(
            waitForAgentsEnabled: true, liveAgentCount: 0) == nil,
                     "waitingStatusText returns nil when no agents are active")
        suite.expect(KeepAwakeAutomationSupport.waitingStatusText(
            waitForAgentsEnabled: true, liveAgentCount: 1) == "Waiting for 1 AI agent to finish",
                     "waitingStatusText formats singular live agent")
        suite.expect(KeepAwakeAutomationSupport.waitingStatusText(
            waitForAgentsEnabled: true, liveAgentCount: 3) == "Waiting for 3 AI agents to finish",
                     "waitingStatusText formats plural live agents")

        let enabled = KeepAwakeAutomationSupport.enabledConditions(
            externalDisplayEnabled: false,
            powerEnabled: false,
            runningAppsEnabled: false,
            aiAgentsRunningEnabled: true
        )
        let matching = KeepAwakeAutomationSupport.matchingConditions(
            externalDisplayEnabled: false,
            externalDisplayConnected: false,
            powerEnabled: false,
            connectedToPower: false,
            runningAppsEnabled: false,
            selectedAppsRunning: false,
            aiAgentsRunningEnabled: true,
            aiAgentsRunning: true
        )
        suite.expect(enabled == [.aiAgentsRunning] && matching == [.aiAgentsRunning],
                     "KeepAwakeAutomationCondition.aiAgentsRunning integrates with enabled and matching conditions")
    }
}
