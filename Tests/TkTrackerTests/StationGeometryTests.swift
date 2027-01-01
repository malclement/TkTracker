import Foundation
import Metal
import RealityKit
import Testing
@testable import TkTracker

@Suite("Station Metal geometry")
struct StationGeometryTests {
    @Test func rejectsDamagedStreamsAndAmbiguousJoints() throws {
        let header = Data("TKQ1".utf8) + Data([1, 0, 0, 0])
        let name = Data("Head".utf8) + Data(repeating: 0, count: 28)
        let group = name + Data([1, 0, 0, 0]) + Data(repeating: 0, count: 72)
        let valid = header + group
        func decode(_ source: Data) throws -> StationGeometry.Part? {
            var bytes = Data(), parts = [String: StationGeometry.Part]()
            try StationGeometry.decode(source, into: &bytes, parts: &parts, asset: .people)
            return parts["Head"]
        }
        let part = try decode(valid)
        #expect(part == .init(start: 0, count: 1))
        let duplicate = Data("TKQ1".utf8) + Data([2, 0, 0, 0]) + group + group
        for broken in [Data(), Data(valid.dropFirst()), header, Data(valid.prefix(43)),
                       Data(valid.dropLast()), valid + Data([0]), duplicate,
                       header + name + Data(repeating: 255, count: 4)] {
            #expect(throws: StationGeometry.Failure.self) { _ = try decode(broken) }
        }
    }

    @Test @MainActor func roomsAndJointsUseTheFallbacksMetresAndPivots() async throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let kit = try await StationKit.shared.value
        let geometry = try StationGeometry(device: device)
        #expect(StationGeometry.stride == 72)
        var cursor = 0
        for (name, part) in geometry.parts.sorted(by: { $0.value.start < $1.value.start }) {
            try #require(part.start == cursor)
            cursor += part.count
            try #require(cursor * 72 <= geometry.faces.length)
            let expected: BoundingBox
            if let room = StationAsset(rawValue: name) {
                expected = kit[room].visualBounds(relativeTo: nil)
            } else {
                // Character data is joint-local. Workstation pivots were
                // applied to the positions when exporting the mesh.
                let joint = name.contains("_")
                let model = kit[joint ? .people : .workstation]
                let mesh = try #require(model.findEntity(named: name + "_mesh"))
                expected = mesh.visualBounds(relativeTo: joint ? mesh : nil)
            }
            var lower = SIMD3<Float>(repeating: .infinity), upper = -lower
            for face in part.start..<cursor {
                let ptr = geometry.faces.contents().advanced(by: face * 72)
                for corner in 0..<4 {
                    let p = ptr.advanced(by: corner * 12).assumingMemoryBound(to: Float.self)
                    let v = SIMD3<Float>(p[0], p[1], p[2])
                    lower = simd_min(lower, v)
                    upper = simd_max(upper, v)
                }
            }
            #expect(simd_abs(expected.min - lower).max() < 0.00005, "\(name) minimum")
            #expect(simd_abs(expected.max - upper).max() < 0.00005, "\(name) maximum")
        }
        #expect(cursor * 72 == geometry.faces.length)
    }

    @Test func irradianceChartsKeepStraightColorAndSeparateVisibility() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let geometry = try StationGeometry(device: device)
        #expect(Set(geometry.maps.keys) == Set(StationAsset.environments))
        for room in StationAsset.environments {
            let map = try #require(geometry.maps[room])
            let volume = try #require(geometry.volumes[room])
            #expect(volume.textureType == .type3D && volume.width == 14 && volume.height == 6 && volume.depth == 36)
            let part = try #require(geometry.parts[room.rawValue])
            try #require(map.width == 1024 && (5...1024).contains(map.height) && map.pixelFormat == .rgba8Unorm)
            var rgba = [UInt8](repeating: 0, count: 1024 * map.height * 4)
            rgba.withUnsafeMutableBytes { bytes in
                map.getBytes(bytes.baseAddress!, bytesPerRow: 4096,
                             from: MTLRegionMake2D(0, 0, 1024, map.height), mipmapLevel: 0)
            }
            #expect(Array(rgba.prefix(4)) == [0, 0, 0, 255])
            let probeCount = 14 * 6 * 9
            let sky = (0..<probeCount).map { rgba[4096 + 4 * $0 + 3] }
            if StationAsset.rooms.contains(room) {
                #expect(Set(sky).count > 40, "Variable air visibility in \(room)")
            }
            var charts = 0, unassociated = 0
            for face in part.start..<(part.start + part.count) {
                let uv = geometry.faces.contents().advanced(by: face * 72 + 48).assumingMemoryBound(to: Float.self)
                let rect = (0..<4).map { uv[$0] * 1024 - 0.5 }
                if rect.allSatisfy({ $0 == 0 }) { continue }
                guard rect.allSatisfy({ (2...1021).contains($0) && $0 == $0.rounded() }),
                      rect[0] <= rect[2], rect[1] <= rect[3], Int(rect[3]) + 2 < map.height else {
                    Issue.record("Invalid \(room) light chart at face \(face)")
                    return
                }
                charts += 1
                let index = 4 * (Int(rect[1]) * 1024 + Int(rect[0]))
                // A premultiplied image cannot have any RGB channel above alpha.
                if max(rgba[index], rgba[index + 1], rgba[index + 2]) > rgba[index + 3] { unassociated += 1 }
            }
            #expect(charts > 0 && unassociated > 0, "\(room) light charts")
        }
        let rows = geometry.maps.values.reduce(0) { $0 + $1.height }
        #expect(rows < geometry.maps.count * 1024)
    }
}
