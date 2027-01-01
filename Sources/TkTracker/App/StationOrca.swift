import AppKit
import Darwin
import Foundation

/// A destination the user explicitly picks, independent of the model's transcript ID.
struct StationChat: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let workspace: String
    let source: UsageSource
}

actor StationOrca {
    static let maximumMessageBytes = 16_000

    enum Failure: LocalizedError, Equatable {
        case unavailable, incomplete, missing, invalidText, tooLong, busy, unconfirmed

        var errorDescription: String? {
            switch self {
            case .unavailable: return "Open Orca on this Mac to list its chats."
            case .incomplete: return "Orca couldn’t provide a complete local chat list. Refresh to try again."
            case .missing: return "This chat is no longer available. Choose a local chat again."
            case .invalidText: return "Enter a message without null characters."
            case .tooLong: return "Shorten your message to 16,000 UTF-8 bytes or less."
            case .busy: return "A message is already being sent to this chat."
            case .unconfirmed: return "Delivery unconfirmed. Check the chat in Orca before sending again."
            }
        }
    }

    typealias Execute = @Sendable ([String]) async throws -> Data
    private let execute: Execute
    private var sending: Set<String> = []

    init() { execute = { try await LocalCLI.run($0) } }
    init(execute: @escaping Execute) { self.execute = execute }

    private static let local = ["--environment", "local", "--json"]

    func chats(for source: UsageSource) async throws -> [StationChat] {
        try Task.checkCancellation()
        let data: Data
        do {
            data = try await execute(["agent", "list"] + Self.local)
        } catch is CancellationError {
            throw CancellationError()
        } catch Failure.unavailable {
            throw Failure.unavailable
        } catch {
            throw Failure.incomplete
        }
        guard let response = try? JSONDecoder().decode(Response<Listing>.self, from: data),
              response.ok, !response.result.truncated,
              response.result.hostScope?.hostIds == ["local"] else { throw Failure.incomplete }

        // Count every occurrence before filtering. A duplicate with a different
        // kind or provider makes the address ambiguous too.
        let rows = response.result.agents
        let counts = Dictionary(grouping: rows.compactMap(\.orcaSessionId), by: { $0.lowercased() })
        return rows.filter { row in
            guard let id = row.orcaSessionId, counts[id.lowercased()]?.count == 1,
                  row.kind == "chat", row.hostId == "local", row.agent == source.rawValue,
                  let state = row.state, ["working", "waiting", "blocked", "done"].contains(state)
            else { return false }
            return Self.valid(id, for: source)
        }.sorted { ($0.updatedAt ?? 0) > ($1.updatedAt ?? 0) }.compactMap { row in
            guard let id = row.orcaSessionId else { return nil }
            let title = row.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return StationChat(id: id, title: title.isEmpty ? source.displayName : title,
                               workspace: row.workspace ?? "", source: source)
        }
    }

    func send(_ text: String, to chat: StationChat, steer: Bool) async throws -> String {
        guard text.utf8.count <= Self.maximumMessageBytes else { throw Failure.tooLong }
        guard !text.utf8.contains(0), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw Failure.invalidText }
        guard Self.valid(chat.id, for: chat.source) else { throw Failure.missing }
        guard sending.insert(chat.id).inserted else { throw Failure.busy }
        defer { sending.remove(chat.id) }

        let current = try await chats(for: chat.source)
        guard current.contains(where: { $0.id == chat.id }) else { throw Failure.missing }
        try Task.checkCancellation()

        // The CLI treats a separate value beginning with "--" as another
        // option. Its assignment form keeps even "--now" literal.
        var args = ["agent", "send", "orca_session_id:\(chat.id)"]
        args += text.hasPrefix("-") ? ["--text=\(text)"] : ["--text", text]
        if steer { args.append("--now") }

        // A missing receipt may mean the send happened. Never replay it or
        // expose command output, which can include private conversation text.
        guard let data = try? await execute(args + Self.local),
              let response = try? JSONDecoder().decode(Response<Acceptance>.self, from: data),
              response.ok, response.result.status == "accepted",
              response.result.receipt.orcaSessionId == chat.id else { throw Failure.unconfirmed }
        if response.result.receipt.delivery == "admitted_queued" {
            return steer ? "Queued to steer the current turn." : "Queued after the current turn."
        }
        return "Accepted by Orca."
    }

    private static func valid(_ id: String, for source: UsageSource) -> Bool {
        if UUID(uuidString: id) != nil { return true }
        // Older Claude tabs use claude_ plus an underscore-separated UUID.
        // Validate its shape but always address the original ID verbatim.
        guard source == .claude, id.hasPrefix("claude_") else { return false }
        let suffix = id.dropFirst("claude_".count)
        return UUID(uuidString: suffix.replacingOccurrences(of: "_", with: "-")) != nil
    }

    // Decode only the routing fields. Never retain replies, prompts or metadata.
    private struct Response<Result: Decodable>: Decodable {
        let ok: Bool
        let result: Result
    }
    private struct Listing: Decodable {
        let agents: [Row]
        let truncated: Bool
        let hostScope: Scope?
        struct Scope: Decodable { let hostIds: [String] }
        struct Row: Decodable {
            let orcaSessionId, kind, agent, hostId, title, workspace, state: String?
            let updatedAt: Int64?
        }
    }
    private struct Acceptance: Decodable {
        let status: String
        let receipt: Receipt
        struct Receipt: Decodable {
            let orcaSessionId, delivery: String
        }
    }
}

private enum LocalCLI {
    private static let app = "/Applications/Orca.app"
    private static let cli = URL(fileURLWithPath: app + "/Contents/Resources/bin/orca")

    static func run(_ arguments: [String]) async throws -> Data {
        let running = await MainActor.run {
            NSWorkspace.shared.runningApplications.contains {
                !$0.isTerminated && $0.bundleURL?.path == app
            }
        }
        guard running, cli.resolvingSymlinksInPath().path == cli.path,
              FileManager.default.isExecutableFile(atPath: cli.path)
        else { throw StationOrca.Failure.unavailable }

        let process = Process()
        process.executableURL = cli
        process.arguments = arguments
        // The packaged launcher can hand off to ORCA_CLI_COMMAND or a user
        // runtime. Start from a clean environment and use the bundled runtime.
        process.environment = [
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
            "TMPDIR": FileManager.default.temporaryDirectory.path,
            "ORCA_DISABLE_BUN_AOT_RUNTIME": "1"
        ]
        let output = Pipe()
        process.standardOutput = output
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let reader = output.fileHandleForReading
        defer { try? reader.close() }
        let fd = reader.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw StationOrca.Failure.unavailable }
        try Task.checkCancellation()
        try process.run()
        defer {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }

        // Drain stdout while the child runs, even when a large list exceeds
        // the pipe capacity. An inherited descriptor mustn't stall the UI.
        let deadline = ContinuousClock.now + .seconds(10)
        var data = Data()
        var bytes = [UInt8](repeating: 0, count: 32_768)
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            let count = Darwin.read(fd, &bytes, bytes.count)
            if count > 0 {
                guard data.count + count <= 8 << 20 else { throw StationOrca.Failure.incomplete }
                data.append(bytes, count: count)
                continue
            }
            if count == 0, !process.isRunning {
                guard process.terminationStatus == 0 else { throw StationOrca.Failure.incomplete }
                return data
            }
            if count < 0, errno != EAGAIN, errno != EINTR { throw StationOrca.Failure.incomplete }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw StationOrca.Failure.incomplete
    }
}
