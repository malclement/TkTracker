import Foundation
import Metal
import Testing
@testable import TkTracker

@Suite("Workshop scopes and interaction")
struct StationScopeTests {
    private func sample(_ count: Int = 0) -> StationDeskIndex {
        StationDeskIndex(WorkshopDemo.agents(step: 0, now: Date(timeIntervalSince1970: 1_800_000_000), crowd: count))
    }

    @Test func drillDownAndBackRestoresTheWholeRoute() throws {
        let index = sample()
        let child = try #require(index.agents.first { $0.sessionID == "tests" })
        let lead = try #require(child.parentID)
        var nav = StationDeskNavigation()
        nav.global()
        nav.directory(child.projectPath)
        let browse = nav.current
        #expect(browse.overview && browse.path == child.projectPath)
        nav.team(child.id, in: index)
        let team = nav.current
        #expect(team.teamID == lead && !team.overview)
        #expect(Set(index.scoped(to: nav.current).agents.map(\.sessionID)) == ["studio", "tests", "design"])
        nav.choose(child.id, in: index)
        #expect(nav.current.teamID == lead && nav.current.selection == child.id)
        nav.show(.activity)
        nav.show(.now)
        #expect(nav.current.teamID == lead)
        nav.move(1, in: index)
        #expect(nav.current.selection.flatMap { index.teamByMember[$0] } == lead)
        while nav.canGoBack && nav.current != team { nav.history() }
        #expect(nav.current == team)
        nav.history()
        #expect(nav.current == browse)
        nav.history()
        #expect(nav.current.overview && nav.current.path == nil)
        nav.history()
        #expect(nav.current == StationDeskRoute())
        nav.history(forward: true)
        nav.choose(child.id, in: index, keepLive: true)
        #expect(!nav.current.overview && nav.current.path == child.projectPath)
    }

    @Test func teamPagingDoesNotLeakNeighboringSessions() throws {
        let index = sample(49)
        let team = try #require(index.teams.first { $0.lead.sessionID == "studio" })
        var nav = StationDeskNavigation()
        nav.team(team.id, in: index)
        let project = try #require(index.scoped(to: nav.current).projects.first)
        #expect(project.agents.count == 52)
        #expect(!project.agents.contains { $0.sessionID == "notes" })
        nav.page(7, in: project)
        #expect(nav.current.teamID == team.id && nav.current.page == 7)
        let last = try #require(project.agents.last)
        nav.choose(last.id, in: index)
        #expect(nav.current.page == 8)
        nav.reconcile(StationDeskIndex([team.lead]))
        #expect(nav.current.selection == team.id && nav.current.teamID == nil)
        #expect(nav.current.page == 0)
        nav.reconcile(StationDeskIndex([]))
        #expect(nav.current.path == nil && nav.current.teamID == nil)
    }

    @Test func crossingScopesDropsStaleTeamWhileKeepingHistory() throws {
        let index = sample()
        let a = try #require(index.teams.first { $0.lead.sessionID == "api" })
        var nav = StationDeskNavigation()
        nav.team(a.id, in: index)
        nav.nextRequest(in: index)
        #expect(nav.current.path == "/Demo/TkTracker")
        #expect(nav.current.teamID == nil)
        nav.history()
        #expect(nav.current.teamID == a.id)
        nav.live()
        #expect(nav.current.path == nil && nav.current.teamID == nil && !nav.current.overview)
    }

    @Test func visitorCanBePickedAndFollowedThroughoutTheVisit() throws {
        let index = StationDeskIndex(WorkshopDemo.teamwork(now: .now))
        let room = StationLayout(projects: index.projects, path: "/Demo/TrailForge", page: 0)
        let lead = room.seats[0], peer = room.seats[1]
        let visit = StationVisit(from: lead, to: peer, count: room.seats.count)
        for angle in -2...2 {
            let lens = StationCamera(layout: room, size: CGSize(width: 720, height: 525), angle: angle)
            let close = lens.focus(on: lead, zoom: 2.6)
            for t in stride(from: 0, to: visit.duration, by: 0.1) {
                let frame = try #require(visit.frame(at: t))
                let people = room.presenting(frame)
                let walker = people.seats[0]
                let tracked = close.following(frame, id: lead.id, in: room)
                let head = tracked.project(walker.head)
                #expect(CGRect(origin: .zero, size: lens.size).contains(head))
                #expect(tracked.person(at: head, in: people)?.id == lead.id)
                #expect(lens.person(at: lens.project(walker.head), in: people)?.id == lead.id)
                #expect(people.seats[0].chair == lead.chair)
                if frame.conferring {
                    let badges = lens.nameplates(in: people, labels: true, selected: nil, hover: nil)
                    #expect(badges.contains { $0.id == lead.id } && badges.contains { $0.id == peer.id })
                    #expect(badges.allSatisfy { b in !badges.contains { $0.id != b.id && b.frame.intersects($0.frame) } })
                }
            }
        }
    }

    @Test func resumeIsBoundToTheProfileAndCannotTreatSessionDataAsCommands() throws {
        var lead = try #require(sample().agents.first { $0.sessionID == "studio" })
        lead.projectPath = "/Users/demo/Art's folder/$(echo test)"
        let profile = SourceProfile(id: "demo", name: "Example", source: .codex, rootPath: "/Users/demo/O'neil/sessions")
        let command = try #require(StationResume(agent: lead, profile: profile)?.command)
        #expect(command.contains("cd -- '/Users/demo/Art'\"'\"'s folder/$(echo test)'"))
        #expect(command.contains("CODEX_HOME='/Users/demo/O'\"'\"'neil' codex resume studio"))
        lead.parentSessionID = "another"
        #expect(StationResume(agent: lead, profile: profile) == nil)
        lead.parentSessionID = nil
        for bad in ["--help", "x; echo test", "name\ncmd", "", "a|b"] {
            lead.sessionID = bad
            #expect(StationResume(agent: lead, profile: profile) == nil)
        }
    }
}
