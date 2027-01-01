import Foundation
import Testing
@testable import TkTracker

@Suite("Workshop room sizes")
struct StationRoomSizeTests {
    private func room(_ count: Int, page: Int = 0, state: WorkshopState = .working) -> StationLayout {
        let demo = WorkshopDemo.agents(step: 0, now: Date(timeIntervalSinceReferenceDate: 0))
        var roster = Array(demo.prefix(count))
        for i in roster.indices { roster[i].state = state }
        return StationLayout(projects: [], path: nil, page: page, preview: roster)
    }

    @Test func capacityAndManualOverridesPreserveEverySeat() {
        let expected: [StationRoomSize] = [.compact, .compact, .standard, .standard, .spacious, .spacious, .spacious]
        for (count, automatic) in expected.enumerated() {
            var layout = room(count)
            let ids = layout.seats.map(\.id)
            #expect(ids.count == count)
            let choices: [(StationRoomSize, StationRoomSize)] = [
                (.standard, .standard), (.spacious, .spacious),
                (.compact, count > 1 ? .standard : .compact), (.automatic, automatic),
            ]
            for (requested, resolved) in choices {
                layout.resize(requested)
                #expect(layout.roomSize == resolved, "Requested \(requested) with \(count) occupants")
                #expect(layout.seats.map(\.id) == ids)
            }
        }
    }

    @Test func automaticKeepsTheSameShellOnASparseLastPage() {
        let count = StationLayout.desksPerPage + 1
        for page in 0...1 {
            var layout = room(count, page: page)
            #expect(layout.pages == 2)
            #expect(layout.seats.count == (page == 0 ? StationLayout.desksPerPage : 1))
            layout.resize(.standard)
            #expect(layout.roomSize == .standard)
            layout.resize(.automatic)
            #expect(layout.roomSize == .spacious)
            #expect(layout.page == page)
        }
    }

    @Test func compactShellStillClearsTheFullSizeDeskAndChair() throws {
        // Original unobstructed floor, measured in metres in the XZ plane.
        let floor = CGRect(x: -2.31 * 0.8, y: -0.8, width: 5.06 * 0.8, height: 2.82 * 0.8)
        for state in [WorkshopState.working, .idle] {
            var layout = room(1, state: state)
            layout.resize(.compact)
            let seat = try #require(layout.seats.first)
            #expect(seat.scale == 1)
            #expect(seat.chair == StationLayout.soloChair)
            #expect(floor.contains(seat.footprint))
            #expect(floor.contains(CGPoint(x: CGFloat(seat.position.x), y: CGFloat(seat.position.z))))
        }
    }

    @Test func fitAndPickingAgreeAtEveryAngleAndAspectRatio() {
        let sizes = [CGSize(width: 350, height: 550), CGSize(width: 860, height: 620), CGSize(width: 1120, height: 410)]
        for requested in [StationRoomSize.compact, .standard, .spacious] {
            let scale: Float = requested == .compact ? 0.8 : 1
            let east: Float = requested == .spacious ? 5.11 : 2.97
            let counts = requested == .compact ? [0, 1] : [1, 3, 6]
            for count in counts {
                var layout = room(count)
                layout.resize(requested)
                for size in sizes {
                    let viewport = CGRect(origin: .zero, size: size)
                    for angle in -2...2 {
                        let lens = StationCamera(layout: layout, size: size, angle: angle)
                        // Include the underside of the brass plinth as well as the upper rear wall.
                        for x in [Float(-2.97), east] {
                            for y in [Float(-0.30), Float(2.94)] {
                                for z in [Float(-2.03), Float(2.03)] {
                                    let point = SIMD3<Float>(x, y, z) * scale
                                    #expect(viewport.contains(lens.project(point)),
                                            "Clipped \(point) in \(requested) at angle \(angle), viewport \(size)")
                                }
                            }
                        }
                        for seat in layout.seats {
                            let head = lens.project(seat.head)
                            #expect(viewport.contains(head))
                            #expect(lens.person(at: head, in: layout)?.id == seat.id)
                        }
                    }
                }
            }
        }
    }
}
