// Build with reference.py. This program only reads the sample roster.
// No live usage store, app windows, or Metal renderer are started.
import Foundation
import RealityKit
@testable import TkTracker

@main @MainActor
enum Reference {
    struct Instance: Encodable {
        let asset: String
        let group: String?
        let transform: [SIMD4<Float>]
        let powered: Bool

        init(_ asset: StationAsset, group: String? = nil, matrix: simd_float4x4, powered: Bool = false) {
            self.asset = asset.rawValue
            self.group = group
            let rows = matrix.transpose.columns
            self.transform = [rows.0, rows.1, rows.2, rows.3]
            self.powered = powered
        }
    }

    struct Fixture: Encodable {
        let centre, energy: SIMD4<Float>
    }

    struct Frame: Encodable {
        let sun, radiance, sky, floor, exterior: SIMD3<Float>
        let practical, softness: Float
        let fixtures: [Fixture]
        let aim, forward: SIMD3<Float>
        let width, height: Int
        let span: Float
        let meshes: [Instance]
    }

    static func main() throws {
        let roster = WorkshopDemo.agents(step: 0, now: Date(timeIntervalSince1970: 1_800_000_000))
        let solo = Array(roster.filter(\.isOnLiveFloor).prefix(1))
        let projects = StationDeskIndex(roster).projects
        var frames = [String: Frame]()
        // Preserve the original three project rosters. Every other room uses
        // the same solo desk, pose and lens so the lighting can be compared.
        let live = StationLayout(projects: StationDeskIndex(solo).projects, path: nil, page: 0)
        for room in StationAsset.rooms {
            if let project = projects.first(where: { StationLayout.theme(for: $0) == room }) {
                let layout = StationLayout(projects: projects, path: project.path, page: 0)
                frames[room.rawValue] = capture(layout, angle: 0)
            } else {
                var layout = live
                layout.theme = room
                frames[room.rawValue] = capture(layout, angle: -1)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(frames).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }

    private static func capture(_ layout: StationLayout, angle: Int) -> Frame {
        let size = CGSize(width: 860, height: 620)
        let camera = StationCamera(layout: layout, size: size, angle: angle)
        var instances = [Instance(layout.theme, matrix: matrix_identity_float4x4)]
        for seat in layout.seats {
            let scale = SIMD3<Float>(repeating: seat.scale)
            if seat.seated || seat.solo {
                let desk = Transform(scale: scale, rotation: simd_quatf(angle: seat.yaw, axis: [0, 1, 0]),
                                     translation: seat.chair)
                instances.append(Instance(.workstation, matrix: desk.matrix, powered: seat.agent.state.isWorking))
            }
            // StationActor computes the pose even without USDZ meshes. Collect
            // joint matrices and reattach the exact same named Metal parts.
            let actor = StationActor(kit: Entity(), agent: seat.agent)
            actor.root.transform = Transform(scale: scale, rotation: simd_quatf(angle: seat.orientation, axis: [0, 1, 0]),
                                             translation: seat.position)
            func visit(_ parent: Entity) {
                for part in parent.children {
                    instances.append(Instance(.people, group: seat.agent.stationName + "_" + part.name,
                                              matrix: part.transformMatrix(relativeTo: nil)))
                    visit(part)
                }
            }
            visit(actor.root)
        }
        let lighting = StationLighting(theme: layout.theme, mood: StationMood(rawValue: CommandLine.arguments[2])!)
        return Frame(sun: lighting.sun, radiance: lighting.radiance, sky: lighting.sky, floor: lighting.floor,
                     exterior: lighting.exterior, practical: lighting.practical, softness: lighting.softness,
                     fixtures: lighting.fixtures(layout.theme).map { Fixture(centre: $0.centre, energy: $0.energy) },
                     aim: camera.target, forward: camera.forward, width: Int(size.width), height: Int(size.height),
                     span: camera.halfWidth * 2, meshes: instances)
    }
}
