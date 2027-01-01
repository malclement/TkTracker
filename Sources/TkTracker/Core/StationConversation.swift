import Darwin
import Foundation

struct StationMessage: Identifiable, Equatable, Sendable {
    enum Role: String, Sendable { case user, assistant }
    let id: String
    let role: Role
    let text: String
    let date: Date?
}

struct StationConversation: Equatable, Sendable {
    let messages: [StationMessage]
    let hasEarlier: Bool
}

/// One reader belongs to the open conversation. No transcript content enters
/// the monitor, disk cache, search index or archived usage history.
actor StationConversationReader {
    private enum Failure: LocalizedError {
        case privateSession, unconfirmed, unavailable, mismatch
        var errorDescription: String? {
            switch self {
            case .privateSession: return "Messages are hidden by your privacy settings."
            case .unconfirmed: return "This session is no longer confirmed open."
            case .unavailable: return "The local transcript is unavailable."
            case .mismatch: return "The transcript could not be matched to this session."
            }
        }
    }

    private typealias Object = [String: Any]
    private static let byteLimit: UInt64 = 12 * 1_024 * 1_024
    private static let lineLimit = 1_024 * 1_024
    private static let messageLimit = 300

    private struct FileID: Equatable {
        let session, path: String
        let device: dev_t
        let inode: ino_t
        let policy: PrivacyPolicy
    }

    private struct Record {
        let message: StationMessage
        var origins: Set<String>
    }

    private struct Tail {
        let file: FileID
        var offset: UInt64 = 0
        var size: UInt64 = 0
        var modified = timespec()
        var boundary = 0
        var records: [Record] = []
        var bodyStart: UInt64 = 0
        var earliest: UInt64 = 0
        var replayStamp: String?
    }
    private var tail: Tail?

    func read(agent: WorkshopAgent, profile: SourceProfile, policy: PrivacyPolicy, limit: Int) throws -> StationConversation {
        try snapshot(agent: agent, profile: profile, policy: policy, limit: limit, earlier: false)
    }

    /// Only a user action can move the lower boundary of the loaded range.
    /// A sparse window may contain no visible text at all.
    func loadEarlier(agent: WorkshopAgent, profile: SourceProfile, policy: PrivacyPolicy, limit: Int) throws -> StationConversation {
        try snapshot(agent: agent, profile: profile, policy: policy, limit: limit, earlier: true)
    }

    private func snapshot(agent: WorkshopAgent, profile: SourceProfile, policy: PrivacyPolicy, limit: Int,
                          earlier: Bool) throws -> StationConversation {
        do {
            try Task.checkCancellation()
            guard !policy.omitTitles else { throw Failure.privateSession }
            guard agent.presenceConfirmed else { throw Failure.unconfirmed }
            guard profile.enabled, profile.id == agent.profileID, profile.source == agent.source,
                  agent.id == WorkshopAgent.key(profile: profile.id, source: profile.source, session: agent.sessionID)
            else { throw Failure.mismatch }

            let url = try Self.transcript(agent, profile: profile)
            let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW_ANY | O_NONBLOCK)
            guard fd >= 0 else { throw Failure.unavailable }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            defer { try? handle.close() }
            var info = stat()
            guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size >= 0
            else { throw Failure.unavailable }

            let id = FileID(session: agent.id, path: url.path, device: info.st_dev, inode: info.st_ino, policy: policy)
            let size = UInt64(info.st_size)
            var buffer = tail ?? Tail(file: id)
            let modified = info.st_mtimespec
            if id != buffer.file || size < buffer.size || (size > buffer.size && size - buffer.offset > Self.byteLimit) ||
               (size == buffer.size && (modified.tv_sec != buffer.modified.tv_sec || modified.tv_nsec != buffer.modified.tv_nsec)) {
                buffer = Tail(file: id)
            } else if size > buffer.size, buffer.offset > 0,
                      try Self.boundary(handle, at: buffer.offset) != buffer.boundary {
                // A truncate-and-rewrite can look like an append between polls.
                buffer = Tail(file: id)
            }
            if size > buffer.size {
                try Self.update(&buffer, handle: handle, agent: agent, url: url, size: size)
                buffer.size = size
                buffer.modified = modified
                buffer.boundary = try Self.boundary(handle, at: buffer.offset)
            }
            let count = min(Self.messageLimit, max(1, limit))
            if earlier, buffer.earliest > buffer.bodyStart, buffer.records.count < count {
                try Self.prepend(&buffer, handle: handle, agent: agent)
            }
            if policy.detailRetentionDays > 0 {
                let cutoff = Date().addingTimeInterval(-Double(policy.detailRetentionDays) * 86_400)
                buffer.records.removeAll { ($0.message.date ?? .distantPast) < cutoff }
            }
            try Task.checkCancellation()
            tail = buffer
            let messages = buffer.records.suffix(count).map(\.message)
            let more = messages.count < Self.messageLimit && (buffer.records.count > count || buffer.earliest > buffer.bodyStart)
            return StationConversation(messages: messages, hasEarlier: more)
        } catch {
            if error is CancellationError { throw error }
            tail = nil
            if error is Failure { throw error }
            throw Failure.unavailable
        }
    }

    private static func transcript(_ agent: WorkshopAgent, profile: SourceProfile) throws -> URL {
        let root = profile.root
        let canonical = ScanCore.canonicalPath(root)
        let raw: String
        if let path = agent.digestPath {
            raw = path
        } else if agent.source == .claude, agent.parentSessionID == nil {
            raw = root.appendingPathComponent(CodexParser.encodeProjectDir(agent.projectPath))
                .appendingPathComponent(agent.sessionID + ".jsonl").path
        } else { throw Failure.unavailable }

        // Accept a symlink explicitly configured as the account root, never
        // a symlink in the untrusted path beneath it. open() enforces this
        // again at lookup time, including intermediate path components.
        let prefix = raw.hasPrefix(root.path + "/") ? root.path : canonical
        guard raw.hasPrefix(prefix + "/"), !raw.utf8.contains(0), raw.hasSuffix(".jsonl"),
              !raw.split(separator: "/").contains("..") else { throw Failure.mismatch }
        let url = URL(fileURLWithPath: canonical + raw.dropFirst(prefix.count))
        guard url.path.hasPrefix(canonical + "/") else { throw Failure.mismatch }
        if agent.source == .claude {
            let folder = url.deletingLastPathComponent()
            let parent = folder.lastPathComponent == "subagents" ? folder.deletingLastPathComponent().lastPathComponent : nil
            guard url.deletingPathExtension().lastPathComponent == agent.sessionID, parent == agent.parentSessionID
            else { throw Failure.mismatch }
        }
        return url
    }

    private static func boundary(_ handle: FileHandle, at offset: UInt64) throws -> Int {
        let count = min(offset, 512)
        guard count > 0 else { return 0 }
        try handle.seek(toOffset: offset - count)
        guard let data = try handle.read(upToCount: Int(count)) else { return 0 }
        // Data.hashValue may sample only the beginning of a long record.
        var hash = Hasher()
        data.withUnsafeBytes { hash.combine(bytes: $0) }
        return hash.finalize()
    }

    private static func update(_ tail: inout Tail, handle: FileHandle, agent: WorkshopAgent, url: URL, size: UInt64) throws {
        if tail.offset == 0 && agent.source == .codex {
            try handle.seek(toOffset: 0)
            let head = try handle.read(upToCount: Int(min(size, UInt64(lineLimit)))) ?? Data()
            guard let end = head.firstIndex(of: 10) else {
                if head.count == lineLimit { throw Failure.mismatch }
                return // first record still being written
            }
            guard let header = object(head[..<end]), header["type"] as? String == "session_meta",
                  let payload = header["payload"] as? Object,
                  (payload["id"] as? String ?? CodexParser.fallbackSessionId(url: url)) == agent.sessionID
            else { throw Failure.mismatch }
            tail.offset = UInt64(end + 1)
            tail.bodyStart = tail.offset
            if payload["forked_from_id"] is String {
                // Replayed parent history is stamped at the fork instant. The
                // first replayed record can be another session's header.
                let second = head[(end + 1)...].prefix { $0 != 10 }
                tail.replayStamp = object(second)?["timestamp"] as? String ?? header["timestamp"] as? String
                guard tail.replayStamp != nil else { throw Failure.mismatch }
            }
        }
        let start = size > byteLimit ? max(tail.offset, size - byteLimit) : tail.offset
        let initial = tail.offset == tail.bodyStart
        let first = try parse(handle, range: start..<size, agent: agent, tail: &tail)
        if initial { tail.earliest = first }
    }

    private static func prepend(_ tail: inout Tail, handle: FileHandle, agent: WorkshopAgent) throws {
        let end = tail.earliest
        let start = end - min(byteLimit, end - tail.bodyStart)
        var previous = Tail(file: tail.file)
        previous.bodyStart = tail.bodyStart
        previous.offset = tail.bodyStart
        previous.replayStamp = tail.replayStamp
        tail.earliest = try parse(handle, range: start..<end, agent: agent, tail: &previous)
        // The two providers can mirror one message across a window boundary.
        // Keep the ID of the copy already on screen to preserve scroll anchors.
        if let older = previous.records.last, let current = tail.records.first,
           older.message.role == current.message.role, older.message.text == current.message.text,
           older.origins.isDisjoint(with: current.origins) {
            tail.records[0].origins.formUnion(older.origins)
            previous.records.removeLast()
        }
        let capacity = messageLimit - tail.records.count
        tail.records.insert(contentsOf: previous.records.suffix(capacity), at: 0)
    }

    /// Return the first record boundary we actually covered. The next backward
    /// read ends here, so a message split at the lower edge is recovered whole.
    private static func parse(_ handle: FileHandle, range: Range<UInt64>, agent: WorkshopAgent,
                              tail: inout Tail) throws -> UInt64 {
        let start = range.lowerBound
        guard !range.isEmpty else { return start }
        try handle.seek(toOffset: start)
        let data = try handle.read(upToCount: range.count) ?? Data()
        guard data.count == range.count else { throw Failure.unavailable }
        var skipPartial = start != tail.offset
        var first = start
        var cursor = data.startIndex
        while cursor < data.endIndex, let newline = data[cursor...].firstIndex(of: 10) {
            try Task.checkCancellation()
            defer {
                cursor = newline + 1
                tail.offset = start + UInt64(cursor)
                skipPartial = false
            }
            if skipPartial {
                // Never re-read an oversized tool record indefinitely.
                if newline < lineLimit { first += UInt64(newline + 1) }
                continue
            }
            guard newline - cursor <= lineLimit else { continue }
            let line = data[cursor..<newline]
            // Avoid decoding potentially large tool arguments and results.
            let prefix = line.prefix(512)
            if agent.source == .codex && prefix.range(of: Data("\"message\"".utf8)) == nil &&
                prefix.range(of: Data("\"item_completed\"".utf8)) == nil { continue }
            guard let row = object(line), visible(row), let type = row["type"] as? String,
                  row["isMeta"] as? Bool != true, row["isSynthetic"] as? Bool != true else { continue }
            let stamp = row["timestamp"] as? String
            if let replay = tail.replayStamp, stamp == nil || stamp == replay { continue }
            let entry = agent.source == .codex ? codex(type, row) : claude(type, row, agent: agent)
            guard let (role, body, origin) = entry, !body.isEmpty else { continue }
            let text = body.utf8.count <= 32_768 ? body : String(decoding: body.utf8.prefix(32_768), as: UTF8.self) + "\n… [Message shortened]"
            // The same visible turn can be written as an event, completed
            // item and response item. Repeated prompts from one stream are real.
            if let last = tail.records.last, last.message.role == role, last.message.text == text,
               !last.origins.contains(origin) {
                tail.records[tail.records.count - 1].origins.insert(origin)
                continue
            }
            let date = stamp.flatMap(JSONLParser.epoch(fromISO8601:)).map(Date.init(timeIntervalSince1970:))
            let message = StationMessage(id: "\(agent.id):\(start + UInt64(cursor))", role: role, text: text, date: date)
            tail.records.append(Record(message: message, origins: [origin]))
            if tail.records.count > messageLimit { tail.records.removeFirst() }
        }
        return first
    }

    private static func object(_ data: Data) -> Object? {
        try? JSONSerialization.jsonObject(with: data) as? Object
    }

    private typealias Entry = (StationMessage.Role, String, String)

    private static func codex(_ type: String, _ row: Object) -> Entry? {
        guard let p = row["payload"] as? Object, let kind = p["type"] as? String, visible(p) else { return nil }
        switch (type, kind) {
        case ("event_msg", "user_message"), ("event_msg", "agent_message"):
            return (kind == "user_message" ? .user : .assistant, text(p["message"]), kind)
        case ("event_msg", "item_completed"):
            guard let item = p["item"] as? Object, visible(item),
                  let t = item["type"] as? String, t == "UserMessage" || t == "AgentMessage" else { return nil }
            return (t == "UserMessage" ? .user : .assistant, text(item["content"] ?? item["text"]), kind)
        case ("response_item", "message"):
            guard let r = p["role"] as? String, let role = StationMessage.Role(rawValue: r) else { return nil }
            return (role, text(p["content"]), type)
        default: return nil
        }
    }

    private static func visible(_ message: Object) -> Bool {
        if let channel = message["channel"] as? String, !["commentary", "final"].contains(channel) { return false }
        if let phase = message["phase"] as? String, !["commentary", "final_answer", "final"].contains(phase) { return false }
        if let recipient = message["recipient"] as? String, recipient != "all" { return false }
        return true
    }

    private static func claude(_ type: String, _ row: Object, agent: WorkshopAgent) -> Entry? {
        guard let role = StationMessage.Role(rawValue: type), let message = row["message"] as? Object,
              (message["role"] as? String ?? type) == type, row["isCompactSummary"] as? Bool != true,
              row["toolUseResult"] == nil, !((message["model"] as? String)?.contains("synthetic") ?? false)
        else { return nil }
        if let id = row["sessionId"] as? String, id != agent.sessionID && id != agent.parentSessionID { return nil }
        if let child = row["agentId"] as? String {
            guard agent.parentSessionID != nil, agent.sessionID == "agent-" + child || agent.sessionID == child else { return nil }
        } else if (row["isSidechain"] as? Bool == true) != (agent.parentSessionID != nil) { return nil }
        return (role, text(message["content"]), type)
    }

    private static func text(_ content: Any?) -> String {
        let parts: [String]
        if let value = content as? String { parts = [value] }
        else {
            let blocks = content as? [Object] ?? []
            parts = blocks.compactMap { block in
                guard let kind = block["type"] as? String, ["text", "input_text", "output_text"].contains(kind)
                else { return nil }
                return block["text"] as? String
            }
        }
        return parts.compactMap { part in
            let value = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { return nil }
            let prefix = value.prefix(150).lowercased()
            let injected = ["# agents.md instructions", "<environment_context", "<permissions instructions", "<instructions>",
                            "<system-reminder", "<system>", "<system_message", "<developer>", "<developer_message", "<developer_instructions",
                            "<command-", "<local-command-", "<task-notification", "<subagent_notification",
                            "<turn_aborted", "<user_instructions", "<teammate-message", "<agent_notification", "<available_skills", "<collaboration_mode", "<skills_instructions",
                            "this session is being continued from a previous conversation"]
            return injected.contains(where: { prefix.hasPrefix($0) }) ? nil : value
        }.joined(separator: "\n")
    }
}
