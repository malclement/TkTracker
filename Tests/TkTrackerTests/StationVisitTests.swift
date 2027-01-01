import Foundation
import simd
import Testing
@testable import TkTracker

@Suite("Station teamwork")
struct StationVisitTests {
    private func agent(_ name: String, parent: String? = nil, tool: WorkshopToolKind? = nil,
                       profile: String = "demo") -> WorkshopAgent {
        let state: WorkshopState = tool == nil ? .working : .usingTool
        return WorkshopAgent(id: WorkshopAgent.key(profile: profile, source: .codex, session: name),
                             sessionID: name, profileID: profile, source: .codex, parentSessionID: parent,
                             projectPath: "/Studio", title: name, state: state, activity: state.label,
                             tool: tool, openedAt: Date(timeIntervalSinceReferenceDate: 0))
    }

    private func layout(_ agents: [WorkshopAgent]) -> StationLayout {
        StationLayout(projects: [], path: nil, page: 0, preview: agents)
    }

    private func frame(_ visits: inout StationVisits, at time: Double) throws -> StationVisit.Frame {
        let current = visits.frame(at: time)
        return try #require(current)
    }

    @Test func onlyConfirmedDelegationLinksProduceVisits() throws {
        var lead = agent("lead")
        var child = agent("child", parent: "lead", tool: .edit)
        let pair = try #require(StationVisit.pairs(in: [lead, child]).first)
        #expect(pair.visitor == lead.id && pair.colleague == child.id)
        #expect(StationVisit.pairs(in: [lead, agent("unlinked")]).isEmpty)
        #expect(StationVisit.pairs(in: [lead, agent("other", parent: "lead", profile: "other")]).isEmpty)
        #expect(StationVisit.pairs(in: [child]).isEmpty)
        lead.presenceConfirmed = false
        #expect(StationVisit.pairs(in: [lead, child]).isEmpty)
        lead.presenceConfirmed = true
        child.presenceConfirmed = false
        #expect(StationVisit.pairs(in: [lead, child]).isEmpty)
        child.presenceConfirmed = true
        child.state = .needsInput
        #expect(StationVisit.pairs(in: [lead, child]).isEmpty)
    }

    @Test func cyclesAndTheirDescendantsDoNotStageVisits() {
        let invalid = [agent("self", parent: "self"), agent("one", parent: "two"),
                       agent("two", parent: "one"), agent("nested", parent: "two")]
        #expect(StationVisit.pairs(in: invalid).isEmpty)
        let valid = [agent("lead", tool: .run), agent("free", parent: "lead")]
        let pairs = StationVisit.pairs(in: invalid + valid)
        #expect(pairs.map(\.visitor) == [valid[1].id])
        #expect(pairs.map(\.colleague) == [valid[0].id])
    }

    @Test func reducedMotionStopsAnActiveVisitAndSuppressesFutureOnes() {
        let room = layout([agent("lead"), agent("child", parent: "lead")])
        var visits = StationVisits()
        visits.update(room, seconds: 0, reduced: false)
        #expect(visits.frame(at: 2) != nil)
        visits.update(room, seconds: 2, reduced: true)
        #expect(visits.frame(at: 2) == nil)
        visits.update(room, seconds: 12, reduced: true)
        #expect(visits.frame(at: 20) == nil)
        visits.update(room, seconds: 20, reduced: false)
        #expect(visits.frame(at: 20) == nil)
        #expect(visits.frame(at: 22) != nil)
    }

    @Test func refreshesPreserveTheVisitAndTheNextTeammateGetsATurn() throws {
        var team = [agent("lead"), agent("first", parent: "lead"), agent("next", parent: "lead")]
        team[0].state = .waitingForAgents
        let room = layout(team)
        var visits = StationVisits()
        visits.update(room, seconds: 0, reduced: false)
        let first = try frame(&visits, at: 2)
        #expect(first.colleague == team[1].id)
        var baseline = visits
        for second in 2...12 {
            let time = Double(second)
            team[0].lastActivity = Date(timeIntervalSinceReferenceDate: time)
            team[1].lastActivity = team[0].lastActivity
            visits.update(layout(team), seconds: time, reduced: false)
            let frame = visits.frame(at: time)
            #expect(frame == baseline.frame(at: time))
        }
        let next = try frame(&visits, at: 30)
        #expect(next.visitor == team[0].id)
        #expect(next.colleague == team[2].id)
    }

    @Test func takingUpAToolRetracesTheRouteWithoutTeleporting() throws {
        let team = [agent("lead"), agent("child", parent: "lead", tool: .edit)]
        let room = layout(team)
        let route = StationVisit(from: room.seats[0], to: room.seats[1], count: 2)
        let busy = layout([agent("lead", tool: .run), team[1]])
        #expect(StationVisit.pairs(in: busy.seats.map(\.agent)).isEmpty)
        for elapsed in [route.arrival / 2, route.arrival + 1] {
            var visits = StationVisits()
            visits.update(room, seconds: 0, reduced: false)
            let now = 0.65 + elapsed
            let before = try frame(&visits, at: now)
            #expect(before.conferring == (elapsed >= route.arrival))
            visits.update(busy, seconds: now, reduced: false)
            let after = try frame(&visits, at: now)
            #expect(simd_distance(before.position, after.position) < 0.001)
            #expect(!after.conferring)
            let remaining = min(elapsed, route.arrival)
            visits.update(busy, seconds: now + 0.2, reduced: false)
            let back = try frame(&visits, at: now + remaining / 2)
            let outward = try #require(route.frame(at: remaining / 2))
            #expect(!back.conferring)
            #expect(simd_distance(back.position, outward.position) < 0.001)
            let home = try frame(&visits, at: now + remaining - 0.01)
            #expect(simd_distance(home.position, route.home) < 0.01)
            #expect(visits.frame(at: now + remaining + 0.01) == nil)
        }
    }

    @Test(arguments: 2...6)
    func everyAisleRouteKeepsTheVisitorOnTheFloorAndClearOfFurniture(count: Int) throws {
        let people = (0..<count).map { agent(String($0), parent: $0 == 0 ? nil : "0") }
        let seats = layout(people).seats
        #expect(seats.count == count)
        for start in seats {
            for end in seats where start.id != end.id {
                let route = StationVisit(from: start, to: end, count: count)
                let startFrame = try #require(route.frame(at: 0))
                #expect(startFrame.position == start.chair)
                #expect(route.frame(at: route.duration) == nil)
                let exchange = try #require(route.frame(at: route.duration / 2))
                #expect(exchange.conferring)
                #expect(exchange.position.x < end.chair.x && exchange.position.z > end.chair.z)

                var floor = Float.infinity, desk = Float.infinity, chair = Float.infinity
                for t in stride(from: 0.0, to: route.duration, by: 1.0 / 60) {
                    guard let frame = route.frame(at: t) else {
                        Issue.record("Missing frame at \(t) on \(start.id) to \(end.id)")
                        return
                    }
                    // A turning visitor sweeps the width of the sleeves. While
                    // rising they are still tucked in at their own keyboard.
                    let radius: Float
                    if case .rise = frame.action { radius = 0.31 } else { radius = 0.405 }
                    let p = frame.position
                    floor = min(floor, floorClearance(p) - radius * start.scale)
                    if case .walk(let phase) = frame.action {
                        // The leading toe can extend beyond the turning radius.
                        let right = SIMD3<Float>(cos(frame.yaw), 0, -sin(frame.yaw))
                        let forward = SIMD3<Float>(sin(frame.yaw), 0, cos(frame.yaw))
                        let swing = 0.164 * sin(Float(phase) * 2 * .pi)
                        for sign: Float in [-1, 1] {
                            let toe = right * (sign * 0.227) + forward * (0.254 + sign * swing)
                            floor = min(floor, floorClearance(p + toe * start.scale))
                        }
                    }
                    for seat in seats {
                        // Transform back to workstation metres. The physical
                        // top in room.py starts 0.3895 m ahead of the chair.
                        let delta = (p - seat.chair) / seat.scale
                        let x = cos(seat.yaw) * delta.x - sin(seat.yaw) * delta.z
                        let z = sin(seat.yaw) * delta.x + cos(seat.yaw) * delta.z
                        let gap = hypot(max(0, abs(x) - 0.841), max(0, abs(z - 0.806) - 0.4165))
                        let reach = radius * start.scale / seat.scale
                        desk = min(desk, gap - reach)
                        if seat.id != start.id {
                            // Include the swept corners of a swiveling chair.
                            chair = min(chair, simd_length(delta) - 0.405 - reach)
                        }
                    }
                }
                #expect(floor >= 0, "Off floor from \(start.id) to \(end.id)")
                #expect(desk >= 0, "Worktop collision from \(start.id) to \(end.id)")
                #expect(chair >= 0, "Chair collision from \(start.id) to \(end.id)")
            }
        }
    }

    private func floorClearance(_ p: SIMD3<Float>) -> Float {
        min(p.x + 2.31, 2.75 - p.x, p.z + 1, 1.82 - p.z)
    }
}
