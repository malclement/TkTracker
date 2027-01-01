import Foundation
import RealityKit
import Testing
@testable import TkTracker

@Suite("Station 3D characters")
@MainActor
struct StationActorTests {
    private func loadKit() async throws -> Entity {
        let url = try #require(StationAsset.people.url)
        return try await Entity(contentsOf: url)
    }

    private func agent(_ session: String, _ state: WorkshopState, _ tool: WorkshopToolKind? = nil) -> WorkshopAgent {
        WorkshopAgent(id: WorkshopAgent.key(profile: "demo", source: .codex, session: session),
                      sessionID: session, profileID: "demo", source: .codex, projectPath: "/Demo",
                      title: "Test", state: state, activity: state.label, tool: tool, openedAt: Date())
    }

    private func joint(_ actor: StationActor, _ name: String) throws -> Entity {
        try #require(actor.root.findEntity(named: name))
    }

    @Test func eachPortraitHasACompleteArticulatedCharacter() async throws {
        let kit = try await loadKit()
        let sessions = ["studio", "design", "tests", "notes", "website", "api",
                        "auth", "schema", "review", "docs", "new"]
        for (index, session) in sessions.enumerated() {
            let item = agent(session, .idle)
            #expect(StationActor.lookIndex(for: item.id) == index)
            let actor = StationActor(kit: kit, agent: item)
            let parts = ["Head", "Eyes", "Neck", "Torso"] +
                ["L", "R"].flatMap { side in
                    ["Upper", "Sleeve", "Palm", "Fingers", "Thigh", "Shin", "Shoe"].map { $0 + side }
                }
            for part in parts {
                let mesh = try joint(actor, part)
                #expect(mesh.components[ModelComponent.self] != nil)
            }
            let bounds = actor.root.visualBounds(relativeTo: actor.root)
            #expect(abs(bounds.min.y) < 0.002)
            #expect((1.70...2.1).contains(bounds.max.y))
        }
    }

    @Test func fingersReachTheKeycapsAndAlternateWithoutMovingTheDeskAnchor() async throws {
        let kit = try await loadKit()
        let actor = StationActor(kit: kit, agent: agent("studio", .usingTool, .edit))
        let left = try joint(actor, "FingersL")
        let right = try joint(actor, "FingersR")
        actor.root.position = [9, 0, -4]
        var leftHigher = false, rightHigher = false
        for frame in 0..<24 {
            actor.animate(seconds: Double(frame) / 12, reducedMotion: false)
            let a = left.visualBounds(relativeTo: actor.root)
            let b = right.visualBounds(relativeTo: actor.root)
            #expect((0.843...0.864).contains(a.min.y))
            #expect((0.843...0.864).contains(b.min.y))
            #expect((0.46...0.65).contains(a.center.z))
            #expect((0.46...0.65).contains(b.center.z))
            #expect(a.center.x < -0.05 && b.center.x > 0.05)
            leftHigher = leftHigher || a.min.y > b.min.y + 0.004
            rightHigher = rightHigher || b.min.y > a.min.y + 0.004
            #expect(actor.root.position == [9, 0, -4])
        }
        #expect(leftHigher && rightHigher)
    }

    @Test func gesturesReadAtRestAndReducedMotionFreezesEveryJoint() async throws {
        let kit = try await loadKit()
        for state in WorkshopState.allCases {
            let actor = StationActor(kit: kit, agent: agent("design", state, state == .usingTool ? .read : nil))
            let head = try joint(actor, "Head")
            let hand = try joint(actor, "PalmR")
            let seated = state.isWorking || state == .waitingForAgents
            #expect((head.position.y < 1.12) == seated)
            #expect((hand.position.y > head.position.y) == (state == .needsInput))
            if state == .usingTool { #expect(hand.position.y > 0.98) }
            if state == .waitingForAgents { #expect(hand.position.y < 0.80) }

            let joints = Array(actor.root.children) + [try joint(actor, "Eyes"),
                                                      try joint(actor, "FingersL"), try joint(actor, "FingersR")]
            let initial = joints.map(\.transform)
            actor.animate(seconds: 1.23, reducedMotion: false)
            if state == .unavailable { #expect(joints.map(\.transform) == initial) }
            actor.animate(seconds: 100_000, reducedMotion: true)
            #expect(joints.map(\.transform) == initial)
        }
    }

    @Test func aLiveSessionKeepsItsFaceAndOutfitAcrossWorkAndAttention() async throws {
        let kit = try await loadKit()
        var item = agent("live-session", .usingTool, .run)
        item.profileID = "local"
        item.id = WorkshopAgent.key(profile: item.profileID, source: item.source, session: item.sessionID)
        let working = StationActor(kit: kit, agent: item)
        let mouseHand = try joint(working, "PalmR")
        #expect(abs(mouseHand.position.x - 0.38) < 0.001)
        item.state = .needsInput
        item.tool = nil
        item.title = "Renamed"
        let standing = StationActor(kit: kit, agent: item)
        for part in ["Head", "Torso", "ThighL", "PalmR"] {
            let before = try joint(working, part)
            let after = try joint(standing, part)
            #expect(before !== after)
            let original = try #require(before.components[ModelComponent.self])
            let clone = try #require(after.components[ModelComponent.self])
            #expect(original.mesh === clone.mesh)
        }
    }

    @Test func walkingPlantsAlternatingFeetAndPreservesWorldPlacement() async throws {
        let kit = try await loadKit()
        let actor = StationActor(kit: kit, agent: agent("design", .idle))
        actor.root.position = [-2, 0, 0.5]
        actor.root.orientation = simd_quatf(angle: 0.8, axis: [0, 1, 0])
        let world = actor.root.transform
        let left = try joint(actor, "ShoeL")
        let right = try joint(actor, "ShoeR")
        let neutral = left.transform
        let hips = try joint(actor, "Torso")
        actor.walk(phase: 0)
        let start = right.transform
        #expect(right.position.y > left.position.y)
        #expect(hips.position.x < 0)
        actor.walk(phase: 0.5)
        #expect(left.position.y > right.position.y)
        #expect(hips.position.x > 0)
        actor.walk(phase: 1)
        #expect(right.transform == start)
        #expect(actor.root.transform == world)
        actor.animate(seconds: 0, reducedMotion: true)
        #expect(left.transform == neutral)
    }

    @Test func eachDeskGestureIsDistinctEvenWithoutMotion() async throws {
        let kit = try await loadKit()
        let thinking = StationActor(kit: kit, agent: agent("studio", .working))
        let reading = StationActor(kit: kit, agent: agent("studio", .usingTool, .read))
        let search = StationActor(kit: kit, agent: agent("studio", .usingTool, .search))
        let running = StationActor(kit: kit, agent: agent("studio", .usingTool, .run))
        let delegate = StationActor(kit: kit, agent: agent("studio", .usingTool, .delegate))
        // From the open side of the room the near arm is the left arm.
        #expect(try joint(thinking, "PalmL").position.y > 0.96)
        #expect(try joint(reading, "PalmR").position.y > 0.98)
        #expect(try joint(search, "Head").position.z > joint(running, "Head").position.z + 0.05)
        #expect(try joint(running, "PalmL").position.y < 0.84)
        #expect(try joint(delegate, "PalmL").position.x < -0.38)
        for actor in [running, search] {
            let mouse = try joint(actor, "PalmR")
            let fingers = try joint(actor, "FingersR")
            for frame in 0..<45 {
                actor.animate(seconds: Double(frame) / 15, reducedMotion: false)
                #expect(abs(mouse.position.x - 0.38) < 0.001)
                let box = fingers.visualBounds(relativeTo: actor.root)
                #expect((0.844...0.86).contains(box.min.y))
                #expect((0.48...0.60).contains(box.center.z))
            }
        }
    }

    @Test func aReaderScansLinesWhileAnEditorReachesAcrossKeys() async throws {
        let kit = try await loadKit()
        let reader = StationActor(kit: kit, agent: agent("schema", .usingTool, .read))
        let editor = StationActor(kit: kit, agent: agent("schema", .usingTool, .edit))
        let head = try joint(reader, "Head")
        let hand = try joint(editor, "FingersL")
        let hips = try joint(reader, "Torso")
        let seated = hips.position
        var left: Float = 1, right: Float = -1
        var top: Float = -1, bottom: Float = 1
        var keys: [Float] = []
        for frame in 0..<90 {
            let time = Double(frame) / 15
            reader.animate(seconds: time, reducedMotion: false)
            editor.animate(seconds: time, reducedMotion: false)
            let gaze = head.orientation.act([0, 0, 1])
            left = min(left, gaze.x)
            right = max(right, gaze.x)
            top = max(top, gaze.y)
            bottom = min(bottom, gaze.y)
            #expect(hips.position == seated)
            let fingers = hand.visualBounds(relativeTo: editor.root)
            #expect(fingers.min.x >= -0.271 && fingers.max.x < 0)
            #expect((0.843...0.864).contains(fingers.min.y))
            keys.append(fingers.center.x)
        }
        #expect(right - left > 0.22)
        #expect(top - bottom > 0.08)
        let first = try #require(keys.min())
        let last = try #require(keys.max())
        #expect(last - first > 0.045)
    }

    @Test func attentionUsesAShortWaveThenHoldsTheHandUp() async throws {
        let kit = try await loadKit()
        let actor = StationActor(kit: kit, agent: agent("design", .needsInput))
        let wrist = try joint(actor, "PalmR")
        let feet = try joint(actor, "ShoeL")
        let torso = try joint(actor, "Torso")
        let planted = feet.transform
        let steady = torso.position
        var holds = 0, maxX: Float = 0, minX: Float = 1
        let resting = wrist.position
        for frame in 0..<90 {
            actor.animate(seconds: Double(frame) / 15, reducedMotion: false)
            if wrist.position == resting { holds += 1 }
            maxX = max(maxX, wrist.position.x)
            minX = min(minX, wrist.position.x)
            #expect(wrist.position.y > 1.36)
            #expect(feet.transform == planted)
            #expect(torso.position == steady)
        }
        #expect(holds >= 60)
        #expect(maxX - minX > 0.09)
    }

    @Test func colleaguesExchangeAGestureAndReturnToTheirOwnWork() async throws {
        let kit = try await loadKit()
        let visitor = StationActor(kit: kit, agent: agent("design", .idle))
        let worker = StationActor(kit: kit, agent: agent("studio", .usingTool, .edit))
        let hand = try joint(visitor, "PalmL")
        let keys = try joint(worker, "FingersL")
        let visitorHead = try joint(visitor, "Head")
        let workerHead = try joint(worker, "Head")
        let forward = SIMD3<Float>(0, 0, 1)
        let atRest = hand.position
        let now = 15.0
        worker.animate(seconds: now, reducedMotion: false)
        let normal = workerHead.transform
        worker.confer(seconds: now, progress: 0, visitor: false, bearing: -2.1)
        #expect(workerHead.transform == normal)
        visitor.confer(seconds: now, progress: 0.4, visitor: true, bearing: 0.7)
        worker.confer(seconds: now, progress: 0.4, visitor: false, bearing: -2.1)
        #expect(hand.position.y > atRest.y + 0.26)
        #expect(hand.position.y < visitorHead.position.y)
        #expect(visitorHead.orientation.act(forward).x > 0.55)
        let gaze = workerHead.orientation.act(forward)
        #expect(gaze.x < -0.85 && gaze.z > 0)
        #expect(keys.visualBounds(relativeTo: worker.root).max.y < 0.8)
        worker.confer(seconds: now, progress: 0.57, visitor: false, bearing: -2.1)
        #expect(workerHead.orientation.act(forward).y < gaze.y - 0.15)
        worker.animate(seconds: now, reducedMotion: false)
        #expect(workerHead.transform == normal)
        #expect((0.843...0.864).contains(keys.visualBounds(relativeTo: worker.root).min.y))
        visitor.confer(seconds: now, progress: 1, visitor: true, bearing: 0.7)
        #expect(hand.position == atRest)
    }

    @Test func seatedColleagueRestsBothHandsWhileTurnedThenResumesTheTool() async throws {
        let kit = try await loadKit()
        let modes = WorkshopToolKind.allCases.map { agent("studio", .usingTool, $0) }
            + [agent("studio", .working), agent("studio", .waitingForAgents)]
        for mode in modes {
            let actor = StationActor(kit: kit, agent: mode)
            let hands = try ["PalmL", "PalmR"].map { try joint(actor, $0) }
            let now = 4.2
            actor.animate(seconds: now, reducedMotion: false)
            let working = hands.map(\.transform)
            for p in [0.25, 0.5, 0.75] {
                actor.confer(seconds: now + p, progress: p, visitor: false, bearing: -1.28)
                for hand in hands {
                    let bounds = hand.visualBounds(relativeTo: actor.root)
                    #expect((0.70...0.72).contains(bounds.min.y))
                    #expect(bounds.max.y < 0.8)
                    #expect(bounds.max.z < 0.389)
                }
            }
            actor.confer(seconds: now, progress: 0.999, visitor: false, bearing: -2.3)
            for (hand, pose) in zip(hands, working) {
                #expect(simd_distance(hand.position, pose.translation) < 0.001)
            }
            actor.confer(seconds: now, progress: 1, visitor: false, bearing: -2.3)
            #expect(hands.map(\.transform) == working)
        }
    }

    @Test func risingClearsTheDeskAndKeepsArmJointsConnected() async throws {
        let kit = try await loadKit()
        let idle = StationActor(kit: kit, agent: agent("studio", .idle))
        for tool in WorkshopToolKind.allCases {
            let actor = StationActor(kit: kit, agent: agent("studio", .usingTool, tool))
            actor.root.position = [9, 0, -2]
            actor.root.orientation = simd_quatf(angle: 0.9, axis: [0, 1, 0])
            let placement = actor.root.transform
            let foot = try joint(actor, "ShoeL")
            let wrist = try joint(actor, "PalmL")
            let elbow = try joint(actor, "SleeveL")
            let shoulder = try joint(actor, "UpperL")
            let hips = try joint(actor, "Torso")
            let now = 2.4
            actor.animate(seconds: now, reducedMotion: false)
            let start = wrist.transform
            for frame in 0...30 {
                let fraction = Double(frame) / 30
                actor.rise(seconds: now, progress: fraction)
                if frame == 0 { #expect(wrist.transform == start) }
                if frame >= 15 { #expect(wrist.position.z < 0.3) }
                #expect(actor.root.transform == placement)
                #expect(abs(foot.visualBounds(relativeTo: actor.root).min.y) < 0.002)
                let end = shoulder.convert(position: [0, -0.206, 0], to: actor.root)
                let cuff = elbow.convert(position: [0, -0.25, 0], to: actor.root)
                #expect(simd_distance(end, elbow.position) < 0.001)
                #expect(simd_distance(cuff, wrist.position) < 0.001)
            }
            #expect(hips.position.y > 0.68)
            let idleHand = try joint(idle, "PalmL")
            #expect(simd_distance(wrist.position, idleHand.position) < 0.001)
            actor.rise(seconds: now, progress: 0)
            #expect(wrist.transform == start)
        }
    }
}
