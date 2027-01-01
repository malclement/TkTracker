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

enum StationPass: String, CaseIterable, Codable {
    case beauty, albedo, normals, roughness, metallic, material, direct, indirect, occlusion,
         shadow, shadowMap, emission, reflection, depth, complexity, atmosphere, exposure, rays
    var id: Float { Float(Self.allCases.firstIndex(of: self) ?? 0) }
}

struct StationRenderSettings: Hashable, Codable {
    enum CodingKeys: CodingKey { case quality, mood, exposure, indirect, bloom, shafts, shadows, decorMotion }
    var quality: StationQuality = .automatic
    var mood: StationMood = .authored
    var exposure: Float = 0
    var indirect: Float = 1
    var bloom = true
    var shafts = true
    var shadows = true
    var decorMotion = true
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
        case (.authored, .glasshouse), (.authored, .harbor), (.authored, .nook), (.authored, .bakery): scene = .daylight
        case (.authored, .atelier): scene = .daylight
        case (.authored, .orbit), (.authored, .reef), (.authored, .tower), (.authored, .machiya): scene = .night
        case (.authored, .archive), (.authored, .loft), (.authored, .studio): scene = .night
        case (.authored, .lodge): scene = .overcast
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
        if mood == .authored {
            switch theme {
            case .atelier:
                sky = [0.63, 0.72, 0.85]
                floor = [0.43, 0.30, 0.19]
                radiance = [3.47, 3.11, 2.26]
                sun = [-0.62, 0.85, -1]
                exterior = [1.25, 1.33, 1.39]
            case .machiya:
                sky = [0.25, 0.32, 0.58]
                exterior = [0.95, 1.09, 1.37]
                radiance = [0.76, 1.06, 2.06]
                sun = [-0.29, 0.94, -1]
                softness = 0.06
                haze = 0.036
            case .tower:
                sky = [0.38, 0.27, 0.63]
                floor = [0.26, 0.14, 0.26]
                exterior = [1.21, 0.97, 1.48]
                radiance = [1.36, 1.02, 2.65]
                sun = [0.04, 0.71, -1]
                haze = 0.095
            case .reef:
                // Cool water and warm pressure lamps. Keep the faces neutral.
                sky = [0.20, 0.53, 0.66]
                floor = [0.14, 0.27, 0.32]
                exterior = [0.98, 1.24, 1.43]
                radiance = [0.60, 2.67, 3.40]
                sun = [-0.28, 1.27, -1]
                softness = 0.046
                haze = 0.112
            case .orbit:
                sky = [0.28, 0.39, 0.67]
                floor = [0.21, 0.22, 0.32]
                exterior = [1.01, 1.14, 1.38]
                radiance = [2.26, 2.69, 3.42]
                sun = [-0.51, 0.58, -1]
                softness = 0.008
                haze = 0.015
            case .bakery:
                sky = [0.66, 0.65, 0.74]
                radiance = [3.7, 2.67, 1.78]
                sun = [-0.35, 0.73, -1]
                practical = 0.88
            case .studio:
                sky = [0.26, 0.26, 0.60]
                radiance = [0.89, 0.47, 1.91]
                exterior = [1.32, 1.14, 1.52]
                sun = [-0.16, 0.74, -1]
            case .harbor:
                sun = [0.34, 0.89, -1]
            case .lodge:
                sky = [0.41, 0.49, 0.76]
                floor = [0.43, 0.21, 0.17]
                radiance = [1.22, 1.44, 2.34]
                exterior = [0.91, 1.05, 1.47]
                softness = 0.025
            case .loft:
                sky = [0.26, 0.30, 0.53]
                exterior = [0.91, 1.15, 1.46]
                radiance = [0.47, 0.81, 1.54]
                softness = 0.052
            default: break
            }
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

    func fixtures(_ theme: StationAsset, size: StationRoomSize = .standard, side: StationAsset? = nil, time: Float = 0) -> [Light] {
        let scale = size.scale
        var lights = fixturesForRoom(theme)
        if theme == .lodge || theme == .bakery {
            let flame: Float = 1 + 0.095 * sin(time * 6.1) + 0.045 * sin(time * 12.7)
            lights[0].energy *= SIMD4(flame, flame, flame, 1)
        }
        if theme == .tower { lights[0].centre.y += 0.069 * sin(time * 1.76) }
        if size == .compact {
            for i in lights.indices {
                lights[i].centre *= scale
                let flux = scale * scale
                lights[i].energy *= SIMD4(flux, flux, flux, scale)
            }
        } else if size == .spacious {
            let glow = V(1,0.44,0.15) * practical
            if (side ?? theme.extensionRoom) == .annex {
                lights.append(Light([3.325,2.025,-1.13], glow * 0.81, range: 2.45, radius: 0.2))
                lights.append(Light([4.745,2.235,-1.13], glow * 0.89, range: 2.45, radius: 0.2))
            } else {
                lights.append(Light([4.60 + 0.725 * sin(time * 1.75) * 0.056,2.065,-1.40],
                                    glow * 0.54, range: 1.85, radius: 0.17))
            }
        }
        return lights
    }

    private func fixturesForRoom(_ theme: StationAsset) -> [Light] {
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
        case .harbor:
            return [Light([-2.59, 1.02, 1.37], color * 0.72, range: 1.75, radius: 0.23)]
        case .lodge:
            return [Light([1.83,0.62,-1.17], V(1,0.26,0.048)*1.3, range: 2.8, radius: 0.42),
                    Light([-2.38,1.78,1.47], color * 0.65, range: 2.15, radius: 0.23)]
        case .studio:
            return [Light([-1.84,2.30,-1.55], [0.04,0.99,1.86], range: 2.6, radius: 0.36),
                    Light([1.84,2.30,-1.55], [2.4,0.06,0.68], range: 2.6, radius: 0.36),
                    Light([0,1.06,-1.27], [0.02,0.37,0.29], range: 1.4, radius: 0.23)]
        case .loft:
            return [Light([-1.922,1.604,-1.47], color * 0.90, range: 2.45, radius: 0.28),
                    Light([-2.552,1.094,1.10], color * 0.3, range: 1.35, radius: 0.15)]
        case .nook:
            return [Light([-2.505,1.68,1.087], color * 0.63, range: 1.8, radius: 0.17)]
        case .reef:
            return [-2.414, 2.414].map { Light([Float($0),1.04,-1.35], color*0.36, range: 1.67, radius: 0.16) }
                + [Light([-2.46,2.135,1.23], color*0.59, range: 2.1, radius: 0.21)]
        case .orbit:
            return [Light([-2.36,2.37,-0.315], [0.66,1.18,1.71], range: 2.45, radius: 0.3),
                    Light([-1.22,0.76,-1.26], [0.06,0.45,0.74], range: 1.7, radius: 0.37),
                    Light([2.35,1.77,-1.34], color * 0.39, range: 2.0, radius: 0.2)]
        case .bakery:
            return [Light([2.12,1.38,-1.23], [1.44,0.33,0.042], range: 1.55, radius: 0.3),
                    Light([-2.23,1.992,-1.345], color * 0.74, range: 1.35, radius: 0.2)]
        case .atelier:
            return [Light([-2.248,2.094,-1.329], color * 0.86, range: 1.55, radius: 0.24)]
        case .machiya:
            return [Light([2.414,1.961,-1.383], color * 0.58, range: 2.3, radius: 0.23),
                    Light([1.894,2.212,-1.417], color * 0.49, range: 2.2, radius: 0.23),
                    Light([-2.46,1.058,1.284], color * 0.7, range: 2.30, radius: 0.24),
                    Light([-2.60,1.735,0.019], color * 0.29, range: 1.8, radius: 0.61)]
        case .tower:
            return [Light([-1.57,1.53,-1.20], [0.04,0.96,0.82], range: 1.56, radius: 0.39),
                    Light([1.73,1.14,-1.16], [1.36,0.15,0.39], range: 1.85, radius: 0.31),
                    Light([-2.32,1.15,1.17], color * 0.67, range: 2.0, radius: 0.2)]
        default: return []
        }
    }
}
