import SwiftUI

/// The scope and the representation are independent. Changing a team while
/// inspecting its activity keeps the time view open.
struct StationScopeBar: View {
    let index: StationDeskIndex
    @Binding var navigation: StationDeskNavigation
    var choose: (String) -> Void

    private var route: StationDeskRoute { navigation.current }
    private var projects: [WorkshopProject] { index.projects }
    private var teams: [WorkshopIsland] {
        index.teams.filter { route.path == nil || index.roomByID[$0.id] == route.path }
    }
    private var people: [WorkshopAgent] {
        if let id = route.teamID { return index.agents.filter { index.teamByMember[$0.id] == id } }
        if let path = route.path { return index.agents.filter { index.roomByID[$0.id] == path } }
        return index.agents
    }

    var body: some View {
        let scene = route.mode == .scene
        let global = route.path == nil && (route.overview || !scene)
        let project = route.path.flatMap { index.projectLabels[$0] }
        let team = route.teamID.flatMap { index.byID[$0]?.stationName }
        let person = route.selection.flatMap { index.byID[$0]?.stationName }
        HStack(spacing: 5) {
            Button { navigation.global(mode: route.mode) } label: {
                item("Global", icon: "square.grid.2x2", current: global)
            }.help("All projects (G)").accessibilityAddTraits(global ? .isSelected : [])
            if scene {
                let active = !global && route.path == nil
                Button { navigation.live() } label: {
                    item("Live", icon: "waveform.path.ecg", current: active, count: index.liveAgents.count)
                }.help("Active sessions across projects (L)").accessibilityAddTraits(active ? .isSelected : [])
            }
            Divider().frame(height: 17).padding(.horizontal, 4)
            Menu {
                ForEach(projects) { room in
                    Button { navigation.open(room.path, mode: route.mode) } label: {
                        let name = index.projectLabels[room.path] ?? room.name
                        let requests = room.agents.filter { $0.state == .needsInput }.count
                        let count = room.agents.filter { $0.state.isWorking }.count
                        Label(requests > 0 ? "\(name) · \(requests) need input" : "\(name) · \(count) working",
                              systemImage: route.path == room.path ? "checkmark" : "folder")
                    }
                }
            } label: {
                item(project ?? "Project", icon: "folder", current: project != nil && team == nil, menu: true)
            }.modifier(ScopeMenu(title: project ?? "Project", active: project != nil && team == nil && !route.overview))
                .help("Show a project and all its sessions").accessibilityLabel("Project, \(project ?? "all")")
            chevron
            Menu {
                if let path = route.path {
                    if scene { Button("Browse teams and sessions") { navigation.directory(path) } }
                    Button("Whole project") { navigation.open(path, mode: route.mode) }
                    Divider()
                }
                ForEach(teams) { family in
                    Button { navigation.team(family.id, in: index, mode: route.mode) } label: {
                        let lead = family.lead
                        let context = route.path == nil ? index.projectName(for: lead) + " · " : ""
                        Label("\(context)\(lead.stationName) · \(family.agents.count) agents · \(index.assignment(for: lead).prefix(50))",
                              systemImage: family.id == route.teamID ? "checkmark" : "person.2")
                    }
                }
            } label: {
                item(team.map { "\($0)’s team" } ?? (route.overview && project != nil ? "Sessions" : "Team"), icon: "person.2", current: team != nil, menu: true)
            }.modifier(ScopeMenu(title: team.map { "\($0)’s team" } ?? "Sessions", active: team != nil || (route.overview && project != nil)))
                .disabled(teams.isEmpty && project == nil)
                .help(teams.isEmpty ? "No delegated teams in this project" : "Focus on one lead and its delegates")
                .accessibilityLabel("Team, \(team ?? "all")")
            chevron
            Menu {
                if route.selection != nil {
                    Button("Clear selection") { navigation.closeInspector() }
                    Divider()
                }
                ForEach(people.sorted(by: WorkshopAgent.deskOrder)) { agent in
                    Button { choose(agent.id) } label: {
                        let project = route.path == nil ? " · " + index.projectName(for: agent) : ""
                        Label("\(agent.stationName)\(project) · \(agent.stationActivity)",
                              systemImage: route.selection == agent.id ? "checkmark" : agent.stationSymbol)
                    }
                }
            } label: {
                item(person ?? "Agent", icon: "person", current: person != nil, menu: true)
            }.modifier(ScopeMenu(title: person ?? "Agent", active: person != nil))
                .help("Inspect an agent in this scope").accessibilityLabel("Agent, \(person ?? "all")")
            Spacer(minLength: 0)
        }
        .buttonStyle(.plain)
        .menuStyle(.borderlessButton).menuIndicator(.visible)
        .font(.system(size: 12.5, weight: .medium))
        .padding(.horizontal, 12).frame(height: 41)
        .background(StationDeskColor.panel)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
            .foregroundStyle(StationDeskColor.secondary).accessibilityHidden(true)
    }

    private func item(_ title: String, icon: String, current: Bool, count: Int? = nil, menu: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title).lineLimit(1).truncationMode(.middle).fontWeight(current ? .semibold : .medium)
            if let count { Text("\(count)").monospacedDigit() }
        }
        .foregroundStyle(current ? WorkshopState.working.tint : StationDeskColor.secondary)
        .padding(.horizontal, menu ? 0 : 9).frame(minHeight: 28)
        .background(current && !menu ? WorkshopState.working.tint.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }
}

private struct ScopeMenu: ViewModifier {
    let title: String
    let active: Bool

    func body(content: Content) -> some View {
        content
            .frame(width: min(139, max(82, 45 + CGFloat(title.count) * 7.3)))
            .padding(.horizontal, 7).frame(height: 28)
            .background(active ? WorkshopState.working.tint.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}
