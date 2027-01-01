import AppKit
import ImageIO

/// The roster and menu share one crop per 3D character, independent of how
/// many sessions are open. Scripts/StationArt/portraits.py renders the strip.
@MainActor
enum StationPeople {
    private static let portraits: [CGImage] = {
        guard let url = PricingCatalog.resourceURL(named: "Portraits", extension: "png", subdirectory: "Station3D"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let strip = CGImageSourceCreateImageAtIndex(source, 0, nil),
              strip.height > 0, strip.width.isMultiple(of: strip.height) else { return [] }
        let side = strip.height
        var cells = [CGImage]()
        for x in stride(from: 0, to: strip.width, by: side) {
            guard let cell = strip.cropping(to: CGRect(x: x, y: 0, width: side, height: side)) else { return [] }
            cells.append(cell)
        }
        return cells
    }()

    static func portrait(for agentID: String) -> CGImage {
        let index = StationActor.lookIndex(for: agentID)
        return portraits.indices.contains(index) ? portraits[index] : placeholder
    }

    // An unbundled executable can still show current work. This symbol is
    // part of macOS on every supported version and uses no Station resources.
    private static let placeholder = NSImage(systemSymbolName: "person.crop.circle.fill", accessibilityDescription: nil)!
        .cgImage(forProposedRect: nil, context: nil, hints: nil)!
}
