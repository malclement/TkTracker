import Foundation
import simd

/// A visit illustrates a verified delegation link. Nothing here writes activity
/// records, presumes a conversation or needs the contents of either session.
struct StationVisit: Equatable {
    typealias Point = SIMD3<Float>
    let visitor: String
    let colleague: String
    let home, destination: Point
    let yaw, scale, facing: Float
    let waypoints: [Point]
    let distance: Float

    static func pairs(in agents: [WorkshopAgent]) -> [(visitor: String, colleague: String)] {
        let visible = Dictionary(uniqueKeysWithValues: agents.map { ($0.id, $0) })
        var result: [(String, String)] = []
        for child in agents where child.presenceConfirmed && child.state.isWorking {
            guard let id = child.parentID, let lead = visible[id], lead.presenceConfirmed,
                  lead.state.isWorking || lead.state == .waitingForAgents else { continue }
            // Even a partially corrupt tree must not stage a visit to oneself.
            var seen = Set([child.id])
            var parent: WorkshopAgent? = lead
            while let current = parent, seen.insert(current.id).inserted {
                parent = current.parentID.flatMap { visible[$0] }
            }
            guard parent == nil else { continue }
            // Keep anyone operating a tool at their keyboard. A thinking
            // delegate may instead come to the lead's desk.
            if lead.state == .waitingForAgents || lead.state == .working || lead.tool == .delegate {
                result.append((lead.id, child.id))
            } else if child.state == .working {
                result.append((child.id, lead.id))
            }
        }
        return result
    }

    init(from start: StationLayout.Seat, to end: StationLayout.Seat, count: Int) {
        visitor = start.id
        colleague = end.id
        home = start.chair
        destination = end.chair
        yaw = start.yaw
        scale = start.scale
        let dense = count > 3
        let lane: Float = dense ? 0.41 : 1.28
        let side: Float = home.z < lane ? 1 : -1
        let door = home + Point(-0.085, 0, side * 0.63) * scale
        let corner = Point(door.x, 0, lane)
        // The near shoulder is visible from the open wall. Approach it via
        // the gap behind the chair, never diagonally through the worktop.
        let dx: Float = dense ? 0.825 : count == 3 ? 0.52 : 0.72
        let dz: Float = count == 3 ? 0.79 : 0.57
        let stop = destination + Point(-dx, 0, dz) * scale
        let turn = Point(stop.x, 0, lane)
        let path = [door, corner, turn, stop]
        waypoints = path
        distance = zip(path, path.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) }
        facing = atan2(destination.x - stop.x, destination.z - stop.z) - 0.39
    }

    enum Action: Equatable {
        case rise(Double)
        case walk(Double)
        case confer(Double)
    }

    struct Frame: Equatable {
        let visitor, colleague: String
        let position: Point
        let yaw: Float
        let action: Action
        let chairPull: Float
        var strideWeight: Float = 0
        var conferring: Bool {
            if case .confer = action { return true }
            return false
        }
    }

    private static let riseTime = 0.72
    private static let turnTime = 0.38
    static let exchange = 3.2
    private var walkTime: Double { Double(distance / (1.18 * scale)) }
    var arrival: Double { Self.riseTime + walkTime + Self.turnTime }
    var duration: Double { 2 * arrival + Self.exchange }

    private func ease(_ t: Double) -> Float {
        let f = Float(min(1, max(0, t)))
        return f * f * (3 - 2 * f)
    }

    private func angle(_ a: Float, _ b: Float, _ f: Float) -> Float {
        a + atan2(sin(b - a), cos(b - a)) * f
    }

    /// Distance determines footfalls. Rounding the two corners avoids both
    /// instant 90-degree turns and a diagonal shortcut across another desk.
    private func sample(_ distanceAlong: Float) -> Point {
        var remaining = distanceAlong
        for (a, b) in zip(waypoints, waypoints.dropFirst()) {
            let length = simd_distance(a, b)
            if remaining <= length { return a + (b - a) * max(0, remaining / max(0.001, length)) }
            remaining -= length
        }
        return waypoints.last!
    }

    func frame(at elapsed: Double) -> Frame? {
        guard elapsed >= 0, elapsed < duration else { return nil }
        let returning = elapsed >= arrival + Self.exchange - 1e-8
        let t = returning ? duration - elapsed : elapsed
        func frame(_ point: Point, _ heading: Float, _ action: Action, pull: Float = 1) -> Frame {
            Frame(visitor: visitor, colleague: colleague, position: point, yaw: heading,
                  action: action, chairPull: pull)
        }
        let exit = waypoints[0], stop = waypoints.last!
        let outward: Float = exit.z > home.z ? 0 : .pi
        if t < Self.riseTime {
            let p = t / Self.riseTime
            let pull = ease(p / 0.44)
            let step = ease((p - 0.17) / 0.83)
            let shift = Point(sin(yaw), 0, cos(yaw)) * (0.18 * scale * pull * (1 - step))
            let heading = angle(yaw, returning ? outward + .pi : outward, ease((p - 0.12) / 0.88))
            return frame(home + (exit - home) * step - shift, heading, .rise(p), pull: pull)
        }
        if !returning && t >= arrival {
            return frame(stop, facing, .confer((t - arrival) / Self.exchange))
        }
        let u = (t - Self.riseTime) / walkTime
        // Short acceleration ramps, constant speed through the aisle.
        let ramp = min(0.18, 0.2 / walkTime)
        let f = u < ramp ? u*u/(2*ramp) : u > 1-ramp ? 1-ramp-pow(max(0,1-u),2)/(2*ramp) : u-ramp/2
        let d = distance * Float(f / (1 - ramp))
        let radius = min(0.16 * scale, d, distance - d)
        let a = sample(d - radius), b = sample(d + radius)
        let point = (a + 2 * sample(d) + b) / 4
        let delta = sample(d + 0.22 * scale) - sample(d - 0.22 * scale)
        let direction = atan2(delta.x, delta.z) + (returning ? .pi : 0)
        let heading = angle(direction, facing, ease((t - arrival + Self.turnTime) / Self.turnTime))
        let stride = Double(distance / (0.82 * scale)).rounded()
        let phase = Double(returning ? distance - d : d) / Double(distance) * max(1, stride)
        var step = frame(point, heading, .walk(phase))
        step.strideWeight = ease(min(u, 1 - u) / ramp)
        return step
    }
}

/// A single aisle has one visitor at a time. Refreshes can change tools and
/// timestamps without resetting a walk or starving later teammates.
struct StationVisits {
    private var choices: [StationVisit] = []
    private var current: StationVisit?
    private var next = 0
    private var start: Double = 0
    private var room: String?
    private var page = 0
    private var recalling = false

    mutating func update(_ layout: StationLayout, seconds: Double, reduced: Bool) {
        let seats = layout.seats
        let routes = reduced ? [] : StationVisit.pairs(in: seats.map(\.agent)).compactMap { pair -> StationVisit? in
            guard let a = seats.first(where: { $0.id == pair.visitor }),
                  let b = seats.first(where: { $0.id == pair.colleague }) else { return nil }
            return StationVisit(from: a, to: b, count: seats.count)
        }
        let changedRoom = room != layout.project?.path || page != layout.page
        room = layout.project?.path
        page = layout.page
        choices = routes
        if let visit = current, !changedRoom, !reduced {
            if let i = routes.firstIndex(of: visit), !recalling {
                next = i + 1
                return
            }
            // A live tool can finish mid-visit. Drop the gesture immediately
            // and retrace the path if the same chair and aisle still exist.
            if let home = seats.first(where: { $0.id == visit.visitor }),
               home.seated, home.chair == visit.home, home.scale == visit.scale,
               seconds > start, seconds < start + visit.duration {
                if !recalling {
                    let t = seconds - start
                    recalling = true
                    start = seconds - max(t, visit.duration - min(t, visit.arrival))
                }
                return
            }
        }
        current = nil
        recalling = false
        next = 0
        if !routes.isEmpty { begin(at: seconds + 0.65) }
    }

    private mutating func begin(at seconds: Double) {
        let i = next % choices.count
        current = choices[i]
        next = i + 1
        start = seconds
        recalling = false
    }

    mutating func frame(at seconds: Double) -> StationVisit.Frame? {
        guard let visit = current else { return nil }
        if seconds >= start + visit.duration {
            let time = start + visit.duration
            current = nil
            guard !choices.isEmpty else { return nil }
            begin(at: max(seconds, time + (choices.count > 1 ? 4.5 : 10)))
        }
        return current?.frame(at: seconds - start)
    }
}
