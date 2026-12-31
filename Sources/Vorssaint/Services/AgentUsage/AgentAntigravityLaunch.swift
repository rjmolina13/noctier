// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Reads optional subagent and swarm launch metadata JSON files under
/// `<root>/brain/<id>/...` or `<root>/messages/*.json` to recover a parent
/// conversation ID or inherited model when a transcript omits them.
enum AgentAntigravityLaunch {
    struct Info: Equatable, Sendable {
        var parentConversationId: String?
        var model: String?
    }

    private static let maxFileSize = 64 * 1024
    private static let maxMessageFiles = 64

    private static let brainRelativePaths = [
        "launch.json",
        "subagent.json",
        "metadata.json",
        ".system_generated/launch.json",
        ".system_generated/subagent.json",
        ".system_generated/metadata.json",
        ".system_generated/logs/launch.json",
        ".system_generated/logs/metadata.json",
    ]

    /// Resolves optional launch info for `conversationId` under `root`.
    /// Returns `nil` when no matching metadata file provides a parent or model.
    static func resolve(root: String, conversationId: String) -> Info? {
        guard !root.isEmpty, !conversationId.isEmpty,
              conversationId != ".", conversationId != "..",
              !conversationId.contains("/"), !conversationId.contains("\\") else { return nil }
        let rootURL = URL(fileURLWithPath: root, isDirectory: true)
        var merged = Info()

        let brainURL = rootURL
            .appendingPathComponent("brain", isDirectory: true)
            .appendingPathComponent(conversationId, isDirectory: true)
        for relative in brainRelativePaths {
            let candidate = brainURL.appendingPathComponent(relative, isDirectory: false)
            if let info = readInfo(at: candidate, conversationId: conversationId, requireTargetMatch: false) {
                merge(info, into: &merged)
                if merged.parentConversationId != nil && merged.model != nil { return merged }
            }
        }

        let messagesURL = rootURL.appendingPathComponent("messages", isDirectory: true)
        let directMessage = messagesURL.appendingPathComponent("\(conversationId).json", isDirectory: false)
        if let info = readInfo(at: directMessage, conversationId: conversationId, requireTargetMatch: false) {
            merge(info, into: &merged)
            if merged.parentConversationId != nil && merged.model != nil { return merged }
        }

        if let names = try? FileManager.default.contentsOfDirectory(atPath: messagesURL.path) {
            for name in names.sorted().prefix(maxMessageFiles) where name.hasSuffix(".json") && name != "\(conversationId).json" {
                let candidate = messagesURL.appendingPathComponent(name, isDirectory: false)
                let matchRequired = !name.contains(conversationId)
                if let info = readInfo(at: candidate, conversationId: conversationId, requireTargetMatch: matchRequired) {
                    merge(info, into: &merged)
                    if merged.parentConversationId != nil && merged.model != nil { return merged }
                }
            }
        }

        return (merged.parentConversationId != nil || merged.model != nil) ? merged : nil
    }

    /// Parses one launch or message JSON payload for `conversationId`.
    static func parseLaunchJSON(_ data: Data, conversationId: String, requireTargetMatch: Bool = false) -> Info? {
        guard data.count <= maxFileSize,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let targetID = firstNonEmpty(json, keys: [
            "conversation_id", "conversationId", "child_id", "childId",
            "subagent_id", "subagentId", "recipient", "target_id", "targetId",
        ])
        if requireTargetMatch {
            guard targetID == conversationId else { return nil }
        } else if let targetID, targetID != conversationId {
            return nil
        }

        let rawParent = firstNonEmpty(json, keys: [
            "parent_conversation_id", "parentConversationId",
            "parent_id", "parentId",
            "root_conversation_id", "rootConversationId",
            "caller_id", "callerId",
            "sender",
        ])
        let parent = rawParent.flatMap { candidate -> String? in
            candidate == conversationId ? nil : AgentLogParser.native(candidate)
        }

        let rawModel = firstNonEmpty(json, keys: [
            "inherited_model", "inheritedModel",
            "model_id", "modelId",
            "model_name", "modelName",
            "model",
        ])
        let model = rawModel.flatMap { candidate -> String? in
            let lower = candidate.lowercased()
            guard lower != "inherit", lower != "default", !candidate.hasPrefix("<") else { return nil }
            return AgentLogParser.native(candidate)
        }

        guard parent != nil || model != nil else { return nil }
        return Info(parentConversationId: parent, model: model)
    }

    private static func readInfo(at url: URL, conversationId: String, requireTargetMatch: Bool) -> Info? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attrs[.type] as? FileAttributeType) == .typeRegular,
              let size = attrs[.size] as? NSNumber, size.intValue > 0, size.intValue <= maxFileSize,
              let data = try? Data(contentsOf: url) else { return nil }
        return parseLaunchJSON(data, conversationId: conversationId, requireTargetMatch: requireTargetMatch)
    }

    private static func merge(_ source: Info, into target: inout Info) {
        if target.parentConversationId == nil { target.parentConversationId = source.parentConversationId }
        if target.model == nil { target.model = source.model }
    }

    private static func firstNonEmpty(_ json: [String: Any], keys: [String]) -> String? {
        for key in keys {
            guard let text = (json[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { continue }
            return text
        }
        return nil
    }
}
