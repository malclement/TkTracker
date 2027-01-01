import AppKit
import Metal
import RealityKit

/// Untouched templates. Instances share their mesh and texture resources, never
/// a transform. The menu and list views don't start a renderer.
@MainActor
final class StationKit {
    enum Failure: Error { case missing(String), unavailable }

    static let shared = Task { try await StationKit() }
    private var models: [StationAsset: Entity] = [:]
    private(set) var sky: EnvironmentResource?
    private(set) var metal: StationMetalLibrary?
    // Avoid loading the entire USD gallery and its environment when the
    // renderer needs only the armature. Shader compilation is off the UI thread.
    static let live = Task { @MainActor in
        do {
            let library = try await Task.detached(priority: .userInitiated) { try StationMetalLibrary() }.value
            return StationKit(library)
        } catch {
            NSLog("Workshop Metal setup failed, using RealityKit: %@", String(describing: error))
            return try await shared.value
        }
    }

    private init(_ library: StationMetalLibrary) { metal = library }
    var people: Entity? { models[.people] }

    private init() async throws {
        for asset in StationAsset.allCases {
            guard let url = asset.url else { throw Failure.missing(asset.rawValue) }
            let model = try await Entity(contentsOf: url)
            guard !model.children.isEmpty || model.components[ModelComponent.self] != nil else {
                throw Failure.missing(asset.rawValue)
            }
            models[asset] = model
        }
        // A broad, cool skylight keeps faces readable in directional shadows.
        // Generate the tiny environment once, with less light from the floor.
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGContext(data: nil, width: 256, height: 128, bitsPerComponent: 8,
                                    bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Failure.unavailable }
        for y in 0..<128 {
            let f = CGFloat(y) / 128
            image.setFillColor(red: 0.62 + f * 0.20, green: 0.57 + f * 0.26, blue: 0.67 + f * 0.25, alpha: 1)
            image.fill(CGRect(x: 0, y: y, width: 256, height: 1))
        }
        guard let panorama = image.makeImage() else { throw Failure.unavailable }
        sky = try await EnvironmentResource(equirectangular: panorama)
    }

    subscript(_ asset: StationAsset) -> Entity {
        // The initializer loads every case or fails before publishing this kit.
        models[asset]!
    }
}

@MainActor
final class StationWorld {
    // The drawable and the QA capture both consume these display bytes.
    // An sRGB pixel format would apply another transfer curve on output.
    static let pixelFormat: MTLPixelFormat = .bgra8Unorm
    static func image(from output: MTLTexture) -> CGImage? {
        let stride = output.width * 4
        var bytes = Data(count: stride * output.height)
        bytes.withUnsafeMutableBytes { raw in
            output.getBytes(raw.baseAddress!, bytesPerRow: stride,
                from: MTLRegionMake2D(0, 0, output.width, output.height), mipmapLevel: 0)
        }
        let info = CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue))
        guard let source = CGDataProvider(data: bytes as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
           let frame = CGImage(width: output.width, height: output.height, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: stride, space: space, bitmapInfo: info, provider: source,
                               decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return frame
    }

    private let renderer: RealityRenderer?
    private let metal: StationMetalFrame?
    var settings = StationRenderSettings()
    var renderingWithMetal: Bool { metal != nil }
    var effectiveQuality: StationQuality? { metal?.effectiveQuality }
    private let kit: StationKit
    private let camera = Entity()
    private let key = DirectionalLight()
    private let fill = DirectionalLight()
    private let lamp = PointLight()
    private let stage = Entity()
    private var room: Entity?
    private var vacantDesk: Entity?
    private var theme: StationAsset?
    private var sideRoom: StationAsset?
    private var roomSize: StationRoomSize = .standard
    private var path: String?
    private var occupants: [String: Occupant] = [:]
    private var lastLens: StationCamera?
    private var baseLens: StationCamera?
    private var layout: StationLayout?
    private var visits = StationVisits()
    private(set) var visit: StationVisit.Frame?
    private var lastTime: TimeInterval?
    private(set) var hasMotion = false

    init(kit: StationKit) throws {
        self.kit = kit
        if let library = kit.metal {
            metal = StationMetalFrame(library)
            renderer = nil
            return
        }
        metal = nil
        let renderer = try RealityRenderer()
        self.renderer = renderer
        renderer.entities.append(contentsOf: [stage, camera, key, fill, lamp])
        renderer.activeCamera = camera
        renderer.cameraSettings.antialiasing = .multisample4X
        renderer.cameraSettings.colorBackground = .color(NSColor(srgbRed: 0.27, green: 0.35, blue: 0.43, alpha: 1).cgColor)
        renderer.lighting.resource = kit.sky
        key.shadow = .init(shadowProjection: .fixed(zNear: 0.1, zFar: 19, orthographicScale: 8.5), depthBias: 0.8)
        key.look(at: [0, 0.5, 0], from: [2.4, 6, 3.4], relativeTo: nil)
        fill.look(at: [0, 0.8, 0], from: [-4, 2.5, -4], relativeTo: nil)
        fill.light.color = NSColor(srgbRed: 0.76, green: 0.88, blue: 1, alpha: 1)
        lamp.light.color = NSColor(srgbRed: 1, green: 0.6, blue: 0.29, alpha: 1)
        lamp.light.attenuationRadius = 1.65
    }

    /// Keep a stable room across new observations. Title, time and tool
    /// activity changes shouldn't rebuild the architecture or other people.
    func arrange(_ layout: StationLayout, seconds: TimeInterval, reducedMotion: Bool) {
        visits.update(layout, seconds: seconds, reduced: reducedMotion)
        self.layout = layout
        let switched = path != layout.project?.path
        if switched || theme != layout.theme || roomSize != layout.roomSize || sideRoom != layout.sideRoom {
            sideRoom = layout.sideRoom
            roomSize = layout.roomSize
            room?.removeFromParent()
            if metal == nil {
                let model = kit[layout.theme].clone(recursive: true)
                model.scale *= roomSize.scale
                if let sideRoom {
                    let container = Entity()
                    container.addChild(model)
                    container.addChild(kit[sideRoom].clone(recursive: true))
                    stage.addChild(container)
                    room = container
                } else {
                    stage.addChild(model)
                    room = model
                }
            }
            theme = layout.theme
            path = layout.project?.path
            if switched {
                for old in occupants.values { old.root.removeFromParent() }
                occupants.removeAll()
            }
            illuminate(layout.theme)
            if metal == nil { lamp.position *= roomSize.scale }
        }
        // An empty Live room keeps the same desk as a solo room, with the
        // display switched off. Never substitute a finished worker here.
        if layout.isLive && layout.seats.isEmpty {
            if vacantDesk == nil {
                let desk = Entity()
                if metal == nil {
                    let model = kit[.workstation].clone(recursive: true)
                    model.findEntity(named: "ScreenContent")?.isEnabled = false
                    desk.addChild(model)
                }
                desk.position = StationLayout.soloChair
                desk.orientation = simd_quatf(angle: StationLayout.soloYaw, axis: [0, 1, 0])
                stage.addChild(desk)
                vacantDesk = desk
            }
        } else {
            vacantDesk?.removeFromParent()
            vacantDesk = nil
        }
        let visible = Set(layout.seats.map(\.id))
        for id in occupants.keys where !visible.contains(id) {
            occupants.removeValue(forKey: id)?.root.removeFromParent()
        }
        for seat in layout.seats {
            let previous = occupants[seat.id]
            if let previous, previous.matches(seat) {
                previous.seat = seat
                continue
            }
            previous?.root.removeFromParent()
            let next = Occupant(seat: seat, kit: kit)
            if let old = previous?.seat, !reducedMotion, old.chair == seat.chair, old.seated != seat.seated {
                next.transition(from: old, at: seconds, kit: kit)
            }
            occupants[seat.id] = next
            stage.addChild(next.root)
        }
        hasMotion = !reducedMotion && (visit != nil || occupants.values.contains { $0.moves })
    }

    private func illuminate(_ theme: StationAsset) {
        guard let renderer else { return }
        if theme == .observatory {
            renderer.lighting.intensityExponent = 2.26
            key.light.color = NSColor(srgbRed: 1, green: 0.84, blue: 0.71, alpha: 1)
            key.light.intensity = 1810
            fill.light.intensity = 570
            lamp.position = [-2.29, 1.31, -0.55]
            lamp.light.intensity = 215
            return
        }
        let night = [.archive, .loft, .studio, .orbit, .reef, .tower, .machiya].contains(theme)
        renderer.lighting.intensityExponent = night ? 2.04 : 2.32
        key.light.color = NSColor(srgbRed: 1, green: night ? 0.78 : 0.88, blue: night ? 0.63 : 0.78, alpha: 1)
        key.light.intensity = night ? 1830 : 1960
        fill.light.intensity = night ? 575 : 410
        let fixture = StationLighting(theme: theme, mood: .authored).fixtures(theme).first?.centre
        lamp.position = fixture.map { [$0.x, $0.y, $0.z] } ?? [0, 1.25, -1.32]
        lamp.light.intensity = theme == .glasshouse ? 0 : night ? 380 : 140
    }

    func aim(_ lens: StationCamera) { baseLens = lens }

    private func project(_ lens: StationCamera) {
        guard lastLens != lens else { return }
        if metal != nil { lastLens = lens; return }
        var projection = OrthographicCameraComponent()
        projection.scaleDirection = .horizontal
        projection.scale = lens.halfWidth
        projection.near = 0.1
        projection.far = 42
        camera.components.set(projection)
        camera.look(at: lens.target, from: lens.target + lens.forward * 12, relativeTo: nil)
        lastLens = lens
    }

    func render(to texture: MTLTexture, seconds: TimeInterval, reducedMotion: Bool,
                following id: String? = nil, timing: (@Sendable (Double) -> Void)? = nil,
                completion: @escaping @Sendable () -> Void) throws {
        visit = reducedMotion ? nil : visits.frame(at: seconds)
        if let baseLens, let layout {
            project(baseLens.following(visit, id: id, in: layout))
        }
        for person in occupants.values {
            person.animate(seconds: seconds, reducedMotion: reducedMotion, visit: visit, kit: kit)
        }
        hasMotion = !reducedMotion && (visit != nil || occupants.values.contains { $0.moves })
        if let metal, let library = kit.metal, let theme, let lastLens, let layout {
            let lighting = StationLighting(theme: theme, mood: settings.mood)
            var list = StationDrawList(geometry: library.geometry)
            // Decor shares the active animation clock. Never wake a quiet
            // room for weather, and keep the neutral pose for still captures.
            let animate = settings.decorMotion && !reducedMotion && hasMotion
            let time = animate ? Float(seconds.truncatingRemainder(dividingBy: 4096)) : 0
            list.lights = lighting.fixtures(theme, size: roomSize, side: sideRoom, time: time)
            let s = roomSize.scale
            try list.add(theme.rawValue, simd_float4x4(diagonal: [s, s, s, 1]))
            if let sideRoom { try list.add(sideRoom.rawValue) }
            if let vacantDesk {
                try list.workstation(vacantDesk.transform.matrix, chair: vacantDesk.transform.matrix, active: false)
            }
            // Stable seat order is the GPU instance order, even during a visit.
            for seat in layout.seats { try occupants[seat.id]?.append(to: &list) }
            try metal.draw(list, lighting: lighting, theme: theme, side: sideRoom, camera: lastLens, settings: settings, time: time,
                           output: texture, timing: timing, completion: completion)
            return
        }
        guard let renderer else { throw StationMetalLibrary.Failure.badFrame }
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        let delta = min(0.1, max(0, seconds - (lastTime ?? seconds)))
        lastTime = seconds
        try renderer.updateAndRender(deltaTime: delta, cameraOutput: output, onComplete: { _ in completion() })
    }

    /// A chair, keyboard, screen and actor share a single scale. Apply yaw to
    /// a parent, preserving the USD root's source-axis conversion underneath it.
    @MainActor private final class Occupant {
        var seat: StationLayout.Seat
        let root = Entity()
        let actor: StationActor
        private let desk = Entity()
        private var chair: Entity?
        private var chairRest = Transform()
        private var visitor: StationActor?
        private var interacting = false
        private var walk: (actor: StationActor, start: TimeInterval, from: SIMD3<Float>, to: SIMD3<Float>)?

        var moves: Bool { walk != nil || seat.agent.state.isWorking || seat.agent.state == .needsInput }

        init(seat: StationLayout.Seat, kit: StationKit) {
            self.seat = seat
            actor = StationActor(kit: kit.people, agent: seat.agent)
            actor.root.position = seat.position
            actor.root.scale = .init(repeating: seat.scale)
            actor.root.orientation = simd_quatf(angle: seat.orientation, axis: [0, 1, 0])
            root.addChild(actor.root)
            if seat.seated || seat.solo {
                let model = kit.metal == nil ? kit[.workstation].clone(recursive: true) : Entity()
                model.findEntity(named: "ScreenContent")?.isEnabled = seat.agent.state.isWorking
                desk.addChild(model)
                // A close desk gets a small cool bounce from the lit panel.
                // Keep crowded rooms under the light budget.
                if kit.metal == nil && seat.scale >= 0.8 && seat.agent.state.isWorking {
                    let screen = PointLight()
                    screen.position = [0, 1.17, 0.78]
                    screen.light.color = NSColor(srgbRed: 0.51, green: 0.85, blue: 1, alpha: 1)
                    screen.light.intensity = 22
                    screen.light.attenuationRadius = 0.93
                    desk.addChild(screen)
                }
                if kit.metal == nil {
                    chair = model.findEntity(named: "Chair")
                } else {
                    let pivot = Entity()
                    desk.addChild(pivot)
                    chair = pivot
                }
                if let chair {
                    chairRest = Transform(matrix: chair.transformMatrix(relativeTo: desk))
                }
                desk.position = seat.chair
                desk.scale = .init(repeating: seat.scale)
                desk.orientation = simd_quatf(angle: seat.yaw, axis: [0, 1, 0])
                root.addChild(desk)
            }
        }

        func append(to list: inout StationDrawList) throws {
            if desk.isEnabled, let chair {
                try list.workstation(desk.transform.matrix, chair: chair.transformMatrix(relativeTo: root),
                                     active: seat.agent.state.isWorking)
            }
            let person = walk?.actor ?? (actor.root.isEnabled ? actor : visitor)
            guard let person, person.root.isEnabled else { return }
            for (name, joint) in person.joints {
                let matrix = joint.transformMatrix(relativeTo: root)
                try list.add(name, matrix)
                if joint.name.hasPrefix("Shoe") {
                    let foot = matrix * SIMD4<Float>(0,-0.149,0.07,1)
                    let strength = max(0, 1 - foot.y / (0.32 * seat.scale))
                    list.contacts.append([foot.x,foot.z,0.37 * seat.scale,0.82 * strength])
                }
            }
        }

        func matches(_ next: StationLayout.Seat) -> Bool {
            seat.position == next.position && seat.scale == next.scale && seat.orientation == next.orientation
                && seat.solo == next.solo
                && seat.agent.state == next.agent.state && seat.agent.tool == next.agent.tool
        }

        func transition(from previous: StationLayout.Seat, at seconds: TimeInterval, kit: StationKit) {
            var standing = seat.agent
            standing.state = .idle
            standing.tool = nil
            let walker = StationActor(kit: kit.people, agent: standing)
            walker.root.scale = .init(repeating: seat.scale)
            root.addChild(walker.root)
            // In a private room the desk stays in place. Start/end the
            // walk behind the chair, clear of the seat and keyboard.
            let aisle = seat.chair - SIMD3<Float>(sin(seat.yaw), 0, cos(seat.yaw)) * 0.64
            let from = previous.solo && previous.seated ? aisle : previous.position
            let to = seat.solo && seat.seated ? aisle : seat.position
            walk = (walker, seconds, from, to)
        }

        func animate(seconds: TimeInterval, reducedMotion: Bool, visit: StationVisit.Frame?, kit: StationKit) {
            if let walk {
                let t = min(1, max(0, (seconds - walk.start) / 0.42))
                if !reducedMotion && t < 1 {
                    actor.root.isEnabled = false
                    desk.isEnabled = seat.solo
                    let delta = walk.to - walk.from
                    walk.actor.root.position = walk.from + delta * Float(t * t * (3 - 2 * t))
                    walk.actor.root.orientation = simd_quatf(angle: atan2(delta.x, delta.z), axis: [0,1,0])
                    walk.actor.walk(phase: t)
                    return
                }
                walk.actor.root.removeFromParent()
                self.walk = nil
                actor.root.isEnabled = true
                desk.isEnabled = true
            }
            if let visit, visit.visitor == seat.id {
                interacting = true
                var transform = chairRest
                transform.translation.z -= 0.18 * visit.chairPull
                chair?.setTransformMatrix(transform.matrix, relativeTo: desk)
                if case .rise(let p) = visit.action {
                    visitor?.root.isEnabled = false
                    actor.root.isEnabled = true
                    actor.root.position = visit.position
                    actor.root.orientation = simd_quatf(angle: visit.yaw, axis: [0, 1, 0])
                    actor.rise(seconds: seconds, progress: p)
                } else {
                    if visitor == nil {
                        var standing = seat.agent
                        standing.state = .idle
                        standing.tool = nil
                        let walker = StationActor(kit: kit.people, agent: standing)
                        walker.root.scale = .init(repeating: seat.scale)
                        root.addChild(walker.root)
                        visitor = walker
                    }
                    guard let visitor else { return }
                    actor.root.isEnabled = false
                    visitor.root.isEnabled = true
                    visitor.root.position = visit.position
                    visitor.root.orientation = simd_quatf(angle: visit.yaw, axis: [0, 1, 0])
                    switch visit.action {
                    case .walk(let phase): visitor.walk(phase: phase, weight: visit.strideWeight)
                    case .confer(let p): visitor.confer(seconds: seconds, progress: p, visitor: true, bearing: 0.39)
                    case .rise: break
                    }
                }
                return
            }
            if let visit, visit.colleague == seat.id, case .confer(let p) = visit.action {
                interacting = true
                let delta = visit.position - seat.position
                let bearing = atan2(delta.x, delta.z) - seat.yaw
                let u = Float(min(1, max(0, min((p - 0.06) / 0.24, (1 - p) / 0.22))))
                let swivel = max(-1.06, bearing + 1.28) * u * u * (3 - 2 * u)
                var transform = chairRest
                transform.rotation = simd_quatf(angle: swivel, axis: [0, 1, 0]) * transform.rotation
                chair?.setTransformMatrix(transform.matrix, relativeTo: desk)
                actor.root.orientation = simd_quatf(angle: seat.yaw + swivel, axis: [0, 1, 0])
                actor.confer(seconds: seconds, progress: p, visitor: false, bearing: bearing - swivel)
                return
            }
            if interacting {
                interacting = false
                visitor?.root.isEnabled = false
                chair?.setTransformMatrix(chairRest.matrix, relativeTo: desk)
                actor.root.isEnabled = true
                actor.root.position = seat.position
                actor.root.orientation = simd_quatf(angle: seat.orientation, axis: [0, 1, 0])
            }
            actor.animate(seconds: seconds, reducedMotion: reducedMotion)
        }
    }
}
