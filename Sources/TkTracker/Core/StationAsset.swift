import Foundation

enum StationAsset: String, CaseIterable {
    case observatory = "Observatory"
    case clockHall = "ClockHall"
    case glasshouse = "Glasshouse"
    case archive = "Archive"
    case workstation = "Workstation"
    case people = "People"

    var url: URL? {
        PricingCatalog.resourceURL(named: rawValue, extension: "usdz", subdirectory: "Station3D")
    }
}
