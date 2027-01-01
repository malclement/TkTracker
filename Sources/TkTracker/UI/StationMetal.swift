import Foundation
import Metal
import simd

/// Geometry, baked light and compiled pipeline states outlive individual views.
/// A renderer owns its attachments and pose data. The live view and the serial
/// project photographer never share writable GPU memory.
final class StationMetalLibrary: @unchecked Sendable {
    enum Failure: Error { case unavailable, command, missingFunction(String), badFrame }
    let device: MTLDevice
    let geometry: StationGeometry
    let queue: MTLCommandQueue
    let depth: MTLDepthStencilState
    let shadow, contact, raster, sampled, output: MTLRenderPipelineState
    let trace: MTLRenderPipelineState?
    let vertices: MTLComputePipelineState?
    let bright, blur: MTLComputePipelineState

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let url = PricingCatalog.resourceURL(named: "Station", extension: "metal", subdirectory: "Station3D")
        else { throw Failure.unavailable }
        self.device = device
        self.queue = queue
        let dd = MTLDepthStencilDescriptor()
        dd.depthCompareFunction = .lessEqual
        dd.isDepthWriteEnabled = true
        guard let depth = device.makeDepthStencilState(descriptor: dd) else { throw Failure.unavailable }
        self.depth = depth
        let source = try String(contentsOf: url, encoding: .utf8)
        func compile(_ traces: Bool) throws -> MTLLibrary {
            let options = MTLCompileOptions()
            options.preprocessorMacros = ["TRACE": NSNumber(value: traces)]
            return try device.makeLibrary(source: source, options: options)
        }
        let library = try compile(false)
        func pipeline(_ lib: MTLLibrary, _ vertex: String, _ fragment: String?, _ format: MTLPixelFormat,
                      samples: Int = 1, depth: Bool = true) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = fragment ?? "Window shadow"
            descriptor.vertexFunction = lib.makeFunction(name: vertex)
            descriptor.fragmentFunction = fragment.flatMap { lib.makeFunction(name: $0) }
            descriptor.colorAttachments[0].pixelFormat = format
            if format == .r8Unorm {
                let channel = descriptor.colorAttachments[0]!
                channel.isBlendingEnabled = true
                channel.sourceRGBBlendFactor = .zero
                channel.destinationRGBBlendFactor = .sourceColor
            }
            descriptor.depthAttachmentPixelFormat = depth ? .depth32Float : .invalid
            descriptor.rasterSampleCount = samples
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        func compute(_ lib: MTLLibrary, _ name: String) throws -> MTLComputePipelineState {
            guard let function = lib.makeFunction(name: name) else { throw Failure.missingFunction(name) }
            return try device.makeComputePipelineState(function: function)
        }
        shadow = try pipeline(library, "shadowVertex", nil, .invalid)
        contact = try pipeline(library, "contactVertex", "contactFragment", .r8Unorm, depth: false)
        raster = try pipeline(library, "sceneVertex", "illuminate", .rgba16Float)
        let samples = device.supportsTextureSampleCount(4) ? 4 : 1
        sampled = try pipeline(library, "sceneVertex", "illuminate", .rgba16Float, samples: samples)
        output = try pipeline(library, "fullScreen", "composite", .bgra8Unorm, depth: false)
        bright = try compute(library, "brightPass")
        blur = try compute(library, "diffuseGlow")
        // A missing RT feature or compiler must never disable the raster path.
        if StationRenderSettings.canTrace(device), let lib = try? compile(true),
           let draw = try? pipeline(lib, "sceneVertex", "illuminate", .rgba16Float, samples: samples),
           let prepare = try? compute(lib, "rayVertices") {
            trace = draw
            vertices = prepare
        } else {
            trace = nil
            vertices = nil
        }
        geometry = try StationGeometry(device: device)
    }
}

final class StationTargets {
    struct Key: Equatable { let width, height, samples, shadow: Int }
    let key: Key
    let depth, shadow, footprint, color, bright, ping: MTLTexture
    let msaa: MTLTexture?

    init(device: MTLDevice, key: Key) throws {
        self.key = key
        func texture(_ label: String, _ format: MTLPixelFormat, _ w: Int, _ h: Int,
                     samples: Int = 1, transient: Bool = false, compute: Bool = false) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            d.textureType = samples > 1 ? .type2DMultisample : .type2D
            d.sampleCount = samples
            d.storageMode = transient && device.supportsFamily(.apple1) ? .memoryless : .private
            d.usage = compute ? [.shaderWrite, .shaderRead] : transient ? .renderTarget : [.shaderRead, .renderTarget]
            guard let image = device.makeTexture(descriptor: d) else { throw StationGeometry.Failure.allocation }
            image.label = label
            return image
        }
        footprint = try texture("Movable contact visibility", .r8Unorm, 768, 512)
        shadow = try texture("Sun depth", .depth32Float, key.shadow, key.shadow)
        depth = try texture("View depth", .depth32Float, key.width, key.height, samples: key.samples, transient: true)
        color = try texture("Scene linear", .rgba16Float, key.width, key.height)
        msaa = key.samples > 1 ? try texture("Tile color", .rgba16Float, key.width, key.height,
                                             samples: key.samples, transient: true) : nil
        bright = try texture("Highlights", .rgba16Float, max(1,key.width/4), max(1,key.height/4), compute: true)
        ping = try texture("Horizontal diffusion", .rgba16Float, bright.width, bright.height, compute: true)
    }
}

/// Single level for the bounded room. Refit in place while the same triangles
/// move. A kit change (including screen power) invalidates the topology.
final class StationRays {
    let positions, scratch: MTLBuffer
    let descriptor: MTLPrimitiveAccelerationStructureDescriptor
    let structure: MTLAccelerationStructure
    let vertices: Int
    var built = false

    init(device: MTLDevice, vertices: Int) throws {
        self.vertices = vertices
        guard let p = device.makeBuffer(length: vertices * 12, options: .storageModePrivate) else {
            throw StationGeometry.Failure.allocation
        }
        positions = p
        let triangles = MTLAccelerationStructureTriangleGeometryDescriptor()
        triangles.vertexBuffer = p
        triangles.vertexFormat = .float3
        triangles.vertexStride = 12
        triangles.triangleCount = vertices / 3
        triangles.opaque = true
        descriptor = MTLPrimitiveAccelerationStructureDescriptor()
        descriptor.usage = [.refit, .preferFastBuild]
        descriptor.geometryDescriptors = [triangles]
        let sizes = device.accelerationStructureSizes(descriptor: descriptor)
        guard let structure = device.makeAccelerationStructure(size: sizes.accelerationStructureSize),
              let scratch = device.makeBuffer(length: max(sizes.buildScratchBufferSize, sizes.refitScratchBufferSize),
                                              options: .storageModePrivate) else { throw StationGeometry.Failure.allocation }
        self.structure = structure
        self.scratch = scratch
    }

    func encode(_ buffer: MTLCommandBuffer, library: StationMetalLibrary, references: MTLBuffer, poses: MTLBuffer, time: Float) throws {
        guard let pipeline = library.vertices, let compute = buffer.makeComputeCommandEncoder() else {
            throw StationMetalLibrary.Failure.command
        }
        compute.label = "Pose triangles"
        compute.setComputePipelineState(pipeline)
        compute.setBuffer(library.geometry.faces, offset: 0, index: 0)
        compute.setBuffer(references, offset: 0, index: 1)
        compute.setBuffer(poses, offset: 0, index: 2)
        compute.setBuffer(positions, offset: 0, index: 3)
        var clock = time
        compute.setBytes(&clock, length: 4, index: 4)
        compute.dispatchThreads(MTLSize(width: vertices, height: 1, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 128, height: 1, depth: 1))
        compute.endEncoding()
        guard let accel = buffer.makeAccelerationStructureCommandEncoder() else { throw StationMetalLibrary.Failure.command }
        if built {
            accel.refit(sourceAccelerationStructure: structure, descriptor: descriptor, destinationAccelerationStructure: nil,
                        scratchBuffer: scratch, scratchBufferOffset: 0)
        } else {
            accel.build(accelerationStructure: structure, descriptor: descriptor, scratchBuffer: scratch, scratchBufferOffset: 0)
            built = true
        }
        accel.endEncoding()
    }
}
