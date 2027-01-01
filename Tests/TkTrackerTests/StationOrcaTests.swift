import Foundation
import Testing
@testable import TkTracker

@Suite("Station • local Orca replies")
struct StationOrcaTests {
    private let id = "83961327-c87c-476d-beca-54ab315896ad"
    private let legacy = "claude_00000000_aaaa_bbbb_cccc_000000000001"
    private let list = ["agent", "list", "--environment", "local", "--json"]

    // Every test injects an in-memory executor. No CLI, app or real chat is used.
    private actor Fixture {
        var calls: [[String]] = []
        var responses: [String]
        init(_ responses: [String]) { self.responses = responses }
        func run(_ arguments: [String]) throws -> Data {
            calls.append(arguments)
            guard !responses.isEmpty else { throw URLError(.timedOut) }
            return Data(responses.removeFirst().utf8)
        }
        nonisolated func bridge() -> StationOrca {
            StationOrca { try await self.run($0) }
        }
    }

    private func row(_ address: String, kind: String = "chat", source: String = "codex",
                     host: String = "local", state: String = "done") -> String {
        """
        {"kind":"\(kind)","agent":"\(source)","hostId":"\(host)","state":"\(state)",
         "orcaSessionId":"\(address)","workspace":"Paper","title":"Review","updatedAt":42,
         "lastAssistantMessage":"private reply","extra":{"id":"ignore"}}
        """
    }

    private func listing(_ rows: [String], truncated: Bool = false) -> String {
        """
        {"ok":true,"result":{"truncated":\(truncated),"hostScope":{"hostIds":["local"]},
        "agents":[\(rows.joined(separator: ","))]},"_meta":{"agents":[\(row(id))]}}
        """
    }

    private func receipt(_ address: String, delivery: String = "admitted_queued") -> String {
        """
        {"ok":true,"result":{"status":"accepted","receipt":{"orcaSessionId":"\(address)",
        "delivery":"\(delivery)","requestId":"request-1"}}}
        """
    }

    private var target: StationChat {
        StationChat(id: id, title: "Review", workspace: "Paper", source: .codex)
    }

    @Test func listsOnlyLocalAddressableChatsForThatProvider() async throws {
        let response = listing([
            row(id, state: "working"), row(legacy, source: "claude"),
            row(UUID().uuidString, kind: "terminal"), row(UUID().uuidString, kind: "mailbox"),
            row(UUID().uuidString, host: "remote"), row(UUID().uuidString, state: "closed"),
            row("orca_session_id:\(id)"), row("--environment"), row("dispatch:anonymous")
        ])
        let fixture = Fixture([response, response])
        let bridge = fixture.bridge()
        #expect(try await bridge.chats(for: .codex) == [target])
        #expect(try await bridge.chats(for: .claude).map(\.id) == [legacy])
        #expect(await fixture.calls == [list, list])
    }

    @Test func freshListAndLiteralArgumentsBeforeEachSend() async throws {
        let response = listing([row(id)])
        let fixture = Fixture([response, response, receipt(id), response, receipt(id)])
        let bridge = fixture.bridge()
        let chats = try await bridge.chats(for: .codex)
        let chat = try #require(chats.first)
        let body = "Here’s a 'quote' and $(whoami)\n\t--now \u{1F34A}"
        #expect(try await bridge.send(body, to: chat, steer: false) == "Queued after the current turn.")
        #expect(try await bridge.send("--now", to: chat, steer: true) == "Queued to steer the current turn.")
        let send = ["agent", "send", "orca_session_id:\(id)"]
        let local = ["--environment", "local", "--json"]
        let queued = send + ["--text", body] + local
        let steered = send + ["--text=--now", "--now"] + local
        #expect(await fixture.calls == [list, list, queued, list, steered])
    }

    @Test func exactLegacyAddressAndFlagLikeMessage() async throws {
        let fixture = Fixture([listing([row(legacy, source: "claude")]), receipt(legacy, delivery: "direct")])
        let chat = StationChat(id: legacy, title: "Review", workspace: "Paper", source: .claude)
        let status = try await fixture.bridge().send("--now", to: chat, steer: false)
        #expect(status == "Accepted by Orca.")
        #expect(await fixture.calls.last == [
            "agent", "send", "orca_session_id:\(legacy)", "--text=--now", "--environment", "local", "--json"
        ])
    }

    @Test func staleOrAmbiguousChatCannotReceiveMessages() async throws {
        for rows in [[], [row(id, kind: "terminal")], [row(id, source: "claude")],
                     [row(id, host: "remote")], [row(id), row(id, kind: "terminal")],
                     [row(id), row(id.uppercased())]] {
            let fixture = Fixture([listing([row(id)]), listing(rows)])
            let bridge = fixture.bridge()
            let chats = try await bridge.chats(for: .codex)
            let chat = try #require(chats.first)
            await #expect(throws: StationOrca.Failure.missing) {
                try await bridge.send("Hi", to: chat, steer: false)
            }
            #expect(await fixture.calls == [list, list])
        }
    }

    @Test func incompleteListNeverAllowsSending() async {
        for response in [listing([row(id)], truncated: true), "{}", "bad json"] {
            let fixture = Fixture([response])
            await #expect(throws: StationOrca.Failure.incomplete) {
                try await fixture.bridge().send("Hi", to: target, steer: false)
            }
            #expect(await fixture.calls == [list])
        }
    }

    @Test func malformedTextIsRejectedBeforeExecuting() async {
        let fixture = Fixture([])
        for text in ["", " \n\t ", "broken\0argument"] {
            await #expect(throws: StationOrca.Failure.invalidText) {
                try await fixture.bridge().send(text, to: target, steer: false)
            }
        }
        await #expect(throws: StationOrca.Failure.tooLong) {
            try await fixture.bridge().send(String(repeating: "é", count: 8_001), to: target, steer: false)
        }
        #expect(await fixture.calls.isEmpty)
    }

    @Test func timeoutOrMismatchedReceiptNeverRetriesOrClaimsSuccess() async {
        for responses in [[], [receipt(legacy)], ["{\"ok\":false}"], ["private error"]] {
            let fixture = Fixture([listing([row(id)])] + responses)
            await #expect(throws: StationOrca.Failure.unconfirmed) {
                try await fixture.bridge().send("Hi", to: target, steer: false)
            }
            #expect(await fixture.calls.count == 2)
        }
    }

    @Test func aSecondSendCannotRaceTheFirstAddressCheck() async throws {
        let (entered, started) = AsyncStream.makeStream(of: Void.self)
        let (gate, resume) = AsyncStream.makeStream(of: Void.self)
        let fixture = Fixture([listing([row(id)]), receipt(id)])
        let bridge = StationOrca { args in
            let result = try await fixture.run(args)
            if args == list, await fixture.calls.count == 1 {
                started.finish()
                for await _ in gate {}
            }
            return result
        }
        let first = Task { try await bridge.send("Hi", to: target, steer: false) }
        for await _ in entered {}
        await #expect(throws: StationOrca.Failure.busy) {
            try await bridge.send("Hi", to: target, steer: false)
        }
        resume.finish()
        _ = try await first.value
        #expect(await fixture.calls.count == 2)
    }
}
