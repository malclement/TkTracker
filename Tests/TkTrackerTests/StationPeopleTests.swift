import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import TkTracker

@Suite("Station character art")
@MainActor
struct StationPeopleTests {
    private let sessions = ["studio", "design", "tests", "notes", "website", "api",
                            "auth", "schema", "review", "docs", "new"]

    /// Read the visible crop. A CGImage's data provider may reference its entire parent strip.
    private func pixels(_ image: CGImage) throws -> Data {
        let side = 70  // 35 pt at 2×
        let context = try #require(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                             bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return Data(bytes: try #require(context.data), count: side * side * 4)
    }

    @Test func bundledPortraitsMatchEveryCastMember() throws {
        let url = try #require(PricingCatalog.resourceURL(named: "Portraits", extension: "png", subdirectory: "Station3D"))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let strip = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let side = strip.height
        #expect(side >= 88) // The largest portrait is 44 points at 2×.
        #expect(strip.width == side * sessions.count)
        var faces = Set<Data>()
        for (index, session) in sessions.enumerated() {
            let id = WorkshopAgent.key(profile: "demo", source: .codex, session: session)
            #expect(StationActor.lookIndex(for: id) == index)
            let portrait = StationPeople.portrait(for: id)
            #expect(portrait.width == side && portrait.height == side)
            let cell = CGRect(x: index * side, y: 0, width: side, height: side)
            let expected = try #require(strip.cropping(to: cell))
            let face = try pixels(portrait)
            #expect(try face == pixels(expected))
            faces.insert(face)
        }
        #expect(faces.count == sessions.count)
    }

    @Test func liveAgentsReuseTheSamePortraitAsTheirRoomCharacter() {
        let portraits = sessions.map {
            StationPeople.portrait(for: WorkshopAgent.key(profile: "demo", source: .codex, session: $0))
        }
        for number in 0..<120 {
            let id = WorkshopAgent.key(profile: "work", source: .claude, session: "run-\(number)")
            let look = StationActor.lookIndex(for: id)
            #expect(StationPeople.portrait(for: id) === portraits[look])
        }
    }
}
