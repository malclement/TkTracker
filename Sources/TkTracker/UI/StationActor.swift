import Foundation
import RealityKit
import simd

/// An articulated person, in metres. Only the scene owns the placement of
/// root. Poses are absolute, so a stopped clock or a skipped frame is safe.
@MainActor
final class StationActor {
    private typealias V = SIMD3<Float>
    private static let down = V(0, -1, 0)
    private static let x = V(1, 0, 0)
    private static let y = V(0, 1, 0)
    private static let z = V(0, 0, 1)

    // Same order as CAST in Scripts/StationArt/people.py and the portraits.
    private static let cast = ["Mina", "Alba", "Finn", "Leon", "Rose", "Eli",
                               "Cleo", "June", "Hugo", "Lara", "Kia"]
    private nonisolated static let sessions = ["studio", "design", "tests", "notes", "website",
                                               "api", "auth", "schema", "review", "docs", "new"]

    private nonisolated static func seed(_ id: String) -> UInt64 {
        id.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    nonisolated static func lookIndex(for id: String) -> Int {
        let fields = id.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
        if fields.count == 3, fields[1] == "demo",
           let index = sessions.firstIndex(of: String(fields[2])) { return index }
        return Int(seed(id) % UInt64(sessions.count))
    }

    private struct Limbs {
        let sign: Float
        let upper, sleeve, palm, fingers, thigh, shin, shoe: Entity
    }

    let root = Entity()
    private let torso, neck, head, eyes: Entity
    private let limbs: [Limbs]
    private let state: WorkshopState
    private let tool: WorkshopToolKind?
    private let offset: Float
    private var resting = false

    private(set) var joints: [(String, Entity)] = []

    init(kit: Entity?, agent: WorkshopAgent) {
        var channels = [(String, Entity)]()
        state = agent.state
        tool = state == .usingTool ? agent.tool : nil
        let hash = Self.seed(agent.id)
        offset = Float(hash % 6_283) / 1_000
        let name = Self.cast[Self.lookIndex(for: agent.id)]
        let trousers = agent.profileID == "demo" ? name : Self.cast[Int((hash >> 12) % UInt64(Self.cast.count))]
        let body = root
        // A mesh's local origin is the joint. The parent in the USD only
        // positions it on the contact sheet. Clones reuse the GPU resources.
        func part(_ piece: String, from look: String, on parent: Entity) -> Entity {
            let resource = "\(look)_\(piece)_mesh"
            let mesh = kit?.findEntity(named: resource)?.clone(recursive: false) ?? Entity()
            mesh.name = piece
            channels.append((look + "_" + piece, mesh))
            parent.addChild(mesh)
            return mesh
        }
        torso = part("Torso", from: name, on: body)
        neck = part("Neck", from: name, on: body)
        head = part("Head", from: name, on: body)
        eyes = part("Eyes", from: name, on: head)
        eyes.position = [0, 0.235, 0]
        limbs = [("L", Float(-1)), ("R", Float(1))].map { side, sign in
            let palm = part("Palm" + side, from: name, on: body)
            let fingers = part("Fingers" + side, from: name, on: palm)
            fingers.position = [0, -0.096, 0]
            return Limbs(sign: sign,
                         upper: part("Upper" + side, from: name, on: body),
                         sleeve: part("Sleeve" + side, from: name, on: body),
                         palm: palm, fingers: fingers,
                         thigh: part("Thigh" + side, from: trousers, on: body),
                         shin: part("Shin" + side, from: trousers, on: body),
                         shoe: part("Shoe" + side, from: trousers, on: body))
        }
        joints = channels
        animate(seconds: 0, reducedMotion: true)
    }

    func animate(seconds: Double, reducedMotion: Bool) {
        let still = reducedMotion || state == .unavailable
        if still && resting { return }
        resting = still
        let time = still ? 0 : Float(seconds.truncatingRemainder(dividingBy: 3_600)) + offset
        pose(time: time, motion: still ? 0 : 1, stride: nil)
    }

    /// Face a colleague without taking over the route or root transform.
    /// The visitor speaks first. The seated person looks up, then nods.
    func confer(seconds: Double, progress: Double, visitor: Bool, bearing: Float) {
        animate(seconds: seconds, reducedMotion: false)
        guard progress > 0, progress < 1, bearing.isFinite,
              visitor ? state == .idle : state.isWorking || state == .waitingForAgents else { return }
        let p = Float(progress)
        let look = Self.ease((p - (visitor ? 0 : 0.08)) / 0.19) * Self.ease((1 - p) / 0.2)
        let nodAt: Float = visitor ? 0.22 : 0.49
        let nod = Self.ease((p - nodAt) / 0.08) * Self.ease((nodAt + 0.19 - p) / 0.11)
        let yaw = min(1.38, max(-1.38, bearing))
        let turn = simd_quatf(angle: yaw * (visitor ? 0.33 : 0.22), axis: Self.y)
        let pitch: Float = visitor ? 0.055 + 0.11 * nod : -0.085 + 0.21 * nod
        let gaze = simd_quatf(angle: yaw, axis: Self.y) * simd_quatf(angle: pitch, axis: Self.x)
        torso.orientation = simd_slerp(torso.orientation, turn, look)
        head.orientation = simd_slerp(head.orientation, gaze, look)
        alignNeck(reach: visitor ? 0.044 : 0.085)

        for side in limbs {
            let s = side.sign
            if visitor {
                // A single open-palm explanation at chest height, below
                // the raised-hand signal for a request. Keep the elbow bent.
                let offer = s < 0 ? Self.ease((p - 0.09) / 0.2) * Self.ease((0.79 - p) / 0.21) : 0
                let accent = offer * Self.ease((p - 0.32) / 0.09) * Self.ease((0.54 - p) / 0.13)
                let shoulder = torso.position + torso.orientation.act(V(s * 0.262, 0.332, 0))
                let upper = simd_quatf(angle: -0.67 * offer, axis: Self.x)
                let outward = simd_quatf(angle: 0.64 * offer, axis: Self.y)
                let lower = outward * simd_quatf(angle: -1.86 * offer - 0.19 * accent, axis: Self.x)
                let elbow = shoulder + torso.orientation.act(upper.act(V(s * 0.043, -0.19, 0)))
                let wrist = elbow + torso.orientation.act(lower.act(V(s * 0.021, -0.231, 0.074)))
                let palm = outward * simd_quatf(angle: -1.83 - 0.21 * accent, axis: Self.x)
                arm(side, shoulder, elbow, wrist, palm: torso.orientation * simd_slerp(side.palm.orientation, palm, offer),
                    curl: 0.25 - offer * 0.16)
            } else {
                // Pull clear of the keys before the chair turns, then rest
                // both hands on the thighs. Reverse the arc on the way back.
                let shoulder = torso.position + torso.orientation.act(V(s * 0.236, 0.36, 0.074))
                let phase = min(p, 1 - p)
                let withdraw = Self.ease(phase / 0.125)
                let lower = Self.ease((phase - 0.10) / 0.12)
                let lift: Float = side.palm.position.y < 0.8 ? 0 : 0.155 * (1 - lower)
                lap(side, shoulder: shoulder, amount: withdraw, lift: lift)
            }
        }
    }

    /// Withdraw hands before shifting weight from the chair to the feet.
    /// The caller moves the root clear of the seat and can reverse this pose.
    func rise(seconds: Double, progress: Double) {
        animate(seconds: seconds, reducedMotion: false)
        guard progress > 0, state.isWorking || state == .waitingForAgents else { return }
        let p = min(1, Float(progress))
        let withdraw = Self.ease(p / 0.46)
        let stand = Self.ease((p - 0.22) / 0.78)
        let lower = Self.ease((p - 0.35) / 0.65)
        let lean = 0.24 * withdraw * (1 - stand)
        torso.position = [0, 0.63 + 0.06 * stand, 0]
        torso.orientation = simd_slerp(torso.orientation, simd_quatf(angle: lean, axis: Self.x), withdraw)
        head.orientation = simd_slerp(head.orientation, simd_quatf(angle: 0.11, axis: Self.y), stand)
        alignNeck(reach: 0.085 - 0.041 * stand)
        for side in limbs {
            let s = side.sign
            let shoulder = torso.position + torso.orientation.act(V(s * (0.236 + 0.026 * stand),
                                                                    0.36 - 0.028 * stand, 0.074 * (1 - stand)))
            relaxArm(side, shoulder: shoulder, withdraw: withdraw, lower: lower)
            let x = s * (0.133 + 0.001 * stand)
            let hip = V(x, 0.62 + 0.072 * stand, -0.064 * (1 - stand))
            let knee = V(x, 0.614 - 0.196 * stand, 0.347 * (1 - stand))
            let ankle = V(x, 0.15, 0.371 - 0.339 * stand)
            bone(side.thigh, from: hip, to: knee, length: 0.274, depth: 0.72 + 0.28 * stand)
            bone(side.shin, from: knee, to: ankle, length: 0.268, depth: 0.8 + 0.2 * stand)
            side.shoe.position = ankle
        }
    }

    private func alignNeck(reach: Float) {
        head.position = torso.position + torso.orientation.act(V(0, 0.46, reach))
        neck.position = head.position - V(0, 0.025, 0.02)
    }

    private func relaxArm(_ side: Limbs, shoulder: V, withdraw: Float, lower: Float) {
        let s = side.sign
        let elbow = V(s * 0.326, 0.792, 0.032)
        let wrist = V(s * 0.338, 0.9, 0.215)
        let hand = simd_quatf(angle: -.pi/2, axis: Self.x)
        let rest = simd_quatf(angle: -s * 0.89, axis: Self.y)
        func blend(_ initial: V, _ middle: V, _ final: V) -> V {
            let start = initial + (middle - initial) * withdraw
            return start + (final - start) * lower
        }
        // The elbow swings behind the hip as the wrist descends.
        var bend = blend(side.sleeve.position, elbow, torso.position + V(s * 0.305, 0.142, 0))
        bend.z -= 0.09 * 4 * lower * (1 - lower)
        let reach = blend(side.palm.position, wrist, torso.position + V(s * 0.326, -0.089, 0.074))
        let lift = simd_slerp(side.palm.orientation, hand, withdraw)
        let curl = 2 * atan2(side.fingers.orientation.imag.x, side.fingers.orientation.real)
        arm(side, shoulder, bend, reach, palm: simd_slerp(lift, rest, lower),
            curl: curl * (1 - withdraw) + 0.25 * lower)
    }

    /// One cycle per two footfalls. The scene advances the actor between desks.
    func walk(phase: Double, weight: Float = 1) {
        resting = false
        let angle = Float(phase.truncatingRemainder(dividingBy: 1)) * 2 * .pi
        pose(time: angle, motion: weight, stride: angle)
    }

    /// A short movement with a hold between two eased changes. All cues
    /// derive from elapsed time so a skipped frame never changes the rhythm.
    private static func ease(_ t: Float) -> Float {
        let u = min(1, max(0, t))
        return u * u * (3 - 2 * u)
    }

    private func pose(time t: Float, motion m: Float, stride: Float?) {
        let seated = stride == nil && (state.isWorking || state == .waitingForAgents)
        let walking = stride != nil
        let step = stride.map { m * sin($0) } ?? 0
        let rise = walking ? m * 0.023 * (1 - abs(step)) : 0
        // Shift body weight toward the planted foot during each swing.
        let sway = stride.map { -m * 0.023 * cos($0) } ?? 0
        let hips = V(sway, (seated ? 0.63 : 0.69) + rise, 0)
        let phase = t.truncatingRemainder(dividingBy: 6)
        let glance = m * Self.ease((phase - 1.4) / 0.42) * Self.ease((3.1 - phase) / 0.55)
        var pitch: Float = 0, yaw: Float = 0, tilt: Float = 0
        var lean: Float = 0, turn: Float = 0
        if walking {
            yaw = -0.08 * step
            turn = step * 0.12
        } else {
            switch state {
            case .working:
                // A quiet pause, eyes lifting away from the screen and back.
                lean = 0.04 - 0.08 * glance
                yaw = -0.34 - 0.25 * glance
                pitch = 0.025 - 0.14 * glance
                tilt = 0.075
            case .usingTool where tool == .read || tool == .search:
                // Scan three lines, return quickly to the margin, then
                // settle back on the top line as the document scrolls.
                let scan = phase.truncatingRemainder(dividingBy: 3)
                let line = scan.truncatingRemainder(dividingBy: 1)
                let track = Self.ease(line / 0.78) * Self.ease((1 - line) / 0.22)
                let down = (Self.ease((scan - 0.8) * 5) + Self.ease((scan - 1.8) * 5)) * Self.ease((3 - scan) * 5)
                lean = (tool == .search ? 0.17 : 0.09) + glance * 0.035
                yaw = -0.25 + 0.32 * m * track
                pitch = 0.02 + 0.052 * m * down
                tilt = tool == .read ? -0.065 : 0
            case .usingTool where tool == .delegate:
                turn = -0.24 - 0.10 * glance
                yaw = -0.65 - 0.26 * glance
                pitch = -0.06 + 0.10 * glance
            case .usingTool where tool == .run:
                lean = -0.02 + glance * 0.035
                yaw = -0.12 + glance * 0.18
                pitch = -0.055 + glance * 0.12
            case .usingTool:
                lean = 0.06
                yaw = -0.18 + glance * 0.11
                pitch = 0.075 + glance * 0.12
            case .waitingForAgents:
                yaw = -0.31
                tilt = -0.075
            case .needsInput:
                yaw = 0.17
                tilt = -0.08 + 0.08 * m * Self.ease(phase * 4) * Self.ease((1.5 - phase) * 3)
            case .completed:
                yaw = -0.16
                pitch = -0.09
            case .interrupted:
                yaw = -0.21
                pitch = 0.16
            case .idle:
                yaw = 0.11
            case .unavailable:
                pitch = 0.22
                tilt = 0.06
            }
        }
        // Pivot at the hips. Shoulders and neck travel with the torso,
        // while the chair, planted feet and hand contact points stay fixed.
        torso.position = hips
        torso.orientation = simd_quatf(angle: turn, axis: Self.y) * simd_quatf(angle: lean, axis: Self.x)
        alignNeck(reach: seated ? 0.085 : 0.044)
        head.orientation = simd_quatf(angle: yaw, axis: Self.y)
            * simd_quatf(angle: pitch, axis: Self.x) * simd_quatf(angle: tilt, axis: Self.z)
        let blink = abs((t + 0.5).truncatingRemainder(dividingBy: 4.7) - 2.35)
        eyes.scale.y = walking || m == 0 ? 1 : min(1, max(0.08, blink * 11))

        for side in limbs {
            let s = side.sign
            if seated {
                bone(side.thigh, from: [s * 0.133, 0.62, -0.064], to: [s * 0.133, 0.614, 0.347],
                     length: 0.274, depth: 0.72)
                bone(side.shin, from: [s * 0.133, 0.614, 0.347], to: [s * 0.133, 0.15, 0.371],
                     length: 0.268, depth: 0.8)
                side.shoe.position = [s * 0.133, 0.15, 0.371]
            } else {
                let lift = stride.map { m * max(0, s * cos($0)) } ?? 0
                let hip = hips + V(s * 0.134, 0.002, 0)
                let knee = V(s * 0.134, 0.418 + lift * 0.049, s * step * 0.082 + lift * 0.11)
                let ankle = V(s * 0.134, 0.15 + lift * 0.081, 0.032 + s * step * 0.164)
                bone(side.thigh, from: hip, to: knee, length: 0.274)
                bone(side.shin, from: knee, to: ankle, length: 0.268)
                side.shoe.position = ankle
            }
            if seated {
                atDesk(side, time: t, motion: m, glance: glance)
            } else {
                standing(side, hips: hips, step: step, walking: walking, phase: phase, motion: m)
            }
        }
    }

    private func lap(_ side: Limbs, shoulder: V, amount: Float = 1, lift: Float = 0) {
        let s = side.sign
        let elbow = V(s * 0.29, 0.792, 0.033)
        let wrist = V(s * 0.19, 0.75 + lift, 0.19)
        let palm = simd_quatf(angle: -s * 0.85, axis: Self.y) * simd_quatf(angle: -.pi/2, axis: Self.x)
        let curl = 2 * atan2(side.fingers.orientation.imag.x, side.fingers.orientation.real)
        arm(side, shoulder, simd_mix(side.sleeve.position, elbow, V(repeating: amount)),
            simd_mix(side.palm.position, wrist, V(repeating: amount)),
            palm: simd_slerp(side.palm.orientation, palm, amount), curl: curl * (1 - amount))
    }

    private func atDesk(_ side: Limbs, time: Float, motion: Float, glance: Float) {
        let s = side.sign
        let shoulder = torso.position + torso.orientation.act(V(s * 0.236, 0.36, 0.074))
        let flat = simd_quatf(angle: -.pi/2, axis: Self.x)
        if state == .waitingForAgents || (tool == .run && s < 0) {
            lap(side, shoulder: shoulder)
        } else if (state == .working && s < 0) || (tool == .read && s > 0) {
            // Support the chin with the near hand during a pause, or the
            // opposite hand while reading. Follow the lean, not the eye scan.
            let wrist = head.position + V(s * 0.222, -0.085, 0.24)
            arm(side, shoulder, [s * 0.305, 0.84, 0.186], wrist,
                palm: simd_quatf(angle: .pi + s * 0.73, axis: Self.z), curl: 0.34)
        } else if tool == .delegate && s < 0 {
            // Offer an open palm to the side, well below a request for input.
            let reach = V(-0.43 - 0.06 * glance, 1.01 + 0.045 * glance, 0.24)
            let palm = simd_quatf(from: Self.down, to: simd_normalize(V(-0.56, 0.36, 0.76)))
            arm(side, shoulder, [-0.39, 0.859, 0.071], reach, palm: palm)
        } else if s > 0 && (tool == .run || tool == .search || tool == .delegate) {
            // Rest one hand over the mouse, beyond the right edge of the keys.
            let click = motion * pow(max(0, sin(time * 3.2)), 8)
            arm(side, shoulder, [0.283, 0.834, 0.19], [0.38, 0.889, 0.424],
                palm: flat, curl: 0.093 + click * 0.056)
        } else {
            // Alternate keystrokes in short bursts. Looking up, reading
            // or pausing leaves the hand resting over the home row.
            let beat = 0.5 + 0.5 * s * sin(time * 17)
            let typing = tool == .edit || tool == .search
            let tap = typing ? motion * beat * min(1, max(0, 1.3 + sin(time * 2.6) * 1.5)) : 0
            // Shift by a key width between groups of taps, with a different
            // rhythm for each hand. Do not slide the palm on every stroke.
            let beatTime = (time + (s > 0 ? 0.45 : 0)).truncatingRemainder(dividingBy: 2.4)
            let reach = Self.ease((beatTime - 0.3) / 0.18) - 2 * Self.ease((beatTime - 1.1) / 0.25)
                + Self.ease((beatTime - 1.95) / 0.21)
            let shift = typing ? 0.035 * motion * reach : 0
            let wrist = V(s * (0.144 + shift), 0.879 + 0.009 * tap, 0.414)
            arm(side, shoulder, [s * 0.239, 0.829, 0.19], wrist, palm: flat, curl: 0.062 - tap * 0.11)
        }
    }

    private func standing(_ side: Limbs, hips: V, step: Float, walking: Bool, phase: Float, motion: Float) {
        let s = side.sign
        let shoulder = hips + V(s * 0.262, 0.332, -s * 0.032 * step)
        if !walking && state == .needsInput && s > 0 {
            // Two short sweeps, then a long, steady raised hand.
            let sweep = min(1, phase / 1.4)
            let wave = motion * sin(sweep * 4 * .pi) * Self.ease(sweep * 7) * Self.ease((1 - sweep) * 7)
            arm(side, shoulder, [0.445, 1.152, 0.039], [0.49 + wave * 0.061, 1.439 - 0.013 * abs(wave), 0.075],
                palm: simd_quatf(angle: .pi - 0.13 - wave * 0.22, axis: Self.z))
        } else if !walking && state == .interrupted {
            let layer = s * 0.076
            arm(side, shoulder, [s * 0.262, 0.861 + layer, 0.179], [s * 0.012, 0.877 + layer, 0.263],
                palm: simd_quatf(angle: -s * 1.58, axis: Self.z))
        } else if !walking && state == .completed {
            arm(side, shoulder, [s * 0.403, 0.844, -0.023], [s * 0.274, 0.748, 0.153],
                palm: simd_quatf(angle: -s * 1.31, axis: Self.z))
        } else if !walking && state == .unavailable {
            arm(side, shoulder, [s * 0.312, 0.843, -0.084], [s * 0.146, 0.686, -0.229],
                palm: simd_quatf(angle: -s * 0.79, axis: Self.z))
        } else {
            let swing = -s * step
            arm(side, shoulder, hips + V(s * 0.305, 0.142, swing * 0.083),
                hips + V(s * 0.326, -0.089 + abs(step) * 0.041, 0.074 + swing * 0.18),
                palm: simd_quatf(angle: -s * 0.89, axis: Self.y)
                    * simd_quatf(angle: -swing * 0.43, axis: Self.x), curl: 0.25)
        }
    }

    private func arm(_ side: Limbs, _ shoulder: V, _ elbow: V, _ wrist: V, palm: simd_quatf, curl: Float = 0) {
        bone(side.upper, from: shoulder, to: elbow, length: 0.206)
        bone(side.sleeve, from: elbow, to: wrist, length: 0.25)
        side.palm.position = wrist
        side.palm.orientation = palm
        side.fingers.orientation = simd_quatf(angle: curl, axis: Self.x)
    }

    private func bone(_ part: Entity, from start: V, to end: V, length: Float, depth: Float = 1) {
        let axis = end - start
        part.transform = Transform(scale: [1, simd_length(axis) / length, depth],
                                   rotation: simd_quatf(from: Self.down, to: simd_normalize(axis)),
                                   translation: start)
    }
}
