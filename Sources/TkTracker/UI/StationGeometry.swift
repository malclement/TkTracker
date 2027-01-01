import Foundation
import ImageIO
import Metal
import simd

/// A compact stream of Blender faces. There are four vertices, a light chart
/// rectangle, a swatch and four material bytes per face. No vertex descriptors
/// or platform-dependent Swift structure padding cross the file boundary.
struct StationGeometry {
    static let stride = 72
    struct Part: Equatable {
        let start: Int
        let count: Int
    }
    enum Failure: Error { case missing(String), malformed(String), allocation }

    let faces: MTLBuffer
    let parts: [String: Part]
    let maps: [StationAsset: MTLTexture]
    let volumes: [StationAsset: MTLTexture]

    static func decode(_ source: Data, into bytes: inout Data, parts: inout [String: Part],
                       asset: StationAsset) throws {
        let error = Failure.malformed(asset.rawValue)
        guard source.count >= 8, source.prefix(4) == Data("TKQ1".utf8) else { throw error }
        func integer(at offset: Int) -> Int {
            Int(source.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self)) })
        }
        let groups = integer(at: 4)
        guard 1...512 ~= groups else { throw error }
        var cursor = 8
        let first = bytes.count / stride
        for _ in 0..<groups {
            guard cursor + 36 <= source.count,
                  let name = String(bytes: source[cursor..<(cursor + 32)].prefix { $0 != 0 }, encoding: .ascii),
                  !name.isEmpty else { throw error }
            let count = integer(at: cursor + 32)
            cursor += 36
            let end = cursor + count * stride
            guard count > 0, end <= source.count else { throw error }
            if asset == .people || asset == .workstation {
                guard parts[name] == nil else { throw error }
                parts[name] = Part(start: bytes.count / stride, count: count)
            }
            bytes.append(source[cursor..<end])
            cursor = end
        }
        guard cursor == source.count, bytes.count / stride < (1 << 20) else { throw error }
        if asset != .people && asset != .workstation {
            parts[asset.rawValue] = Part(start: first, count: bytes.count / stride - first)
        }
    }

    init(device: MTLDevice) throws {
        var stream = Data(), parts = [String: Part](), maps = [StationAsset: MTLTexture]()
        var volumes = [StationAsset: MTLTexture]()
        for asset in StationAsset.allCases {
            guard let url = PricingCatalog.resourceURL(named: asset.rawValue, extension: "quads", subdirectory: "Station3D")
            else { throw Failure.missing(asset.rawValue) }
            try Self.decode(Data(contentsOf: url), into: &stream, parts: &parts, asset: asset)
            if asset != .people && asset != .workstation, let part = parts[asset.rawValue] {
                let rows = try Self.usedRows(in: stream, part: part, asset: asset)
                let light = try Self.loadMap(asset, rows: rows, device: device)
                maps[asset] = light.atlas
                volumes[asset] = light.volume
            }
        }
        guard let buffer = stream.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count) })
        else { throw Failure.allocation }
        buffer.label = "Workshop surface library"
        faces = buffer
        self.parts = parts
        self.maps = maps
        self.volumes = volumes
    }

    // The baker packs charts from the top of a virtual 1024² page. Keep
    // both dilation rows below the last texel and the reserved probe rows.
    // Derive occupancy from UVs, not pixel values (black is valid irradiance).
    private static func usedRows(in stream: Data, part: Part, asset: StationAsset) throws -> Int {
        try stream.withUnsafeBytes { bytes in
            var last: Float = 0
            for index in part.start..<(part.start + part.count) {
                let bottom = bytes.loadUnaligned(fromByteOffset: index * Self.stride + 60, as: Float.self)
                guard (0...1).contains(bottom) else { throw Failure.malformed(asset.rawValue) }
                last = max(last, bottom)
            }
            let rows = max(5, Int((last * 1024).rounded(.up)) + 2)
            return min(1024, ((rows + 31) / 32) * 32)
        }
    }

    private static func loadMap(_ asset: StationAsset, rows: Int, device: MTLDevice) throws -> (atlas: MTLTexture, volume: MTLTexture) {
        // Straight, linear RGB is reflected irradiance, alpha is visibility.
        // Drawing through a CGContext would premultiply the two quantities.
        guard let url = PricingCatalog.resourceURL(named: asset.rawValue, extension: "png", subdirectory: "Station3D"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.bitsPerComponent == 8, image.bitsPerPixel == 32, image.alphaInfo == .last,
              image.width == 1024, image.height == 1024, let data = image.dataProvider?.data,
              CFDataGetLength(data) >= image.bytesPerRow * image.height, let base = CFDataGetBytePtr(data)
        else { throw Failure.malformed(asset.rawValue + ".png") }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: image.width,
                                                           height: rows, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        guard let map = device.makeTexture(descriptor: desc) else { throw Failure.allocation }
        map.label = asset.rawValue + " · irradiance and visibility"
        map.replace(region: MTLRegionMake2D(0, 0, image.width, rows), mipmapLevel: 0,
                    withBytes: base, bytesPerRow: image.bytesPerRow)
        // The first four reserved rows hold diffuse transport through the
        // working area. Lay out four tightly packed 3D slabs once, on load.
        let grid = MTLTextureDescriptor()
        grid.textureType = .type3D
        grid.pixelFormat = .rgba8Unorm
        grid.width = 14
        grid.height = 6
        grid.depth = 9 * 4
        grid.storageMode = .shared
        grid.usage = .shaderRead
        guard let volume = device.makeTexture(descriptor: grid) else { throw Failure.allocation }
        volume.label = asset.rawValue + " · diffuse volume"
        for lobe in 0..<4 {
            volume.replace(region: MTLRegionMake3D(0, 0, lobe * 9, 14, 6, 9), mipmapLevel: 0, slice: 0,
                           withBytes: base.advanced(by: (1+lobe) * image.bytesPerRow),
                           bytesPerRow: 14 * 4, bytesPerImage: 14 * 6 * 4)
        }
        return (map, volume)
    }
}

/// A pose changes matrices only. Rebuild the face reference buffer solely on
/// roster/kit changes, including screen power and entering/leaving the chair.
struct StationDrawList {
    var parts = [StationGeometry.Part]()
    var transforms = [simd_float4x4]()
    var lights = [StationLighting.Light]()
    var contacts = [SIMD4<Float>]()
    let geometry: StationGeometry

    mutating func add(_ name: String, _ matrix: simd_float4x4 = matrix_identity_float4x4) throws {
        guard let part = geometry.parts[name] else { throw StationGeometry.Failure.missing(name) }
        parts.append(part)
        transforms.append(matrix)
    }

    mutating func workstation(_ base: simd_float4x4, chair: simd_float4x4, active: Bool) throws {
        for name in ["Desk", "Keyboard", "Display", "Accessories", "DesktopCactus"] { try add(name, base) }
        try add("Chair", chair)
        let s = simd_length(base.columns.0)
        let table = base * SIMD4<Float>(0, 0, 0.80, 1)
        contacts.append([table.x, table.z, 1.16 * s, 0.62])
        for x: Float in [-0.728, 0.728] {
            for z: Float in [0.501, 1.111] {
                let leg = base * SIMD4<Float>(x,0,z,1)
                contacts.append([leg.x, leg.z, 0.153 * s, 0.77])
            }
        }
        for wheel in 0..<5 {
            let a = (Float(wheel)+0.5) * 2 * .pi / 5
            let foot = chair * SIMD4<Float>(0.27*sin(a),0,-0.27*cos(a),1)
            contacts.append([foot.x,foot.z,0.12 * s,0.7])
        }
        contacts.append([chair.columns.3.x, chair.columns.3.z, 0.34 * s, 0.46])
        if active {
            try add("ScreenContent", base)
            let screen = base * SIMD4<Float>(0, 1.21, 0.905, 1)
            let facing = -base.columns.2 / s
            lights.append(.init([screen.x, screen.y, screen.z], SIMD3<Float>(0.12, 0.58, 0.90) * (0.25 * s * s),
                                range: 1.18 * s, radius: 0.26 * s, normal: [facing.x, facing.y, facing.z]))
        }
    }
}
