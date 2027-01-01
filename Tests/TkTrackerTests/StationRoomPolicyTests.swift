import Foundation
import Testing
@testable import TkTracker

@Suite("Station room selection")
struct StationRoomPolicyTests {
    private let office = "/Projects/Example"
    private let personal = "/Projects/private-repositories/Garden"
    private let calendar: Calendar = {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        return utc
    }()

    // The Foundation reference date is Monday, 1 January 2001 at midnight UTC.
    private func time(_ hour: Int, _ minute: Int = 0, daysLater: Int = 0) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(((daysLater * 24 + hour) * 60 + minute) * 60))
    }

    @Test func customHomePairPreservesPinsAndEarlierSettings() throws {
        let earlier = StationRoomPolicy(start: 610, pinned: ["live": "Reef"])
        let data = try JSONEncoder().encode(earlier)
        var policy = try JSONDecoder().decode(StationRoomPolicy.self, from: data)
        #expect(policy.start == 610 && policy.home(daytime: true) == .nook)
        #expect(policy.home(daytime: false) == .loft)
        policy.dayHome = "Atelier"
        policy.nightHome = "Machiya"
        policy = try JSONDecoder().decode(StationRoomPolicy.self, from: JSONEncoder().encode(policy))
        func theme(_ hour: Int, _ path: String?) -> StationAsset {
            policy.resolve(path: path, occupants: [], selected: nil, standard: .archive,
                           date: time(hour), calendar: calendar).theme
        }
        #expect(theme(6, office) == .machiya)
        #expect(theme(7, office) == .atelier)
        #expect(theme(10, office) == .atelier)
        #expect(theme(11, office) == .archive)
        #expect(theme(11, personal) == .atelier)
        #expect(theme(18, personal) == .machiya)
        #expect(theme(18, nil) == .reef)
        policy.dayHome = "Workstation"
        policy.nightHome = "missing"
        #expect(theme(8, personal) == .nook && theme(19, personal) == .loft)
    }

    @Test func weekdayAndHomeOfficeBoundaries() {
        var policy = StationRoomPolicy()
        func room(_ date: Date) -> StationRoomPolicy.Decision {
            policy.resolve(path: office, occupants: [], selected: nil, standard: .lodge,
                           date: date, calendar: calendar)
        }
        #expect(room(time(6, 59)) == .init(theme: .loft, reason: .offHours))
        #expect(room(time(7)).theme == .nook)
        #expect(room(time(8, 59)).theme == .nook)
        #expect(room(time(9)) == .init(theme: .lodge, reason: .office))
        #expect(room(time(17, 59, daysLater: 4)).theme == .lodge)
        #expect(room(time(18)).theme == .loft)
        #expect(room(time(12, daysLater: 5)).theme == .nook)
        policy.enabled = false
        #expect(room(time(23)).theme == .lodge)
    }

    @Test func overnightShiftBelongsToTheWeekdayItStartedOn() {
        let saturday = StationRoomPolicy(start: 22 * 60 + 15, end: 6 * 60 + 30, days: [7])
        func working(_ days: Int, _ h: Int, _ m: Int) -> Bool {
            saturday.atWork(time(h, m, daysLater: days), calendar: calendar)
        }
        #expect(!working(5, 6, 29))
        #expect(!working(5, 22, 14))
        #expect(working(5, 22, 15))
        #expect(working(6, 0, 0))
        #expect(working(6, 6, 29))
        #expect(!working(6, 6, 30))
        #expect(!working(6, 22, 15))
    }

    @Test func privateDirectoryRequiresAWholeComponentAndAllowsBothOverrides() {
        var policy = StationRoomPolicy(enabled: false)
        #expect(policy.isPrivate(personal))
        #expect(!policy.isPrivate("/Projects/private-repositories-old/Garden"))
        policy.privateProjects[StationRoomPolicy.key(personal)] = false
        policy.privateProjects[StationRoomPolicy.key(office)] = true
        #expect(!policy.isPrivate(personal + "/"))
        #expect(policy.isPrivate(office))
        let room = policy.resolve(path: office, occupants: [], selected: personal, standard: .studio,
                                  date: time(19), calendar: calendar)
        #expect(room == .init(theme: .loft, reason: .personal))
    }

    @Test func pinsOverrideAutomaticChoicesAndStayInTheirOwnScope() {
        var policy = StationRoomPolicy()
        let key = StationRoomPolicy.key(personal)
        policy.pinned[StationRoomPolicy.key(nil)] = StationAsset.studio.rawValue
        func room(_ path: String?) -> StationRoomPolicy.Decision {
            policy.resolve(path: path, occupants: [personal], selected: personal, standard: .observatory,
                           date: time(23), calendar: calendar)
        }
        let gallery: Set<StationAsset> = [.observatory, .archive, .clockHall, .glasshouse, .harbor,
                                          .lodge, .studio, .nook, .loft, .bakery, .orbit, .reef,
                                          .machiya, .atelier, .tower]
        #expect(Set(StationAsset.rooms) == gallery)
        for theme in gallery {
            policy.pinned[key] = theme.rawValue
            #expect(room(personal) == .init(theme: theme, reason: .fixed))
        }
        #expect(room(nil) == .init(theme: .studio, reason: .fixed))
        for invalid in ["Unknown", StationAsset.people.rawValue, StationAsset.workstation.rawValue] {
            policy.pinned[key] = invalid
            #expect(room(personal) == .init(theme: .loft, reason: .personal))
        }
    }

    @Test func roomCollectionsFitTwoRowsAndNeverShowAccessories() {
        let collections = StationAsset.Collection.allCases.map(\.rooms)
        #expect(collections.allSatisfy { (1...6).contains($0.count) })
        let rooms = collections.flatMap { $0 }
        #expect(Set(rooms) == Set(StationAsset.rooms))
        #expect(Set(rooms).count == rooms.count)
        #expect(!rooms.contains(.annex) && !rooms.contains(.terrace))
        #expect(StationAsset.Collection.explore.rooms.contains(.reef))
    }

    @Test @MainActor func liveUsesTheSelectedSeatOrAnEntirelyPrivateFloor() throws {
        let appearance = StationAppearance(defaults: nil)
        appearance.rooms.enabled = false
        let date = time(12)
        var work = try #require(WorkshopDemo.agents(step: 0, now: date).first)
        work.profileID = "local"
        work.projectPath = office
        var home = work
        home.id = "home"
        home.projectPath = personal
        appearance.rooms.pinned[StationRoomPolicy.key(personal)] = StationAsset.harbor.rawValue
        func reason(_ agents: [WorkshopAgent], _ selected: String? = nil) -> StationRoomPolicy.Reason {
            let layout = StationLayout(projects: [], path: nil, page: 0, preview: agents)
            return appearance.room(layout, selected: selected, at: date).reason
        }
        #expect(reason([]) == .live)
        #expect(reason([home]) == .personal)
        #expect(reason([work, home]) == .live)
        #expect(reason([work, home], home.id) == .personal)
        #expect(reason([work, home], work.id) == .live)
        #expect(reason([work], home.id) == .live)
    }

    @Test func preferencesRoundTripWithoutProjectPathsOrDebugViews() throws {
        let key = StationRoomPolicy.key(personal)
        let policy = StationRoomPolicy(enabled: false, start: 645, end: 1140, days: [1, 4],
                                       privateProjects: [key: false], pinned: [key: StationAsset.nook.rawValue])
        let data = try JSONEncoder().encode(policy)
        #expect(!String(decoding: data, as: UTF8.self).contains("private-repositories"))
        #expect(try JSONDecoder().decode(StationRoomPolicy.self, from: data) == policy)
        var settings = StationRenderSettings(quality: .ultra, mood: .golden, bloom: false, pass: .occlusion)
        let saved = try JSONEncoder().encode(settings)
        settings.pass = .beauty
        #expect(try JSONDecoder().decode(StationRenderSettings.self, from: saved) == settings)
    }
}
