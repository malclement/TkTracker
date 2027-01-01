import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    /// Appearance-adaptive color; the palette is validated per mode, not auto-flipped.
    static func adaptive(
        light: UInt32, dark: UInt32,
        lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(hex: dark, alpha: darkAlpha)
                : NSColor(hex: light, alpha: lightAlpha)
        })
    }
}

/// Chart palette. Slot order Fable → Sonnet → Opus → Haiku → GPT is
/// load-bearing: it was chosen so adjacent stacked segments stay
/// CVD-distinguishable in both modes (validated: light worst adjacent ΔE 16.6,
/// dark 15.7; the GPT magenta ramp keeps CVD ΔE ≥ 12.3 against every step of
/// every other family in both modes — worst pairs 13.7 light / 12.3 dark — and
/// ≥ 54 at its Haiku stack boundary).
extension ModelFamily {
    // Stored once: dynamic NSColors compare by instance, and per-render allocation
    // would break both Color equality and the chart's foreground scale.
    private static let anchors: [ModelFamily: Color] = [
        .fable: .adaptive(light: 0x4A3AA7, dark: 0x9085E9),
        .sonnet: .adaptive(light: 0x1BAF7A, dark: 0x199E70),
        .opus: .adaptive(light: 0x2A78D6, dark: 0x3987E5),
        .haiku: .adaptive(light: 0xEDA100, dark: 0xC98500),
        .gpt: .adaptive(light: 0xAB247E, dark: 0xD966AC),
        .other: .adaptive(light: 0x898781, dark: 0x898781),
    ]

    var color: Color { Self.anchors[self] ?? Color.gray }
}

/// Per-model colors: hue = family, lightness = generation. The newest version of
/// a family takes the strongest step; older ones recede toward the surface. Every
/// ramp passed the ordinal palette validator (monotone lightness, ΔL ≥ 0.06 gaps,
/// ≥2:1 light-end contrast, single hue) in both modes, and family boundary pairs
/// in the stack keep CVD ΔE ≥ 49.
struct ModelColorScale {
    /// Steps per family, strongest (newest) first — light/dark validated separately.
    /// Stored constants so identical colors compare equal and scales stay stable.
    private static let ramps: [ModelFamily: [Color]] = [
        .fable: [
            .adaptive(light: 0x4A3AA7, dark: 0x9085E9),
            .adaptive(light: 0x6E61C8, dark: 0x7466C2),
            .adaptive(light: 0x9188DB, dark: 0x584D9B),
            .adaptive(light: 0xADA5E8, dark: 0x584D9B),
        ],
        .sonnet: [
            .adaptive(light: 0x128057, dark: 0x199E70),
            .adaptive(light: 0x1BAF7A, dark: 0x15825C),
            .adaptive(light: 0x4FC697, dark: 0x106847),
        ],
        .opus: [
            .adaptive(light: 0x1C5CAB, dark: 0x57A0F2),
            .adaptive(light: 0x2A78D6, dark: 0x3987E5),
            .adaptive(light: 0x5598E7, dark: 0x2568B6),
            .adaptive(light: 0x86B6EF, dark: 0x184F95),
        ],
        // Yellow can't go lighter and stay legible; older steps darken instead.
        .haiku: [
            .adaptive(light: 0xEDA100, dark: 0xC98500),
            .adaptive(light: 0xBE7E00, dark: 0xA76E00),
            .adaptive(light: 0x8F5D00, dark: 0x865800),
        ],
        // GPT (Codex) — magenta at OKLCH hue 345°, picked by maximizing the
        // worst CVD pair against the Anthropic families (rose at 0–10° collapses
        // into Sonnet green under deuteranopia; magenta keeps ΔE ≥ 12.3 vs
        // every family step in both modes and passes the ordinal ramp checks).
        .gpt: [
            .adaptive(light: 0xAB247E, dark: 0xD966AC),
            .adaptive(light: 0xC34A96, dark: 0xB95391),
            .adaptive(light: 0xD96DAE, dark: 0x9A4478),
            .adaptive(light: 0xED90C6, dark: 0x803764),
        ],
        .other: [
            .adaptive(light: 0x898781, dark: 0x898781),
            .adaptive(light: 0xA5A39C, dark: 0x6E6C66),
        ],
    ]

    static func ramp(for family: ModelFamily) -> [Color] {
        Self.ramps[family] ?? [ModelFamily.other.color]
    }

    private let colors: [String: Color]
    /// Short names in stack order (family, then version ascending).
    let orderedNames: [String]

    init(palette: [ModelPaletteEntry]) {
        var assigned: [String: Color] = [:]
        for (_, entries) in Dictionary(grouping: palette, by: \.family) {
            guard let family = entries.first?.family else { continue }
            let ramp = Self.ramp(for: family)
            // Newest version claims the strongest step; overflow shares the last
            // one. Name breaks version ties so assignment is deterministic.
            let ordered = entries.sorted {
                $0.version != $1.version ? $0.version > $1.version : $0.name < $1.name
            }
            for (index, entry) in ordered.enumerated() {
                assigned[entry.name] = ramp[min(index, ramp.count - 1)]
            }
        }
        colors = assigned
        orderedNames = palette.map(\.name)
    }

    func color(for name: String, family: ModelFamily = .other) -> Color {
        colors[name] ?? family.color
    }
}

enum Theme {
    /// App accent — the Fable violet.
    static let accent = Color.adaptive(light: 0x4A3AA7, dark: 0x9085E9)

    // Status ramp (reserved for state, never used as a series color).
    static let good = Color.adaptive(light: 0x0CA30C, dark: 0x0CA30C)
    static let warning = Color.adaptive(light: 0xFAB219, dark: 0xFAB219)
    static let serious = Color.adaptive(light: 0xEC835A, dark: 0xEC835A)
    static let critical = Color.adaptive(light: 0xD03B3B, dark: 0xD03B3B)

    /// How full is too full, for any "fraction of a limit" meter.
    ///
    /// One table so that a context-window gauge and a plan-allowance gauge can
    /// never disagree about what "nearly full" means — they previously escalated
    /// at 0.92 and 0.95 respectively, for no reason beyond being written on
    /// different days. `PlanGauge.isNearLimit` uses the same 0.8 boundary.
    enum FillLevel {
        case calm, notable, high, critical

        init(_ fraction: Double) {
            switch fraction {
            case ..<0.6: self = .calm
            case ..<0.8: self = .notable
            case ..<0.92: self = .high
            default: self = .critical
            }
        }
    }

    /// Status color for a fill fraction. `calm` is the only thing callers vary:
    /// a context gauge recedes to secondary text, an allowance gauge sits in the
    /// app accent until it starts mattering.
    static func fillColor(_ fraction: Double, calm: Color) -> Color {
        switch FillLevel(fraction) {
        case .calm: return calm
        case .notable: return warning
        case .high: return serious
        case .critical: return critical
        }
    }

    static func contextColor(_ fraction: Double) -> Color {
        fillColor(fraction, calm: .secondary)
    }

    // MARK: Surfaces

    /// Recessed canvas the dashboard cards sit on.
    static let canvas = Color(nsColor: .underPageBackgroundColor)
    static let rail = Color.adaptive(light: 0xF0EFF7, dark: 0x24232C)
    static let selection = Color.adaptive(light: 0xDDD8F5, dark: 0x423B63)
    static let chartInk = Color.adaptive(light: 0x55545F, dark: 0xC2C1CC)
    static let paper = Color.adaptive(light: 0xFFFFFF, dark: 0x1D1D20)
    static let sectionTitle = Font.system(size: 17, weight: .semibold)
    static let positiveText = Color.adaptive(light: 0x187143, dark: 0x76D6A4)
    static let increaseText = Color.adaptive(light: 0xA4461C, dark: 0xFFAE85)

    static let cardFill = Color.adaptive(light: 0xF7F7FA, dark: 0x27272B)
    static let cardStroke = Color.adaptive(
        light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.10)
    static let cardRadius: CGFloat = 12
    /// Recessed track behind gauge/meter fills.
    static let track = Color.adaptive(
        light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.09)

    // MARK: Type & ink

    /// Numeral face for metric values; rounded to sit well next to SF Pro text.
    static func metric(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Vertical sheen for gauge and meter fills; flat chart series stay flat.
    static func gaugeFill(_ color: Color) -> LinearGradient {
        LinearGradient(
            colors: [color, color.opacity(0.72)],
            startPoint: .top, endPoint: .bottom
        )
    }
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(Theme.cardFill)
            )
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardBackground(padding: padding))
    }
}
