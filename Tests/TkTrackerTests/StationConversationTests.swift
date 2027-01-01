import Foundation
import Testing
@testable import TkTracker

@Suite("Station local conversations")
struct StationConversationTests {
    private struct Fixture {
        let root: URL
        let file: URL
        var agent: WorkshopAgent
        var profile: SourceProfile
        let reader = StationConversationReader()

        init(_ source: UsageSource = .codex, parent: String? = nil, session: String = "test") throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            root = folder
            var dir = folder.appendingPathComponent("-demo")
            if source == .claude, let parent { dir = dir.appendingPathComponent(parent + "/subagents") }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            file = dir.appendingPathComponent(session + ".jsonl")
            profile = SourceProfile(id: "local", name: "Sample", source: source, rootPath: folder.path)
            agent = WorkshopAgent(id: WorkshopAgent.key(profile: "local", source: source, session: session),
                sessionID: session, profileID: "local", source: source, parentSessionID: parent, projectPath: "/demo",
                title: "Test", model: nil, digestPath: file.path, state: .working, activity: "Working",
                lastActivity: Date(), openedAt: Date())
        }

        func write(_ lines: [String]) throws { try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: file) }
        func append(_ chunk: String) throws {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(chunk.utf8))
        }
        func read(_ limit: Int = 40, policy: PrivacyPolicy = .init()) async throws -> StationConversation {
            try await reader.read(agent: agent, profile: profile, policy: policy, limit: limit)
        }
        func earlier(_ limit: Int = 300, policy: PrivacyPolicy = .init()) async throws -> StationConversation {
            try await reader.loadEarlier(agent: agent, profile: profile, policy: policy, limit: limit)
        }
        func clean() { try? FileManager.default.removeItem(at: root) }
    }

    private let header = #"{"type":"session_meta","payload":{"id":"test"}}"#
    private let prompt = #"{"type":"event_msg","payload":{"type":"user_message","message":"Try again"}}"#

    @Test func codexIncludesOnlyVisibleTextAndDeduplicatesMirrors() async throws {
        let fixture = try Fixture()
        defer { fixture.clean() }
        try fixture.write([
            header,
            #"{"type":"response_item","payload":{"type":"message","role":"developer","content":[{"type":"input_text","text":"internal"}]}}"#,
            ##"{"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"# AGENTS.md instructions for /test"},{"type":"input_text","text":"<environment_context>internal"}]}}"##,
            #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","content":[{"type":"text","text":"Try again"}]}}}"#,
            prompt,
            #"{"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"Try again"}]}}"#,
            #"{"type":"response_item","payload":{"type":"reasoning","text":"internal"}}"#,
            #"{"type":"response_item","payload":{"type":"message","role":"assistant","channel":"analysis","content":[{"type":"output_text","text":"internal"}]}}"#,
            #"{"type":"response_item","payload":{"type":"function_call_output","output":"internal"}}"#,
            "malformed",
            #"{"type":"event_msg","payload":{"type":"agent_message","phase":"commentary","message":"Starting"}}"#,
            #"{"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Starting"}]}}"#,
            #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"AgentMessage","content":[{"type":"text","text":"Finished"}]}}}"#,
            prompt, prompt
        ])
        let result = try await fixture.read()
        #expect(result.messages.map(\.text) == ["Try again", "Starting", "Finished", "Try again", "Try again"])
        #expect(result.messages.map(\.role) == [.user, .assistant, .assistant, .user, .user])
        #expect(Set(result.messages.map(\.id)).count == 5)
    }

    @Test func followsWritesWithoutPublishingPartialOrRewrittenLines() async throws {
        let fixture = try Fixture()
        defer { fixture.clean() }
        try fixture.write([header, prompt])
        let first = try await fixture.read()
        try fixture.append(#"{"type":"event_msg","payload":{"type":"agent_message","message":"hel"#)
        #expect(try await fixture.read() == first)
        try fixture.append("lo\"}}\n")
        let updated = try await fixture.read()
        #expect(updated.messages.map(\.text) == ["Try again", "hello"])
        #expect(updated.messages.first?.id == first.messages.first?.id)
        #expect(try await fixture.read() == updated)
        try fixture.write([header, prompt.replacingOccurrences(of: "Try again", with: "Replacement")])
        #expect(try await fixture.read().messages.map(\.text) == ["Replacement"])
        try fixture.write([header, prompt.replacingOccurrences(of: "Try again", with: "Replacement with a much longer line")])
        #expect(try await fixture.read().messages.map(\.text) == ["Replacement with a much longer line"])
    }

    @Test func skipsForkReplayAndNeverAdoptsTheReplayedHeader() async throws {
        let fixture = try Fixture(parent: "lead")
        defer { fixture.clean() }
        try fixture.write([
            #"{"timestamp":"2026-04-04T10:00:00Z","type":"session_meta","payload":{"id":"test","forked_from_id":"lead"}}"#,
            #"{"timestamp":"2026-04-04T10:00:00Z","type":"session_meta","payload":{"id":"lead"}}"#,
            #"{"timestamp":"2026-04-04T10:00:00Z","type":"event_msg","payload":{"type":"user_message","message":"Parent task"}}"#,
            #"{"timestamp":"2026-04-04T10:00:01Z","type":"event_msg","payload":{"type":"agent_message","message":"Child reply"}}"#
        ])
        #expect(try await fixture.read().messages.map(\.text) == ["Child reply"])
    }

    @Test func claudeFiltersInvisibleBlocksAndResolvesUncachedSession() async throws {
        var fixture = try Fixture(.claude)
        defer { fixture.clean() }
        fixture.agent.digestPath = nil
        try fixture.write([
            #"{"type":"user","sessionId":"test","message":{"role":"user","content":"Hello"}}"#,
            #"{"type":"user","sessionId":"different","message":{"content":"Unrelated"}}"#,
            #"{"type":"user","isMeta":true,"message":{"content":"Hidden"}}"#,
            #"{"type":"user","isSidechain":true,"message":{"content":"Hidden"}}"#,
            #"{"type":"user","message":{"content":[{"type":"tool_result","content":"Hidden"}]}}"#,
            #"{"type":"assistant","message":{"model":"<synthetic>","content":"Bookkeeping"}}"#,
            #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"thinking","thinking":"Hidden"},{"type":"text","text":"Part 1"},{"type":"text","text":"Part 2"},{"type":"tool_use","input":"Hidden"}]}}"#
        ])
        #expect(try await fixture.read().messages.map(\.text) == ["Hello", "Part 1\nPart 2"])
    }

    @Test func claudeSidechainMatchesItsParentAndAgent() async throws {
        let fixture = try Fixture(.claude, parent: "root", session: "agent-abc")
        defer { fixture.clean() }
        try fixture.write([
            #"{"type":"user","sessionId":"root","agentId":"abc","isSidechain":true,"message":{"content":"Assigned work"}}"#,
            #"{"type":"assistant","sessionId":"root","agentId":"def","isSidechain":true,"message":{"content":"Sibling"}}"#,
            #"{"type":"assistant","sessionId":"other","agentId":"abc","isSidechain":true,"message":{"content":"Other session"}}"#,
            #"{"type":"assistant","sessionId":"root","isSidechain":true,"message":{"content":"Here it is"}}"#
        ])
        #expect(try await fixture.read().messages.map(\.text) == ["Assigned work", "Here it is"])
    }

    @Test func refusesAnotherAccountSessionAndSymlinks() async throws {
        var fixture = try Fixture()
        let other = try Fixture()
        defer { fixture.clean(); other.clean() }
        try fixture.write([header, prompt])
        try other.write([header, prompt])
        let original = fixture
        #expect(try await fixture.read().messages.count == 1)
        fixture.profile.enabled = false
        await #expect(throws: Error.self) { try await fixture.read() }
        fixture = original
        fixture.agent.presenceConfirmed = false
        await #expect(throws: Error.self) { try await fixture.read() }
        fixture = original
        fixture.agent.digestPath = other.file.path
        await #expect(throws: Error.self) { try await fixture.read() }
        fixture = original
        try fixture.write([header.replacingOccurrences(of: "test", with: "wrong"), prompt])
        await #expect(throws: Error.self) { try await fixture.read() }
        try FileManager.default.removeItem(at: fixture.file)
        try FileManager.default.createSymbolicLink(at: fixture.file, withDestinationURL: other.file)
        await #expect(throws: Error.self) { try await fixture.read() }
    }

    @Test func respectsActivePrivacyPolicyAndMessageTimestamps() async throws {
        let fixture = try Fixture()
        defer { fixture.clean() }
        let now = ISO8601DateFormatter().string(from: Date())
        try fixture.write([header, prompt,
            #"{"timestamp":"2005-01-01T10:00:00Z","type":"event_msg","payload":{"type":"user_message","message":"Expired"}}"#,
            #"{"timestamp":"\#(now)","type":"event_msg","payload":{"type":"agent_message","message":"Recent"}}"#
        ])
        #expect(try await fixture.read().messages.count == 3)
        #expect(try await fixture.read(policy: .init(detailRetentionDays: 2)).messages.map(\.text) == ["Recent"])
        await #expect(throws: Error.self) { try await fixture.read(policy: .init(omitTitles: true)) }
    }

    @Test func boundsHistoryAndKeepsTheNewestMessages() async throws {
        let fixture = try Fixture()
        defer { fixture.clean() }
        try fixture.write([header, String(repeating: "x", count: 13 * 1_024 * 1_024)] + (0..<322).map {
            prompt.replacingOccurrences(of: "Try again", with: "Message \($0)")
        })
        let latest = try await fixture.read(2)
        #expect(latest.hasEarlier)
        #expect(latest.messages.map(\.text) == ["Message 320", "Message 321"])
        let more = try await fixture.read(900)
        #expect(more.messages.count == 300)
        #expect(!more.hasEarlier)
        #expect(more.messages.first?.text == "Message 22")
        #expect(Array(more.messages.suffix(2)) == latest.messages)
    }
    @Test func earlierWindowsAreExplicitAndKeepTheirIDsWhileLiveMessagesArrive() async throws {
        let fixture = try Fixture()
        defer { fixture.clean() }
        let gap = String(repeating: "x", count: 13 * 1_024 * 1_024)
        func line(_ value: String) -> String { prompt.replacingOccurrences(of: "Try again", with: value) }
        try fixture.write([header, line("First"), gap, line("Middle"), gap, line("Recent")])
        let first = try await fixture.read(300)
        #expect(first.messages.map(\.text) == ["Recent"])
        #expect(first.hasEarlier)
        #expect(try await fixture.read(300) == first)
        let second = try await fixture.earlier()
        #expect(second.messages.map(\.text) == ["Middle", "Recent"])
        #expect(second.messages.last == first.messages.last)
        #expect(second.hasEarlier)
        try fixture.append(line("Live") + "\n")
        let updated = try await fixture.read(300)
        #expect(updated.messages.map(\.text) == ["Middle", "Recent", "Live"])
        let third = try await fixture.earlier()
        #expect(third.messages.map(\.text) == ["First", "Middle", "Recent", "Live"])
        #expect(third.messages.suffix(3).elementsEqual(updated.messages))
        #expect(!third.hasEarlier)
        #expect(try await fixture.earlier() == third)
        await #expect(throws: Error.self) { try await fixture.earlier(policy: .init(omitTitles: true)) }
    }

    @Test func earlierRecoversSplitLinesWithoutCountingTheirMirrorsTwice() async throws {
        let fixture = try Fixture()
        defer { fixture.clean() }
        let mirror = #"{"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"Try again"}]}}"#
        // Place the 12 MiB boundary halfway into the message before its mirror.
        let pad = String(repeating: "x", count: 12 * 1_024 * 1_024 - mirror.utf8.count - 19)
        try fixture.write([header, prompt.replacingOccurrences(of: "Try again", with: "Earlier"), prompt, mirror, pad])
        let first = try await fixture.read()
        #expect(first.messages.map(\.text) == ["Try again"])
        #expect(first.hasEarlier)
        let older = try await fixture.earlier()
        #expect(older.messages.map(\.text) == ["Earlier", "Try again"])
        #expect(older.messages.last == first.messages.last)
        #expect(!older.hasEarlier)
    }

    @Test func olderForkWindowsStillHonorTheReplayAndRetentionBoundary() async throws {
        let fixture = try Fixture(parent: "lead")
        defer { fixture.clean() }
        let now = ISO8601DateFormatter().string(from: Date())
        let policy = PrivacyPolicy(detailRetentionDays: 2)
        try fixture.write([
            #"{"timestamp":"\#(now)","type":"session_meta","payload":{"id":"test","forked_from_id":"lead"}}"#,
            #"{"timestamp":"\#(now)","type":"event_msg","payload":{"type":"user_message","message":"Parent task"}}"#,
            #"{"timestamp":"2005-04-04T10:00:01Z","type":"event_msg","payload":{"type":"agent_message","message":"Expired"}}"#,
            String(repeating: "x", count: 13 * 1_024 * 1_024)
        ])
        let result = try await fixture.read(policy: policy)
        #expect(result.hasEarlier)
        let all = try await fixture.earlier(policy: policy)
        #expect(all.messages.isEmpty)
        #expect(!all.hasEarlier)
    }
}
