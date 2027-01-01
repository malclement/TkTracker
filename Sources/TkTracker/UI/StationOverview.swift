import SwiftUI

/// The global view keeps each project in its original opening order within
/// a priority group. Ordinary tool events never re-sort the grid.
struct StationOverview: View {
    let index: StationDeskIndex
    let open: (String) -> Void
    let team: (String) -> Void
    let select: (String) -> Void
    var directory: WorkshopProject?
    var browse: ((String) -> Void)?

    var body: some View {
        let items = directory?.sessions.map { WorkshopProject(sessions: [$0]) } ?? index.projects
        let rooms = items.map { RoomSummary($0, individual: directory != nil) }.sorted { $0.priority < $1.priority }
        GeometryReader { geo in
            let margin: CGFloat = geo.size.width < 900 ? 14 : 20
            let gap: CGFloat = geo.size.width < 900 ? 12 : 16
            let available = geo.size.width - 2 * margin
            let count = max(1, min(rooms.count, Int((available + gap) / (278 + gap))))
            let width = min(730, (available + gap) / CGFloat(count) - gap)
            let height = min(width * 0.75, max(180, geo.size.height - 2 * margin - 132))
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: gap), count: count), spacing: gap) {
                    ForEach(rooms) { room in
                        ProjectTile(room: room, name: room.name(in: index),
                                    assignment: index.assignment(for: room.featured), previewHeight: height,
                                    open: { _ in
                                        if room.individual {
                                            if room.total > 1 { team(room.id) } else { select(room.id) }
                                        } else { open(room.id) }
                                    }, team: team, select: select, browse: browse)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, margin)
            }
        }
        .background(StationDeskColor.base)
    }
}

private struct RoomSummary: Identifiable {
    let project: WorkshopProject
    let featured: WorkshopAgent
    let teams: [WorkshopIsland]
    let working, requests, total: Int

    let individual: Bool
    var id: String { individual ? project.lead.id : project.id }
    func name(in index: StationDeskIndex) -> String {
        if individual { return project.lead.stationName + (total > 1 ? "’s team" : "") }
        return index.projectLabels[id] ?? project.name
    }
    var priority: Int { requests > 0 ? 0 : working > 0 ? 1 : featured.state == .waitingForAgents ? 2 : 3 }
    var requestText: String { requests == 1 ? "1 needs you" : "\(requests) need you" }
    var totalText: String { total == 1 ? "1 agent" : "\(total) agents" }

    init(_ project: WorkshopProject, individual: Bool) {
        self.individual = individual
        self.project = project
        let people = project.agents
        working = people.filter { $0.presenceConfirmed && $0.state.isWorking }.count
        requests = people.filter { $0.presenceConfirmed && $0.state == .needsInput }.count
        total = people.count
        featured = people.min(by: WorkshopAgent.deskOrder) ?? project.lead
        teams = project.sessions.filter { !$0.subagents.isEmpty }
    }
}

private struct ProjectTile: View {
    let room: RoomSummary
    let name: String
    let assignment: String
    let previewHeight: CGFloat
    let open: (String) -> Void
    let team: (String) -> Void
    let select: (String) -> Void
    let browse: ((String) -> Void)?
    @State private var overRoom = false
    @State private var overPerson = false

    var body: some View {
        VStack(spacing: 0) {
            Button { open(room.id) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    StationRoomPreview(project: room.project)
                        .aspectRatio(4 / 3, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .frame(height: previewHeight)
                        .background(Color(red: 0.065, green: 0.095, blue: 0.144))
                        .clipped().allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text(name).font(.system(size: 16, weight: .semibold)).truncationMode(.middle)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(StationDeskColor.secondary)
                        }
                        counts
                    }
                    .lineLimit(1).padding(.horizontal, 14).frame(height: 65)
                    .background(overRoom ? StationDeskColor.hover : StationDeskColor.panel)
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { overRoom = $0 }
            .help("Open \(room.project.path)")
            .accessibilityLabel("Open \(name), \(room.totalText), \(room.working) working, \(room.requestText)")
            Divider()
            HStack(spacing: 8) {
                person
                teams
            }
            .padding(.horizontal, 12).frame(height: 61)
        }
        .background(StationDeskColor.panel)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(overRoom ? StationDeskColor.secondary : StationDeskColor.rule, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private var counts: some View {
        HStack(spacing: 8) {
            Text(room.totalText)
            Text("·")
            Text("\(room.working) working")
                .foregroundStyle(room.working == 0 ? StationDeskColor.secondary : WorkshopState.working.tint)
            if room.requests > 0 {
                Label(room.requestText, systemImage: "hand.raised.fill")
                    .fontWeight(.semibold).foregroundStyle(WorkshopState.needsInput.tint)
            }
        }
        .font(.system(size: 12, weight: .medium)).monospacedDigit()
        .foregroundStyle(StationDeskColor.secondary).minimumScaleFactor(0.9)
    }

    private var person: some View {
        let agent = room.featured
        return Button { select(agent.id) } label: {
            HStack(spacing: 9) {
                StationDeskPortrait(agent: agent, size: 33)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(agent.stationName).fontWeight(.semibold).layoutPriority(1)
                        Text(agent.stationModel).foregroundStyle(StationDeskColor.secondary)
                    }
                    Text(assignment).font(.system(size: 12)).foregroundStyle(StationDeskColor.secondary)
                }.font(.system(size: 12.5)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6).padding(.horizontal, 4)
            .background(overPerson ? StationDeskColor.hover : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { overPerson = $0 }
        .help("\(agent.stationName) · \(agent.stationModel) · \(agent.stationActivity)\n\(assignment)")
        .accessibilityLabel("Inspect \(agent.stationName), \(agent.stationModel), \(agent.stationActivity), \(assignment)")
    }

    @ViewBuilder private var teams: some View {
        if room.individual {
            Button { open(room.id) } label: { Image(systemName: "arrow.up.right").frame(width: 24, height: 24) }
                .buttonStyle(.plain).help("Open " + name).accessibilityLabel("Open " + name)
        } else if room.project.sessions.count > 1, let browse {
            Button { browse(room.id) } label: {
                Label("\(room.project.sessions.count) sessions", systemImage: "square.grid.2x2").frame(minHeight: 28)
            }.buttonStyle(.link).fixedSize().help("Browse teams and independent sessions")
        } else if room.teams.count == 1, let group = room.teams.first {
            Button { team(group.id) } label: {
                Label("Team", systemImage: "person.2").frame(minHeight: 28).contentShape(Rectangle())
            }
            .buttonStyle(.link).fixedSize()
            .help("Open \(group.lead.stationName)’s team · \(group.agents.count) agents")
            .accessibilityLabel("Open \(group.lead.stationName)’s team, \(group.agents.count) agents")
        } else if room.teams.count > 1 {
            Menu("\(room.teams.count) teams") {
                ForEach(room.teams) { group in
                    Button("\(group.lead.stationName) · \(group.agents.count) agents") { team(group.id) }
                }
            }
            .menuStyle(.borderlessButton).fixedSize()
            .accessibilityLabel("Choose a team in \(name)")
        }
    }
}
