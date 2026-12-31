// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CryptoKit
import Darwin
import Foundation

/// Hardened local Unix-domain socket server, embedded relay installer, and safe
/// config updater for Antigravity real-time hooks and CLI statusLine quotas.
final class AntigravityHookServer: ObservableObject, @unchecked Sendable {
    static let shared = AntigravityHookServer()

    static let maxConnections = 32
    static let maxPayloadBytes = 1024 * 1024
    static let maxPending = 5
    static let maxRetainedDiffs = 20
    static let socketTimeoutSeconds: Int = 5
    static let approvalWaitSeconds: TimeInterval = 110.0
    static let handledDisplaySeconds: TimeInterval = 4.0
    static let preToolUseHookTimeout = 120
    static let defaultHookTimeout = 10
    static let hookGroupKey = "vorssaint"

    static let hookEvents: [String] = [
        "SessionStart",
        "PreInvocation",
        "PostInvocation",
        "PreToolUse",
        "PostToolUse",
        "Stop"
    ]

    // MARK: - Public Types

    enum ApprovalDecision: String, Equatable, Sendable {
        case allow
        case deny
        case ask
    }

    enum ApprovalStatus: Equatable, Sendable {
        case waiting
        case stillWaiting
        case handledExternally
    }

    struct PendingApproval: Identifiable, Equatable, Sendable {
        let id: UUID
        let conversationId: String
        let toolName: String
        let command: String?
        let summary: String
        let workspacePath: String?
        let workspaceName: String?
        let createdAt: Date
        var status: ApprovalStatus
        var diffID: String?
    }

    struct PendingQuestion: Identifiable, Equatable, Sendable {
        let id: UUID
        let conversationId: String
        let prompt: String
        let options: [String]
        let workspaceName: String?
        let createdAt: Date
    }

    struct HookLifecycleEvent: Equatable, Sendable {
        enum Kind: String, Sendable {
            case sessionStart = "SessionStart"
            case preInvocation = "PreInvocation"
            case postInvocation = "PostInvocation"
            case preToolUse = "PreToolUse"
            case postToolUse = "PostToolUse"
            case stop = "Stop"
        }

        let kind: Kind
        let conversationId: String
        let transcriptPath: String?
        let workspacePaths: [String]
        let toolName: String?
        let fullyIdle: Bool?
        let terminationReason: String?
        let timestamp: Date
    }

    struct StatusLineQuota: Equatable, Sendable {
        struct Window: Equatable, Sendable {
            let id: String
            let label: String
            let usedPercent: Double
            let resetsAt: Date?
        }

        let planName: String?
        let windows: [Window]
        let rawJSON: String
        let observedAt: Date
    }

    enum HookInstallStatus: Equatable, Sendable {
        case notInstalled
        case installed
        case legacyTimeout(current: Int)
    }

    enum ConfigTarget: String, Sendable {
        case hooks
        case statusLine
    }

    struct HookConfigPreview: Identifiable, Equatable, Sendable {
        let id: UUID
        let target: ConfigTarget
        let fileURL: URL
        let beforeText: String
        let afterText: String
        let fingerprint: String
        let isRemoval: Bool
        let hasChanges: Bool
        let pendingBackupData: Data?
    }

    enum HookConfigError: LocalizedError, Sendable {
        case fingerprintMismatch
        case invalidExistingJSON(String)
        case invalidDirectory(String)
        case socketPathTooLong
        case socketCreationFailed(Int32)
        case bindFailed(Int32)
        case listenFailed(Int32)
        case writeFailed(String)

        var errorDescription: String? {
            switch self {
            case .fingerprintMismatch:
                return "Configuration file changed after preview."
            case .invalidExistingJSON(let path):
                return "Existing JSON file could not be parsed: \(path)"
            case .invalidDirectory(let path):
                return "Directory is not owned by the current user or is a symlink: \(path)"
            case .socketPathTooLong:
                return "Unix socket path exceeds macOS sun_path limit."
            case .socketCreationFailed(let code):
                return "Failed to create Unix socket (errno \(code))."
            case .bindFailed(let code):
                return "Failed to bind Unix socket (errno \(code))."
            case .listenFailed(let code):
                return "Failed to listen on Unix socket (errno \(code))."
            case .writeFailed(let detail):
                return "Failed to write configuration: \(detail)"
            }
        }
    }

    // MARK: - Published State & Callbacks

    @Published var pendingApprovals: [PendingApproval] = []
    @Published var pendingQuestion: PendingQuestion?
    @Published var recentDiffs: [AntigravityDiffItem] = []
    @Published private(set) var isRunning = false
    @Published private(set) var lastError: String?

    var onLifecycleEvent: ((HookLifecycleEvent) -> Void)?
    var onStatusLineQuota: ((StatusLineQuota) -> Void)?

    // MARK: - Paths

    let homeDirectory: URL

    var appSupportDirectory: URL {
        homeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("Noctier", isDirectory: true)
    }

    var socketURL: URL {
        appSupportDirectory.appendingPathComponent("agent-hook.sock", isDirectory: false)
    }

    var relayURL: URL {
        appSupportDirectory.appendingPathComponent("vorssaint-hook", isDirectory: false)
    }

    var hooksConfigURL: URL {
        homeDirectory
            .appendingPathComponent(".gemini", isDirectory: true)
            .appendingPathComponent("config", isDirectory: true)
            .appendingPathComponent("hooks.json", isDirectory: false)
    }

    var cliSettingsURL: URL {
        homeDirectory
            .appendingPathComponent(".gemini", isDirectory: true)
            .appendingPathComponent("antigravity-cli", isDirectory: true)
            .appendingPathComponent("settings.json", isDirectory: false)
    }

    private var previousStatusLineBackupURL: URL {
        appSupportDirectory.appendingPathComponent("agy-statusline-previous.json", isDirectory: false)
    }

    // MARK: - Internal Concurrency State

    private struct PendingConnection {
        let id: UUID
        let conversationId: String
        var fd: Int32
        let readSource: DispatchSourceRead
        let timeoutWorkItem: DispatchWorkItem
        var didTimeout: Bool
        var closed: Bool
    }

    private let lock = NSLock()
    private let serverQueue = DispatchQueue(label: "com.noctier.antigravity-hook-server", qos: .userInitiated)
    private let connectionQueue = DispatchQueue(
        label: "com.noctier.antigravity-hook-connections",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private var listenFD: Int32 = -1
    private var acceptSource: DispatchSourceRead?
    private var activeConnections = 0
    private var pendingConnections: [UUID: PendingConnection] = [:]
    private var retainedDiffBytes = 0

    // MARK: - Init

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
        _ = signal(SIGPIPE, SIG_IGN)
    }

    deinit {
        stop()
    }

    // MARK: - Server Lifecycle

    /// Starts the local socket server if either hooks or statusLine relay is enabled,
    /// otherwise stops it.
    func syncRunningState() {
        let hooksOn = boolDefault(DefaultsKey.notchAgentsAntigravityHooks, fallback: false)
        let statusLineOn = boolDefault(DefaultsKey.notchAgentsAntigravityStatusLine, fallback: false)
        if hooksOn || statusLineOn {
            start()
        } else {
            stop()
        }
    }

    func start() {
        serverQueue.async { [weak self] in
            self?.startOnServerQueue()
        }
    }

    func stop() {
        let toCancel: [PendingConnection] = lock.withLock {
            let items = Array(pendingConnections.values)
            pendingConnections.removeAll()
            return items
        }
        for connection in toCancel {
            connection.timeoutWorkItem.cancel()
            writeDecisionAndClose(connection, decision: .ask, reason: "Noctier hook server stopped")
        }

        let sourceToCancel: DispatchSourceRead? = lock.withLock {
            let src = acceptSource
            acceptSource = nil
            listenFD = -1
            return src
        }
        sourceToCancel?.cancel()
        unlinkSocketIfOwned()

        DispatchQueue.main.async { [weak self] in
            self?.isRunning = false
        }
    }

    private func startOnServerQueue() {
        if lock.withLock({ listenFD >= 0 }) { return }
        _ = signal(SIGPIPE, SIG_IGN)

        do {
            try ensureSecureDirectory(appSupportDirectory)
            try installRelayScriptIfNeeded()
            let fd = try bindListeningSocket(at: socketURL.path)

            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: serverQueue)
            source.setEventHandler { [weak self] in
                self?.acceptPendingConnections(listenFD: fd)
            }
            source.setCancelHandler {
                close(fd)
            }

            lock.withLock {
                listenFD = fd
                acceptSource = source
            }
            source.resume()

            DispatchQueue.main.async { [weak self] in
                self?.isRunning = true
                self?.lastError = nil
            }
        } catch {
            let message = error.localizedDescription
            DispatchQueue.main.async { [weak self] in
                self?.isRunning = false
                self?.lastError = message
            }
        }
    }

    private func ensureSecureDirectory(_ url: URL) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(
                at: url,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: NSNumber(value: 0o700)]
            )
        }
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            throw HookConfigError.invalidDirectory(url.path)
        }
        let isDir = (info.st_mode & S_IFMT) == S_IFDIR
        let isLink = (info.st_mode & S_IFMT) == S_IFLNK
        guard isDir, !isLink, info.st_uid == getuid() else {
            throw HookConfigError.invalidDirectory(url.path)
        }
        if (info.st_mode & 0o777) != 0o700 {
            chmod(url.path, 0o700)
        }
    }

    private func unlinkSocketIfOwned() {
        var info = stat()
        guard lstat(socketURL.path, &info) == 0 else { return }
        let isSocket = (info.st_mode & S_IFMT) == S_IFSOCK
        if isSocket && info.st_uid == getuid() {
            unlink(socketURL.path)
        }
    }

    private func bindListeningSocket(at path: String) throws -> Int32 {
        let utf8 = Array(path.utf8)
        var addr = sockaddr_un()
        let maxPathBytes = MemoryLayout.size(ofValue: addr.sun_path)
        guard utf8.count < maxPathBytes else {
            throw HookConfigError.socketPathTooLong
        }

        // Remove stale socket only when lstat confirms it is a user-owned socket.
        var info = stat()
        if lstat(path, &info) == 0 {
            guard (info.st_mode & S_IFMT) == S_IFSOCK, info.st_uid == getuid() else {
                throw HookConfigError.invalidDirectory(path)
            }
            unlink(path)
        }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw HookConfigError.socketCreationFailed(errno)
        }

        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { buffer in
            buffer.initializeMemory(as: UInt8.self, repeating: 0)
            for (index, byte) in utf8.enumerated() {
                buffer[index] = byte
            }
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else {
            let err = errno
            close(fd)
            throw HookConfigError.bindFailed(err)
        }

        chmod(path, 0o600)

        guard listen(fd, Int32(Self.maxConnections)) == 0 else {
            let err = errno
            close(fd)
            unlink(path)
            throw HookConfigError.listenFailed(err)
        }

        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }

        return fd
    }

    // MARK: - Accepting & Handling Connections

    private func acceptPendingConnections(listenFD: Int32) {
        while true {
            var clientAddr = sockaddr_un()
            var clientLen = socklen_t(MemoryLayout<sockaddr_un>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    accept(listenFD, sockPtr, &clientLen)
                }
            }
            if clientFD < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK { break }
                if errno == EINTR { continue }
                break
            }

            // Enforce same-user peer credentials.
            var euid: uid_t = 0
            var egid: gid_t = 0
            guard getpeereid(clientFD, &euid, &egid) == 0, euid == getuid() else {
                close(clientFD)
                continue
            }

            // Enforce concurrent connection cap.
            let accepted = lock.withLock { () -> Bool in
                guard activeConnections < Self.maxConnections else { return false }
                activeConnections += 1
                return true
            }
            guard accepted else {
                close(clientFD)
                continue
            }

            configureClientSocket(clientFD)
            connectionQueue.async { [weak self] in
                self?.handleClient(fd: clientFD)
            }
        }
    }

    private func configureClientSocket(_ fd: Int32) {
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var timeout = timeval(tv_sec: Self.socketTimeoutSeconds, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        // Ensure blocking mode for bounded read.
        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags & ~O_NONBLOCK)
        }
    }

    private func releaseConnectionSlot() {
        lock.withLock {
            activeConnections = max(0, activeConnections - 1)
        }
    }

    private func handleClient(fd: Int32) {
        var ownsFD = true
        defer {
            if ownsFD {
                close(fd)
            }
            releaseConnectionSlot()
        }

        guard let rawData = readBoundedLine(fd: fd, maxBytes: Self.maxPayloadBytes),
              let envelope = (try? JSONSerialization.jsonObject(with: rawData)) as? [String: Any] else {
            return
        }

        // Support both vorssaint_kind and coucou_kind for Antigravity CLI statusLine relay.
        let kind = (envelope["vorssaint_kind"] as? String) ?? (envelope["coucou_kind"] as? String)
        if kind == "agy_statusline" {
            handleStatusLine(envelope: envelope, rawData: rawData)
            return
        }

        let eventName = (envelope["event"] as? String) ?? ""
        let payload = (envelope["payload"] as? [String: Any]) ?? envelope
        guard let eventKind = HookLifecycleEvent.Kind(rawValue: eventName) else {
            writeJSON(["decision": "ask"], to: fd)
            return
        }

        let conversationId = stringField(payload, keys: ["conversationId", "conversation_id"]) ?? ""
        let transcriptPath = stringField(payload, keys: ["transcriptPath", "transcript_path"])
        let workspacePaths = stringArrayField(payload, keys: ["workspacePaths", "workspace_paths"])
        let toolCall = (payload["toolCall"] as? [String: Any]) ?? (payload["tool_call"] as? [String: Any])
        let toolName = toolCall.flatMap { stringField($0, keys: ["name", "toolName", "tool_name"]) }
            ?? stringField(payload, keys: ["toolName", "tool_name"])
        let toolArgs = (toolCall?["args"] as? [String: Any])
            ?? (toolCall?["arguments"] as? [String: Any])
            ?? (payload["toolInput"] as? [String: Any])
            ?? [:]
        let fullyIdle = (payload["fullyIdle"] as? Bool) ?? (payload["fully_idle"] as? Bool)
        let terminationReason = stringField(payload, keys: ["terminationReason", "termination_reason"])

        let lifecycle = HookLifecycleEvent(
            kind: eventKind,
            conversationId: conversationId,
            transcriptPath: transcriptPath,
            workspacePaths: workspacePaths,
            toolName: toolName,
            fullyIdle: fullyIdle,
            terminationReason: terminationReason,
            timestamp: Date()
        )
        onLifecycleEvent?(lifecycle)

        // Clear stale question banner or timed-out waiting badges when conversation advances.
        if eventKind == .postToolUse || eventKind == .stop {
            clearCompletedState(conversationId: conversationId, toolName: toolName, eventKind: eventKind)
            writeJSON([:], to: fd)
            return
        }

        guard eventKind == .preToolUse else {
            writeJSON([:], to: fd)
            return
        }

        guard boolDefault(DefaultsKey.notchAgentsAntigravityHooks, fallback: false) else {
            writeJSON(["decision": "ask"], to: fd)
            return
        }

        // Capture live file diff on PreToolUse (before disk mutation) if enabled.
        var capturedDiffID: String?
        if let toolName,
           AntigravityLiveDiff.supportedTools.contains(toolName),
           boolDefault(DefaultsKey.notchAgentsAntigravityLiveDiffs, fallback: true) {
            let currentBytes = lock.withLock { retainedDiffBytes }
            if let item = AntigravityLiveDiff.extract(
                toolName: toolName,
                args: toolArgs,
                existingTotalBytes: currentBytes
            ) {
                capturedDiffID = item.id
                appendDiff(item)
            }
        }

        // Handle ask_question alert banner.
        if toolName == "ask_question" {
            if boolDefault(DefaultsKey.notchAgentsAntigravityQuestionAlert, fallback: true) {
                let prompt = stringField(toolArgs, keys: ["question", "prompt", "message", "title"])
                    ?? extractFirstQuestionPrompt(from: toolArgs)
                    ?? "Input requested"
                let options = extractQuestionOptions(from: toolArgs)
                let question = PendingQuestion(
                    id: UUID(),
                    conversationId: conversationId,
                    prompt: prompt,
                    options: options,
                    workspaceName: workspacePaths.first.map { URL(fileURLWithPath: $0).lastPathComponent },
                    createdAt: Date()
                )
                DispatchQueue.main.async { [weak self] in
                    self?.pendingQuestion = question
                }
            }
            writeJSON(["decision": "ask"], to: fd)
            return
        }

        // Evaluate shell command permission rules for run_command-like tools.
        let isCommandTool = toolName == "run_command"
            || toolName == "bash"
            || toolName == "shell"
            || toolName == "execute_command"

        guard isCommandTool,
              let command = stringField(toolArgs, keys: ["CommandLine", "command", "cmd"]),
              !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            writeJSON(["decision": "ask"], to: fd)
            return
        }

        let rules = AgyPermissionRules.load(workspacePaths: workspacePaths, homeDirectory: homeDirectory)
        switch rules.verdict(for: command) {
        case .allowed:
            writeJSON(["decision": "allow"], to: fd)
            return
        case .denied:
            if let diffID = capturedDiffID { removeDiff(id: diffID) }
            writeJSON(["decision": "deny", "reason": "Denied by Antigravity permission rules"], to: fd)
            return
        case .unknown:
            break
        }

        guard boolDefault(DefaultsKey.notchAgentsAntigravityApprovals, fallback: true) else {
            writeJSON(["decision": "ask"], to: fd)
            return
        }

        let waitingCount = lock.withLock { pendingConnections.count }
        guard waitingCount < Self.maxPending else {
            writeJSON(["decision": "ask"], to: fd)
            return
        }

        // Phase 1: acknowledge receipt immediately so relay extends timeout to 115s.
        guard writeJSON(["pending": true], to: fd) else {
            return
        }

        let approvalID = UUID()
        let workspacePath = workspacePaths.first
        let workspaceName = workspacePath.map { URL(fileURLWithPath: $0).lastPathComponent }
        let approval = PendingApproval(
            id: approvalID,
            conversationId: conversationId,
            toolName: toolName ?? "run_command",
            command: command,
            summary: summarizeCommand(command),
            workspacePath: workspacePath,
            workspaceName: workspaceName,
            createdAt: Date(),
            status: .waiting,
            diffID: capturedDiffID
        )

        // Transfer FD ownership to the DispatchSource read watcher (closed in cancel handler).
        ownsFD = false
        registerPendingApproval(approval, fd: fd)
    }

    private func registerPendingApproval(_ approval: PendingApproval, fd: Int32) {
        let approvalID = approval.id

        // Switch fd to non-blocking for hangup polling inside the read source.
        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }

        let readSource = DispatchSource.makeReadSource(fileDescriptor: fd, queue: serverQueue)
        readSource.setCancelHandler {
            close(fd)
        }

        let timeoutWorkItem = DispatchWorkItem { [weak self] in
            self?.handleApprovalTimeout(id: approvalID)
        }

        let connection = PendingConnection(
            id: approvalID,
            conversationId: approval.conversationId,
            fd: fd,
            readSource: readSource,
            timeoutWorkItem: timeoutWorkItem,
            didTimeout: false,
            closed: false
        )

        readSource.setEventHandler { [weak self] in
            self?.handleConnectionReadable(id: approvalID, fd: fd)
        }

        lock.withLock {
            pendingConnections[approvalID] = connection
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingApprovals.append(approval)
        }

        readSource.resume()
        serverQueue.asyncAfter(deadline: .now() + Self.approvalWaitSeconds, execute: timeoutWorkItem)
    }

    private func handleConnectionReadable(id: UUID, fd: Int32) {
        var byte: UInt8 = 0
        let result = recv(fd, &byte, 1, MSG_PEEK | MSG_DONTWAIT)
        let hungUp = result == 0 || (result < 0 && errno != EAGAIN && errno != EWOULDBLOCK)
        guard hungUp else { return }

        let removed: PendingConnection? = lock.withLock {
            guard var entry = pendingConnections.removeValue(forKey: id) else { return nil }
            guard !entry.closed else { return nil }
            entry.closed = true
            entry.fd = -1
            return entry
        }
        guard let connection = removed else { return }
        connection.timeoutWorkItem.cancel()
        connection.readSource.cancel()

        if connection.didTimeout {
            // Keep the "Still waiting in Antigravity" badge visible until user dismisses
            // or Antigravity finishes the turn.
            return
        }

        // Antigravity closed the socket before timeout: handled directly inside Antigravity.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let index = self.pendingApprovals.firstIndex(where: { $0.id == id }) {
                self.pendingApprovals[index].status = .handledExternally
            }
        }
        serverQueue.asyncAfter(deadline: .now() + Self.handledDisplaySeconds) { [weak self] in
            DispatchQueue.main.async {
                self?.pendingApprovals.removeAll { $0.id == id && $0.status == .handledExternally }
            }
        }
    }

    private func handleApprovalTimeout(id: UUID) {
        let shouldMark = lock.withLock { () -> Bool in
            guard var entry = pendingConnections[id], !entry.closed else { return false }
            entry.didTimeout = true
            pendingConnections[id] = entry
            return true
        }
        guard shouldMark else { return }

        // Keep the badge visible with "Still waiting in Antigravity".
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let index = self.pendingApprovals.firstIndex(where: { $0.id == id }) {
                self.pendingApprovals[index].status = .stillWaiting
            }
        }
    }

    // MARK: - User Actions

    func respond(approvalID: UUID, decision: ApprovalDecision) {
        let connection: PendingConnection? = lock.withLock {
            pendingConnections.removeValue(forKey: approvalID)
        }

        var diffToRemove: String?
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let index = self.pendingApprovals.firstIndex(where: { $0.id == approvalID }) {
                if decision == .deny {
                    diffToRemove = self.pendingApprovals[index].diffID
                }
                self.pendingApprovals.remove(at: index)
            }
            if let diffToRemove {
                self.removeDiff(id: diffToRemove)
            }
        }

        guard let connection else { return }
        connection.timeoutWorkItem.cancel()
        writeDecisionAndClose(connection, decision: decision, reason: nil)
    }

    func dismissApproval(id: UUID) {
        let connection: PendingConnection? = lock.withLock {
            pendingConnections.removeValue(forKey: id)
        }
        if let connection {
            connection.timeoutWorkItem.cancel()
            writeDecisionAndClose(connection, decision: .ask, reason: "Dismissed in Noctier")
        }
        DispatchQueue.main.async { [weak self] in
            self?.pendingApprovals.removeAll { $0.id == id }
        }
    }

    func dismissQuestion() {
        DispatchQueue.main.async { [weak self] in
            self?.pendingQuestion = nil
        }
    }

    func clearRecentDiffs() {
        lock.withLock { retainedDiffBytes = 0 }
        DispatchQueue.main.async { [weak self] in
            self?.recentDiffs.removeAll()
        }
    }

    private func writeDecisionAndClose(_ connection: PendingConnection, decision: ApprovalDecision, reason: String?) {
        serverQueue.async { [weak self] in
            guard connection.fd >= 0 else { return }
            var body: [String: Any] = ["decision": decision.rawValue]
            if let reason, !reason.isEmpty {
                body["reason"] = reason
            }
            _ = self?.writeJSON(body, to: connection.fd)
            connection.readSource.cancel()
        }
    }

    private func clearCompletedState(conversationId: String, toolName: String?, eventKind: HookLifecycleEvent.Kind) {
        guard !conversationId.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if eventKind == .stop || toolName == "ask_question" {
                if self.pendingQuestion?.conversationId == conversationId {
                    self.pendingQuestion = nil
                }
            }
            if eventKind == .stop {
                self.pendingApprovals.removeAll {
                    $0.conversationId == conversationId && $0.status != .waiting
                }
            }
        }
    }

    // MARK: - Live Diff Storage (Memory Only)

    private func appendDiff(_ item: AntigravityDiffItem) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.recentDiffs.insert(item, at: 0)
            while self.recentDiffs.count > Self.maxRetainedDiffs {
                self.recentDiffs.removeLast()
            }
            var total = self.recentDiffs.reduce(0) { $0 + AntigravityLiveDiff.approximateByteSize($1) }
            while total > AntigravityLiveDiff.maxTotalBytes && self.recentDiffs.count > 1 {
                let removed = self.recentDiffs.removeLast()
                total -= AntigravityLiveDiff.approximateByteSize(removed)
            }
            self.lock.withLock { self.retainedDiffBytes = total }
        }
    }

    private func removeDiff(id: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.recentDiffs.removeAll { $0.id == id }
            let total = self.recentDiffs.reduce(0) { $0 + AntigravityLiveDiff.approximateByteSize($1) }
            self.lock.withLock { self.retainedDiffBytes = total }
        }
    }

    // MARK: - StatusLine Quota Parsing

    private func handleStatusLine(envelope: [String: Any], rawData: Data) {
        guard boolDefault(DefaultsKey.notchAgentsAntigravityStatusLine, fallback: false) else { return }
        let payload = (envelope["payload"] as? [String: Any]) ?? envelope
        let rawString = String(data: rawData, encoding: .utf8) ?? "{}"
        let planName = stringField(payload, keys: ["plan", "planName", "plan_name", "tier"])
        var windows: [StatusLineQuota.Window] = []

        if let rawWindows = payload["windows"] as? [[String: Any]] {
            for (index, entry) in rawWindows.enumerated() {
                if let window = parseQuotaWindow(entry, fallbackID: "window-\(index)", fallbackLabel: "Quota") {
                    windows.append(window)
                }
            }
        }
        for (key, label) in [("five_hour", "5h"), ("fiveHour", "5h"), ("session", "Session"), ("weekly", "Weekly")] {
            if let entry = payload[key] as? [String: Any],
               let window = parseQuotaWindow(entry, fallbackID: key, fallbackLabel: label) {
                windows.append(window)
            }
        }
        if windows.isEmpty,
           let direct = parseQuotaWindow(payload, fallbackID: "primary", fallbackLabel: "Quota") {
            windows.append(direct)
        }

        let quota = StatusLineQuota(
            planName: planName,
            windows: windows,
            rawJSON: rawString,
            observedAt: Date()
        )
        onStatusLineQuota?(quota)
    }

    private func parseQuotaWindow(
        _ dict: [String: Any],
        fallbackID: String,
        fallbackLabel: String
    ) -> StatusLineQuota.Window? {
        let usedPercent: Double?
        if let used = numberField(dict, keys: ["usedPercent", "used_percent", "used_percentage"]) {
            usedPercent = used
        } else if let utilization = numberField(dict, keys: ["utilization"]) {
            usedPercent = utilization <= 1.0 ? utilization * 100.0 : utilization
        } else if let remaining = numberField(dict, keys: ["remainingFraction", "remaining_fraction"]) {
            usedPercent = max(0, min(100, (1.0 - remaining) * 100.0))
        } else if let remainingPct = numberField(dict, keys: ["remainingPercent", "remaining_percent", "remaining_percentage"]) {
            usedPercent = max(0, min(100, 100.0 - remainingPct))
        } else {
            usedPercent = nil
        }
        guard let usedPercent else { return nil }

        let id = stringField(dict, keys: ["id", "name", "key"]) ?? fallbackID
        let label = stringField(dict, keys: ["label", "name", "scope"]) ?? fallbackLabel
        let resetsAt = parseDateField(dict, keys: ["resetsAt", "resets_at", "resetTime", "reset_time"])
        return StatusLineQuota.Window(
            id: id,
            label: label,
            usedPercent: max(0, min(100, usedPercent)),
            resetsAt: resetsAt
        )
    }

    // MARK: - Socket I/O

    private func readBoundedLine(fd: Int32, maxBytes: Int) -> Data? {
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while buffer.count < maxBytes {
            let remaining = min(chunk.count, maxBytes - buffer.count)
            let count = recv(fd, &chunk, remaining, 0)
            if count > 0 {
                if let newlineIndex = chunk[0..<count].firstIndex(of: 0x0A) {
                    buffer.append(contentsOf: chunk[0..<newlineIndex])
                    return buffer
                }
                buffer.append(contentsOf: chunk[0..<count])
            } else if count == 0 {
                return buffer.isEmpty ? nil : buffer
            } else {
                if errno == EINTR { continue }
                return nil
            }
        }
        return nil
    }

    @discardableResult
    private func writeJSON(_ object: [String: Any], to fd: Int32) -> Bool {
        guard var data = try? JSONSerialization.data(withJSONObject: object, options: []) else {
            return false
        }
        data.append(0x0A)
        return data.withUnsafeBytes { rawBuffer -> Bool in
            guard let base = rawBuffer.baseAddress else { return false }
            var sent = 0
            while sent < rawBuffer.count {
                let n = send(fd, base.advanced(by: sent), rawBuffer.count - sent, 0)
                if n > 0 {
                    sent += n
                } else if n < 0 && errno == EINTR {
                    continue
                } else {
                    return false
                }
            }
            return true
        }
    }

    // MARK: - Embedded Relay Script

    func installRelayScriptIfNeeded() throws {
        try ensureSecureDirectory(appSupportDirectory)
        let data = Data(Self.embeddedRelayScript.utf8)
        let target = relayURL
        let existing = try? Data(contentsOf: target)
        if existing != data {
            try data.write(to: target, options: .atomic)
        }
        chmod(target.path, 0o700)
    }

    private func removeRelayIfUnused() {
        if hookInstallStatus() == .notInstalled && !isStatusLineInstalled() {
            try? FileManager.default.removeItem(at: relayURL)
        }
    }

    static let embeddedRelayScript: String = #"""
#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Vorssaint Antigravity hook and statusLine relay

SOCK="$HOME/Library/Application Support/Vorssaint/agent-hook.sock"
MODE="$1"
AGENT="$2"
EVENT="$3"

fallback() {
  if [ "$MODE" = "--agent" ] && [ "$EVENT" = "PreToolUse" ]; then
    printf '{"decision":"ask"}\n'
  elif [ "$MODE" = "--agent" ]; then
    printf '{}\n'
  fi
  exit 0
}

if [ ! -S "$SOCK" ]; then
  fallback
fi

PYTHON="$(command -v python3 2>/dev/null || true)"
if [ -z "$PYTHON" ] && [ -x /usr/bin/python3 ]; then
  PYTHON="/usr/bin/python3"
fi
if [ -z "$PYTHON" ]; then
  fallback
fi

PY_SCRIPT='
import json, socket, sys

MAX_HOOK_BYTES = 1048576
MAX_STATUSLINE_BYTES = 262144
MAX_REPLY_BYTES = 65536

def read_line(sock):
    buf = bytearray()
    while len(buf) < MAX_REPLY_BYTES:
        chunk = sock.recv(min(4096, MAX_REPLY_BYTES - len(buf)))
        if not chunk:
            break
        nl = chunk.find(b"\n")
        if nl != -1:
            buf.extend(chunk[:nl])
            break
        buf.extend(chunk)
    return bytes(buf)

def print_fallback(mode, event):
    if mode == "--agent" and event == "PreToolUse":
        sys.stdout.write("{\"decision\":\"ask\"}\n")
    elif mode == "--agent":
        sys.stdout.write("{}\n")
    sys.stdout.flush()

def main():
    sock_path, mode, agent, event = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
    if mode == "--agy-statusline":
        raw = sys.stdin.buffer.read(MAX_STATUSLINE_BYTES)
        try:
            payload = json.loads(raw.decode("utf-8", "replace")) if raw.strip() else {}
        except Exception:
            return 0
        if not isinstance(payload, dict):
            return 0
        msg = json.dumps({"vorssaint_kind": "agy_statusline", "payload": payload}, separators=(",", ":")).encode("utf-8") + b"\n"
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            sock.settimeout(2.0)
            sock.connect(sock_path)
            sock.sendall(msg)
        except Exception:
            pass
        finally:
            sock.close()
        return 0

    if mode != "--agent":
        return 0

    raw = sys.stdin.buffer.read(MAX_HOOK_BYTES)
    try:
        payload = json.loads(raw.decode("utf-8", "replace")) if raw.strip() else {}
    except Exception:
        payload = {}
    if not isinstance(payload, dict):
        payload = {}

    envelope = {
        "vorssaint_kind": "agent_hook",
        "agent": agent,
        "event": event,
        "payload": payload,
    }
    msg = json.dumps(envelope, separators=(",", ":")).encode("utf-8") + b"\n"
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        sock.settimeout(3.0)
        sock.connect(sock_path)
        sock.sendall(msg)
        first = read_line(sock)
        if not first:
            print_fallback(mode, event)
            return 0
        reply = json.loads(first.decode("utf-8", "replace"))
        if event == "PreToolUse" and isinstance(reply, dict) and reply.get("pending") is True:
            sock.settimeout(115.0)
            second = read_line(sock)
            if not second:
                print_fallback(mode, event)
                return 0
            reply = json.loads(second.decode("utf-8", "replace"))
        if event == "PreToolUse":
            decision = reply.get("decision") if isinstance(reply, dict) else None
            if decision in ("allow", "deny", "ask"):
                out = {"decision": decision}
                if isinstance(reply.get("reason"), str) and reply["reason"]:
                    out["reason"] = reply["reason"]
                sys.stdout.write(json.dumps(out, separators=(",", ":")) + "\n")
                sys.stdout.flush()
            else:
                print_fallback(mode, event)
        else:
            sys.stdout.write("{}\n")
            sys.stdout.flush()
    except Exception:
        print_fallback(mode, event)
    finally:
        sock.close()
    return 0

raise SystemExit(main())
'

"$PYTHON" -c "$PY_SCRIPT" "$SOCK" "$MODE" "$AGENT" "$EVENT" || fallback
exit 0
"""#

    // MARK: - hooks.json Inspector, Preview, Installer & Uninstaller

    func hookInstallStatus() -> HookInstallStatus {
        guard let raw = readOptionalFileData(hooksConfigURL) else {
            return .notInstalled
        }
        guard let root = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any],
              let group = root[Self.hookGroupKey] as? [String: Any] else {
            return .notInstalled
        }
        let enabled = (group["enabled"] as? Bool) ?? false
        let hooksDict = group["hooks"] as? [String: Any] ?? [:]

        if let preEntries = hooksDict["PreToolUse"] as? [[String: Any]],
           let first = preEntries.first,
           let timeout = parseTimeoutSeconds(first["timeout"]),
           timeout < Self.preToolUseHookTimeout {
            return .legacyTimeout(current: timeout)
        }

        let hasAllEvents = Self.hookEvents.allSatisfy { event in
            guard let entries = hooksDict[event] as? [[String: Any]], !entries.isEmpty else {
                return false
            }
            return true
        }
        guard enabled, hasAllEvents else {
            let current = (hooksDict["PreToolUse"] as? [[String: Any]])?.first
                .flatMap { parseTimeoutSeconds($0["timeout"]) } ?? Self.defaultHookTimeout
            return .legacyTimeout(current: current)
        }

        return .installed
    }

    func isStatusLineInstalled() -> Bool {
        guard let raw = readOptionalFileData(cliSettingsURL),
              let root = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any],
              let statusLine = root["statusLine"] as? [String: Any],
              let command = statusLine["command"] as? String else {
            return false
        }
        return command.contains("--agy-statusline") && command.contains("vorssaint-hook")
    }

    func previewHookInstall() throws -> HookConfigPreview {
        let (existingData, root) = try loadJSONObjectForPreview(at: hooksConfigURL)
        var updated = root
        var hooksMap: [String: Any] = [:]
        let quotedRelay = singleQuoteShell(relayURL.path)

        for event in Self.hookEvents {
            let timeout = event == "PreToolUse" ? Self.preToolUseHookTimeout : Self.defaultHookTimeout
            hooksMap[event] = [
                [
                    "command": "\(quotedRelay) --agent antigravity \(event)",
                    "timeout": timeout
                ]
            ]
        }

        updated[Self.hookGroupKey] = [
            "enabled": true,
            "hooks": hooksMap
        ]

        return try makePreview(
            target: .hooks,
            fileURL: hooksConfigURL,
            existingData: existingData,
            updatedObject: updated,
            isRemoval: false
        )
    }

    func previewHookRemove() throws -> HookConfigPreview {
        let (existingData, root) = try loadJSONObjectForPreview(at: hooksConfigURL)
        var updated = root
        updated.removeValue(forKey: Self.hookGroupKey)
        return try makePreview(
            target: .hooks,
            fileURL: hooksConfigURL,
            existingData: existingData,
            updatedObject: updated,
            isRemoval: true
        )
    }

    func applyHookPreview(_ preview: HookConfigPreview) throws {
        guard preview.target == .hooks else { return }
        if !preview.isRemoval {
            try installRelayScriptIfNeeded()
        }
        try writePreviewAtomically(preview)
        if preview.isRemoval {
            removeRelayIfUnused()
        }
    }

    // MARK: - CLI statusLine Preview, Installer & Uninstaller

    func previewStatusLineInstall() throws -> HookConfigPreview {
        let (existingData, root) = try loadJSONObjectForPreview(at: cliSettingsURL)
        var updated = root
        let quotedRelay = singleQuoteShell(relayURL.path)
        var backupData: Data?

        if let existingStatus = root["statusLine"],
           let existingDict = existingStatus as? [String: Any],
           let command = existingDict["command"] as? String,
           !(command.contains("vorssaint-hook") && command.contains("--agy-statusline")) {
            backupData = try JSONSerialization.data(
                withJSONObject: existingStatus,
                options: [.prettyPrinted, .sortedKeys]
            )
        } else if let existingStatus = root["statusLine"], !(existingStatus is [String: Any]) {
            backupData = try JSONSerialization.data(
                withJSONObject: ["value": existingStatus],
                options: [.prettyPrinted, .sortedKeys]
            )
        }

        updated["statusLine"] = [
            "type": "command",
            "command": "\(quotedRelay) --agy-statusline",
            "stack_with_default": true
        ]

        return try makePreview(
            target: .statusLine,
            fileURL: cliSettingsURL,
            existingData: existingData,
            updatedObject: updated,
            isRemoval: false,
            pendingBackupData: backupData
        )
    }

    func previewStatusLineRemove() throws -> HookConfigPreview {
        let (existingData, root) = try loadJSONObjectForPreview(at: cliSettingsURL)
        var updated = root

        if let restored = loadPreviousStatusLineObject() {
            updated["statusLine"] = restored
        } else {
            updated.removeValue(forKey: "statusLine")
        }

        return try makePreview(
            target: .statusLine,
            fileURL: cliSettingsURL,
            existingData: existingData,
            updatedObject: updated,
            isRemoval: true
        )
    }

    func applyStatusLinePreview(_ preview: HookConfigPreview) throws {
        guard preview.target == .statusLine else { return }
        if !preview.isRemoval {
            try installRelayScriptIfNeeded()
            if let backupData = preview.pendingBackupData {
                try ensureSecureDirectory(appSupportDirectory)
                try backupData.write(to: previousStatusLineBackupURL, options: .atomic)
                chmod(previousStatusLineBackupURL.path, 0o600)
            }
        }
        try writePreviewAtomically(preview)
        if preview.isRemoval {
            try? FileManager.default.removeItem(at: previousStatusLineBackupURL)
            removeRelayIfUnused()
        }
    }

    // MARK: - Config Helpers

    private func loadJSONObjectForPreview(at url: URL) throws -> (Data?, [String: Any]) {
        guard let existingData = readOptionalFileData(url) else {
            return (nil, [:])
        }
        if existingData.trimmingWhitespaceUTF8().isEmpty {
            return (existingData, [:])
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: existingData)) as? [String: Any] else {
            throw HookConfigError.invalidExistingJSON(url.path)
        }
        return (existingData, obj)
    }

    private func makePreview(
        target: ConfigTarget,
        fileURL: URL,
        existingData: Data?,
        updatedObject: [String: Any],
        isRemoval: Bool,
        pendingBackupData: Data? = nil
    ) throws -> HookConfigPreview {
        let beforeText: String
        if let existingData, !existingData.isEmpty {
            beforeText = String(decoding: existingData, as: UTF8.self)
        } else {
            beforeText = "{}\n"
        }

        var afterData = try JSONSerialization.data(
            withJSONObject: updatedObject,
            options: [.prettyPrinted, .sortedKeys]
        )
        afterData.append(0x0A)
        let afterText = String(decoding: afterData, as: UTF8.self)

        return HookConfigPreview(
            id: UUID(),
            target: target,
            fileURL: fileURL,
            beforeText: beforeText,
            afterText: afterText,
            fingerprint: sha256Hex(existingData),
            isRemoval: isRemoval,
            hasChanges: beforeText != afterText,
            pendingBackupData: pendingBackupData
        )
    }

    private func writePreviewAtomically(_ preview: HookConfigPreview) throws {
        let currentData = readOptionalFileData(preview.fileURL)
        let currentFingerprint = sha256Hex(currentData)
        guard currentFingerprint == preview.fingerprint else {
            throw HookConfigError.fingerprintMismatch
        }

        let parent = preview.fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        } catch {
            throw HookConfigError.writeFailed(error.localizedDescription)
        }

        if let currentData {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            let stamp = formatter.string(from: Date())
            let backupURL = URL(fileURLWithPath: preview.fileURL.path + ".bak-\(stamp)")
            do {
                try currentData.write(to: backupURL, options: .atomic)
                chmod(backupURL.path, 0o600)
            } catch {
                throw HookConfigError.writeFailed(error.localizedDescription)
            }
        }

        do {
            let data = Data(preview.afterText.utf8)
            try data.write(to: preview.fileURL, options: .atomic)
            chmod(preview.fileURL.path, 0o600)
        } catch {
            throw HookConfigError.writeFailed(error.localizedDescription)
        }
    }

    private func loadPreviousStatusLineObject() -> Any? {
        guard let data = readOptionalFileData(previousStatusLineBackupURL),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        if let dict = object as? [String: Any], dict.count == 1, let wrapped = dict["value"] {
            return wrapped
        }
        return object
    }

    private func readOptionalFileData(_ url: URL) -> Data? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path),
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true,
              values.isSymbolicLink != true,
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return data
    }

    private func sha256Hex(_ data: Data?) -> String {
        guard let data else { return "MISSING" }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", locale: Locale(identifier: "en_US_POSIX"), $0) }.joined()
    }

    private func singleQuoteShell(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // MARK: - Field Helpers

    private func boolDefault(_ key: String, fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
    }

    private func stringField(_ dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let value = dict[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }

    private func stringArrayField(_ dict: [String: Any], keys: [String]) -> [String] {
        for key in keys {
            if let values = dict[key] as? [Any] {
                return values.compactMap { $0 as? String }.filter { !$0.isEmpty }
            }
        }
        return []
    }

    private func numberField(_ dict: [String: Any], keys: [String]) -> Double? {
        for key in keys {
            if let num = dict[key] as? Double { return num }
            if let num = dict[key] as? Int { return Double(num) }
            if let num = dict[key] as? NSNumber { return num.doubleValue }
        }
        return nil
    }

    private func parseTimeoutSeconds(_ raw: Any?) -> Int? {
        if let value = raw as? Int { return value }
        if let value = raw as? Double { return Int(value) }
        if let value = raw as? NSNumber { return value.intValue }
        return nil
    }

    private func parseDateField(_ dict: [String: Any], keys: [String]) -> Date? {
        for key in keys {
            if let seconds = dict[key] as? Double {
                return seconds > 10_000_000_000 ? Date(timeIntervalSince1970: seconds / 1000.0) : Date(timeIntervalSince1970: seconds)
            }
            if let seconds = dict[key] as? Int {
                let d = Double(seconds)
                return d > 10_000_000_000 ? Date(timeIntervalSince1970: d / 1000.0) : Date(timeIntervalSince1970: d)
            }
            if let text = dict[key] as? String {
                let iso = ISO8601DateFormatter()
                iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = iso.date(from: text) { return date }
                iso.formatOptions = [.withInternetDateTime]
                if let date = iso.date(from: text) { return date }
            }
        }
        return nil
    }

    private func extractFirstQuestionPrompt(from args: [String: Any]) -> String? {
        guard let questions = args["questions"] as? [[String: Any]], let first = questions.first else {
            return nil
        }
        return stringField(first, keys: ["question", "prompt", "header", "title"])
    }

    private func extractQuestionOptions(from args: [String: Any]) -> [String] {
        if let direct = args["options"] as? [Any] {
            return parseOptionsList(direct)
        }
        if let questions = args["questions"] as? [[String: Any]],
           let first = questions.first,
           let nested = first["options"] as? [Any] {
            return parseOptionsList(nested)
        }
        return []
    }

    private func parseOptionsList(_ list: [Any]) -> [String] {
        list.compactMap { entry in
            if let text = entry as? String { return text }
            if let dict = entry as? [String: Any] {
                return stringField(dict, keys: ["label", "title", "value", "text"])
            }
            return nil
        }
    }

    private func summarizeCommand(_ command: String) -> String {
        let singleLine = command
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if singleLine.count <= 120 { return singleLine }
        return String(singleLine.prefix(117)) + "..."
    }
}

private extension Data {
    func trimmingWhitespaceUTF8() -> String {
        String(decoding: self, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
