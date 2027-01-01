import Foundation
import Testing
@testable import TkTracker

@Suite("Station • assignment browser")
struct StationDeskTests {
    private let time = Date(timeIntervalSince1970: 1_800_000_000)

    private func sample(_ stage: Int = 0, extra: Int = 0) -> StationDeskIndex {
        StationDeskIndex(WorkshopDemo.agents(step: stage, now: time, crowd: extra))
    }

    @Test func modelFiltersPreserveEachAssignmentAndScope() throws {
        let index = sample()
        let mini = try #require(index.agents.first { $0.sessionID == "design" }?.stationModel)
        let allMini = index.rows(matching: StationDeskFilters(model: mini))
        #expect(Set(allMini.map(\.sessionID)) == ["design", "tests", "auth", "schema"])
        let active = index.rows(matching: StationDeskFilters(project: "/Demo/TkTracker", model: mini, status: .working))
        #expect(active.map(\.stationName) == ["Finn"])
        #expect(active.first?.stationAssignment == "Test session cleanup on exit")
        #expect(active.first?.stationActivity == "Running a tool")
        #expect(index.search("FiNN   GPT-5.4  cleanup").map(\.sessionID) == ["tests"])
        #expect(index.search("claude release").map(\.stationName) == ["Leon"])
        #expect(index.search("not present").isEmpty)
    }

    @Test func holdingOneProjectDoesNotHideAnotherProjectsRequest() throws {
        let index = sample(4)
        var navigation = StationDeskNavigation()
        navigation.filters.project = "/Demo/Portfolio"
        navigation.open("/Demo/Portfolio")
        navigation.current.zoom = 2
        navigation.nextRequest(in: index)
        #expect(navigation.current.path == "/Demo/TrailForge")
        #expect(navigation.current.selection == index.requests.first?.id)
        #expect(navigation.filters.project == "/Demo/Portfolio")
        navigation.history()
        #expect(navigation.current.path == "/Demo/Portfolio")
        #expect(navigation.current.zoom == 2)
        navigation.history(forward: true)
        #expect(navigation.current.path == "/Demo/TrailForge")
        navigation.history()
        navigation.show(.activity)
        #expect(!navigation.canGoForward)
    }

    @Test func keepsZoomAndCyclesAll53AgentsByIdentity() throws {
        let index = sample(extra: 49)
        let room = try #require(index.projects.first { $0.path == "/Demo/TkTracker" })
        #expect(room.agents.count == 53)
        var navigation = StationDeskNavigation()
        navigation.open(room.path)
        navigation.current.zoom = 3
        navigation.nextRequest(in: index)
        #expect(navigation.current.selection == index.requests.first?.id)
        navigation.nextRequest(in: index)
        #expect(navigation.current.selection == index.requests.last?.id)
        #expect(navigation.current.zoom == 3)
        navigation.nextRequest(in: index)
        #expect(navigation.current.selection == index.requests.first?.id)
        let start = navigation.current.selection
        var reached: Set<String> = []
        for _ in 0..<53 {
            navigation.move(1, in: index)
            reached.insert(try #require(navigation.current.selection))
        }
        #expect(reached == Set(room.agents.map(\.id)))
        #expect(navigation.current.selection == start)
        navigation.show(.now)
        navigation.filters.status = .needsInput
        navigation.pinned = index.requests.last?.id
        #expect(index.rows(matching: navigation.filters, pinned: navigation.pinned).first?.id == navigation.pinned)
        navigation.move(-1, in: index)
        #expect(navigation.current.selection == navigation.pinned)
        navigation.toggleNow()
        #expect(navigation.current.mode == .scene)
    }

    @Test func scopeChangesCloseAStaleInspectorAndPinWithoutResurrectingThem() throws {
        let all = sample()
        let removed = try #require(all.agents.first { $0.sessionID == "notes" })
        var navigation = StationDeskNavigation()
        navigation.choose(removed.id, in: all)
        navigation.pinned = removed.id
        navigation.filters.model = removed.stationModel
        navigation.show(.activity)
        let codex = StationDeskIndex(all.agents.filter { $0.source == .codex })
        navigation.reconcile(codex)
        #expect(navigation.current.selection == nil)
        #expect(navigation.pinned == nil)
        #expect(navigation.filters.model == nil)
        navigation.history()
        #expect(navigation.current.selection == nil)
        navigation.reconcile(StationDeskIndex([]))
        #expect(navigation.current.path == nil)
        #expect(!navigation.canGoBack)
    }

    @Test func duplicateProjectNamesAndSubagentWorkingDirectoriesStayDistinct() throws {
        var agents = WorkshopDemo.agents(step: 0, now: time)
        agents[1].projectPath = "/tmp/test-checkout"
        agents[4].projectPath = "/Other/TkTracker"
        let index = StationDeskIndex(agents)
        #expect(index.projects.count == 3)
        #expect(index.roomByID[agents[1].id] == "/Demo/TkTracker")
        #expect(index.projectName(for: agents[1]) == "/Demo/TkTracker")
        #expect(index.projectName(for: agents[4]) == "/Other/TkTracker")
        #expect(index.rows(matching: StationDeskFilters(project: "/Other/TkTracker")).map(\.id) == [agents[4].id])
        var navigation = StationDeskNavigation()
        navigation.choose(agents[1].id, in: index)
        #expect(navigation.current.path == "/Demo/TkTracker")
    }

    @Test func unavailablePreservesEvidenceWithoutCallingItCurrent() throws {
        let index = sample(2)
        var cleo = try #require(index.agents.first { $0.sessionID == "auth" })
        #expect(cleo.stationActivity == "Unavailable")
        #expect(cleo.stationLastConfirmed == time.addingTimeInterval(-5 * 60))
        cleo.events.removeLast()
        cleo.lastActivity = time.addingTimeInterval(-23)
        #expect(cleo.stationLastConfirmed == cleo.lastActivity)
        cleo.events = []
        cleo.lastActivity = nil
        #expect(cleo.stationLastConfirmed == nil)
    }

    @Test func closedSubagentFallsBackToTheNearestRemainingParent() throws {
        let root = try #require(sample().agents.first { $0.sessionID == "studio" })
        let child = try #require(sample().agents.first { $0.sessionID == "design" })
        var grandchild = try #require(sample().agents.first { $0.sessionID == "tests" })
        grandchild.parentSessionID = child.sessionID
        let full = StationDeskIndex([root, child, grandchild])
        var navigation = StationDeskNavigation()
        navigation.choose(grandchild.id, in: full)
        navigation.show(.activity)
        navigation.reconcile(StationDeskIndex([root, child]))
        #expect(navigation.current.selection == child.id)
        navigation.history()
        #expect(navigation.current.selection == child.id)
        navigation.reconcile(StationDeskIndex([root]))
        #expect(navigation.current.selection == root.id)
        navigation.reconcile(StationDeskIndex([]))
        #expect(navigation.current.selection == nil)
        #expect(navigation.current.path == nil)
    }

    @Test func privacyAndMissingMetadataDontInventTasks() throws {
        var agent = try #require(sample().agents.first)
        agent.model = nil
        agent.title = "Session \(agent.sessionID.prefix(8))"
        #expect(agent.stationAssignment == "Title unavailable")
        #expect(agent.stationModel == "Unknown model")
        agent.title = agent.stationName
        #expect(agent.stationAssignment == "Title unavailable")
        agent.title = "Title hidden"
        let hidden = StationDeskIndex([agent])
        #expect(hidden.search("clipped").isEmpty)
        #expect(hidden.search(agent.stationName).count == 1)
    }

    @Test func cameraStepsStayBoundedAndFollowAgentHistory() throws {
        let index = sample()
        let agent = try #require(index.agents.first { $0.sessionID == "design" })
        var nav = StationDeskNavigation()
        nav.open("/Demo/TkTracker")
        for _ in 0..<4 { nav.rotate(-1) }
        #expect(nav.current.angle == -2)
        nav.current.zoom = 2
        nav.choose(agent.id, in: index)
        #expect(nav.current.angle == -2)
        for _ in 0..<6 { nav.rotate(1) }
        #expect(nav.current.angle == 2)
        nav.closeInspector()
        #expect(nav.current.angle == 2)
        #expect(nav.current.zoom == 2)
        nav.open("/Demo/Portfolio")
        #expect(nav.current.angle == 0)
        nav.history()
        #expect(nav.current.angle == 2)
        let reset = nav.cameraReset
        nav.fit()
        #expect(nav.current.zoom == 0)
        #expect(nav.current.angle == 0)
        #expect(nav.cameraReset == reset + 1)
        nav.show(.now)
        nav.rotate(1)
        #expect(nav.current.angle == 0)
    }

    @Test func attentionAndSearchStayUsefulWhenWorkFiltersExcludeTheTarget() throws {
        let index = sample()
        var nav = StationDeskNavigation()
        nav.filters.project = "/Demo/Portfolio"
        nav.filters.status = .working
        nav.show(.now)
        nav.nextRequest(in: index)
        #expect(nav.current.selection == index.requests.first?.id)
        #expect(nav.filters.project == "/Demo/Portfolio")
        #expect(nav.filters.status == .working)
        #expect(nav.selectionExcluded(in: index))
        nav.filters = StationDeskFilters()
        #expect(!nav.selectionExcluded(in: index))
        nav.filters.status = .needsInput
        nav.move(-1, in: index)
        #expect(nav.current.selection == index.requests.first?.id)
        let child = try #require(index.agents.first { $0.sessionID == "tests" })
        nav.choose(child.id, in: index)
        #expect(nav.selectionExcluded(in: index))
        nav.move(1, in: index)
        #expect(nav.current.selection == index.requests.first?.id)
    }

    @Test func aDeskPageSurvivesFitDeselectAndSwitchingViews() throws {
        let index = sample(extra: 49)
        let project = try #require(index.projects.first { $0.agents.count > 30 })
        var nav = StationDeskNavigation()
        nav.open(project.path)
        nav.page(3, in: project)
        let person = project.agents[20]
        nav.choose(person.id, in: index)
        nav.closeInspector()
        nav.fit()
        nav.toggleNow()
        nav.toggleNow()
        #expect(nav.current.page == 3)
        #expect(nav.current.selection == nil)
        nav.choose(person.id, in: index)
        nav.page(4, in: project)
        #expect(nav.current.selection == nil)
        #expect(nav.current.page == 4)
        nav.history()
        #expect(nav.current.selection == person.id)
        #expect(nav.current.page == 3)
        nav.reconcile(sample())
        #expect(nav.current.page == 0)
    }

    @Test func aMenuJumpTakesOneHistoryStepAndFindsTheRightPage() throws {
        let index = sample(extra: 49)
        let project = try #require(index.projects.first { $0.agents.count > 30 })
        let person = project.agents[30]
        var nav = StationDeskNavigation()
        nav.show(.now)
        nav.choose(person.id, in: index, mode: .scene)
        #expect(nav.current.mode == .scene)
        #expect(nav.current.page == 5)
        nav.history()
        #expect(nav.current.mode == .now)
        #expect(nav.current.selection == nil)
    }
}
