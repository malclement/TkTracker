import Foundation
import Darwin
import Observation

/// Read-only observation of this user's local processes. No hooks, configuration
/// changes, new agent servers, network requests, or transcript writes.
enum WorkshopProcessProbe {
    struct Result: Sendable {
        var codexTranscripts: Set<String> = []
        var codexUncertain = false
        /// When the process holding each transcript's writer started: the
        /// current run of that session, for bounding its subagents.
        var codexStarts: [String: Date] = [:]
    }

    static func sample() -> Result {
        var result = Result()
        let required = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), nil, 0)
        guard required > 0 else { result.codexUncertain = true; return result }
        var ids = [Int32](repeating: 0, count: Int(required) / MemoryLayout<Int32>.stride + 256)
        let capacity = Int32(ids.count * MemoryLayout<Int32>.stride)
        let bytes = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), &ids, capacity)
        guard bytes > 0 && bytes < capacity else { result.codexUncertain = true; return result }
        for pid in ids.prefix(Int(bytes) / MemoryLayout<Int32>.stride) where pid > 0 {
            var executable = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
            guard proc_pidpath(pid, &executable, UInt32(executable.count)) > 0 else { continue }
            guard URL(fileURLWithPath: String(cString: executable)).lastPathComponent.lowercased() == "codex" else { continue }
            var bsd = proc_bsdinfo()
            let started = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, Int32(MemoryLayout.size(ofValue: bsd))) > 0
                ? Date(timeIntervalSince1970: Double(bsd.pbi_start_tvsec)) : nil
            let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard needed > 0 else {
                if kill(pid, 0) == 0 || errno == EPERM { result.codexUncertain = true }
                continue
            }
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / MemoryLayout<proc_fdinfo>.stride + 128)
            let fdCapacity = Int32(fds.count * MemoryLayout<proc_fdinfo>.stride)
            let fdBytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, fdCapacity)
            guard fdBytes > 0 && fdBytes < fdCapacity else { result.codexUncertain = true; continue }
            for fd in fds.prefix(Int(fdBytes) / MemoryLayout<proc_fdinfo>.stride) where fd.proc_fdtype == PROX_FDTYPE_VNODE {
                var info = vnode_fdinfowithpath()
                let read = proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, Int32(MemoryLayout.size(ofValue: info)))
                guard read > 0 else {
                    if errno == EPERM || errno == EACCES { result.codexUncertain = true }
                    continue
                }
                let path = withUnsafePointer(to: &info.pvip.vip_path) {
                    String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
                }
                // History reads also open rollout files. Only a retained writer
                // descriptor establishes a loaded session.
                if path.hasSuffix(".jsonl") && info.pfi.fi_openflags & UInt32(FWRITE) != 0 {
                    result.codexTranscripts.insert(path)
                    if let started { result.codexStarts[path] = min(result.codexStarts[path] ?? started, started) }
                }
            }
        }
        return result
    }

    /// Verify the process start, not just PID existence: metadata can survive a
    /// crash and macOS can reuse its PID for an unrelated process.
    static func presence(pid: Int32, startedAt: Date, processStart: String?) -> Bool? {
        var info = proc_bsdinfo()
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout.size(ofValue: info))) > 0 else {
            return errno == ESRCH ? false : nil
        }
        guard info.pbi_uid == getuid(), info.pbi_status != SZOMB else { return false }
        let actual = Date(timeIntervalSince1970: Double(info.pbi_start_tvsec))
        if let processStart, let expected = claudeProcessStart(processStart) {
            return abs(actual.timeIntervalSince(expected)) < 2
        }
        return actual <= startedAt.addingTimeInterval(2)
    }

    static func claudeProcessStart(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        // Claude records procStart in UTC, without a timezone suffix. Using
        // the Mac's local zone rejects live sessions outside UTC as reused PIDs.
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter.date(from: value)
    }
}

actor WorkshopMonitor {
    struct Snapshot: Sendable {
        var agents: [WorkshopAgent]
        var hasUncertainty: Bool
        var observedAt: Date
    }
    private struct Tail {
        var offset: UInt64 = 0
        var identity: UInt64 = 0
        var pending = Data()
        var reader = WorkshopActivityReader()
    }
    private var tails: [String: Tail] = [:]
    private var opened: [String: Date] = [:]
    private var presence = WorkshopPresenceReducer()
    private let processProbe: @Sendable () -> WorkshopProcessProbe.Result

    init(processProbe: @escaping @Sendable () -> WorkshopProcessProbe.Result = { WorkshopProcessProbe.sample() }) {
        self.processProbe = processProbe
    }

    func snapshot(profiles: [SourceProfile], digests: [FileDigest], keepsTitles: Bool, detailRetentionDays: Int = 0, now: Date = Date()) -> Snapshot {
        let profiles = profiles.filter(\.enabled)
        let probe = profiles.contains { $0.source == .codex } ? processProbe() : .init()
        var observed: [WorkshopAgent] = []
        var uncertain = Set<String>()
        var usedPaths = Set<String>()
        let lookup = Dictionary(digests.map { (WorkshopAgent.key(profile: $0.profileId ?? $0.source.rawValue, source: $0.source, session: $0.sessionId), $0) }, uniquingKeysWith: { a, b in a.mtime >= b.mtime ? a : b })

        for profile in profiles {
            let root = ScanCore.canonicalPath(profile.root)
            if profile.source == .codex {
                if probe.codexUncertain { uncertain.insert(profile.id) }
                var loaded: [(id: String, start: Date?)] = []
                for path in probe.codexTranscripts.sorted() where path.hasPrefix(root + "/") {
                    usedPaths.insert(path)
                    let activity = read(path: path, source: .codex)
                    guard let id = activity?.sessionID ?? Self.sessionID(from: path) else { uncertain.insert(profile.id); continue }
                    let key = WorkshopAgent.key(profile: profile.id, source: .codex, session: id)
                    // Reconfiguring an account can leave the old archive in
                    // memory until its replacement finishes loading.
                    let digest = lookup[key].flatMap { $0.path == path ? $0 : nil }
                    let first = opened[key] ?? now
                    opened[key] = first
                    loaded.append((id, probe.codexStarts[path]))
                    observed.append(makeAgent(id: id, profile: profile, digest: digest, reader: activity,
                        path: path, cwd: digest?.cwd ?? activity?.cwd ?? "", openedAt: first, keepsTitles: keepsTitles))
                }
                // Codex releases a subagent's rollout writer once it is done.
                // Keep its transcript with the loaded parent, as Claude teams
                // do, but only from the parent's current run, and never as
                // still working: without a writer, no turn is in progress.
                let candidates = digests.filter { $0.source == .codex && ($0.profileId ?? "codex") == profile.id && !$0.missing && $0.parentSessionId != nil }
                var seated = Set(loaded.map(\.id))
                for lead in loaded {
                    for child in Self.descendants(of: lead.id, in: candidates, since: lead.start) where !seated.contains(child.sessionId) {
                        guard ScanCore.canonicalPath(URL(fileURLWithPath: child.path)).hasPrefix(root + "/") else { continue }
                        seated.insert(child.sessionId)
                        usedPaths.insert(child.path)
                        var activity = read(path: child.path, source: .codex)
                        if !probe.codexUncertain { activity?.release() }
                        let key = WorkshopAgent.key(profile: profile.id, source: .codex, session: child.sessionId)
                        let first = opened[key] ?? Date(timeIntervalSince1970: child.firstTs ?? now.timeIntervalSince1970)
                        opened[key] = first
                        observed.append(makeAgent(id: child.sessionId, profile: profile, digest: child, reader: activity,
                            path: child.path, cwd: child.cwd ?? activity?.cwd ?? "", openedAt: first, keepsTitles: keepsTitles))
                    }
                }
            } else {
                let metadataRoot = profile.root.deletingLastPathComponent().appendingPathComponent("sessions")
                guard let files = try? FileManager.default.contentsOfDirectory(at: metadataRoot, includingPropertiesForKeys: nil) else {
                    uncertain.insert(profile.id); continue
                }
                for file in files where file.pathExtension == "json" {
                    guard let data = try? Data(contentsOf: file), data.count < 64 * 1024,
                          let meta = try? JSONDecoder().decode(ClaudeSession.self, from: data) else { uncertain.insert(profile.id); continue }
                    // Foreign/remote PID namespaces cannot establish local presence.
                    guard meta.pidDomain == nil || meta.pidDomain == "darwin" else { continue }
                    guard let alive = WorkshopProcessProbe.presence(pid: meta.pid, startedAt: meta.startDate, processStart: meta.procStart) else {
                        uncertain.insert(profile.id); continue
                    }
                    guard alive else { continue }
                    let key = WorkshopAgent.key(profile: profile.id, source: .claude, session: meta.sessionId)
                    let digest = lookup[key].flatMap { $0.missing ? nil : $0 }
                    let candidate = digest?.path ?? profile.root.appendingPathComponent(CodexParser.encodeProjectDir(meta.cwd)).appendingPathComponent(meta.sessionId + ".jsonl").path
                    // Sibling accounts can share a sessions directory. A path
                    // constructed from its metadata cannot establish ownership.
                    let transcript = URL(fileURLWithPath: candidate)
                    guard ScanCore.canonicalPath(transcript).hasPrefix(root + "/"),
                          digest != nil || (try? transcript.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
                    else { continue }
                    usedPaths.insert(candidate)
                    var reader = read(path: candidate, source: .claude) ?? WorkshopActivityReader()
                    reader.applyClaudeStatus(meta.status, at: meta.statusUpdatedAt.map { Date(timeIntervalSince1970: $0 / 1000) })
                    observed.append(makeAgent(id: meta.sessionId, profile: profile, digest: digest, reader: reader,
                        path: digest?.path, cwd: meta.cwd, openedAt: meta.startDate, keepsTitles: keepsTitles))

                    // Subagents are transcript-backed within the currently loaded
                    // parent. Old runs are excluded when a session is resumed.
                    let children = digests.filter { $0.source == .claude && ($0.profileId ?? "claude") == profile.id && !$0.missing && $0.parentSessionId != nil }
                    for child in Self.descendants(of: meta.sessionId, in: children, since: meta.startDate) {
                        guard ScanCore.canonicalPath(URL(fileURLWithPath: child.path)).hasPrefix(root + "/") else { continue }
                        usedPaths.insert(child.path)
                        let activity = read(path: child.path, source: .claude)
                        observed.append(makeAgent(id: child.sessionId, profile: profile, digest: child, reader: activity,
                            path: child.path, cwd: child.cwd ?? meta.cwd, openedAt: Date(timeIntervalSince1970: child.firstTs ?? meta.startDate.timeIntervalSince1970), keepsTitles: keepsTitles))
                    }
                }
            }
        }
        var result = presence.reconcile(observed, uncertainProfiles: uncertain, enabledProfiles: Set(profiles.map(\.id)))
        // A grace-period row may come from the previous observation. Enforce
        // today's privacy rules on *every* row, including those rows.
        if !keepsTitles || detailRetentionDays > 0 {
            let threshold = now.timeIntervalSince1970 - Double(detailRetentionDays) * 86_400
            for i in result.indices where !keepsTitles || (lookup[result[i].id]?.lastTs ?? 0) < threshold {
                result[i].title = result[i].agentName ?? "Session \(result[i].sessionID.prefix(8))"
            }
        }
        let activeIDs = Set(result.map(\.id))
        opened = opened.filter { activeIDs.contains($0.key) }
        let retainedPaths = Set(result.compactMap(\.digestPath))
        tails = tails.filter { usedPaths.contains($0.key) || retainedPaths.contains($0.key) }
        return Snapshot(agents: result, hasUncertainty: !uncertain.isEmpty, observedAt: now)
    }

    /// A session's transcript-backed subagents, nested to any depth (bounded,
    /// so cyclic metadata cannot spin), active since `runStart` when known so a
    /// resumed session doesn't re-seat every agent from its earlier runs.
    static func descendants(of root: String, in candidates: [FileDigest], since runStart: Date?) -> [FileDigest] {
        let current = runStart.map { start in candidates.filter { ($0.lastTs ?? $0.mtime) >= start.timeIntervalSince1970 } } ?? candidates
        var parents: Set<String> = [root]
        var found: [FileDigest] = []
        for _ in 0..<32 {
            var added = false
            for child in current where !parents.contains(child.sessionId) && child.parentSessionId.map({ parents.contains($0) }) == true {
                parents.insert(child.sessionId); added = true
                found.append(child)
            }
            if !added { break }
        }
        return found
    }

    private func makeAgent(id: String, profile: SourceProfile, digest: FileDigest?, reader: WorkshopActivityReader?, path: String?, cwd: String, openedAt: Date, keepsTitles: Bool) -> WorkshopAgent {
        // A spawned agent's nickname is chosen by Codex, not typed by the
        // user, so it shows even when prompt-derived titles are hidden.
        let fallback = reader?.agentName ?? "Session \(id.prefix(8))"
        return WorkshopAgent(id: WorkshopAgent.key(profile: profile.id, source: profile.source, session: id), sessionID: id,
            profileID: profile.id, source: profile.source, parentSessionID: reader?.parentSessionID ?? digest?.parentSessionId,
            projectPath: cwd, title: keepsTitles ? (digest?.title ?? fallback) : fallback,
            model: reader?.model ?? digest?.lastModel, digestPath: path, state: reader?.state ?? .unavailable,
            activity: reader?.activity ?? "Waiting for activity details", tool: reader?.tool, lastActivity: reader?.date,
            openedAt: openedAt, events: reader?.events ?? [], agentName: reader?.agentName)
    }

    private func read(path: String, source: UsageSource) -> WorkshopActivityReader? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = (attributes[.size] as? NSNumber)?.uint64Value,
              let file = try? FileHandle(forReadingFrom: URL(fileURLWithPath: path)) else { return nil }
        defer { try? file.close() }
        let identity = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        var tail = tails[path] ?? Tail()
        if size < tail.offset || identity != tail.identity { tail = Tail(); tail.identity = identity }
        do {
            if tail.offset == 0 {
                // Metadata lives on the first line, even when the activity tail is large.
                let header = try file.read(upToCount: 1024 * 1024) ?? Data()
                if let newline = header.firstIndex(of: 10) { tail.reader.consume(Data(header[..<newline]), source: source) }
                let start = size > 1024 * 1024 ? size - 1024 * 1024 : 0
                if start > 0 { tail.reader.skipReplay() }
                try file.seek(toOffset: start)
                tail.offset = start
                if start > 0 {
                    let chunk = try file.read(upToCount: 1024 * 1024) ?? Data()
                    tail.offset += UInt64(chunk.count)
                    if let newline = chunk.firstIndex(of: 10) { tail.pending = Data(chunk[chunk.index(after: newline)...]) }
                }
            }
            try file.seek(toOffset: tail.offset)
            let chunk = try file.read(upToCount: 2 * 1024 * 1024) ?? Data()
            tail.offset += UInt64(chunk.count)
            tail.pending.append(chunk)
            while let newline = tail.pending.firstIndex(of: 10) {
                tail.reader.consume(Data(tail.pending[..<newline]), source: source)
                tail.pending.removeSubrange(...newline)
            }
            // A huge tool output must not grow the ephemeral cache without bound.
            if tail.pending.count > 2 * 1024 * 1024 { tail.pending.removeAll() }
            tails[path] = tail
            return tail.reader
        } catch { return nil }
    }

    static func sessionID(from path: String) -> String? {
        let stem = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        let suffix = String(stem.suffix(36))
        return UUID(uuidString: suffix) == nil ? nil : suffix
    }
    private struct ClaudeSession: Decodable {
        var pid: Int32
        var sessionId: String
        var cwd: String
        var startedAt: Double
        var procStart: String?
        var pidDomain: String?
        var status: String?
        var statusUpdatedAt: Double?
        var startDate: Date { Date(timeIntervalSince1970: startedAt / 1000) }
    }
}

@MainActor @Observable
final class WorkshopStore {
    private(set) var agents: [WorkshopAgent] = []
    private(set) var hasUncertainty = false
    private(set) var hasLoaded = false
    private(set) var observedAt: Date?

    struct Input {
        var profiles: [SourceProfile]
        var digests: [FileDigest]
        var privacy: PrivacyPolicy
    }

    private let makeMonitor: () -> WorkshopMonitor
    private let interval: Duration
    @ObservationIgnored private var readers: [UUID: CheckedContinuation<Void, Never>] = [:]
    @ObservationIgnored private var input: (@MainActor () -> Input)?
    @ObservationIgnored private var polling: Task<Void, Never>?

    init(interval: Duration = .seconds(2), makeMonitor: @escaping () -> WorkshopMonitor = { WorkshopMonitor() }) {
        self.interval = interval
        self.makeMonitor = makeMonitor
    }

    /// The menu and the dashboard share one polling loop. Each caller waits
    /// only for its own lifetime, even if the other view stays open.
    func observe(_ currentInput: @escaping @MainActor () -> Input) async {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiter in
                guard !Task.isCancelled else { waiter.resume(); return }
                readers[id] = waiter
                if readers.count == 1 {
                    input = currentInput
                    invalidate()
                }
            }
        } onCancel: {
            Task { @MainActor in
                guard let waiter = self.readers.removeValue(forKey: id) else { return }
                if self.readers.isEmpty {
                    self.input = nil
                    self.invalidate()
                }
                waiter.resume()
            }
        }
    }

    /// Throw away the previous account's tail cache as well as visible rows.
    /// A slow observation from that account must never publish after a switch.
    func invalidate() {
        polling?.cancel()
        polling = nil
        hasLoaded = false
        hasUncertainty = false
        observedAt = nil
        agents = []
        guard let input else { return }
        polling = Task { [weak self, monitor = makeMonitor(), interval] in
            while !Task.isCancelled {
                let request = input()
                let result = await monitor.snapshot(profiles: request.profiles, digests: request.digests,
                    keepsTitles: !request.privacy.omitTitles, detailRetentionDays: request.privacy.detailRetentionDays)
                guard !Task.isCancelled, let self else { return }
                if self.agents != result.agents { self.agents = result.agents }
                if self.hasUncertainty != result.hasUncertainty { self.hasUncertainty = result.hasUncertainty }
                self.observedAt = result.observedAt
                if !self.hasLoaded { self.hasLoaded = true }
                do { try await Task.sleep(for: interval) } catch { return }
            }
        }
    }
}
