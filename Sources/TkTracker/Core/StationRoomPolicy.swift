import Foundation

/// Minute precision in the user's calendar. Weekdays follow Calendar (Sunday
/// is 1). Half-open intervals avoid treating the end of a shift as work time.
struct StationRoomPolicy: Codable, Equatable {
    var enabled = true
    var start = 9 * 60
    var end = 18 * 60
    var days = Set(2...6)
    var privateProjects = [String: Bool]()
    var pinned = [String: String]()
    var sides = [String: String]()
    var sizes = [String: StationRoomSize]()
    // Optional raw names preserve earlier room settings and tolerate removed art.
    var dayHome: String?
    var nightHome: String?

    func home(daytime: Bool) -> StationAsset {
        if let name = daytime ? dayHome : nightHome, let room = StationAsset(rawValue: name),
           room.collection == .home { return room }
        return daytime ? .nook : .loft
    }

    func atWork(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        let c = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let day = c.weekday, let hour = c.hour, let minute = c.minute else { return false }
        let t = hour * 60 + minute
        if start > end {
            return t >= start && days.contains(day) || t < end && days.contains(day == 1 ? 7 : day - 1)
        }
        return days.contains(day) && t >= start && t < end
    }

    /// Keep raw project paths out of preferences. The provider does not
    /// report repository visibility, so never guess it from a remote URL.
    static func key(_ path: String?) -> String {
        path.map { String(workshopHash(($0 as NSString).standardizingPath), radix: 16) } ?? "live"
    }

    func isPrivate(_ path: String) -> Bool {
        privateProjects[Self.key(path)] ?? (path as NSString).standardizingPath
            .split(separator: "/").contains("private-repositories")
    }

    func choice(for path: String?) -> StationAsset? {
        guard let name = pinned[Self.key(path)], let theme = StationAsset(rawValue: name),
              StationAsset.rooms.contains(theme) else { return nil }
        return theme
    }

    enum Reason: String {
        case fixed = "Selected room"
        case office = "Project room"
        case personal = "Private project"
        case offHours = "Outside working hours"
        case live = "Live view"
    }
    struct Decision: Equatable { let theme: StationAsset; let reason: Reason }

    func resolve(path: String?, occupants: [String], selected: String?, standard: StationAsset,
                 date: Date, calendar: Calendar = .autoupdatingCurrent) -> Decision {
        if let room = choice(for: path) { return .init(theme: room, reason: .fixed) }
        let personal: Bool
        if let focus = path ?? selected {
            personal = isPrivate(focus)
        } else {
            personal = !occupants.isEmpty && occupants.allSatisfy { isPrivate($0) }
        }
        if personal || (enabled && !atWork(date, calendar: calendar)) {
            let daytime = (7..<18).contains(calendar.component(.hour, from: date))
            return .init(theme: home(daytime: daytime), reason: personal ? .personal : .offHours)
        }
        return .init(theme: standard, reason: path == nil ? .live : .office)
    }
}
