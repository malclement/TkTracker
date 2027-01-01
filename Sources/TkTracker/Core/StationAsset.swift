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
    case reef = "Reef"
    case orbit = "Orbit"
    case bakery = "Bakery"
    case atelier = "Atelier"
    case machiya = "Machiya"
    case tower = "Tower"
    case terrace = "Terrace"
    case annex = "Annex"
    case workstation = "Workstation"
    case people = "People"

    static let environments = allCases.filter { $0 != .workstation && $0 != .people }
    static let rooms = environments.filter { $0 != .annex && $0 != .terrace }

    enum Collection: String, CaseIterable {
        case work = "Workspaces"
        case home = "Home"
        case explore = "Explore"

        var rooms: [StationAsset] { StationAsset.rooms.filter { $0.collection == self } }
    }

    var collection: Collection {
        switch self {
        case .loft, .nook, .lodge, .atelier, .machiya: .home
        case .reef, .orbit, .bakery, .tower: .explore
        default: .work
        }
    }

    var extensionRoom: StationAsset {
        switch self {
        case .glasshouse, .harbor, .nook, .clockHall, .bakery, .atelier: .terrace
        default: .annex
        }
    }

    var title: String {
        switch self {
        case .clockHall: return "Clock Hall"
        case .studio: return "Sound Studio"
        case .loft: return "City Loft"
        case .nook: return "Garden Nook"
        case .reef: return "Reef Station"
        case .orbit: return "Orbit Lab"
        case .bakery: return "Corner Bakery"
        case .atelier: return "Painter’s Attic"
        case .machiya: return "Kyoto House"
        case .tower: return "Alchemy Tower"
        default: return rawValue
        }
    }

    var url: URL? {
        PricingCatalog.resourceURL(named: rawValue, extension: "usdz", subdirectory: "Station3D")
    }
}
