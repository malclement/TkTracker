import Foundation
import Metal
import RealityKit
import Testing
@testable import TkTracker

@Suite("Station rendered assets")
@MainActor
struct StationWorldTests {
    @Test func shippedKitMatchesTheCameraAndWorkstationAnchors() async throws {
        guard MTLCreateSystemDefaultDevice() != nil else { return }
        let kit = try await StationKit.shared.value
        for theme in StationAsset.rooms {
            let room = kit[theme]
            let box = room.visualBounds(relativeTo: nil)
            let span = StationCamera.roomSpan
            #expect(box.extents.x > 5.9 && box.extents.z > 3.95)
            #expect(box.min.x >= -span.x / 2 && box.max.x <= span.x / 2)
            #expect(box.min.z >= -span.z / 2 && box.max.z <= span.z / 2)
            #expect(box.extents.y <= span.y)
            #expect(abs(box.max.y - 2.94) < 0.02)
            #expect(abs(box.min.y + 0.30) < 0.02)
        }
        let station = kit[.workstation]
        let desk = station.visualBounds(relativeTo: nil)
        #expect(abs(desk.min.y) < 0.002)
        #expect(desk.max.z < 1.225 && desk.min.z > -0.315)
        #expect(abs(desk.extents.x - 1.681) < 0.002)
        let chair = try #require(station.findEntity(named: "Chair"))
        let screen = try #require(station.findEntity(named: "ScreenContent"))
        #expect(abs(chair.visualBounds(relativeTo: nil).center.x) < 0.01)
        let powered = screen.visualBounds(relativeTo: nil)
        #expect(powered.min.z < 0.94) // code facing the sitter
        #expect(powered.max.z > 1.07) // illuminated rear emblem facing the camera
    }

    private func target(on device: MTLDevice) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: StationWorld.pixelFormat,
            width: 480, height: 360, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead, .shaderWrite]
        descriptor.storageMode = .shared
        return try #require(device.makeTexture(descriptor: descriptor))
    }

    private func pixels(_ world: StationWorld, into image: MTLTexture, time: Double,
                        reduced: Bool) async throws -> [UInt32] {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            do {
                try world.render(to: image, seconds: time, reducedMotion: reduced) { done.resume() }
            } catch { done.resume(throwing: error) }
        }
        var pixels = [UInt32](repeating: 0, count: image.width * image.height)
        pixels.withUnsafeMutableBytes { data in
            image.getBytes(data.baseAddress!, bytesPerRow: image.width * 4,
                           from: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0)
        }
        return pixels
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func catalogReusesSmallStillsWithoutChangingProjectThumbnails() async throws {
        let photos = RoomPhotographer()
        let sample = try await photos.sample(.nook)
        let cached = try await photos.sample(.nook)
        #expect(sample === cached)
        #expect(sample.width == 288 && sample.height == 216)
        let room = StationLayout(projects: [], path: nil, page: 0)
        let overview = try await photos.image(room, settings: .init())
        #expect(overview.width == 720 && overview.height == 540)
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func liveMetalRendersQualityTiersAndLightingPasses() async throws {
        let kit = try await StationKit.live.value
        let library = try #require(kit.metal)
        let world = try StationWorld(kit: kit)
        let image = try target(on: library.device)
        let people = WorkshopDemo.agents(step: 0, now: Date(timeIntervalSinceReferenceDate: 0))
        var layout = StationLayout(projects: [], path: nil, page: 0, preview: [try #require(people.first)])
        layout.theme = .nook
        world.arrange(layout, seconds: 0, reducedMotion: true)
        world.aim(StationCamera(layout: layout, size: CGSize(width: image.width, height: image.height)))

        var previous = [UInt32]()
        for quality in [StationQuality.performance, .high, .ultra, .cinematic] {
            world.settings.quality = quality
            let frame = try await pixels(world, into: image, time: 0, reduced: true)
            #expect(Set(frame).count > 100, "\(quality)")
            let expected = quality.traces && library.trace == nil ? .high : quality
            #expect(world.effectiveQuality == expected)
            if quality == .high {
                #expect(zip(frame, previous).filter(!=).count > 1_000, "High vs Performance")
            }
            previous = frame
        }
        world.settings.quality = .high
        for pass in [StationPass.direct, .indirect, .occlusion, .reflection] {
            world.settings.pass = pass
            let frame = try await pixels(world, into: image, time: 0, reduced: true)
            #expect(Set(frame).count > 20, "\(pass)")
            #expect(zip(frame, previous).filter(!=).count > 1_000, "\(pass) vs previous pass")
            previous = frame
        }
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func decorationAndMotionSettingsReachTheRenderedFrame() async throws {
        let kit = try await StationKit.live.value
        let library = try #require(kit.metal)
        let world = try StationWorld(kit: kit)
        let image = try target(on: library.device)
        var agent = try #require(WorkshopDemo.agents(step: 0, now: .distantPast).first)
        agent.state = .working
        var layout = StationLayout(projects: [], path: nil, page: 0, preview: [agent])
        world.settings.quality = .high
        for room in StationAsset.rooms {
            layout.theme = room
            layout.resize(.standard)
            world.arrange(layout, seconds: 0, reducedMotion: false)
            world.aim(StationCamera(layout: layout, size: CGSize(width: image.width, height: image.height)))
            world.settings.decorMotion = true
            let active = try await pixels(world, into: image, time: 4.7, reduced: false)
            world.settings.decorMotion = false
            let frozen = try await pixels(world, into: image, time: 4.7, reduced: false)
            #expect(active != frozen, "Missing decoration animation in \(room)")
        }

        layout.theme = .loft
        layout.resize(.spacious)
        world.settings.decorMotion = true
        func render(_ side: StationAsset, at time: Double) async throws -> [UInt32] {
            layout.sideOverride = side
            world.arrange(layout, seconds: time, reducedMotion: true)
            world.aim(StationCamera(layout: layout, size: CGSize(width: image.width, height: image.height)))
            return try await pixels(world, into: image, time: time, reduced: true)
        }
        let lounge = try await render(.annex, at: 1)
        let still = try await render(.annex, at: 3)
        let terrace = try await render(.terrace, at: 3)
        #expect(lounge == still)
        #expect(zip(lounge, terrace).filter(!=).count > 5_000)
        #expect(!world.hasMotion)
    }

    @Test func rendersMovingPeopleAndStopsAtRest() async throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let world = try StationWorld(kit: await StationKit.shared.value)
        let image = try target(on: device)
        var agent = try #require(WorkshopDemo.agents(step: 0, now: Date()).first)
        func layout(_ agent: WorkshopAgent) -> StationLayout {
            StationLayout(projects: StationDeskIndex([agent]).projects, path: agent.projectPath, page: 0)
        }
        func frame(_ time: Double, reduced: Bool = false) async throws -> [UInt32] {
            try await pixels(world, into: image, time: time, reduced: reduced)
        }
        agent.state = .usingTool
        agent.tool = .edit
        let active = layout(agent)
        world.arrange(active, seconds: 0, reducedMotion: false)
        world.aim(StationCamera(layout: active, size: CGSize(width: image.width, height: image.height)))
        let working = try await frame(0.1)
        let typing = try await frame(0.5)
        #expect(world.hasMotion)
        #expect(Set(working).count > 100)
        // The dark stage background must match the surrounding SwiftUI
        // panel. An extra sRGB conversion turns this channel up to 69.
        let red = (working[0] >> 16) & 255
        #expect((8...30).contains(red))
        #expect(zip(working, typing).filter(!=).count > 10)

        agent.state = .idle
        let quiet = layout(agent)
        world.arrange(quiet, seconds: 1, reducedMotion: false)
        #expect(world.hasMotion)
        _ = try await frame(1.2)
        let idle = try await frame(1.5)
        #expect(!world.hasMotion)
        #expect(zip(working, idle).filter(!=).count > 1_000)
        world.arrange(active, seconds: 2, reducedMotion: true)
        _ = try await frame(2, reduced: true)
        #expect(!world.hasMotion)
    }
}
