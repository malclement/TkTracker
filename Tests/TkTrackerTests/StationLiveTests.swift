import Foundation
import Testing
@testable import TkTracker

@Suite("Station live observations")
struct StationLiveTests {
    private struct Fixture {
        let root: URL
        let path: String
        let profile: SourceProfile
        let digest: FileDigest

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("station-live-\(UUID())")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("rollout-12345678-0000-0000-0000-000000000001.jsonl")
            let rows = """
            {"type":"session_meta","payload":{"id":"worker","source":{"subagent":{"thread_spawn":{"parent_thread_id":"lead","agent_nickname":"Alba"}}}}}
            {"type":"turn_context","payload":{"model":"gpt-5.4-mini","cwd":"/studio"}}
            {"type":"response_item","timestamp":"2026-09-10T12:23:00Z","payload":{"type":"function_call","name":"read_file","arguments":"private material","call_id":"read"}}

            """
            try Data(rows.utf8).write(to: file)
            path = ScanCore.canonicalPath(file)
            profile = SourceProfile(id: "account", name: "Account", source: .codex, rootPath: root.path)
            digest = FileDigest(path: path, source: .codex, sessionId: "worker", projectDir: "studio",
                                aiTitle: "Test session teardown", profileId: "account")
        }

        func cleanup() { try? FileManager.default.removeItem(at: root) }
    }

    @Test func firstMissPreservesEvidenceButRetiresTheToolAndTitle() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let monitor = WorkshopMonitor(processProbe: {
            .init(codexTranscripts: FileManager.default.fileExists(atPath: fixture.path) ? [fixture.path] : [])
        })
        let first = await monitor.snapshot(profiles: [fixture.profile], digests: [fixture.digest], keepsTitles: true)
        let active = try #require(first.agents.first)
        #expect(active.agentName == "Alba")
        #expect(active.title == "Test session teardown")
        #expect(active.model == "gpt-5.4-mini")
        #expect(active.tool == .read)
        #expect(active.activity == "Reading files")
        #expect(!active.events.isEmpty)
        #expect(active.events.allSatisfy { !$0.label.contains("private") })
        try FileManager.default.removeItem(atPath: fixture.path)
        let second = await monitor.snapshot(profiles: [fixture.profile], digests: [fixture.digest], keepsTitles: false)
        let stale = try #require(second.agents.first)
        #expect(stale.state == .unavailable)
        #expect(!stale.presenceConfirmed)
        #expect(stale.title == "Alba")
        #expect(stale.tool == nil)
        #expect(stale.events == active.events)
        #expect(stale.lastActivity == active.lastActivity)
        let third = await monitor.snapshot(profiles: [fixture.profile], digests: [fixture.digest], keepsTitles: false)
        #expect(third.agents.isEmpty)
    }

    @Test func unrelatedOrExpiredDigestCannotSupplyAnAssignment() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let monitor = WorkshopMonitor(processProbe: { .init(codexTranscripts: [fixture.path]) })
        var old = fixture.digest
        old.path = "/another-account/worker.jsonl"
        let stale = await monitor.snapshot(profiles: [fixture.profile], digests: [old], keepsTitles: true)
        #expect(stale.agents.first?.title == "Alba")
        let expired = await monitor.snapshot(profiles: [fixture.profile], digests: [fixture.digest], keepsTitles: true, detailRetentionDays: 1)
        #expect(expired.agents.first?.title == "Alba")
    }

    @Test func claudeSiblingRootsRequireTheirOwnTranscriptBeforeTheFirstScan() async throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("station-siblings-\(UUID())")
        defer { try? files.removeItem(at: root) }
        let cwd = "/private-project"
        let metadata = root.appendingPathComponent("sessions")
        let first = root.appendingPathComponent("projects-a")
        let second = root.appendingPathComponent("projects-b")
        let folder = CodexParser.encodeProjectDir(cwd)
        for dir in [metadata, first.appendingPathComponent(folder), second.appendingPathComponent(folder)] {
            try files.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let id = UUID().uuidString
        let session = try JSONSerialization.data(withJSONObject: [
            "pid": getpid(), "pidDomain": "darwin", "sessionId": id, "cwd": cwd,
            "startedAt": Date().timeIntervalSince1970 * 1000, "status": "needs_input"
        ])
        try session.write(to: metadata.appendingPathComponent("active.json"))
        let transcript = first.appendingPathComponent(folder).appendingPathComponent(id + ".jsonl")
        try Data().write(to: transcript)
        var a = SourceProfile(id: "a", name: "A", source: .claude, rootPath: ScanCore.canonicalPath(first))
        let b = SourceProfile(id: "b", name: "B", source: .claude, rootPath: ScanCore.canonicalPath(second))
        let monitor = WorkshopMonitor()
        let both = await monitor.snapshot(profiles: [a, b], digests: [], keepsTitles: true)
        #expect(both.agents.map(\.profileID) == ["a"])
        #expect(both.agents.first?.state == .needsInput)
        a.enabled = false
        let disabled = await monitor.snapshot(profiles: [a, b], digests: [], keepsTitles: true)
        #expect(disabled.agents.isEmpty)
        let link = second.appendingPathComponent(folder).appendingPathComponent(id + ".jsonl")
        // A path under the right root still isn't sufficient. An existing
        // directory also exercises this guard on /var → /private/var systems.
        try files.createDirectory(at: link, withIntermediateDirectories: false)
        let directory = await WorkshopMonitor().snapshot(profiles: [b], digests: [], keepsTitles: true)
        #expect(directory.agents.isEmpty)
        try files.removeItem(at: link)
        try files.createSymbolicLink(at: link, withDestinationURL: transcript)
        let linked = await WorkshopMonitor().snapshot(profiles: [b], digests: [], keepsTitles: true)
        #expect(linked.agents.isEmpty)
    }

    @MainActor
    @Test func observersShareOneProbeAndCancelIndependently() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        var loops = 0
        let store = WorkshopStore(interval: .seconds(60)) {
            loops += 1
            return WorkshopMonitor(processProbe: { .init(codexTranscripts: [fixture.path]) })
        }
        var privacy = PrivacyPolicy()
        let input: @MainActor () -> WorkshopStore.Input = {
            .init(profiles: [fixture.profile], digests: [fixture.digest], privacy: privacy)
        }
        let menu = Task { await store.observe(input) }
        let dashboard = Task { await store.observe(input) }
        defer { menu.cancel(); dashboard.cancel() }
        try await waitForSnapshot(store)
        #expect(loops == 1)
        #expect(store.agents.first?.title == "Test session teardown")
        menu.cancel()
        await menu.value
        #expect(store.hasLoaded)
        #expect(loops == 1)
        privacy.omitTitles = true
        store.invalidate()
        #expect(store.agents.isEmpty)
        #expect(!store.hasLoaded)
        try await waitForSnapshot(store)
        #expect(loops == 2)
        #expect(store.agents.first?.title == "Alba")
        dashboard.cancel()
        await dashboard.value
        #expect(!store.hasLoaded)
        #expect(store.agents.isEmpty)
        #expect(store.observedAt == nil)
    }

    @MainActor
    @Test func delayedAccountSnapshotCannotOverwriteANewerScope() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let started = AsyncStream<Void>.makeStream()
        let resume = DispatchSemaphore(value: 0)
        let first = WorkshopMonitor(processProbe: {
            started.continuation.yield()
            started.continuation.finish()
            _ = resume.wait(timeout: .now() + 5)
            return .init(codexTranscripts: [fixture.path])
        })
        var oldAccount = true
        let store = WorkshopStore(interval: .seconds(60)) {
            oldAccount ? first : WorkshopMonitor(processProbe: { .init() })
        }
        let observer = Task {
            await store.observe {
                .init(profiles: [fixture.profile], digests: [fixture.digest], privacy: PrivacyPolicy())
            }
        }
        defer { resume.signal(); observer.cancel() }
        for await _ in started.stream { break }
        oldAccount = false
        store.invalidate()
        try await waitForSnapshot(store)
        let fresh = store.observedAt
        #expect(store.agents.isEmpty)
        resume.signal()
        // A second method on the same actor cannot return before the held
        // scan. Its stale result must already have been discarded.
        _ = await first.snapshot(profiles: [], digests: [], keepsTitles: false)
        await Task.yield()
        #expect(store.observedAt == fresh)
        #expect(store.agents.isEmpty)
        observer.cancel()
        await observer.value
    }

    @MainActor
    private func waitForSnapshot(_ store: WorkshopStore) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !store.hasLoaded && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(store.hasLoaded)
    }
}
