import Foundation
import simd

enum StationRoomSize: String, Codable, CaseIterable {
    case automatic, compact, standard, spacious

    var scale: Float { self == .compact ? 0.8 : 1 }
    var centre: SIMD3<Float> { [self == .spacious ? 1.07 : 0, 1.30 * scale, 0] }
    var span: SIMD3<Float> {
        var bounds = StationCamera.roomSpan * scale
        if self == .spacious { bounds.x += 2.14 }
        return bounds
    }
}

/// Model coordinates are metres. The room's floor is y = 0 and its open edge
/// faces +Z. Position a complete station by the ground point below its chair.
struct StationLayout: Equatable {
    static let desksPerPage = 6
    static let soloYaw = Float(81) * .pi / 180
    static let soloChair = SIMD3<Float>(0.76, 0, 0.20) - SIMD3(sin(soloYaw), 0, cos(soloYaw)) * 0.455

    struct Seat: Identifiable, Equatable {
        let agent: WorkshopAgent
        let chair: SIMD3<Float>
        let yaw: Float
        let scale: Float
        let standing: SIMD3<Float>
        let solo: Bool
        var movingPosition: SIMD3<Float>?
        var id: String { agent.id }
        var seated: Bool { agent.state.isWorking || agent.state == .waitingForAgents }
        var position: SIMD3<Float> { movingPosition ?? (seated ? chair : standing) }
        var orientation: Float { seated ? yaw : (chair.x < 0 ? 0.43 : 0.10) }
        var head: SIMD3<Float> { position + SIMD3(0, (seated && movingPosition == nil ? 1.36 : 1.43) * scale, 0) }
        var top: SIMD3<Float> { position + SIMD3(0, 1.89 * scale, 0) }

        /// The chair pedestal and the far corners of the worktop bound the
        /// complete kit. Both desk and character inherit this one transform.
        var footprint: CGRect {
            let halfX = (0.841 * abs(cos(yaw)) + 0.77 * abs(sin(yaw))) * scale
            let halfZ = (0.841 * abs(sin(yaw)) + 0.77 * abs(cos(yaw))) * scale
            let center = chair + SIMD3(sin(yaw), 0, cos(yaw)) * (0.455 * scale)
            return CGRect(x: CGFloat(center.x - halfX), y: CGFloat(center.z - halfZ),
                          width: CGFloat(2 * halfX), height: CGFloat(2 * halfZ))
        }
    }

    let project: WorkshopProject?
    var theme: StationAsset
    private(set) var roomSize: StationRoomSize = .standard
    var sideOverride: StationAsset?
    var sideRoom: StationAsset? {
        guard roomSize == .spacious else { return nil }
        if sideOverride == .annex || sideOverride == .terrace { return sideOverride }
        return theme.extensionRoom
    }
    var soloSpace: Bool { pages == 1 && seats.count <= 1 }
    mutating func resize(_ requested: StationRoomSize) {
        switch requested {
        case .automatic: roomSize = soloSpace ? .compact : (dense || pages > 1 ? .spacious : .standard)
        case .compact: roomSize = soloSpace ? .compact : .standard
        default: roomSize = requested
        }
    }

    private(set) var seats: [Seat]
    private(set) var interaction: StationVisit.Frame?
    let page: Int
    let pages: Int
    var dense: Bool { seats.count > 3 }
    var isLive: Bool { project == nil }

    init(projects: [WorkshopProject], path: String?, page requested: Int, preview: [WorkshopAgent]? = nil) {
        project = projects.first { $0.id == path }
        theme = Self.theme(for: project)
        let all = preview ?? project?.agents ?? Self.liveAgents(in: projects)
        pages = max(1, (all.count + Self.desksPerPage - 1) / Self.desksPerPage)
        page = max(0, min(requested, pages - 1))
        let agents = Array(all.dropFirst(page * Self.desksPerPage).prefix(Self.desksPerPage))
        // Reserve the aisle from the delegation tree, independent of tool
        // changes. The same chair stays put while a person is away from it.
        let ids = Set(agents.map(\.id))
        let aisle = agents.contains { $0.parentID.map(ids.contains) == true }
        seats = agents.indices.map { Self.place(agents[$0], index: $0, count: agents.count, aisle: aisle) }
    }

    /// The very same position as the presented RealityKit frame. Keep the
    /// model and furniture immutable when projecting a moving hit target.
    func presenting(_ frame: StationVisit.Frame?) -> Self {
        guard let frame, let i = seats.firstIndex(where: { $0.id == frame.visitor }) else { return self }
        var copy = self
        copy.seats[i].movingPosition = frame.position
        copy.interaction = frame
        return copy
    }

    /// The Live room is a view of the existing agents. It has no project
    /// path and never changes an agent's real project or parent.
    static func liveAgents(in projects: [WorkshopProject]) -> [WorkshopAgent] {
        WorkshopAgent.stationOrder(projects.flatMap(\.agents).filter(\.isOnLiveFloor))
    }

    static func theme(for project: WorkshopProject?) -> StationAsset {
        guard let project else { return .observatory }
        if project.lead.profileID == "demo" {
            switch project.name {
            case "TkTracker": return .clockHall
            case "TrailForge": return .glasshouse
            case "Portfolio": return .archive
            default: break
            }
        }
        let offices: [StationAsset] = [.clockHall, .glasshouse, .archive, .harbor, .studio, .lodge]
        return offices[Int(workshopHash(project.path) % UInt64(offices.count))]
    }

    static func page(containing id: String?, projects: [WorkshopProject], path: String?) -> Int? {
        guard let id else { return nil }
        let agents = projects.first(where: { $0.id == path })?.agents ?? liveAgents(in: projects)
        return agents.firstIndex { $0.id == id }.map { $0 / desksPerPage }
    }

    private static func place(_ agent: WorkshopAgent, index: Int, count: Int, aisle: Bool) -> Seat {
        let columns = count == 4 ? 2 : min(3, count)
        let row = index / columns
        let n = min(count - row * columns, columns)
        let column = index % columns
        let multi = count > 3
        let scale: Float = aisle ? (multi ? 0.59 : count == 3 ? 0.765 : 0.94)
                                 : (multi ? 0.685 : count == 3 ? 0.83 : 1)
        // Stagger the front row so its labels fall between the people
        // seated behind it. In a group of five, nest two bays in the gaps.
        let spacing: Float = columns == 3 ? 1.63 : 2.45
        let stagger: Float = !multi ? 0 : count == 5 ? (row == 0 ? 0 : 0.36) : (row == 0 ? 0.20 : -0.20)
        let center: Float = aisle ? (multi ? 0.43 + stagger * 0.5 : 0.42) : 0.20 + stagger
        let x = center + (Float(column) - Float(n - 1) / 2) * spacing
        let z: Float = aisle ? (multi ? (row == 0 ? -0.425 : 1.245) : 0.04)
                             : (multi ? (row == 0 ? -0.29 : 1.11) : column == 0 ? 0.20 : 0.50)
        // The open corner is on the right. Face toward it so the monitor
        // never forces the viewer to look at the back of a person's head.
        let yaw: Float = aisle ? 87 * .pi / 180 : column.isMultiple(of: 2) ? soloYaw : 86 * .pi / 180
        let chair = count == 1 ? soloChair : SIMD3<Float>(x, 0, z) - SIMD3(sin(yaw), 0, cos(yaw)) * (0.455 * scale)
        // Each person owns an aisle position within their own bay. A change
        // in another person's observed status must never reorder these bays.
        let standing = count == 1 ? SIMD3<Float>(-0.98, 0, 0.65) : SIMD3<Float>(x, 0, z + (multi ? 0.09 : 0.19))
        return Seat(agent: agent, chair: chair, yaw: yaw, scale: scale, standing: standing, solo: count == 1)
    }
}

/// Single orthographic projection for the Metal output, picking and labels.
/// The lens looks along -forward. Its scale is half the visible world width.
struct StationCamera: Equatable {
    static let roomSpan = SIMD3<Float>(5.94, 3.25, 4.06)
    let size: CGSize
    var azimuth: Float
    var elevation: Float
    let roomSize: StationRoomSize
    var focus: SIMD3<Float>
    var zoom: CGFloat = 1
    var offset = CGSize.zero

    init(layout: StationLayout, size: CGSize, angle: Int = 0) {
        self.size = size
        roomSize = layout.roomSize
        focus = roomSize.centre
        let steps = Float(max(-2, min(2, angle)))
        azimuth = (layout.dense ? 15 + steps * 7 : 21 + steps * 9) * .pi / 180
        elevation = (layout.dense ? 36 : 23) * .pi / 180
    }

    var right: SIMD3<Float> { [cos(azimuth), 0, -sin(azimuth)] }
    var forward: SIMD3<Float> {
        [sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation)]
    }
    var up: SIMD3<Float> { simd_cross(forward, right) }
    var pointsPerMetre: CGFloat {
        // The camera fits the actual upper rear and lower front corners,
        // including the brass base. No geometry changes on window resize.
        let span = roomSize.span
        let w = span.x * cos(azimuth) + span.z * sin(azimuth)
        let h = span.y * cos(elevation) + (span.x * sin(azimuth) + span.z * cos(azimuth)) * sin(elevation)
        return max(1, min(size.width / CGFloat(w + 0.55), size.height / CGFloat(h + 0.38))) * zoom
    }
    var target: SIMD3<Float> {
        focus - right * Float(offset.width / pointsPerMetre) + up * Float(offset.height / pointsPerMetre)
    }
    var halfWidth: Float { Float(size.width / (2 * pointsPerMetre)) }

    func project(_ point: SIMD3<Float>) -> CGPoint {
        let p = point - target
        return CGPoint(x: size.width / 2 + CGFloat(simd_dot(p, right)) * pointsPerMetre,
                       y: size.height / 2 - CGFloat(simd_dot(p, up)) * pointsPerMetre)
    }

    func focus(on seat: StationLayout.Seat?, zoom factor: CGFloat) -> Self {
        var next = self
        next.zoom = min(3.35, max(0.78, factor))
        if let seat {
            let shift: Float = seat.seated ? 0.32 * seat.scale : 0
            next.focus = seat.position + SIMD3(sin(seat.yaw) * shift, 1.02 * seat.scale, cos(seat.yaw) * shift)
        }
        return next
    }

    mutating func pan(_ proposed: CGSize) {
        // Allow a close-up to travel all the way across the room, while
        // retaining at least the central part of the diorama at Fit.
        let x = CGFloat(simd_dot(focus - roomSize.centre, right)) * pointsPerMetre
        let y = -CGFloat(simd_dot(focus - roomSize.centre, up)) * pointsPerMetre
        let limitX = max(0, pointsPerMetre * CGFloat(roomSize.span.x * 0.60) - size.width * 0.29)
        let limitY = max(0, pointsPerMetre * CGFloat(2.8 * roomSize.scale) - size.height * 0.29)
        offset = CGSize(width: min(x + limitX, max(x - limitX, proposed.width)),
                        height: min(y + limitY, max(y - limitY, proposed.height)))
    }

    func following(_ frame: StationVisit.Frame?, id: String?, in layout: StationLayout) -> Self {
        guard let frame, id == frame.visitor,
              let visitor = layout.seats.first(where: { $0.id == id }) else { return self }
        var result = self
        result.focus += frame.position - visitor.chair
        return result
    }

    func hitArea(_ seat: StationLayout.Seat) -> CGRect {
        let feet = project(seat.position), top = project(seat.top)
        let width = max(32, CGFloat(seat.scale) * pointsPerMetre * 0.80)
        return CGRect(x: feet.x - width / 2, y: top.y, width: width, height: max(32, feet.y - top.y))
    }

    func person(at point: CGPoint, in layout: StationLayout) -> StationLayout.Seat? {
        // Prefer the closest projected head in overlapping rows.
        layout.seats.filter { hitArea($0).contains(point) }.min {
            let a = project($0.head), b = project($1.head)
            return hypot(point.x - a.x, point.y - a.y) < hypot(point.x - b.x, point.y - b.y)
        }
    }
}

extension StationCamera {
    struct Nameplate: Identifiable {
        let seat: StationLayout.Seat
        let frame: CGRect
        var id: String { seat.id }
    }

    /// Keep a badge directly above its person. When rows overlap, put it
    /// at their feet instead of covering another face. The roster remains
    /// available even at scales where neither position is safe.
    func nameplates(in layout: StationLayout, labels: Bool, selected: String?, hover: String?) -> [Nameplate] {
        let viewport = CGRect(origin: .zero, size: size)
        let withProject = layout.isLive && layout.seats.count <= 3 && size.width >= 460
        let height: CGFloat = withProject ? 38 : 23
        func badgeWidth(_ seat: StationLayout.Seat) -> CGFloat {
            let together = layout.interaction?.conferring == true &&
                (seat.id == layout.interaction?.visitor || seat.id == layout.interaction?.colleague)
            let padding: CGFloat = withProject ? 51 : (together ? 48 : 36)
            return min(withProject ? 154 : 132, max(withProject ? 113 : 60, CGFloat(seat.agent.stationName.count) * 7.5 + padding))
        }
        // Treat both people at one workstation as a pair when reserving
        // space, while keeping their names separately selectable.
        var linked: [String: CGRect] = [:]
        if let frame = layout.interaction, frame.conferring,
           let a = layout.seats.first(where: { $0.id == frame.visitor }),
           let b = layout.seats.first(where: { $0.id == frame.colleague }) {
            let left = project(a.top), right = project(b.top)
            let w = badgeWidth(a), v = badgeWidth(b)
            let span = w + 5 + v
            let x = min(size.width - span - 3, max(3, (left.x + right.x - span) / 2))
            let y = min(left.y, right.y) - height - 7
            linked[a.id] = CGRect(x: x, y: y, width: w, height: height)
            linked[b.id] = CGRect(x: x + w + 5, y: y, width: v, height: height)
        }
        func priority(_ s: StationLayout.Seat) -> Int {
            s.id == selected ? 0 : s.id == hover ? 1 : s.agent.state == .needsInput ? 2 : linked[s.id] != nil ? 3 : 4
        }
        let faces = layout.seats.map { seat in
            let head = project(seat.head)
            let radius = CGFloat(seat.scale) * pointsPerMetre * 0.42
            return CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)
        }
        var shown: [Nameplate] = []
        for seat in layout.seats.sorted(by: { priority($0) < priority($1) }) where labels || priority(seat) < 3 {
            let width = badgeWidth(seat)
            let top = project(seat.top), feet = project(seat.position)
            let above = CGRect(x: top.x - width / 2, y: top.y - height - 7, width: width, height: height)
            let below = CGRect(x: feet.x - width / 2, y: feet.y + 6, width: width, height: height)
            for box in [linked[seat.id], above, below].compactMap({ $0 }) {
                guard viewport.contains(box), !faces.contains(where: { box.intersects($0) }),
                      !shown.contains(where: { box.intersects($0.frame.insetBy(dx: -4, dy: -2)) }) else { continue }
                shown.append(Nameplate(seat: seat, frame: box))
                break
            }
        }
        return shown
    }
}
