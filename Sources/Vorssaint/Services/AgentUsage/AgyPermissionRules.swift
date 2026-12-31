// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Clean-room POSIX shell tokenizer and Antigravity `command(...)` permission
/// rule evaluator. Loads allow and deny lists from CLI settings, global config,
/// and any project configuration matching one of the supplied workspace paths.
struct AgyPermissionRules: Equatable, Sendable {
    enum Verdict: Equatable, Sendable {
        case allowed
        case denied
        case unknown
    }

    let allowRules: [String]
    let denyRules: [String]

    private static let maxRuleFileBytes = 1024 * 1024

    init(allowRules: [String] = [], denyRules: [String] = []) {
        self.allowRules = allowRules.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        self.denyRules = denyRules.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Load rules from:
    /// 1. `~/.gemini/antigravity-cli/settings.json` (`permissions.allow` / `permissions.deny`)
    /// 2. `~/.gemini/config/config.json` (`userSettings.globalPermissionGrants`)
    /// 3. `~/.gemini/config/projects/*.json` matching any path in `workspacePaths`,
    ///    falling back to `outside-of-project.json` when no project matches.
    static func load(
        workspacePaths: [String],
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> AgyPermissionRules {
        var allows: [String] = []
        var denies: [String] = []

        func appendRules(_ extracted: (allow: [String], deny: [String])) {
            allows.append(contentsOf: extracted.allow)
            denies.append(contentsOf: extracted.deny)
        }

        // (a) Antigravity CLI settings.json
        let cliSettingsURL = homeDirectory
            .appendingPathComponent(".gemini", isDirectory: true)
            .appendingPathComponent("antigravity-cli", isDirectory: true)
            .appendingPathComponent("settings.json", isDirectory: false)
        if let json = readJSONObject(at: cliSettingsURL),
           let permissions = json["permissions"] as? [String: Any] {
            appendRules(extractRuleLists(from: permissions))
        }

        // (b) Global config.json
        let configURL = homeDirectory
            .appendingPathComponent(".gemini", isDirectory: true)
            .appendingPathComponent("config", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
        if let json = readJSONObject(at: configURL),
           let userSettings = json["userSettings"] as? [String: Any],
           let grants = userSettings["globalPermissionGrants"] {
            appendRules(extractGrants(from: grants))
        }

        // (c) Project configs matching ANY path in workspacePaths
        let projectsDir = homeDirectory
            .appendingPathComponent(".gemini", isDirectory: true)
            .appendingPathComponent("config", isDirectory: true)
            .appendingPathComponent("projects", isDirectory: true)
        let normalizedWorkspaces = workspacePaths.compactMap(normalizePath)
        var matchedAnyProject = false

        if !normalizedWorkspaces.isEmpty,
           let entries = try? FileManager.default.contentsOfDirectory(
               at: projectsDir,
               includingPropertiesForKeys: [.isRegularFileKey],
               options: [.skipsHiddenFiles]
           ) {
            let jsonFiles = entries
                .filter { $0.pathExtension.lowercased() == "json" && $0.lastPathComponent != "outside-of-project.json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }

            for fileURL in jsonFiles {
                guard let projectJSON = readJSONObject(at: fileURL) else { continue }
                let roots = extractProjectRoots(from: projectJSON).compactMap(normalizePath)
                guard !roots.isEmpty else { continue }
                let matches = normalizedWorkspaces.contains { workspace in
                    roots.contains { root in path(workspace, isWithinOrEqualTo: root) }
                }
                guard matches else { continue }
                matchedAnyProject = true
                appendRules(extractProjectRules(from: projectJSON))
            }
        }

        if !matchedAnyProject {
            let fallbackURL = projectsDir.appendingPathComponent("outside-of-project.json", isDirectory: false)
            if let fallbackJSON = readJSONObject(at: fallbackURL) {
                appendRules(extractProjectRules(from: fallbackJSON))
            }
        }

        return AgyPermissionRules(
            allowRules: deduplicate(allows),
            denyRules: deduplicate(denies)
        )
    }

    func verdict(for command: String) -> Verdict {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .unknown }

        guard let parsed = ShellParser.parse(trimmed) else {
            // Unclosed quotes, unclosed substitution, or malformed shell input.
            return .unknown
        }
        guard !parsed.segments.isEmpty else { return .unknown }

        let normalizedFull = normalizeWhitespaceOutsideQuotes(trimmed)

        // Deny always wins, across full command and every individual segment.
        for rawRule in denyRules {
            guard let pattern = extractCommandPattern(from: rawRule) else { continue }
            if matchesDenyPattern(pattern, fullCommand: normalizedFull, parsed: parsed) {
                return .denied
            }
        }

        let isChained = parsed.segments.count > 1
        let hasSubstitution = parsed.hasSubstitution

        // Check full-command exact allow match first (covers explicit chained/substitution rules).
        for rawRule in allowRules {
            guard let pattern = extractCommandPattern(from: rawRule) else { continue }
            let cleanPattern = stripWildcard(pattern).pattern
            if !pattern.hasSuffix("*") && exactCommandMatch(pattern: cleanPattern, command: normalizedFull) {
                return .allowed
            }
        }

        if isChained || hasSubstitution {
            // For chained or substitution commands, every segment must exactly match an allow rule.
            guard !parsed.hasDanglingOperator else { return .unknown }
            let exactAllowPatterns = allowRules.compactMap { raw -> String? in
                guard let pattern = extractCommandPattern(from: raw) else { return nil }
                if pattern.hasSuffix(":*") || pattern.hasSuffix("*") { return nil }
                return normalizeWhitespaceOutsideQuotes(pattern)
            }
            let allExact = parsed.segments.allSatisfy { segment in
                let normalizedSegment = normalizeWhitespaceOutsideQuotes(segment.raw)
                return exactAllowPatterns.contains(normalizedSegment)
            }
            return allExact ? .allowed : .unknown
        }

        // Single segment with no substitution: allow prefix or exact match.
        guard !parsed.hasDanglingOperator, let segment = parsed.segments.first else {
            return .unknown
        }
        for rawRule in allowRules {
            guard let pattern = extractCommandPattern(from: rawRule) else { continue }
            if matchesSingleSegmentAllow(pattern: pattern, segment: segment) {
                return .allowed
            }
        }

        return .unknown
    }

    // MARK: - Rule Matching

    private func matchesDenyPattern(
        _ pattern: String,
        fullCommand: String,
        parsed: ShellParser.Result
    ) -> Bool {
        let stripped = stripWildcard(pattern)
        let normalizedPattern = normalizeWhitespaceOutsideQuotes(stripped.pattern)
        guard !normalizedPattern.isEmpty else { return false }

        if exactCommandMatch(pattern: normalizedPattern, command: fullCommand) {
            return true
        }

        // If the deny rule itself contains chaining or substitution, check raw substring equality on full command.
        if let parsedPattern = ShellParser.parse(normalizedPattern),
           parsedPattern.segments.count > 1 || parsedPattern.hasSubstitution {
            return stripped.isWildcard && fullCommand.hasPrefix(normalizedPattern)
        }

        // Otherwise, deny if any segment matches the rule exactly or by token-boundary prefix.
        guard let patternTokens = ShellParser.tokenizeSegment(normalizedPattern), !patternTokens.isEmpty else {
            return false
        }
        for segment in parsed.segments {
            let normalizedSegment = normalizeWhitespaceOutsideQuotes(segment.raw)
            if exactCommandMatch(pattern: normalizedPattern, command: normalizedSegment) {
                return true
            }
            if hasTokenPrefix(tokens: segment.tokens, prefix: patternTokens) {
                return true
            }
            if stripped.isWildcard && normalizedSegment.hasPrefix(normalizedPattern) {
                return true
            }
        }
        return false
    }

    private func matchesSingleSegmentAllow(
        pattern: String,
        segment: ShellParser.Segment
    ) -> Bool {
        let stripped = stripWildcard(pattern)
        let normalizedPattern = normalizeWhitespaceOutsideQuotes(stripped.pattern)
        guard !normalizedPattern.isEmpty else { return false }

        let normalizedSegment = normalizeWhitespaceOutsideQuotes(segment.raw)
        if exactCommandMatch(pattern: normalizedPattern, command: normalizedSegment) {
            return true
        }

        if let patternTokens = ShellParser.tokenizeSegment(normalizedPattern),
           !patternTokens.isEmpty,
           hasTokenPrefix(tokens: segment.tokens, prefix: patternTokens) {
            return true
        }

        if stripped.isWildcard && normalizedSegment.hasPrefix(normalizedPattern) {
            return true
        }
        return false
    }

    private func exactCommandMatch(pattern: String, command: String) -> Bool {
        normalizeWhitespaceOutsideQuotes(pattern) == command
    }

    private func hasTokenPrefix(tokens: [String], prefix: [String]) -> Bool {
        guard prefix.count <= tokens.count else { return false }
        for index in prefix.indices {
            if tokens[index] != prefix[index] { return false }
        }
        return true
    }

    private func extractCommandPattern(from rawRule: String) -> String? {
        let trimmed = rawRule.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("command("), trimmed.hasSuffix(")") else {
            return nil
        }
        let start = trimmed.index(trimmed.startIndex, offsetBy: "command(".count)
        let end = trimmed.index(before: trimmed.endIndex)
        guard start < end else { return nil }
        let inner = trimmed[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
        return inner.isEmpty ? nil : inner
    }

    private func stripWildcard(_ pattern: String) -> (pattern: String, isWildcard: Bool) {
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix(":*") {
            return (String(trimmed.dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines), true)
        }
        if trimmed.hasSuffix(" *") {
            return (String(trimmed.dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines), true)
        }
        if trimmed.hasSuffix("*") {
            return (String(trimmed.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines), true)
        }
        return (trimmed, false)
    }

    // MARK: - JSON Extraction

    private static func readJSONObject(at url: URL) -> [String: Any]? {
        let fm = FileManager.default
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isRegularFile == true,
              values.isSymbolicLink != true,
              (values.fileSize ?? 0) <= maxRuleFileBytes,
              fm.isReadableFile(atPath: url.path),
              let data = try? Data(contentsOf: url),
              data.count <= maxRuleFileBytes,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }

    private static func extractRuleLists(from dict: [String: Any]) -> (allow: [String], deny: [String]) {
        let allow = (dict["allow"] as? [Any])?.compactMap { $0 as? String } ?? []
        let deny = (dict["deny"] as? [Any])?.compactMap { $0 as? String } ?? []
        return (allow, deny)
    }

    private static func extractGrants(from raw: Any) -> (allow: [String], deny: [String]) {
        if let dict = raw as? [String: Any] {
            var allow: [String] = []
            var deny: [String] = []
            let direct = extractRuleLists(from: dict)
            allow.append(contentsOf: direct.allow)
            deny.append(contentsOf: direct.deny)

            if let grants = dict["grants"] {
                let nested = extractGrants(from: grants)
                allow.append(contentsOf: nested.allow)
                deny.append(contentsOf: nested.deny)
            }
            if let permissions = dict["permissions"] as? [String: Any] {
                let nested = extractRuleLists(from: permissions)
                allow.append(contentsOf: nested.allow)
                deny.append(contentsOf: nested.deny)
            }
            return (allow, deny)
        }

        if let list = raw as? [Any] {
            var allow: [String] = []
            var deny: [String] = []
            for entry in list {
                if let rule = entry as? String {
                    allow.append(rule)
                } else if let obj = entry as? [String: Any] {
                    let rule = (obj["rule"] as? String)
                        ?? (obj["pattern"] as? String)
                        ?? (obj["command"] as? String)
                    guard let rule else { continue }
                    let decision = (obj["decision"] as? String)
                        ?? (obj["action"] as? String)
                        ?? (obj["effect"] as? String)
                    let isAllowed = (obj["allow"] as? Bool) ?? (obj["allowed"] as? Bool)
                    if decision?.lowercased() == "deny" || isAllowed == false {
                        deny.append(rule)
                    } else if decision?.lowercased() == "allow" || isAllowed == true || decision == nil {
                        allow.append(rule)
                    }
                }
            }
            return (allow, deny)
        }

        return ([], [])
    }

    private static func extractProjectRules(from dict: [String: Any]) -> (allow: [String], deny: [String]) {
        var allow: [String] = []
        var deny: [String] = []

        if let permissions = dict["permissions"] as? [String: Any] {
            let extracted = extractRuleLists(from: permissions)
            allow.append(contentsOf: extracted.allow)
            deny.append(contentsOf: extracted.deny)
        }
        if let grants = dict["permissionGrants"] {
            let extracted = extractGrants(from: grants)
            allow.append(contentsOf: extracted.allow)
            deny.append(contentsOf: extracted.deny)
        }
        if let allowed = dict["allowedCommands"] as? [String] {
            allow.append(contentsOf: allowed.map { $0.hasPrefix("command(") ? $0 : "command(\($0))" })
        }
        if let denied = dict["deniedCommands"] as? [String] {
            deny.append(contentsOf: denied.map { $0.hasPrefix("command(") ? $0 : "command(\($0))" })
        }
        return (allow, deny)
    }

    private static func extractProjectRoots(from dict: [String: Any]) -> [String] {
        var roots: [String] = []
        let singleKeys = ["workspacePath", "rootPath", "root", "folder", "path", "projectPath", "uri", "workspaceRoot"]
        let arrayKeys = ["workspacePaths", "folders", "paths", "roots", "workspaceRoots"]

        for key in singleKeys {
            if let value = dict[key] as? String { roots.append(value) }
        }
        for key in arrayKeys {
            if let values = dict[key] as? [Any] {
                for value in values {
                    if let str = value as? String {
                        roots.append(str)
                    } else if let obj = value as? [String: Any] {
                        if let path = obj["path"] as? String ?? obj["uri"] as? String {
                            roots.append(path)
                        }
                    }
                }
            }
        }
        return roots
    }

    private static func normalizePath(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if value.hasPrefix("file://"), let url = URL(string: value) {
            value = url.path
        }
        let expanded = (value as NSString).expandingTildeInPath
        let standardized = URL(fileURLWithPath: expanded).resolvingSymlinksInPath().standardizedFileURL.path
        if standardized.count > 1 && standardized.hasSuffix("/") {
            return String(standardized.dropLast())
        }
        return standardized
    }

    private static func path(_ candidate: String, isWithinOrEqualTo root: String) -> Bool {
        if candidate == root { return true }
        if root == "/" { return candidate.hasPrefix("/") }
        return candidate.hasPrefix(root + "/")
    }

    private static func deduplicate(_ items: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in items where seen.insert(item).inserted {
            result.append(item)
        }
        return result
    }

    private func normalizeWhitespaceOutsideQuotes(_ input: String) -> String {
        var result = ""
        var inSingle = false
        var inDouble = false
        var escaped = false
        var pendingSpace = false

        for ch in input.trimmingCharacters(in: .whitespacesAndNewlines) {
            if escaped {
                if pendingSpace { result.append(" "); pendingSpace = false }
                result.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" && !inSingle {
                if pendingSpace { result.append(" "); pendingSpace = false }
                result.append(ch)
                escaped = true
                continue
            }
            if ch == "'" && !inDouble {
                if pendingSpace { result.append(" "); pendingSpace = false }
                inSingle.toggle()
                result.append(ch)
                continue
            }
            if ch == "\"" && !inSingle {
                if pendingSpace { result.append(" "); pendingSpace = false }
                inDouble.toggle()
                result.append(ch)
                continue
            }
            if !inSingle && !inDouble && (ch == " " || ch == "\t") {
                pendingSpace = !result.isEmpty
                continue
            }
            if pendingSpace {
                result.append(" ")
                pendingSpace = false
            }
            result.append(ch)
        }
        return result
    }
}

// MARK: - POSIX Shell Lexer

private enum ShellParser {
    struct Segment {
        let raw: String
        let tokens: [String]
    }

    struct Result {
        let segments: [Segment]
        let hasSubstitution: Bool
        let hasDanglingOperator: Bool
    }

    /// Splits a shell command line on `&&`, `||`, `;`, `|`, `&`, and `\n`
    /// while respecting quotes, escapes, redirections (`2>&1`, `&>`), and
    /// detecting `$(...)` and backtick command substitutions. Returns `nil`
    /// on unclosed quotes, unclosed `$(`, or unclosed backticks.
    static func parse(_ input: String) -> Result? {
        let chars = Array(input)
        var index = 0
        var segmentStart = 0
        var inSingle = false
        var inDouble = false
        var hasSubstitution = false
        var hasDanglingOperator = false
        var sawOperator = false
        var segments: [Segment] = []

        func flushSegment(upTo endIndex: Int, afterOperator: Bool) {
            let raw = String(chars[segmentStart..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !raw.isEmpty {
                let tokens = tokenizeSegment(raw) ?? []
                segments.append(Segment(raw: raw, tokens: tokens))
                hasDanglingOperator = afterOperator
            } else if afterOperator && !segments.isEmpty {
                hasDanglingOperator = true
            }
            if afterOperator { sawOperator = true }
        }

        while index < chars.count {
            let ch = chars[index]

            if inSingle {
                if ch == "'" { inSingle = false }
                index += 1
                continue
            }

            if ch == "\\" {
                if index + 1 < chars.count {
                    index += 2
                } else {
                    // Trailing unescaped backslash leaves input incomplete.
                    return nil
                }
                continue
            }

            if ch == "`" {
                hasSubstitution = true
                index += 1
                var closed = false
                while index < chars.count {
                    if chars[index] == "\\" && index + 1 < chars.count {
                        index += 2
                        continue
                    }
                    if chars[index] == "`" {
                        closed = true
                        index += 1
                        break
                    }
                    index += 1
                }
                guard closed else { return nil }
                continue
            }

            if ch == "$" && index + 1 < chars.count && chars[index + 1] == "(" {
                hasSubstitution = true
                guard let afterParen = skipBalancedCommandSubstitution(chars, start: index + 2) else {
                    return nil
                }
                index = afterParen
                continue
            }

            if inDouble {
                if ch == "\"" { inDouble = false }
                index += 1
                continue
            }

            if ch == "'" {
                inSingle = true
                index += 1
                continue
            }

            if ch == "\"" {
                inDouble = true
                index += 1
                continue
            }

            if ch == "#" {
                let isWordStart = index == segmentStart
                    || chars[index - 1].isWhitespace
                    || ";|&\n".contains(chars[index - 1])
                if isWordStart {
                    while index < chars.count && chars[index] != "\n" {
                        index += 1
                    }
                    continue
                }
            }

            // Two-character control operators: && and ||
            if ch == "&" && index + 1 < chars.count && chars[index + 1] == "&" {
                flushSegment(upTo: index, afterOperator: true)
                index += 2
                segmentStart = index
                continue
            }
            if ch == "|" && index + 1 < chars.count && chars[index + 1] == "|" {
                flushSegment(upTo: index, afterOperator: true)
                index += 2
                segmentStart = index
                continue
            }

            // Single-character control operators: ;, |, &, \n
            // Avoid splitting shell redirections like 2>&1, >&2, <&0, &>.
            if ch == "&" {
                let prev = index > 0 ? chars[index - 1] : nil
                let next = index + 1 < chars.count ? chars[index + 1] : nil
                if prev == ">" || prev == "<" || next == ">" {
                    index += 1
                    continue
                }
            }
            if ch == ";" || ch == "|" || ch == "&" || ch == "\n" {
                flushSegment(upTo: index, afterOperator: true)
                index += 1
                segmentStart = index
                continue
            }

            index += 1
        }

        if inSingle || inDouble { return nil }
        flushSegment(upTo: chars.count, afterOperator: false)
        if sawOperator && segments.isEmpty { return nil }

        return Result(
            segments: segments,
            hasSubstitution: hasSubstitution,
            hasDanglingOperator: hasDanglingOperator
        )
    }

    static func tokenizeSegment(_ raw: String) -> [String]? {
        let chars = Array(raw)
        var tokens: [String] = []
        var current = ""
        var inToken = false
        var inSingle = false
        var inDouble = false
        var index = 0

        while index < chars.count {
            let ch = chars[index]

            if inSingle {
                if ch == "'" {
                    inSingle = false
                } else {
                    current.append(ch)
                }
                index += 1
                continue
            }

            if ch == "\\" {
                if index + 1 < chars.count {
                    inToken = true
                    let next = chars[index + 1]
                    if inDouble && !("\"\\$`\n".contains(next)) {
                        current.append("\\")
                    }
                    if next != "\n" {
                        current.append(next)
                    }
                    index += 2
                } else {
                    return nil
                }
                continue
            }

            if inDouble {
                if ch == "\"" {
                    inDouble = false
                } else {
                    current.append(ch)
                }
                index += 1
                continue
            }

            if ch == "'" {
                inToken = true
                inSingle = true
                index += 1
                continue
            }

            if ch == "\"" {
                inToken = true
                inDouble = true
                index += 1
                continue
            }

            if ch.isWhitespace {
                if inToken {
                    tokens.append(current)
                    current = ""
                    inToken = false
                }
                index += 1
                continue
            }

            inToken = true
            current.append(ch)
            index += 1
        }

        if inSingle || inDouble { return nil }
        if inToken { tokens.append(current) }
        return tokens
    }

    private static func skipBalancedCommandSubstitution(_ chars: [Character], start: Int) -> Int? {
        var index = start
        var depth = 1
        var inSingle = false
        var inDouble = false

        while index < chars.count {
            let ch = chars[index]

            if inSingle {
                if ch == "'" { inSingle = false }
                index += 1
                continue
            }
            if ch == "\\" && index + 1 < chars.count {
                index += 2
                continue
            }
            if ch == "`" {
                index += 1
                var closed = false
                while index < chars.count {
                    if chars[index] == "\\" && index + 1 < chars.count {
                        index += 2
                        continue
                    }
                    if chars[index] == "`" {
                        closed = true
                        index += 1
                        break
                    }
                    index += 1
                }
                if !closed { return nil }
                continue
            }
            if inDouble {
                if ch == "\"" { inDouble = false }
                index += 1
                continue
            }
            if ch == "'" {
                inSingle = true
            } else if ch == "\"" {
                inDouble = true
            } else if ch == "(" {
                depth += 1
            } else if ch == ")" {
                depth -= 1
                if depth == 0 { return index + 1 }
            }
            index += 1
        }
        return nil
    }
}
