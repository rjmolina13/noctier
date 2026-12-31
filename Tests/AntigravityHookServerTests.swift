// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CryptoKit
import Darwin
import Foundation

/// Tests for Antigravity permission rules, live diffs, hook server config
/// management, statusLine quota parsing, and localized strings.
enum AntigravityHookServerTests {
    static func run(_ suite: TestSuite) {
        permissionRules(suite)
        liveDiff(suite)
        hooksConfiguration(suite)
        statusLineConfigurationAndParsing(suite)
        localizedStrings(suite)
    }

    private static func makeTempDir(prefix: String) -> URL {
        let dir = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("\(prefix)-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: AgyPermissionRules

    private static func permissionRules(_ suite: TestSuite) {
        let root = makeTempDir(prefix: "agy-rules")
        defer { try? FileManager.default.removeItem(at: root) }

        let wsA = root.appendingPathComponent("ws-a", isDirectory: true)
        let wsB = root.appendingPathComponent("ws-b", isDirectory: true)
        let home = root.appendingPathComponent("home", isDirectory: true)
        let projectsDir = home.appendingPathComponent(".gemini/config/projects", isDirectory: true)
        for dir in [wsA, wsB, projectsDir] {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        // Write multi-root project rule files and outside-of-project.json fallback.
        let projectA = """
        {
          "workspacePaths": ["\(wsA.path)"],
          "permissions": {
            "allow": ["command(git status)", "command(ls:*)"],
            "deny": ["command(rm -rf:*)"]
          }
        }
        """
        let projectB = """
        {
          "workspacePaths": ["\(wsB.path)"],
          "permissions": {
            "allow": ["command(swift test:*)"],
            "deny": ["command(curl:*)"]
          }
        }
        """
        let outsideProject = """
        {
          "permissions": {
            "allow": ["command(pwd)"],
            "deny": ["command(sudo:*)"]
          }
        }
        """
        try? Data(projectA.utf8).write(to: projectsDir.appendingPathComponent("project-a.json"))
        try? Data(projectB.utf8).write(to: projectsDir.appendingPathComponent("project-b.json"))
        try? Data(outsideProject.utf8).write(to: projectsDir.appendingPathComponent("outside-of-project.json"))

        // Direct rule evaluation: POSIX shell operators (&&, ||, ;, |) & quotes.
        let directRules = AgyPermissionRules(
            allowRules: ["command(git status)", "command(ls)", "command(pwd)", "command(echo ok)", "command(echo:*)"],
            denyRules: ["command(rm -rf:*)", "command(curl:*)"]
        )
        suite.expect(directRules.verdict(for: "git status && ls || pwd ; echo ok") == .allowed,
                     "chained command where every segment matches an exact allow rule is allowed")
        suite.expect(directRules.verdict(for: #"echo "a && b | c""#) == .allowed,
                     "quoted shell operators stay within a single segment")
        suite.expect(directRules.verdict(for: "ls | git status") == .allowed,
                     "piped segments matching exact allow rules are allowed")

        // Unclosed quotes and command substitutions ($() and backticks) -> .unknown.
        suite.expect(directRules.verdict(for: #"echo "unclosed quote"#) == .unknown,
                     "unclosed double quote returns .unknown")
        suite.expect(directRules.verdict(for: "echo 'unclosed single") == .unknown,
                     "unclosed single quote returns .unknown")
        suite.expect(directRules.verdict(for: "echo $(whoami)") == .unknown,
                     "$() command substitution without exact rule returns .unknown")
        suite.expect(directRules.verdict(for: "echo `whoami`") == .unknown,
                     "backtick command substitution without exact rule returns .unknown")

        // Deny-over-allow precedence.
        let precedenceRules = AgyPermissionRules(
            allowRules: ["command(rm -rf:*)", "command(git status)", "command(ls:*)"],
            denyRules: ["command(rm -rf:*)", "command(curl:*)"]
        )
        suite.expect(precedenceRules.verdict(for: "rm -rf /tmp/demo") == .denied,
                     "deny rule takes precedence over matching allow rule")
        suite.expect(precedenceRules.verdict(for: "git status && curl https://example.com") == .denied,
                     "deny rule in any chained segment denies the entire command")

        // Multi-root workspacePaths lookup.
        let loadedMulti = AgyPermissionRules.load(
            workspacePaths: [wsA.path, wsB.path],
            homeDirectory: home
        )
        suite.expect(loadedMulti.verdict(for: "swift test --filter Foo") == .allowed,
                     "multi-root workspacePaths loads allow rules from matching workspace")
        suite.expect(loadedMulti.verdict(for: "curl https://example.com") == .denied,
                     "multi-root workspacePaths loads deny rules from matching workspace")
        suite.expect(loadedMulti.verdict(for: "pwd") == .unknown,
                     "matched workspace rules do not fall back to outside-of-project.json")

        // Fallback to outside-of-project.json when no workspace root matches.
        let outsidePath = root.appendingPathComponent("unmatched-folder", isDirectory: true).path
        let loadedOutside = AgyPermissionRules.load(
            workspacePaths: [outsidePath],
            homeDirectory: home
        )
        suite.expect(loadedOutside.verdict(for: "pwd") == .allowed
                        && loadedOutside.verdict(for: "sudo whoami") == .denied,
                     "unmatched workspacePaths fall back to outside-of-project.json")
    }

    // MARK: AntigravityLiveDiff

    private static func liveDiff(_ suite: TestSuite) {
        let targetPath = "/tmp/vorssaint-diff-sample.swift"
        let initial = "let a = 1\nlet b = 2\nlet c = 3\n"

        // write_to_file
        let writeItem = AntigravityLiveDiff.extract(
            toolName: "write_to_file",
            args: [
                "TargetFile": targetPath,
                "CodeContent": "let a = 1\nlet b = 20\nlet c = 3\n"
            ],
            readExistingFile: { _ in initial }
        )
        suite.expect(writeItem != nil && writeItem?.addedLines == 1 && writeItem?.removedLines == 1,
                     "write_to_file computes diff against existing file content")

        // replace_file_content
        let replaceItem = AntigravityLiveDiff.extract(
            toolName: "replace_file_content",
            args: [
                "TargetFile": targetPath,
                "TargetContent": "let b = 2",
                "ReplacementContent": "let b = 42",
                "StartLine": 2,
                "EndLine": 2
            ]
        )
        suite.expect(replaceItem != nil
                        && replaceItem?.previewLines.contains(where: { $0.kind == .removed && $0.text == "let b = 2" }) == true
                        && replaceItem?.previewLines.contains(where: { $0.kind == .added && $0.text == "let b = 42" }) == true,
                     "replace_file_content extracts removed and added preview lines")

        // multi_replace_file_content
        let multiItem = AntigravityLiveDiff.extract(
            toolName: "multi_replace_file_content",
            args: [
                "TargetFile": targetPath,
                "ReplacementChunks": [
                    ["TargetContent": "let a = 1", "ReplacementContent": "let a = 10", "StartLine": 1, "EndLine": 1],
                    ["TargetContent": "let c = 3", "ReplacementContent": "let c = 30", "StartLine": 3, "EndLine": 3]
                ]
            ]
        )
        suite.expect(multiItem != nil && multiItem?.addedLines == 2 && multiItem?.removedLines == 2,
                     "multi_replace_file_content combines all replacement chunks")

        // 256 KB file cap and 512 KB total retained cap.
        suite.expect(AntigravityLiveDiff.maxFileBytes == 256 * 1024
                        && AntigravityLiveDiff.maxTotalBytes == 512 * 1024,
                     "live diff enforces 256 KB per-file and 512 KB total caps")
        let hugeContent = String(repeating: "line\n", count: 70_000) // ~350 KB > 256 KB
        let cappedItem = AntigravityLiveDiff.extract(
            toolName: "write_to_file",
            args: ["TargetFile": targetPath, "CodeContent": hugeContent],
            readExistingFile: { _ in "" }
        )
        suite.expect(cappedItem?.truncated == true
                        && (cappedItem.map(AntigravityLiveDiff.approximateByteSize) ?? .max) <= AntigravityLiveDiff.maxTotalBytes,
                     "oversized write_to_file truncates cleanly within caps")

        let exhaustedBudget = AntigravityLiveDiff.extract(
            toolName: "write_to_file",
            args: ["TargetFile": targetPath, "CodeContent": "let x = 1\n"],
            existingTotalBytes: AntigravityLiveDiff.maxTotalBytes,
            readExistingFile: { _ in "" }
        )
        suite.expect(exhaustedBudget == nil,
                     "extract returns nil once 512 KB total budget is reached")
    }

    // MARK: AntigravityHookServer (hooks.json & SHA-256)

    private static func hooksConfiguration(_ suite: TestSuite) {
        let home = makeTempDir(prefix: "agy-hooks")
        defer { try? FileManager.default.removeItem(at: home) }

        let server = AntigravityHookServer(homeDirectory: home)
        let configDir = server.hooksConfigURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)

        let existingJSON = """
        {
          "customSiblingKey": "preserve-me",
          "externalHooks": {
            "enabled": true
          }
        }
        """
        try? Data(existingJSON.utf8).write(to: server.hooksConfigURL)
        suite.expect(server.hookInstallStatus() == .notInstalled,
                     "hooks.json without vorssaint group reports .notInstalled")

        do {
            let preview = try server.previewHookInstall()
            suite.expect(preview.hasChanges && !preview.isRemoval,
                         "previewHookInstall detects pending changes")
            if let afterObj = (try? JSONSerialization.jsonObject(with: Data(preview.afterText.utf8))) as? [String: Any],
               let group = afterObj[AntigravityHookServer.hookGroupKey] as? [String: Any],
               let hooks = group["hooks"] as? [String: Any],
               let preEntries = hooks["PreToolUse"] as? [[String: Any]],
               let sessionEntries = hooks["SessionStart"] as? [[String: Any]] {
                suite.expect(afterObj["customSiblingKey"] as? String == "preserve-me"
                                && (afterObj["externalHooks"] as? [String: Any])?["enabled"] as? Bool == true
                                && group["enabled"] as? Bool == true
                                && !sessionEntries.isEmpty
                                && preEntries.first?["timeout"] as? Int == 120,
                             "hooks.json preview preserves sibling keys and writes enabled: true, SessionStart, and 120s PreToolUse")
            } else {
                suite.expect(false, "previewHookInstall produces valid JSON with vorssaint hook group")
            }

            // Mutating the file after preview must trigger SHA-256 fingerprint mismatch.
            try Data("{\"customSiblingKey\":\"changed\"}\n".utf8).write(to: server.hooksConfigURL)
            var mismatchRejected = false
            do {
                try server.applyHookPreview(preview)
            } catch AntigravityHookServer.HookConfigError.fingerprintMismatch {
                mismatchRejected = true
            }
            suite.expect(mismatchRejected,
                         "applyHookPreview rejects SHA-256 fingerprint mismatch when hooks.json changed")

            // Fresh preview + install succeeds cleanly.
            let freshPreview = try server.previewHookInstall()
            try server.applyHookPreview(freshPreview)
            suite.expect(server.hookInstallStatus() == .installed,
                         "applyHookPreview installs hooks and transitions status to .installed")

            // Removal preserves sibling keys and removes only the vorssaint group.
            let removePreview = try server.previewHookRemove()
            try server.applyHookPreview(removePreview)
            suite.expect(server.hookInstallStatus() == .notInstalled,
                         "remove hook transitions status back to .notInstalled")
            let afterRemoveData = (try? Data(contentsOf: server.hooksConfigURL)) ?? Data()
            let afterRemoveObj = (try? JSONSerialization.jsonObject(with: afterRemoveData)) as? [String: Any]
            suite.expect(afterRemoveObj?["customSiblingKey"] as? String == "changed"
                            && afterRemoveObj?[AntigravityHookServer.hookGroupKey] == nil,
                         "removing vorssaint hooks preserves sibling keys in hooks.json")
        } catch {
            suite.expect(false, "hooks.json lifecycle failed unexpectedly: \(error)")
        }
    }

    // MARK: statusLine Config & Socket JSON Parsing

    private static func statusLineConfigurationAndParsing(_ suite: TestSuite) {
        let home = makeTempDir(prefix: "agy-sl")
        defer { try? FileManager.default.removeItem(at: home) }

        let previousHooks = UserDefaults.standard.object(forKey: DefaultsKey.notchAgentsAntigravityHooks)
        let previousStatusLine = UserDefaults.standard.object(forKey: DefaultsKey.notchAgentsAntigravityStatusLine)
        defer {
            restoreDefault(previousHooks, key: DefaultsKey.notchAgentsAntigravityHooks)
            restoreDefault(previousStatusLine, key: DefaultsKey.notchAgentsAntigravityStatusLine)
        }
        UserDefaults.standard.set(false, forKey: DefaultsKey.notchAgentsAntigravityHooks)
        UserDefaults.standard.set(true, forKey: DefaultsKey.notchAgentsAntigravityStatusLine)

        let server = AntigravityHookServer(homeDirectory: home)
        defer { server.stop() }

        // Test statusLine preview/install/remove in cliSettingsURL.
        do {
            let preview = try server.previewStatusLineInstall()
            try server.applyStatusLinePreview(preview)
            suite.expect(server.isStatusLineInstalled(),
                         "applyStatusLinePreview installs statusLine command")
            let removePreview = try server.previewStatusLineRemove()
            try server.applyStatusLinePreview(removePreview)
            suite.expect(!server.isStatusLineInstalled(),
                         "remove statusLine preview cleans up settings.json")
        } catch {
            suite.expect(false, "statusLine preview/install failed: \(error)")
        }

        // Test statusLine JSON parsing over the local Unix domain socket.
        let receivedLock = NSLock()
        var received: [AntigravityHookServer.StatusLineQuota] = []
        let semaphore = DispatchSemaphore(value: 0)
        server.onStatusLineQuota = { quota in
            receivedLock.lock()
            received.append(quota)
            let done = received.count >= 2
            receivedLock.unlock()
            if done {
                semaphore.signal()
            }
        }
        server.start()

        // Wait briefly for server socket to bind.
        let bindDeadline = Date().addingTimeInterval(2.0)
        while !FileManager.default.fileExists(atPath: server.socketURL.path) && Date() < bindDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }

        let payload1: [String: Any] = [
            "vorssaint_kind": "agy_statusline",
            "payload": [
                "tier": "pro",
                "used_percentage": 28.0,
                "reset_time": "2026-12-29T11:00:00Z"
            ]
        ]
        let payload2: [String: Any] = [
            "vorssaint_kind": "agy_statusline",
            "payload": [
                "plan_name": "ultra",
                "remaining_fraction": 0.40,
                "reset_time": "2026-12-29T12:00:00Z"
            ]
        ]
        suite.expect(sendJSONLine(payload1, to: server.socketURL.path)
                        && sendJSONLine(payload2, to: server.socketURL.path),
                     "statusLine payloads send cleanly over Unix socket")

        _ = semaphore.wait(timeout: .now() + 2.0)
        receivedLock.lock()
        let snapshot = received
        receivedLock.unlock()
        suite.expect(snapshot.count == 2,
                     "AntigravityHookServer delivers both parsed statusLine quota events")
        if snapshot.count == 2 {
            let pro = snapshot.first { $0.planName == "pro" }
            suite.expect(pro != nil
                            && pro?.windows.first?.resetsAt == AgentTimestamp.parse("2026-12-29T11:00:00Z"),
                         "statusLine parses plan tier and reset_time")
            suite.expectClose(pro?.windows.first?.usedPercent ?? -1, 28.0,
                              "statusLine parses used_percentage")

            let ultra = snapshot.first { $0.planName == "ultra" }
            suite.expect(ultra != nil,
                         "statusLine parses plan_name")
            suite.expectClose(ultra?.windows.first?.usedPercent ?? -1, 60.0,
                              "statusLine converts remaining_fraction into usedPercent")
        }
    }

    private static func sendJSONLine(_ object: [String: Any], to socketPath: String) -> Bool {
        guard var data = try? JSONSerialization.data(withJSONObject: object),
              socketPath.utf8.count < MemoryLayout.size(ofValue: sockaddr_un().sun_path) else {
            return false
        }
        data.append(0x0A)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var addr = sockaddr_un()
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { buffer in
            buffer.initializeMemory(as: UInt8.self, repeating: 0)
            for (index, byte) in socketPath.utf8.enumerated() {
                buffer[index] = byte
            }
        }
        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { return false }

        return data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return false }
            var sent = 0
            while sent < raw.count {
                let n = send(fd, base.advanced(by: sent), raw.count - sent, 0)
                if n > 0 { sent += n } else { return false }
            }
            return true
        }
    }

    private static func restoreDefault(_ value: Any?, key: String) {
        if let value {
            UserDefaults.standard.set(value, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    // MARK: AntigravityAgentStrings

    private static func localizedStrings(_ suite: TestSuite) {
        suite.expect(AppLanguage.allCases.count == 18,
                     "localization suite covers all 18 languages")
        for language in AppLanguage.allCases {
            let strings = FeatureStrings.antigravityAgent(language)
            let mirror = Mirror(reflecting: strings)
            var checked = 0
            for child in mirror.children {
                guard let value = child.value as? String else { continue }
                checked += 1
                let field = child.label ?? "field"
                suite.expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                             "\(language.rawValue).\(field) is non-empty")
                suite.expect(!value.contains("\u{2014}"),
                             "\(language.rawValue).\(field) contains no em dash")
            }
            suite.expect(checked > 0,
                         "\(language.rawValue) AntigravityAgentStrings exposes localized string fields")
        }
    }
}
