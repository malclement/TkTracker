#if DEBUG
import AppKit
import Metal
import QuartzCore
import os

/// Offscreen, fixed-clock rendering of demo sessions only. One frame in flight,
/// as in StationStage, without display waits, PNG encoding or a usage scan.
@MainActor
enum StationBenchmark {
    private static let gpuSource = "Metal command buffer"
    private static let warmup = 12
    private static let hz = 15
    private static let scenes = ["team", "live", "pan", "hall", "glass", "archive", "solo"]
    private static let qualities = ["high", "automatic", "performance", "ultra", "cinematic"]
    private static let rooms = StationAsset.rooms
    private static let sizes = StationRoomSize.allCases.map(\.rawValue)
    private static var usage: String {
        "--workshops-benchmark [--scene all|\(scenes.joined(separator: "|"))] " +
        (rooms.isEmpty ? "" : "[--room \(rooms.map(\.rawValue).joined(separator: "|"))] ") +
        (sizes.count > 1 ? "[--size automatic|compact|standard|spacious] " : "") +
        "[--quality \(qualities.joined(separator: "|"))] [--frames 195] [--width 1440] [--height 1080]"
    }

    private struct Options {
        let names: [String]
        let quality: String
        let room: StationAsset?
        let size: String
        let frames, width, height: Int

        @MainActor init?(_ args: [String]) {
            var values: [String: String] = [:]
            var it = args.makeIterator()
            while let flag = it.next() {
                guard ["--scene", "--size", "--room", "--quality", "--frames", "--width", "--height"].contains(flag),
                      let value = it.next(), values.updateValue(value, forKey: flag) == nil else { return nil }
            }
            if let value = values["--room"] {
                guard let match = rooms.first(where: { $0.rawValue.lowercased() == value.lowercased() }) else { return nil }
                room = match
            } else { room = nil }
            // --room alone compares a single active desk. An explicit scene
            // keeps its original roster and movement in the chosen room.
            let scene = values["--scene"] ?? (room == nil ? "all" : "solo")
            size = values["--size"] ?? "standard"
            guard sizes.contains(size) else { return nil }
            quality = values["--quality"] ?? qualities[0]
            guard scene == "all" || scenes.contains(scene), qualities.contains(quality),
                  let count = Int(values["--frames"] ?? "195"), (1...1800).contains(count),
                  let w = Int(values["--width"] ?? "1440"), (64...4096).contains(w),
                  let h = Int(values["--height"] ?? "1080"), (64...4096).contains(h),
                  w * h <= 3840 * 2160 else { return nil }
            names = scene == "all" ? scenes : [scene]
            frames = count
            width = w
            height = h
        }
    }

    private struct Distribution: Encodable {
        let count: Int
        let mean, p50, p95, p99, max: Double

        init?(_ samples: [Double]) {
            guard !samples.isEmpty else { return nil }
            let sorted = samples.sorted()
            count = sorted.count
            func value(_ p: Double) -> Double { sorted[Int(ceil(p * Double(sorted.count))) - 1] }
            mean = sorted.reduce(0, +) / Double(sorted.count)
            p50 = value(0.5)
            p95 = value(0.95)
            p99 = value(0.99)
            max = value(1)
        }
    }

    private struct Result: Encodable {
        let scene, room, size, effectiveQuality: String
        let seats, sampledPeakMetalBytes: Int
        let mainThreadCPUMs, submissionWallMs, gpuMs, frameWallMs: Distribution?
    }

    private struct Report: Encodable {
        let gpu, osVersion, requestedQuality, gpuMeasurement: String
        let unifiedMemory, rayTracingAPI, msaa4: Bool
        let recommendedWorkingSetBytes: UInt64
        let width, height, samples, warmupFrames, simulationHz: Int
        let results: [Result]
    }

    static func run(arguments: [String]) -> Int32 {
        if arguments == ["--help"] { print(usage); return 0 }
        guard let options = Options(arguments) else { print(usage); return 2 }
        NSApplication.shared.setActivationPolicy(.prohibited)
        var code: Int32?
        Task { @MainActor in
            do {
                let report = try await benchmark(options)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                print(String(decoding: try encoder.encode(report), as: UTF8.self))
                code = 0
            } catch {
                print("Workshops benchmark failed. \(error)")
                code = 1
            }
        }
        // RealityKit loads the artwork on the main run loop.
        while code == nil { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        return code ?? 1
    }

    private static func benchmark(_ options: Options) async throws -> Report {
        guard let device = MTLCreateSystemDefaultDevice() else { throw Failure.unavailable }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: StationWorld.pixelFormat,
            width: options.width, height: options.height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead, .shaderWrite]
        descriptor.storageMode = .shared
        guard let output = device.makeTexture(descriptor: descriptor) else { throw Failure.unavailable }
        let kit = try await StationKit.live.value
        var results: [Result] = []
        for name in options.names {
            // Reset the visitor's route and all temporal history for each camera.
            let world = try StationWorld(kit: kit)
            try configure(world, quality: options.quality)
            var layout = scene(name, room: options.room)
            if let size = StationRoomSize(rawValue: options.size) { layout.resize(size) }
            results.append(try await measure(name, layout: layout, frames: options.frames, world: world, output: output))
        }
        return Report(gpu: device.name, osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
                      requestedQuality: options.quality,
                      gpuMeasurement: results.first?.effectiveQuality == "RealityKit" ? "No GPU markers" : gpuSource,
                      unifiedMemory: device.hasUnifiedMemory, rayTracingAPI: device.supportsRaytracing,
                      msaa4: device.supportsTextureSampleCount(4),
                      recommendedWorkingSetBytes: device.recommendedMaxWorkingSetSize,
                      width: options.width, height: options.height, samples: options.frames,
                      warmupFrames: warmup, simulationHz: hz, results: results)
    }

    private enum Failure: Error { case unavailable, invalidQuality }

    private static func configure(_ world: StationWorld, quality: String) throws {
        switch quality {
        case "automatic": world.settings = StationRenderSettings(quality: .automatic)
        case "performance": world.settings = StationRenderSettings(quality: .performance)
        case "high": world.settings = StationRenderSettings(quality: .high)
        case "ultra": world.settings = StationRenderSettings(quality: .ultra)
        case "cinematic": world.settings = StationRenderSettings(quality: .cinematic)
        default: throw Failure.invalidQuality
        }
    }

    private static func scene(_ name: String, room: StationAsset?) -> StationLayout {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var agents = WorkshopDemo.agents(step: 0, now: now)
        if name == "team" { agents = WorkshopDemo.teamwork(now: now) }
        if name == "solo" { agents = agents.filter { $0.sessionID == "studio" } }
        let path = ["archive": "/Demo/Portfolio", "hall": "/Demo/TkTracker", "glass": "/Demo/TrailForge"][name]
        var layout = StationLayout(projects: StationDeskIndex(agents).projects, path: path, page: 0)
        if let room { layout.theme = room }
        return layout
    }

    private static func measure(_ name: String, layout: StationLayout, frames: Int, world: StationWorld,
                                output: MTLTexture) async throws -> Result {
        let size = CGSize(width: output.width, height: output.height)
        var cpu = [Double](), submission = [Double](), gpu = [Double](), wall = [Double]()
        var peak = 0
        for frame in -warmup..<frames {
            let time = Double(max(0, frame)) / Double(hz)
            var camera = StationCamera(layout: layout, size: size)
            if name == "pan" {
                camera.zoom = 1.5 + 0.5 * sin(time * 3)
                camera.azimuth += 0.22 * Float(cos(time * 4))
                camera.focus.x += 0.6 * Float(sin(time * 4))
            }
            let timestamp = OSAllocatedUnfairLock<Double?>(initialState: nil)
            var cpuTime = 0.0, submitted = 0.0
            let start = CACurrentMediaTime()
            let thread = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            world.arrange(layout, seconds: time, reducedMotion: false)
            world.aim(camera)
            let end = try await withCheckedThrowingContinuation { (done: CheckedContinuation<Double, Error>) in
                do {
                    try world.render(to: output, seconds: time, reducedMotion: false, timing: { milliseconds in
                        timestamp.withLock { $0 = milliseconds }
                    }) { done.resume(returning: CACurrentMediaTime()) }
                    submitted = CACurrentMediaTime()
                    cpuTime = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - thread) / 1e6
                } catch { done.resume(throwing: error) }
            }
            guard frame >= 0 else { continue }
            cpu.append(cpuTime)
            submission.append((submitted - start) * 1000)
            wall.append((end - start) * 1000)
            if let ms = timestamp.withLock({ $0 }), ms.isFinite, ms > 0 { gpu.append(ms) }
            peak = max(peak, output.device.currentAllocatedSize)
        }
        return Result(scene: name, room: layout.theme.rawValue, size: layout.roomSize.rawValue,
                      effectiveQuality: world.effectiveQuality?.rawValue ?? "RealityKit",
                      seats: layout.seats.count, sampledPeakMetalBytes: peak,
                      mainThreadCPUMs: Distribution(cpu), submissionWallMs: Distribution(submission),
                      gpuMs: Distribution(gpu), frameWallMs: Distribution(wall))
    }
}
#endif
