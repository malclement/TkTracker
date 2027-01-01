import Foundation

enum StationAsset: String, CaseIterable {
    case observatory = "Observatory"
    case clockHall = "ClockHall"
    case glasshouse = "Glasshouse"
    case archive = "Archive"
    case harbor = "Harbor"
    case lodge = "Lodge"
    case studio = "Studio"
    case loft = "Loft"
    case nook = "Nook"
    case terrace = "Terrace"
    case annex = "Annex"
    case workstation = "Workstation"
    case people = "People"

    static let environments = allCases.filter { $0 != .workstation && $0 != .people }
    static let rooms = environments.filter { $0 != .annex && $0 != .terrace }

    var extensionRoom: StationAsset {
        switch self {
        case .glasshouse, .harbor, .nook, .clockHall: .terrace
        default: .annex
        }
    }

    var title: String {
        switch self {
        case .clockHall: return "Clock Hall"
        case .studio: return "Sound Studio"
        case .loft: return "City Loft"
        case .nook: return "Garden Nook"
        default: return rawValue
        }
    }

    var url: URL? {
        PricingCatalog.resourceURL(named: rawValue, extension: "usdz", subdirectory: "Station3D")
    }
}
