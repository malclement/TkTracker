import Metal
import SwiftUI

/// A thumbnail changes only when its visible cast or pose changes. A title,
/// timestamp, or an activity on another page doesn't require new GPU work.
struct StationRoomPreview: View {
    #if DEBUG
    @MainActor static var captured = Set<String>()
    #endif
    let project: WorkshopProject
    @State private var image: CGImage?
    @State private var failed = false

    private struct Key: Hashable {
        let path: String
        let people: [String]
        let room: StationAsset
        let size: StationRoomSize
        let side: StationAsset?
        let settings: StationRenderSettings
    }

    var body: some View {
        TimelineView(.everyMinute) { tick in preview(at: tick.date) }
    }

    private func preview(at date: Date) -> some View {
        let cast = WorkshopAgent.mostRelevant(project.agents, limit: StationLayout.desksPerPage)
        let base = StationLayout(projects: [project], path: project.path, page: 0, preview: cast)
        let layout = StationAppearance.shared.apply(base, selected: nil, at: date)
        var settings = StationAppearance.shared.settings
        settings.pass = .beauty
        if settings.quality.traces { settings.quality = .high }
        let key = Key(path: project.path, people: cast.map { [$0.id, $0.state.rawValue, $0.tool?.rawValue ?? ""].joined(separator: "|") },
                      room: layout.theme, size: layout.roomSize, side: layout.sideRoom, settings: settings)
        return ZStack {
            Color(red: 0.065, green: 0.095, blue: 0.144)
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit()
            } else if failed {
                HStack { ForEach(cast) { StationDeskPortrait(agent: $0, size: 33) } }
            } else {
                ProgressView().controlSize(.small).environment(\.colorScheme, .dark)
            }
        }
        .aspectRatio(4/3, contentMode: .fit)
        .accessibilityHidden(true)
        .task(id: key) {
            do {
                let shot = try await RoomPhotographer.shared.image(layout, settings: key.settings)
                if !Task.isCancelled {
                    image = shot
                    failed = false
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--workshops-snapshot") { Self.captured.insert(project.lead.id) }
                    #endif
                }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

/// All visible project tiles share one offscreen renderer, with no animation
/// timers. Serialize the entire frame, including the asynchronous GPU readback.
@MainActor final class RoomPhotographer {
    static let shared = RoomPhotographer()
    private var world: StationWorld?
    private var tail: Task<Void, Never>?
    private var release: Task<Void, Never>?
    // The catalog always shows the same empty, standard room. Only cache
    // these small stills, never a project, its roster or a live camera.
    private var samples = [StationAsset: CGImage]()

    func sample(_ room: StationAsset) async throws -> CGImage {
        if let shot = samples[room] { return shot }
        var layout = StationLayout(projects: [], path: nil, page: 0)
        layout.theme = room
        let shot = try await image(layout, settings: .init(quality: .high), catalog: true)
        samples[room] = shot
        return shot
    }

    func image(_ layout: StationLayout, settings: StationRenderSettings, catalog: Bool = false) async throws -> CGImage {
        let previous = tail
        let job = Task {
            await previous?.value
            try Task.checkCancellation()
            return try await self.take(layout, settings: settings, catalog: catalog)
        }
        tail = Task { _ = await job.result }
        return try await withTaskCancellationHandler { try await job.value } onCancel: { job.cancel() }
    }

    private func take(_ layout: StationLayout, settings: StationRenderSettings, catalog: Bool) async throws -> CGImage {
        release?.cancel()
        defer {
            release = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { self?.world = nil }
            }
        }
        if world == nil { world = try StationWorld(kit: await StationKit.live.value) }
        guard let world, let device = MTLCreateSystemDefaultDevice() else { throw StationKit.Failure.unavailable }
        let width = catalog ? 288 : 720, height = width * 3 / 4
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: StationWorld.pixelFormat, width: width,
                                                         height: height, mipmapped: false)
        d.storageMode = .shared
        d.usage = [.renderTarget, .shaderRead, .shaderWrite]
        guard let texture = device.makeTexture(descriptor: d) else { throw StationKit.Failure.unavailable }
        world.settings = settings
        world.arrange(layout, seconds: 0, reducedMotion: true)
        world.aim(StationCamera(layout: layout, size: CGSize(width: width, height: height)))
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            do {
                try world.render(to: texture, seconds: 0, reducedMotion: true) { done.resume() }
            } catch { done.resume(throwing: error) }
        }
        try Task.checkCancellation()
        guard let image = StationWorld.image(from: texture) else { throw StationKit.Failure.unavailable }
        return image
    }
}
