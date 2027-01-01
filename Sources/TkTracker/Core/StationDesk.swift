import Foundation

extension WorkshopAgent {
    var isOnLiveFloor: Bool {
        presenceConfirmed && (state.isWorking || state == .needsInput || state == .waitingForAgents)
    }

    /// Keep a private session identifiable without turning the assignment into its name.
    var stationName: String {
        if let name = agentName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty { return name }
        let sourceName = source == .codex ? "Codex" : "Claude"
        return "\(sourceName) \(sessionID.suffix(5))"
    }

    var stationAssignment: String {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == agentName || text == "Session \(sessionID.prefix(8))" { return "Title unavailable" }
        return text
    }

    var stationModel: String {
        guard let model, !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "Unknown model" }
        return ModelIdentity.displayName(model)
    }

    var stationActivity: String {
        switch state {
        case .unavailable: return "Unavailable"
        case .usingTool: return tool?.label ?? activity
        case .waitingForAgents: return "Waiting for team"
        default: return state.label
        }
    }

    var stationSymbol: String {
        guard state == .usingTool, let tool else { return state.symbol }
        switch tool {
        case .search: return "magnifyingglass"
        case .read: return "book"
        case .edit: return "pencil"
        case .delegate: return "person.2"
        case .run, .other: return "terminal"
        }
    }

    var stationLastConfirmed: Date? {
        if state == .unavailable && events.last?.state == .unavailable {
            return events.last(where: { $0.state != .unavailable })?.date
        }
        return lastActivity ?? events.last?.date
    }

    static func deskOrder(_ lhs: WorkshopAgent, _ rhs: WorkshopAgent) -> Bool {
        (lhs.priority, lhs.openedAt, lhs.id) < (rhs.priority, rhs.openedAt, rhs.id)
    }

    /// Keep a waiting lead beside the first active delegate, even in a
    /// crowded Live room. Requests always take precedence. Group only known
    /// delegation trees, so independent work in a shared path stays distinct.
    static func stationOrder(_ agents: [WorkshopAgent]) -> [WorkshopAgent] {
        let ordered = agents.sorted(by: deskOrder)
        let active = ordered.filter { $0.isOnLiveFloor && $0.state != .needsInput }
        let families = WorkshopIsland.group(active).sorted { lhs, rhs in
            let a = lhs.agents.contains { $0.state.isWorking } ? 0 : 1
            let b = rhs.agents.contains { $0.state.isWorking } ? 0 : 1
            return (a, lhs.lead.openedAt, lhs.id) < (b, rhs.lead.openedAt, rhs.id)
        }
        let grouped = families.flatMap { [$0.lead] + $0.subagents.sorted(by: deskOrder) }
        return ordered.filter { $0.isOnLiveFloor && $0.state == .needsInput } + grouped + ordered.filter { !$0.isOnLiveFloor }
    }

    fileprivate var priority: Int {
        switch state {
        case .needsInput: return 0
        case .working, .usingTool: return 1
        case .waitingForAgents: return 2
        case .unavailable, .interrupted: return 3
        case .completed, .idle: return 4
        }
    }
}

enum StationDeskMode: String, CaseIterable {
    case scene = "Scene", activity = "Activity", now = "Now"

    var icon: String {
        switch self {
        case .scene: return "square.3.layers.3d"
        case .activity: return "chart.bar.xaxis"
        case .now: return "list.bullet"
        }
    }
}

enum StationDeskStatus: String, CaseIterable {
    case all = "All states", working = "Working", needsInput = "Needs you", waiting = "Waiting"
    case unknown = "Unavailable", interrupted = "Interrupted", resting = "Finished or idle"

    func includes(_ state: WorkshopState) -> Bool {
        switch self {
        case .all: return true
        case .working: return state.isWorking
        case .needsInput: return state == .needsInput
        case .waiting: return state == .waitingForAgents
        case .unknown: return state == .unavailable
        case .interrupted: return state == .interrupted
        case .resting: return state == .completed || state == .idle
        }
    }
}

struct StationDeskFilters: Equatable {
    var project: String?
    var model: String?
    var status: StationDeskStatus = .all
}

/// All surfaces share the same root project, even when a delegated agent uses a different cwd.
struct StationDeskIndex {
    let projects: [WorkshopProject]
    let agents: [WorkshopAgent]
    let byID: [String: WorkshopAgent]
    let roomByID: [String: String]
    let projectLabels: [String: String]
    let models: [String]
    let requests: [WorkshopAgent]
    let liveAgents: [WorkshopAgent]
    let teams: [WorkshopIsland]
    let teamByMember: [String: String]
    private let ordered: [WorkshopAgent]

    init(_ rows: [WorkshopAgent], focusTeam: Bool = false) {
        var sessions = WorkshopIsland.group(rows)
        if focusTeam, sessions.count == 1 { sessions[0] = sessions[0].prioritizingDelegates }
        let rooms = WorkshopProject.group(sessions)
        let agents = rooms.flatMap(\.agents)
        self.projects = rooms
        let families = rooms.flatMap(\.sessions).filter { !$0.subagents.isEmpty }
        teams = families
        teamByMember = Dictionary(uniqueKeysWithValues: families.flatMap { team in
            team.agents.map { ($0.id, team.id) }
        })
        self.agents = agents
        byID = Dictionary(uniqueKeysWithValues: agents.map { ($0.id, $0) })
        roomByID = Dictionary(uniqueKeysWithValues: rooms.flatMap { project in
            project.agents.map { ($0.id, project.path) }
        })
        let groups = Dictionary(grouping: rooms, by: \.name)
        projectLabels = Dictionary(uniqueKeysWithValues: rooms.map { project in
            (project.path, groups[project.name]?.count == 1 ? project.name : project.path)
        })
        models = Set(agents.map(\.stationModel)).sorted()
        requests = agents.filter { $0.state == .needsInput }.sorted {
            ($0.lastActivity ?? $0.openedAt, $0.id) < ($1.lastActivity ?? $1.openedAt, $1.id)
        }
        // Keep a stable order within each state so busy agents don't jump on every event.
        ordered = WorkshopAgent.stationOrder(agents)
        liveAgents = ordered.filter(\.isOnLiveFloor)
    }

    func scoped(to route: StationDeskRoute) -> StationDeskIndex {
        if let id = route.teamID, let team = teams.first(where: { $0.id == id }) {
            return StationDeskIndex(team.agents, focusTeam: true)
        }
        if let path = route.path, let project = projects.first(where: { $0.path == path }) {
            return StationDeskIndex(project.agents)
        }
        return self
    }

    func projectName(for agent: WorkshopAgent) -> String {
        roomByID[agent.id].flatMap { projectLabels[$0] } ?? agent.projectName
    }

    /// A lead's title describes the team's context, never a new assignment
    /// inferred for a delegate. Only use already visible, same-account rows.
    func assignment(for agent: WorkshopAgent) -> String {
        let own = agent.stationAssignment
        guard own == "Title unavailable", agent.presenceConfirmed else { return own }
        var parent = agent.parentID
        var visited = Set([agent.id])
        while let id = parent, visited.insert(id).inserted, let lead = byID[id], lead.presenceConfirmed {
            let task = lead.stationAssignment
            if task == "Title hidden" { return own }
            if task != "Title unavailable" { return "Lead task · " + task }
            parent = lead.parentID
        }
        return own
    }

    struct Change: Identifiable {
        let agent: WorkshopAgent
        let event: WorkshopEvent
        var id: String { agent.id + "|" + event.id }
    }

    /// Show what changed in still-open sessions. Repeated generic "working"
    /// events after every tool result would drown out the actual actions.
    func recentChanges(at now: Date) -> [Change] {
        let cutoff = now.addingTimeInterval(-86_400)
        let changes = agents.flatMap { agent in
            agent.events.filter { event in
                event.date >= cutoff && event.date <= now && event.state != .working
            }.map { Change(agent: agent, event: $0) }
        }.sorted { ($0.event.date, $0.id) > ($1.event.date, $1.id) }
        return Array(changes.prefix(6))
    }

    func matches(_ agent: WorkshopAgent, filters: StationDeskFilters) -> Bool {
        filters.status.includes(agent.state)
            && (filters.project == nil || filters.project == roomByID[agent.id])
            && (filters.model == nil || filters.model == agent.stationModel)
    }

    func rows(matching filters: StationDeskFilters, pinned: String? = nil) -> [WorkshopAgent] {
        var result = ordered.filter { matches($0, filters: filters) }
        if let pinned, let index = result.firstIndex(where: { $0.id == pinned }) {
            let item = result.remove(at: index)
            result.insert(item, at: 0)
        }
        return result
    }

    func search(_ query: String) -> [WorkshopAgent] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return ordered }
        return ordered.filter { row in
            let text = [row.stationName, row.stationModel, row.model ?? "", row.source.displayName,
                        projectName(for: row), assignment(for: row), row.stationActivity, row.sessionID].joined(separator: " ")
            return terms.allSatisfy(text.localizedStandardContains)
        }
    }
}

private extension WorkshopIsland {
    var prioritizingDelegates: Self {
        guard agents.count > StationLayout.desksPerPage else { return self }
        var copy = self
        copy.subagents = subagents.sorted { a, b in a.isOnLiveFloor && !b.isOnLiveFloor }
        return copy
    }
}

struct StationDeskRoute: Equatable {
    var mode: StationDeskMode = .scene
    var path: String?
    var selection: String?
    var requestsOnly = false
    var zoom = 0
    var angle = 0
    var page = 0
    var ancestors: [String] = []
    var overview = false
    var teamID: String?

    mutating func reconcile(_ index: StationDeskIndex) {
        // Keep only identifiers. A closing worker may still have a visible parent.
        if let id = selection, index.byID[id] == nil {
            selection = ancestors.first { index.byID[$0] != nil }
        }
        ancestors.removeAll(keepingCapacity: true)
        if let id = selection, let agent = index.byID[id] {
            // Keep a Live selection in the shared room. If the turn ends,
            // keep the inspector open in the agent's own project.
            if path != nil || !agent.isOnLiveFloor { path = index.roomByID[id] }
            if agent.state != .needsInput { requestsOnly = false }
            var visited: Set<String> = [id]
            var parent = agent.parentID
            while let next = parent, let ancestor = index.byID[next], visited.insert(next).inserted {
                ancestors.append(next)
                parent = ancestor.parentID
            }
        }
        if let teamID {
            if index.teamByMember[teamID] != teamID || (selection != nil && selection.flatMap({ index.teamByMember[$0] }) != teamID) {
                self.teamID = nil
                page = 0
            } else { path = index.roomByID[teamID] }
        }
        if let path, index.projectLabels[path] == nil { self.path = nil; zoom = 0; angle = 0 }
        if let teamID, let family = index.teams.first(where: { $0.id == teamID }) {
            if let i = family.prioritizingDelegates.agents.firstIndex(where: { $0.id == selection }) { page = i / StationLayout.desksPerPage }
            else { page = min(page, family.subagents.count / StationLayout.desksPerPage) }
            return
        }
        if let destination = StationLayout.page(containing: selection, projects: index.projects, path: path) {
            page = destination
        } else if page > 0 {
            let count = index.projects.first { $0.path == path }?.agents.count ?? index.liveAgents.count
            page = min(page, max(0, count - 1) / StationLayout.desksPerPage)
        }
    }
}

struct StationDeskNavigation {
    var current = StationDeskRoute()
    var filters = StationDeskFilters()
    var pinned: String?
    var labels = true
    var cameraReset = 0
    var focusRequest = 0
    private(set) var back: [StationDeskRoute] = []
    private(set) var forward: [StationDeskRoute] = []

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    private mutating func visit(_ next: StationDeskRoute) {
        guard next != current else { return }
        back.append(current)
        if back.count > 64 { back.removeFirst() }
        current = next
        forward.removeAll()
    }

    mutating func history(forward advancing: Bool = false) {
        if advancing {
            guard let next = forward.popLast() else { return }
            back.append(current)
            current = next
        } else {
            guard let previous = back.popLast() else { return }
            forward.append(current)
            current = previous
        }
    }

    mutating func global(mode: StationDeskMode = .scene) {
        visit(StationDeskRoute(mode: mode, overview: true))
    }

    mutating func directory(_ path: String) {
        visit(StationDeskRoute(path: path, overview: true))
    }

    mutating func team(_ id: String, in index: StationDeskIndex, mode: StationDeskMode = .scene) {
        guard let lead = index.teamByMember[id], let path = index.roomByID[lead] else { return }
        visit(StationDeskRoute(mode: mode, path: path, teamID: lead))
    }

    mutating func open(_ path: String?, mode: StationDeskMode = .scene) {
        let sameRoom = current.path == path && current.teamID == nil && !current.overview
        visit(StationDeskRoute(mode: mode, path: path, zoom: sameRoom ? current.zoom : 0,
                               angle: sameRoom ? current.angle : 0, page: sameRoom ? current.page : 0))
    }

    mutating func page(_ number: Int, in project: WorkshopProject) {
        guard number >= 0, number <= max(0, project.agents.count - 1) / StationLayout.desksPerPage else { return }
        visit(StationDeskRoute(path: project.path, zoom: current.zoom, angle: current.angle, page: number, teamID: current.teamID))
    }

    mutating func live() {
        visit(StationDeskRoute())
        // Also refit when the shortcut is used from a panned Live room.
        cameraReset += 1
    }

    mutating func livePage(_ number: Int, in index: StationDeskIndex) {
        guard number >= 0, number <= max(0, index.liveAgents.count - 1) / StationLayout.desksPerPage else { return }
        visit(StationDeskRoute(zoom: current.zoom, angle: current.angle, page: number))
    }

    mutating func show(_ mode: StationDeskMode) {
        var next = current
        next.mode = mode
        next.requestsOnly = false
        visit(next)
    }

    mutating func toggleNow() {
        if current.mode == .now, let previous = back.last, previous.mode != .now {
            history()
        } else {
            show(current.mode == .now ? .scene : .now)
        }
    }

    mutating func toggleRequests() {
        var next = current
        next.requestsOnly.toggle()
        next.selection = nil
        next.ancestors = []
        visit(next)
    }

    mutating func choose(_ id: String, in index: StationDeskIndex, mode: StationDeskMode? = nil, keepLive: Bool = false) {
        guard let path = index.roomByID[id] else { return }
        var next = current
        if let mode { next.mode = mode; next.requestsOnly = false }
        if current.selection == id && next.mode == .scene { focusRequest += 1 }
        next.selection = id
        let useLive = keepLive && !current.overview && next.mode == .scene && next.path == nil && index.byID[id]?.isOnLiveFloor == true
        next.overview = false
        if next.teamID != index.teamByMember[id] { next.teamID = nil }
        let destination = useLive ? nil : path
        if next.path != destination { next.zoom = 0; next.angle = 0 }
        next.path = destination
        next.reconcile(index)
        visit(next)
    }

    mutating func closeInspector() {
        guard current.selection != nil else { return }
        var next = current
        next.selection = nil
        next.ancestors = []
        if back.last == next { history() } else { visit(next) }
    }

    mutating func rotate(_ step: Int) {
        guard current.mode == .scene else { return }
        current.angle = min(2, max(-2, current.angle + step.signum()))
    }

    mutating func fit() {
        current.angle = 0
        current.zoom = 0
        cameraReset += 1
    }

    func selectionExcluded(in index: StationDeskIndex) -> Bool {
        guard let id = current.selection, let agent = index.byID[id] else { return false }
        return !index.matches(agent, filters: filters)
    }

    mutating func nextRequest(in index: StationDeskIndex) {
        let requests = index.requests
        guard !requests.isEmpty else { return }
        let i = requests.firstIndex { $0.id == current.selection } ?? -1
        choose(requests[(i + 1) % requests.count].id, in: index, keepLive: true)
    }

    mutating func move(_ delta: Int, in index: StationDeskIndex) {
        let step = delta.signum()
        guard step != 0 else { return }
        if current.mode == .scene && current.selection == nil {
            if let teamID = current.teamID {
                let peers = index.teams.filter { index.roomByID[$0.id] == current.path }
                if let i = peers.firstIndex(where: { $0.id == teamID }) {
                    team(peers[(i + step + peers.count) % peers.count].id, in: index)
                    return
                }
            }
            let rooms: [String?] = [nil] + index.projects.map(\.path)
            let start = rooms.firstIndex(of: current.path) ?? 0
            open(rooms[(start + step + rooms.count) % rooms.count])
            return
        }
        let visible = index.scoped(to: current)
        let scoped = current.mode == .scene && current.path == nil ? index.liveAgents : visible.agents
        var local = filters
        if current.path != nil { local.project = nil }
        let rows = current.mode == .now ? visible.rows(matching: local, pinned: pinned) : scoped.filter {
            (current.path == nil || current.path == index.roomByID[$0.id]) && (!current.requestsOnly || $0.state == .needsInput)
        }
        guard !rows.isEmpty else { return }
        let start = rows.firstIndex { $0.id == current.selection } ?? (step > 0 ? -1 : 0)
        choose(rows[(start + step + rows.count) % rows.count].id, in: index, keepLive: true)
    }

    /// Keep history navigable after a session closes without retaining any titles or transcript data.
    mutating func reconcile(_ index: StationDeskIndex) {
        current.reconcile(index)
        for i in back.indices { back[i].reconcile(index) }
        for i in forward.indices { forward[i].reconcile(index) }
        while back.last == current { back.removeLast() }
        while forward.last == current { forward.removeLast() }
        if let pinned, index.byID[pinned] == nil { self.pinned = nil }
        if let project = filters.project, index.projectLabels[project] == nil { filters.project = nil }
        if let model = filters.model, !index.models.contains(model) { filters.model = nil }
    }
}
