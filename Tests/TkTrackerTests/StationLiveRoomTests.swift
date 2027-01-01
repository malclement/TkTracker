import Foundation
import Testing
@testable import TkTracker

@Suite("Live room across projects")
struct StationLiveRoomTests {
    private func sample(_ crowd: Int = 0) -> [WorkshopAgent] {
        WorkshopDemo.agents(step: 0, now: Date(timeIntervalSince1970: 1_800_000_000), crowd: crowd)
    }

    @Test func aSingleActiveSessionWinsOverAnOlderRoomOfCompletedTurns() throws {
        var agents = Array(sample(28).filter { $0.projectName == "TkTracker" })
        for i in agents.indices { agents[i].state = .completed }
        let worker = try #require(sample().first { $0.sessionID == "auth" })
        agents.append(worker)
        let index = StationDeskIndex(agents)
        let live = StationLayout(projects: index.projects, path: nil, page: 0)
        #expect(live.project == nil)
        #expect(live.seats.map(\.id) == [worker.id])
        #expect(live.pages == 1)
        let old = StationLayout(projects: index.projects, path: "/Demo/TkTracker", page: 0)
        #expect(old.pages == 6)
        #expect(old.seats.allSatisfy { $0.agent.state == .completed })
    }

    @Test func manyProjectsPageAndTrackChangesWithoutLosingAnyone() throws {
        let index = StationDeskIndex(sample(49))
        let first = StationLayout(projects: index.projects, path: nil, page: 0)
        #expect(first.seats.first?.agent.state == .needsInput)
        let pages = (0..<first.pages).map { StationLayout(projects: index.projects, path: nil, page: $0) }
        let seats = pages.flatMap(\.seats)
        #expect(seats.map(\.id) == index.liveAgents.map(\.id))
        #expect(seats.map(\.id) == index.rows(matching: .init()).filter(\.isOnLiveFloor).map(\.id))
        #expect(seats.count == Set(seats.map(\.id)).count)
        #expect(Set(seats.map { $0.agent.projectName }).count == 2)
        var nav = StationDeskNavigation()
        nav.livePage(1, in: index)
        let target = try #require(pages[1].seats.first)
        nav.choose(target.id, in: index, keepLive: true)
        #expect(nav.current.path == nil)
        #expect(nav.current.page == 1)
        nav.reconcile(StationDeskIndex([target.agent]))
        #expect(nav.current.page == 0)
        var done = target.agent
        done.state = .completed
        nav.reconcile(StationDeskIndex([done]))
        #expect(nav.current.path == done.projectPath)
        #expect(nav.current.selection == done.id)
        nav.open(nil)
        #expect(nav.current.page == 0)
    }

    @Test func uncertainAndFinishedSessionsNeverPoseAsLiveWork() throws {
        var items = sample()
        for i in items.indices { items[i].presenceConfirmed = false }
        let empty = StationLayout(projects: StationDeskIndex(items).projects, path: nil, page: 0)
        #expect(empty.seats.isEmpty)
        let index = StationDeskIndex(sample())
        #expect(index.liveAgents.contains { $0.state == .waitingForAgents })
        #expect(!index.liveAgents.contains { $0.state == .idle || $0.state == .completed })
        var nav = StationDeskNavigation()
        nav.move(-1, in: index)
        #expect(nav.current.path == index.projects.last?.path)
        nav.move(1, in: index)
        #expect(nav.current.path == nil)
    }

    @Test func aDelegateCanShowItsLeadsTaskWithExplicitProvenance() throws {
        var parent = try #require(sample().first { $0.sessionID == "studio" })
        var child = try #require(sample().first { $0.sessionID == "design" })
        child.title = child.stationName
        let live = StationDeskIndex([parent, child])
        #expect(live.assignment(for: child) == "Lead task · " + parent.title)
        #expect(child.stationAssignment == "Title unavailable")
        parent.title = "Title hidden"
        #expect(StationDeskIndex([parent, child]).assignment(for: child) == "Title unavailable")
        child.title = "Title hidden"
        #expect(live.assignment(for: child) == "Title hidden")
    }

    @Test func recentChangesAreDatedScopedAndBounded() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let all = StationDeskIndex(sample())
        let visible = all.recentChanges(at: now)
        #expect(visible.count == 6)
        #expect(Set(visible.map(\.id)).count == 6)
        #expect(visible.map(\.event.date) == visible.map(\.event.date).sorted(by: >))
        #expect(visible.allSatisfy { $0.event.state != .working })
        #expect(all.recentChanges(at: now.addingTimeInterval(86_401)).isEmpty)
        let isolated = StationDeskIndex(sample().filter { $0.sessionID == "studio" })
        #expect(isolated.recentChanges(at: now).allSatisfy { $0.agent.sessionID == "studio" })
    }

    @Test func liveShortcutReturnsToTheFirstPageAndBackRestoresTheProject() throws {
        let index = StationDeskIndex(sample(49))
        var nav = StationDeskNavigation()
        let person = try #require(index.agents.last)
        nav.choose(person.id, in: index)
        nav.show(.now)
        let previous = nav.current
        nav.live()
        #expect(nav.current == StationDeskRoute())
        nav.history()
        #expect(nav.current == previous)
    }
}
