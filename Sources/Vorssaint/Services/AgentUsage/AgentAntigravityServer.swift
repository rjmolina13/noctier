// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Reads Antigravity account quota via `agy -p /usage --output-format json`
/// inside an isolated temporary `--gemini_dir`. Requires `agy >= 1.1.11` so
/// older releases never spend quota treating `/usage` as a prompt.
enum AgentAntigravityServer {
    enum Failure: Error, Equatable, Sendable {
        case missing
        case outdated
        case needsSignIn
        case rateLimited
        case unreadable
        case unreachable
    }

    struct Summary: Equatable, Sendable {
        let limits: AgentLimits
        let plan: AgentPlan?
    }

    static let minimumUsageVersion = (major: 1, minor: 1, patch: 11)
    static let versionTimeout: TimeInterval = 5
    static let usageTimeout: TimeInterval = 25
    static let freshness: TimeInterval = 60
    static let backgroundFreshness: TimeInterval = 5 * 60
    static let retryAfter: TimeInterval = 5 * 60
    static let settledRetry: TimeInterval = 30 * 60
    static let maxOutputBytes = 512 * 1024

    static func interval(after failure: Failure?, repeated: Int = 1, pageVisible: Bool) -> TimeInterval {
        switch failure {
        case nil: return pageVisible ? freshness : backgroundFreshness
        case .unreachable?, .unreadable?, .rateLimited?:
            return min(settledRetry, retryAfter * Double(1 << min(3, max(0, repeated - 1))))
        case .missing?, .outdated?, .needsSignIn?:
            return settledRetry
        }
    }

    static func candidates(home: URL, searchPath: String? = nil) -> [URL] {
        var urls: [URL] = [
            URL(fileURLWithPath: "/opt/homebrew/bin/agy"),
            URL(fileURLWithPath: "/usr/local/bin/agy"),
            home.appendingPathComponent(".local/bin/agy"),
            home.appendingPathComponent(".gemini/antigravity/bin/agy"),
            URL(fileURLWithPath: "/Applications/Antigravity.app/Contents/Resources/app/bin/agy"),
            URL(fileURLWithPath: "/Applications/Antigravity.app/Contents/Resources/bin/agy"),
            URL(fileURLWithPath: "/Applications/Antigravity.app/Contents/Resources/agy"),
            home.appendingPathComponent("Applications/Antigravity.app/Contents/Resources/app/bin/agy"),
        ]
        for folder in (searchPath ?? "").split(separator: ":").map(String.init) where folder.hasPrefix("/") {
            urls.append(URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("agy"))
        }
        return urls
    }

    static func executable(home: URL, searchPath: String? = nil) -> URL? {
        candidates(home: home, searchPath: searchPath).first { url in
            var directory: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &directory)
                && !directory.boolValue
                && FileManager.default.isExecutableFile(atPath: url.path)
        }
    }

    static func loginShellPath() -> String? {
        HomebrewEnvironment.loginShellExports(shellPath: HomebrewCommandBuilder.currentShellPath)["PATH"]
    }

    static func environment(for executable: URL, searchPath: String?,
                            base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var env = base
        let folders = [executable.deletingLastPathComponent().path]
            + (searchPath.map { [$0] } ?? ["/opt/homebrew/bin", "/usr/local/bin"])
            + [base["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"]
        env["PATH"] = folders.joined(separator: ":")
        env["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
        return env
    }

    /// Runs the `--version` gate followed by an isolated `/usage` query.
    static func check(_ executable: URL, environment: [String: String]? = nil,
                      timeout: TimeInterval = usageTimeout,
                      cancellation: BoundedProcessCancellation? = nil,
                      now: Date = Date()) -> Result<Summary, Failure> {
        let env = environment ?? Self.environment(for: executable, searchPath: nil)
        let versionResult = BoundedProcessRunner.run(executable.path, ["--version"],
                                                     timeout: versionTimeout,
                                                     maxOutputBytes: 16 * 1024,
                                                     environment: env,
                                                     cancellation: cancellation)
        guard !versionResult.timedOut else { return .failure(.unreachable) }
        let versionText = String(decoding: versionResult.output, as: UTF8.self)
        guard versionResult.status == 0, supportsUsage(version: versionText) else {
            return .failure(.outdated)
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("vorssaint-agy-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        } catch {
            return .failure(.unreachable)
        }
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let arguments = [
            "--gemini_dir", tempRoot.path,
            "--app_data_dir", "isolated",
            "-p", "/usage",
            "--output-format", "json",
        ]
        let result = BoundedProcessRunner.run(executable.path, arguments,
                                              timeout: timeout,
                                              maxOutputBytes: maxOutputBytes,
                                              environment: env,
                                              cancellation: cancellation)
        guard !result.timedOut else { return .failure(.unreachable) }
        guard result.status == 0 else {
            let text = String(decoding: result.output, as: UTF8.self)
            return .failure(classifyFailure(text) ?? .unreachable)
        }
        return parseUsageOutput(result.output, now: now)
    }

    /// Parses the first semantic version tuple (`major.minor.patch`) in `text`.
    static func parseVersion(_ text: String) -> (major: Int, minor: Int, patch: Int)? {
        let bytes = Array(text.utf8)
        var index = 0
        while index < bytes.count {
            guard (0x30...0x39).contains(bytes[index]) else {
                index += 1
                continue
            }
            let start = index
            while index < bytes.count, (0x30...0x39).contains(bytes[index]) || bytes[index] == 0x2E {
                index += 1
            }
            let token = String(decoding: bytes[start..<index], as: UTF8.self)
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let parts = token.split(separator: ".").compactMap { Int($0) }
            if parts.count >= 2 {
                return (parts[0], parts[1], parts.count >= 3 ? parts[2] : 0)
            }
        }
        return nil
    }

    /// True when `version` is `>= 1.1.11`, the first release supporting `/usage`.
    static func supportsUsage(version: String) -> Bool {
        guard let parsed = parseVersion(version) else { return false }
        if parsed.major != minimumUsageVersion.major { return parsed.major > minimumUsageVersion.major }
        if parsed.minor != minimumUsageVersion.minor { return parsed.minor > minimumUsageVersion.minor }
        return parsed.patch >= minimumUsageVersion.patch
    }

    /// Parses either structured JSON or plain-text/TSV `/usage` output into
    /// `AgentLimits` and an optional `AgentPlan`.
    static func parseUsageOutput(_ data: Data, now: Date) -> Result<Summary, Failure> {
        let rawText = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawText.isEmpty else { return .failure(.unreadable) }

        if let json = extractJSONObject(data, text: rawText) {
            if let status = (json["status"] as? String)?.uppercased(), status == "ERROR" || status == "FAILED" {
                let message = (json["error"] as? String) ?? (json["response"] as? String) ?? rawText
                return .failure(classifyFailure(message) ?? .unreadable)
            }
            let plan = extractPlan(json)
            if let windows = extractJSONWindows(json, now: now), !windows.isEmpty {
                return .success(Summary(
                    limits: AgentLimits(provider: .antigravity, windows: windows, observedAt: now, source: .account),
                    plan: plan
                ))
            }
            if let response = json["response"] as? String, !response.isEmpty {
                let windows = parsePlainTextWindows(response, now: now)
                if !windows.isEmpty {
                    return .success(Summary(
                        limits: AgentLimits(provider: .antigravity, windows: windows, observedAt: now, source: .account),
                        plan: plan
                    ))
                }
                if let failure = classifyFailure(response) { return .failure(failure) }
            }
            return .failure(classifyFailure(rawText) ?? .unreadable)
        }

        let windows = parsePlainTextWindows(rawText, now: now)
        if !windows.isEmpty {
            return .success(Summary(
                limits: AgentLimits(provider: .antigravity, windows: windows, observedAt: now, source: .account),
                plan: nil
            ))
        }
        return .failure(classifyFailure(rawText) ?? .unreadable)
    }

    private static func extractJSONObject(_ data: Data, text: String) -> [String: Any]? {
        if let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            return object
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else {
            return nil
        }
        return (try? JSONSerialization.jsonObject(with: Data(text[start...end].utf8))) as? [String: Any]
    }

    private static func extractJSONWindows(_ json: [String: Any], now: Date) -> [AgentLimitWindow]? {
        let commandData = (json["command"] as? [String: Any])?["data"] as? [String: Any]
        guard let groups = (commandData?["groups"] as? [[String: Any]]) ?? (json["groups"] as? [[String: Any]]) else {
            return nil
        }
        var windows: [AgentLimitWindow] = []
        for group in groups {
            let groupName = (group["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let scope = compactScope(groupName)
            guard let buckets = group["buckets"] as? [[String: Any]] else { continue }
            for bucket in buckets {
                let rawID = (bucket["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let windowTag = ((bucket["window"] as? String) ?? (bucket["name"] as? String) ?? "").lowercased()
                let descriptor = windowDescriptor(windowTag)
                guard let usedPercent = extractUsedPercent(bucket) else { continue }
                let resetText = (bucket["reset_time"] as? String) ?? (bucket["resets_at"] as? String) ?? ""
                let resetsAt = resetText.isEmpty ? nil : AgentTimestamp.parse(resetText)
                if let resetsAt, resetsAt <= now { continue }
                let suffix = rawID.isEmpty ? "\(slug(scope ?? "all")).\(descriptor.slug)" : rawID
                windows.append(AgentLimitWindow(
                    id: "antigravity.\(suffix)",
                    kind: descriptor.kind,
                    minutes: descriptor.minutes,
                    scope: scope,
                    usedPercent: min(100, max(0, usedPercent)),
                    resetsAt: resetsAt
                ))
            }
        }
        return windows.sorted { ($0.minutes ?? .max) < ($1.minutes ?? .max) }
    }

    private static func extractUsedPercent(_ bucket: [String: Any]) -> Double? {
        if let value = finiteNumber(bucket["used_percent"]) { return value }
        if let value = finiteNumber(bucket["used_fraction"]) { return value * 100 }
        if let value = finiteNumber(bucket["remaining_fraction"]) { return (1 - value) * 100 }
        if let value = finiteNumber(bucket["remaining_percent"]) { return 100 - value }
        return nil
    }

    private static func extractPlan(_ json: [String: Any]) -> AgentPlan? {
        let commandData = (json["command"] as? [String: Any])?["data"] as? [String: Any]
        let sources: [Any?] = [
            commandData?["plan"], commandData?["tier"],
            json["plan"], json["tier"], json["subscription"],
        ]
        for source in sources {
            if let name = (source as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                return AgentPlan(name: name, monthlyPrice: nil)
            }
            if let dict = source as? [String: Any],
               let name = (dict["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                let monthly = finiteNumber(dict["monthly"]) ?? finiteNumber(dict["monthlyPrice"])
                return AgentPlan(name: name, monthlyPrice: monthly)
            }
        }
        return nil
    }

    private static func parsePlainTextWindows(_ text: String, now: Date) -> [AgentLimitWindow] {
        var windows: [AgentLimitWindow] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let columns = line.split(separator: "\t", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            if columns.count >= 3, let percent = parsePercent(columns[2]) {
                let scope = compactScope(columns[0])
                let label = columns[1].lowercased()
                let descriptor = windowDescriptor(label)
                let used = label.contains("used") ? percent : (100 - percent)
                let resetAt = columns.count >= 4 && !columns[3].isEmpty ? AgentTimestamp.parse(columns[3]) : nil
                if let resetAt, resetAt <= now { continue }
                windows.append(AgentLimitWindow(
                    id: "antigravity.\(slug(scope ?? "all")).\(descriptor.slug)",
                    kind: descriptor.kind,
                    minutes: descriptor.minutes,
                    scope: scope,
                    usedPercent: min(100, max(0, used)),
                    resetsAt: resetAt
                ))
                continue
            }

            let lower = line.lowercased()
            guard lower.contains("%"),
                  let percent = parsePercent(line),
                  lower.contains("weekly") || lower.contains("week") || lower.contains("5-hour")
                    || lower.contains("5h") || lower.contains("five hour") || lower.contains("session") else {
                continue
            }
            let descriptor = windowDescriptor(lower)
            let isUsed = lower.contains("used") && !lower.contains("remaining")
            let used = isUsed ? percent : (100 - percent)
            let scope = lower.contains("gemini") ? "Gemini"
                : (lower.contains("claude") || lower.contains("gpt") || lower.contains("3p") ? "Claude & GPT" : nil)
            windows.append(AgentLimitWindow(
                id: "antigravity.\(slug(scope ?? "all")).\(descriptor.slug)",
                kind: descriptor.kind,
                minutes: descriptor.minutes,
                scope: scope,
                usedPercent: min(100, max(0, used)),
                resetsAt: nil
            ))
        }
        return windows.sorted { ($0.minutes ?? .max) < ($1.minutes ?? .max) }
    }

    private static func windowDescriptor(_ text: String) -> (kind: AgentLimitWindow.Kind, minutes: Int?, slug: String) {
        if text.contains("5h") || text.contains("5-hour") || text.contains("five hour")
            || text.contains("five_hour") || text.contains("session") {
            return (.session, 300, "5h")
        }
        if text.contains("week") || text.contains("7d") {
            return (.weekly, 10_080, "weekly")
        }
        return (.other, nil, "other")
    }

    private static func compactScope(_ groupName: String) -> String? {
        let lower = groupName.lowercased()
        guard !lower.isEmpty else { return nil }
        if lower == "gemini models" || lower == "gemini" { return "Gemini" }
        if lower.contains("claude") && lower.contains("gpt") { return "Claude & GPT" }
        return groupName
    }

    private static func slug(_ value: String) -> String {
        let allowed = value.lowercased().map { char -> Character in
            (char.isLetter || char.isNumber) ? char : "-"
        }
        let collapsed = String(allowed).split(separator: "-").joined(separator: "-")
        return collapsed.isEmpty ? "default" : collapsed
    }

    private static func parsePercent(_ text: String) -> Double? {
        guard let percentIndex = text.firstIndex(of: "%") else { return nil }
        var start = percentIndex
        while start > text.startIndex {
            let prev = text.index(before: start)
            let ch = text[prev]
            if ch.isNumber || ch == "." {
                start = prev
            } else {
                break
            }
        }
        let number = Double(text[start..<percentIndex])
        guard let number, number.isFinite, (0...100).contains(number) else { return nil }
        return number
    }

    private static func finiteNumber(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        return double.isFinite ? double : nil
    }

    private static func classifyFailure(_ text: String) -> Failure? {
        let lower = text.lowercased()
        if lower.contains("not logged in") || lower.contains("sign in") || lower.contains("login")
            || lower.contains("unauthenticated") || lower.contains("not authenticated") || lower.contains("auth required") {
            return .needsSignIn
        }
        if lower.contains("rate limit") || lower.contains("too many requests") || lower.contains("429")
            || lower.contains("quota exceeded") || lower.contains("resource_exhausted") {
            return .rateLimited
        }
        if lower.contains("unknown command") || lower.contains("unknown flag") || lower.contains("unsupported") {
            return .outdated
        }
        return nil
    }
}
