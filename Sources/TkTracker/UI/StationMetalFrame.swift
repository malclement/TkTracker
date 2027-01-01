import Metal
import simd

@MainActor
final class StationMetalFrame {
    private let library: StationMetalLibrary
    private var targets: StationTargets?
    private var rays: StationRays?
    private var batches = [StationGeometry.Part]()
    private var references: MTLBuffer?
    private var poses: MTLBuffer?
    private var vertexCount = 0
    private(set) var effectiveQuality: StationQuality = .performance
    private(set) var traceUnavailable = false

    init(_ library: StationMetalLibrary) { self.library = library }

    private func prepare(_ parts: [StationGeometry.Part]) throws {
        guard batches != parts else { return }
        guard parts.count < 4096 else { throw StationGeometry.Failure.allocation }
        var indices = [UInt32]()
        indices.reserveCapacity(parts.reduce(0) { $0 + $1.count })
        for (bone, part) in parts.enumerated() {
            let base = UInt32(bone << 20 | part.start)
            for f in 0..<part.count { indices.append(base + UInt32(f)) }
        }
        let length = parts.count * MemoryLayout<simd_float4x4>.stride
        guard !indices.isEmpty,
              let ids = library.device.makeBuffer(bytes: indices, length: indices.count * 4),
              let matrices = library.device.makeBuffer(length: length, options: .storageModeShared)
        else { throw StationGeometry.Failure.allocation }
        references = ids
        poses = matrices
        vertexCount = indices.count * 6
        rays = nil
        batches = parts
    }

    // Keep this copy out of the tail of a throwing function. In optimized
    // arm64 builds the memmove tail call left the buffer in Swift's error
    // register, so the caller treated the first matrix as an Error.
    @inline(never)
    private func upload(_ transforms: [simd_float4x4], to buffer: MTLBuffer) {
        transforms.withUnsafeBytes { bytes in
            if let source = bytes.baseAddress { buffer.contents().copyMemory(from: source, byteCount: bytes.count) }
        }
    }

    private func attachments(width: Int, height: Int, quality: StationQuality) throws -> StationTargets {
        let samples = library.device.supportsTextureSampleCount(quality.samples) ? quality.samples : 1
        let key = StationTargets.Key(width: width, height: height, samples: samples, shadow: quality.shadowSize)
        if let targets, targets.key == key { return targets }
        let next = try StationTargets(device: library.device, key: key)
        targets = next
        return next
    }

    func draw(_ list: StationDrawList, lighting: StationLighting, theme: StationAsset, side: StationAsset?, camera: StationCamera,
              settings: StationRenderSettings, time: Float, output: MTLTexture, timing: (@Sendable (Double) -> Void)?,
              completion: @escaping @Sendable () -> Void) throws {
        try prepare(list.parts)
        guard list.transforms.count == list.parts.count, let refs = references, let poses,
              let atlas = library.geometry.maps[theme],
              let buffer = library.queue.makeCommandBuffer() else { throw StationMetalLibrary.Failure.badFrame }
        // StationStage presents exactly one command buffer at a time.
        upload(list.transforms, to: poses)
        buffer.label = "Workshops · " + theme.rawValue
        var quality = settings.resolved(on: library.device)
        if quality.traces && (traceUnavailable || library.trace == nil) { quality = .high }
        if quality.traces {
            if rays == nil { rays = try? StationRays(device: library.device, vertices: vertexCount) }
            if rays == nil { quality = .high; traceUnavailable = true }
        } else { rays = nil }
        let target: StationTargets
        do {
            target = try attachments(width: output.width, height: output.height, quality: quality)
        } catch {
            quality = .performance
            rays = nil
            target = try attachments(width: output.width, height: output.height, quality: quality)
        }
        effectiveQuality = quality
        let tangent = simd_normalize(simd_cross(SIMD3<Float>(0,1,0),lighting.sun))
        let vertical = simd_cross(lighting.sun,tangent)
        let glow = settings.bloom && settings.pass == .beauty
        typealias V = SIMD4<Float>
        let wing = side != nil
        let scale = camera.roomSize.scale
        let uniforms: [V] = [
            V(camera.right,1/camera.halfWidth),
            V(camera.up,Float(camera.size.width/camera.size.height)/camera.halfWidth),
            V(camera.forward,0), V(camera.target,0),
            V(lighting.sun,lighting.softness), V(tangent,theme == .archive ? 1.06 : 2.71),
            V(vertical,theme == .reef ? 1 : 0), V(lighting.radiance, settings.shadows ? 1 : 0),
            V(lighting.sky,lighting.haze), V(lighting.floor,lighting.practical),
            V(lighting.exterior, settings.mood == .overcast ? 2 : 0),
            V(quality.budget,settings.pass.id,Float(list.lights.count),Float(list.contacts.count)),
            V(settings.indirect,exp2(settings.exposure),glow ? 1 : 0,settings.shafts && settings.shadows ? 1 : 0),
            V(time, scale, wing ? 4.85 : 4.05 * scale, wing ? 1.07 : 0)
        ]
        let size = uniforms.count * MemoryLayout<V>.stride
        func geometry(_ encoder: MTLRenderCommandEncoder) {
            encoder.setVertexBytes(uniforms, length: size, index: 0)
            encoder.setVertexBuffer(library.geometry.faces, offset: 0, index: 1)
            encoder.setVertexBuffer(refs, offset: 0, index: 2)
            encoder.setVertexBuffer(poses, offset: 0, index: 3)
            encoder.setDepthStencilState(library.depth)
            encoder.setFrontFacing(.counterClockwise)
            encoder.setCullMode(.back)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertexCount)
            encoder.endEncoding()
        }
        if let rays { try rays.encode(buffer, library: library, references: refs, poses: poses, time: time) }
        let light = MTLRenderPassDescriptor()
        light.depthAttachment.texture = target.shadow
        light.depthAttachment.clearDepth = 1
        light.depthAttachment.loadAction = .clear
        light.depthAttachment.storeAction = .store
        guard let shadow = buffer.makeRenderCommandEncoder(descriptor: light) else { throw StationMetalLibrary.Failure.command }
        shadow.label = "Sun and window occluders"
        shadow.setRenderPipelineState(library.shadow)
        if settings.shadows { geometry(shadow) } else { shadow.endEncoding() }

        let contacts = MTLRenderPassDescriptor()
        contacts.colorAttachments[0].texture = target.footprint
        contacts.colorAttachments[0].loadAction = .clear
        contacts.colorAttachments[0].storeAction = .store
        contacts.colorAttachments[0].clearColor = MTLClearColorMake(1,1,1,1)
        guard let contact = buffer.makeRenderCommandEncoder(descriptor: contacts) else { throw StationMetalLibrary.Failure.command }
        if !list.contacts.isEmpty {
            contact.label = "Dynamic floor visibility"
            contact.setRenderPipelineState(library.contact)
            contact.setVertexBytes(list.contacts, length: list.contacts.count * 16, index: 0)
            contact.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: list.contacts.count)
        }
        contact.endEncoding()

        let scene = MTLRenderPassDescriptor()
        let color = scene.colorAttachments[0]!
        color.texture = target.msaa ?? target.color
        color.resolveTexture = target.msaa == nil ? nil : target.color
        color.clearColor = MTLClearColorMake(0,0,0,0)
        color.loadAction = .clear
        color.storeAction = target.msaa == nil ? .store : .multisampleResolve
        scene.depthAttachment.texture = target.depth
        scene.depthAttachment.clearDepth = 1
        scene.depthAttachment.loadAction = .clear
        scene.depthAttachment.storeAction = .dontCare
        guard let draw = buffer.makeRenderCommandEncoder(descriptor: scene) else { throw StationMetalLibrary.Failure.command }
        draw.label = "Linear materials and light"
        if let rays, let state = library.trace {
            draw.setRenderPipelineState(state)
            draw.setFragmentAccelerationStructure(rays.structure, bufferIndex: 3)
            draw.setFragmentBuffer(library.geometry.faces, offset: 0, index: 4)
            draw.setFragmentBuffer(refs, offset: 0, index: 5)
        } else {
            draw.setRenderPipelineState(target.msaa == nil ? library.raster : library.sampled)
        }
        draw.setFragmentTexture(target.shadow, index: 0)
        draw.setFragmentTexture(atlas, index: 1)
        draw.setFragmentBytes(uniforms, length: size, index: 0)
        if list.lights.isEmpty {
            draw.setFragmentBytes(uniforms, length: size, index: 1)
        } else {
            draw.setFragmentBytes(list.lights, length: list.lights.count * MemoryLayout<StationLighting.Light>.stride, index: 1)
        }
        draw.setFragmentTexture(target.footprint, index: 2)
        draw.setFragmentTexture(library.geometry.volumes[theme], index: 3)
        draw.setFragmentTexture(library.geometry.maps[side ?? theme], index: 4)
        geometry(draw)

        if glow { try diffuse(buffer, target: target) }
        let finish = MTLRenderPassDescriptor()
        finish.colorAttachments[0].texture = output
        finish.colorAttachments[0].loadAction = .dontCare
        finish.colorAttachments[0].storeAction = .store
        guard let composite = buffer.makeRenderCommandEncoder(descriptor: finish) else { throw StationMetalLibrary.Failure.command }
        composite.label = "Exposure and output transfer"
        composite.setRenderPipelineState(library.output)
        composite.setFragmentTexture(target.color, index: 0)
        composite.setFragmentTexture(glow ? target.bright : target.color, index: 1)
        composite.setFragmentTexture(target.shadow, index: 2)
        composite.setFragmentBytes(uniforms, length: size, index: 0)
        composite.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        composite.endEncoding()
        let traced = quality.traces
        buffer.addCompletedHandler { [weak self] gpu in
            if gpu.status == .error {
                NSLog("Workshop Metal frame failed: %@", String(describing: gpu.error))
                // A quiet scene might never ask for another frame. Keep the
                // drawable and finish this one with raster lighting first.
                if traced {
                    Task { @MainActor [weak self] in
                        guard let self else { completion(); return }
                        self.traceUnavailable = true
                        var fallback = settings
                        fallback.quality = .high
                        if fallback.pass == .rays { fallback.pass = .beauty }
                        do {
                            try self.draw(list, lighting: lighting, theme: theme, side: side, camera: camera,
                                          settings: fallback, time: time, output: output,
                                          timing: timing, completion: completion)
                        } catch {
                            NSLog("Workshop raster retry failed: %@", String(describing: error))
                            completion()
                        }
                    }
                    return
                }
            } else {
                timing?((gpu.gpuEndTime-gpu.gpuStartTime)*1000)
            }
            completion()
        }
        buffer.commit()
    }

    private func diffuse(_ command: MTLCommandBuffer, target: StationTargets) throws {
        guard let encoder = command.makeComputeCommandEncoder() else { throw StationMetalLibrary.Failure.command }
        encoder.label = "Optical diffusion · quarter resolution"
        let w = target.bright.width, h = target.bright.height
        func dispatch(_ source: MTLTexture, _ dest: MTLTexture, axis: SIMD2<Float>? = nil) {
            encoder.setComputePipelineState(axis == nil ? library.bright : library.blur)
            encoder.setTexture(source, index: 0)
            encoder.setTexture(dest, index: 1)
            if var axis { encoder.setBytes(&axis, length: 8, index: 0) }
            encoder.dispatchThreads(.init(width: w, height: h, depth: 1),
                                    threadsPerThreadgroup: .init(width: 16, height: 8, depth: 1))
        }
        dispatch(target.color, target.bright)
        dispatch(target.bright, target.ping, axis: [1/Float(w),0])
        dispatch(target.ping, target.bright, axis: [0,1/Float(h)])
        encoder.endEncoding()
    }
}
