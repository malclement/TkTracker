import Foundation
import RealityKit
import Testing
@testable import TkTracker

@Suite("Station 3D layout and controls")
struct StationLayoutTests {
    private var projects: [WorkshopProject] {
        let agents = WorkshopDemo.agents(step: 0, now: Date(timeIntervalSinceReferenceDate: 0), crowd: 49)
        return WorkshopProject.group(WorkshopIsland.group(agents))
    }

    @Test func noSeatIsLostOnLaterPages() {
        let groups = projects
        let people = groups[0].agents
        let path = groups[0].path
        let pages = StationLayout(projects: groups, path: path, page: 0).pages
        let layouts = (0..<pages).map { StationLayout(projects: groups, path: path, page: $0) }
        #expect(layouts.flatMap(\.seats).map(\.id) == people.map(\.id))
        for (page, layout) in layouts.enumerated() {
            for seat in layout.seats {
                #expect(StationLayout.page(containing: seat.id, projects: groups, path: path) == page)
            }
        }
        let overview = StationLayout(projects: groups, path: nil, page: 0)
        #expect(overview.seats.filter { $0.agent.state == .needsInput }.count == 2)
        #expect(overview.seats.count <= 6)
    }

    @Test func cameraKeepsHitAreasUnderRenderedPeople() {
        let groups = projects
        for size in [CGSize(width: 440, height: 325), CGSize(width: 830, height: 635)] {
            for project in groups {
                let layout = StationLayout(projects: groups, path: project.path, page: 0)
                for angle in -2...2 {
                    let lens = StationCamera(layout: layout, size: size, angle: angle)
                    for seat in layout.seats {
                        let head = lens.project(seat.head)
                        #expect(CGRect(origin: .zero, size: size).contains(head))
                        #expect(lens.person(at: head, in: layout)?.id == seat.id)
                        let close = lens.focus(on: seat, zoom: 2.5)
                        #expect(CGRect(origin: .zero, size: size).contains(close.project(seat.head)))
                        #expect(close.person(at: close.project(seat.head), in: layout)?.id == seat.id)
                    }
                }
            }
        }
    }

    @Test func desksFitTheClearFloorAndLeaveRoomForNeighbors() {
        var agents = projects[0].agents
        for i in agents.indices { agents[i].state = .working }
        for count in 1...6 {
            let group = StationDeskIndex(Array(agents.prefix(count))).projects
            let layout = StationLayout(projects: group, path: group.first?.path, page: 0)
            #expect(layout.seats.count == count)
            for seat in layout.seats {
                let rect = seat.footprint
                #expect(CGRect(x: -2.31, y: -1, width: 5.06, height: 2.82).contains(rect), "Off floor: \(count) \(rect)")
                for neighbor in layout.seats where neighbor.id != seat.id {
                    #expect(!neighbor.footprint.intersects(rect), "Colliding desks: \(count) \(neighbor.footprint) \(rect)")
                }
            }
        }
    }

    @Test func denseLabelsAvoidFacesAndStayInsideTheViewport() {
        let groups = projects
        let layout = StationLayout(projects: groups, path: groups[0].path, page: 0)
        for size in [CGSize(width: 440, height: 325), CGSize(width: 830, height: 520)] {
            for angle in -2...2 {
                let lens = StationCamera(layout: layout, size: size, angle: angle)
                let badges = lens.nameplates(in: layout, labels: true, selected: nil, hover: nil)
                if angle == 0 && size.width == 830 { #expect(badges.count == 6) }
                for badge in badges {
                    #expect(CGRect(origin: .zero, size: size).contains(badge.frame))
                    for seat in layout.seats { #expect(!badge.frame.contains(lens.project(seat.head))) }
                    for other in badges where other.id != badge.id { #expect(!other.frame.intersects(badge.frame)) }
                }
            }
        }
    }

    @Test func aProjectKeepsItsInteriorAcrossScopeChanges() {
        let groups = projects
        for group in groups {
            let alone = StationLayout(projects: [group], path: group.path, page: 0)
            let all = StationLayout(projects: groups, path: group.path, page: 0)
            #expect(alone.theme == all.theme)
        }
    }
}
