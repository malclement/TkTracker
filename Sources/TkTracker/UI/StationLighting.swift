import Foundation
import Metal
import simd

enum StationQuality: String, CaseIterable, Codable {
    case automatic, performance, high, ultra, cinematic

    func resolved(fastGPU: Bool, lowPower: Bool, rayTracing: Bool) -> Self {
        switch self {
        case .automatic: return fastGPU && !lowPower ? .high : .performance
        case .ultra, .cinematic: return rayTracing ? self : .high
        default: return self
        }
    }

    var shadowSize: Int {
        switch self {
        case .performance: return 1024
        case .cinematic: return 3072
        default: return 2048
        }
    }
    var samples: Int { self == .performance ? 1 : 4 }
    var traces: Bool { self == .ultra || self == .cinematic }
    var budget: Float {
        switch self {
        case .performance: return 0
        case .ultra: return 2
        case .cinematic: return 3
        default: return 1
        }
    }
}

enum StationMood: String, CaseIterable, Codable {
    case authored, daylight, golden, overcast, night
    var title: String {
        switch self {
        case .authored: return "Room lighting"
        case .golden: return "Golden hour"
        case .night: return "Moonlight"
        default: return rawValue.capitalized
        }
    }
}

enum StationPass: String, CaseIterable {
    case beauty, albedo, normals, roughness, metallic, material, direct, indirect, occlusion,
         shadow, shadowMap, emission, reflection, depth, complexity, atmosphere, exposure, rays
    var id: Float { Float(Self.allCases.firstIndex(of: self) ?? 0) }
}

struct StationRenderSettings: Equatable {
    var quality: StationQuality = .automatic
    var mood: StationMood = .authored
    var exposure: Float = 0
    var indirect: Float = 1
    var bloom = true
    var shafts = true
    var shadows = true
    var pass: StationPass = .beauty

    static func canTrace(_ device: MTLDevice) -> Bool {
        device.supportsRaytracing && device.supportsRaytracingFromRender && device.supportsFamily(.apple9)
    }

    func resolved(on device: MTLDevice) -> StationQuality {
        quality.resolved(fastGPU: device.supportsFamily(.apple7),
                         lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
                         rayTracing: Self.canTrace(device))
    }
}

// One exposure and illuminant set per room. Coordinates are in metres, with
// the open side facing +Z. Radiance values are linear, relative to diffuse white.
struct StationLighting {
    typealias V = SIMD3<Float>
    var sun: V
    var radiance: V
    var sky: V
    var floor: V
    var exterior: V
    var haze: Float
    var practical: Float
    var softness: Float

    init(theme: StationAsset, mood: StationMood) {
        let scene: StationMood
        switch (mood, theme) {
        case (.authored, .glasshouse): scene = .daylight
        case (.authored, .archive): scene = .night
        case (.authored, _): scene = .golden
        default: scene = mood
        }
        switch scene {
        case .night:
            sun = [0.34, 0.79, -1]
            radiance = [0.82, 1.28, 2.65]
            sky = [0.27, 0.35, 0.62]
            floor = [0.24, 0.135, 0.18]
            exterior = theme == .archive ? [0.95, 1.07, 1.45] : [0.15, 0.28, 0.64]
            haze = 0.052
            practical = 1.7
            softness = 0.026
        case .daylight:
            sun = [-0.48, 1.12, -1]
            radiance = [4.1, 3.64, 2.55]
            sky = [0.57, 0.75, 0.88]
            floor = [0.31, 0.32, 0.24]
            exterior = [1.32, 1.50, 1.55]
            haze = 0.075
            practical = 0.46
            softness = 0.018
        case .overcast:
            sun = [-0.3, 0.96, -1]
            radiance = [0.58, 0.71, 0.93]
            sky = [0.67, 0.79, 0.94]
            floor = [0.37, 0.35, 0.39]
            exterior = [0.86, 1.10, 1.42]
            haze = 0.038
            practical = 1.1
            softness = 0.065
        default:
            let hall = theme == .clockHall
            sun = hall ? [-0.58, 0.76, -1] : [-0.46, 0.62, -1]
            radiance = hall ? [3.7, 1.98, 1.07] : [4.1, 2.19, 1.04]
            sky = hall ? [0.49, 0.49, 0.70] : [0.49, 0.48, 0.73]
            floor = [0.39, 0.23, 0.23]
            exterior = [1.58, 1.29, 1.23]
            haze = hall ? 0.085 : 0.108
            practical = 1.0
            softness = 0.019
        }
        sun = simd_normalize(sun)
    }

    struct Light {
        var centre: SIMD4<Float>
        var energy: SIMD4<Float>
        var normal: SIMD4<Float>

        init(_ at: V, _ color: V, range: Float, radius: Float, normal: V = .zero) {
            centre = SIMD4(at, range)
            energy = SIMD4(color, radius)
            self.normal = SIMD4(normal, 0)
        }
    }

    func fixtures(_ theme: StationAsset) -> [Light] {
        let color = V(1, 0.395, 0.113) * practical
        switch theme {
        case .archive:
            return [-0.895, 0.892].map { Light([$0, 1.31, -1.473], color * 0.52, range: 2.34, radius: 0.19) }
        case .glasshouse:
            return [-1.908, 1.908].map { Light([$0, 2.196, -1.454], color * 0.32, range: 2.0, radius: 0.20) }
        case .clockHall:
            return [Light([1.715, 1.258, -1.33], color * 0.72, range: 2.15, radius: 0.18)]
        case .observatory:
            return [Light([-2.516, 1.207, -0.55], color * 0.73, range: 1.88, radius: 0.18)]
        default: return []
        }
    }
}
