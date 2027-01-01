import SwiftUI

/// Keep the camera and person at the same scale while changing selection.
/// The expanded Now view carries all events, accounting and session actions.
struct StationDeskSelection: View {
    let agent: WorkshopAgent
    let index: StationDeskIndex
    @Binding var navigation: StationDeskNavigation
    let conversation: (() -> Void)?
    let choose: (String) -> Void

    private var pinned: Bool { navigation.pinned == agent.id }
    private var parent: WorkshopAgent? {
        guard let id = agent.parentID, id != agent.id else { return nil }
        return index.byID[id]
    }
    private var children: [WorkshopAgent] {
        index.agents.filter { $0.parentID == agent.id && $0.id != agent.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                StationDeskPortrait(agent: agent, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(agent.stationName).font(.system(size: 17, weight: .semibold))
                    HStack(spacing: 5) {
                        Text(agent.stationModel).foregroundStyle(StationDeskColor.secondary)
                        if navigation.current.path == nil {
                            Button { navigation.choose(agent.id, in: index, mode: .scene) } label: {
                                Text(index.projectName(for: agent)).truncationMode(.middle)
                                Image(systemName: "arrow.up.right").font(.system(size: 9))
                            }
                            .buttonStyle(.link)
                            .help("See this agent in \(index.projectName(for: agent))")
                        }
                    }.font(.system(size: 12, weight: .medium))
                }.lineLimit(1).help("\(agent.stationName) · \(agent.stationModel) · \(agent.source.displayName)")
                Spacer(minLength: 0)
                HStack(spacing: 1) {
                    Button { navigation.pinned = pinned ? nil : agent.id } label: {
                        Image(systemName: pinned ? "pin.fill" : "pin")
                            .foregroundStyle(pinned ? WorkshopState.needsInput.tint : StationDeskColor.secondary)
                            .frame(width: 26, height: 26).contentShape(Rectangle())
                    }.help(pinned ? "Unpin agent" : "Keep this agent at the top of Now")
                        .accessibilityLabel(pinned ? "Unpin agent" : "Pin agent")
                    Button { navigation.closeInspector() } label: {
                        Image(systemName: "xmark").frame(width: 26, height: 26).contentShape(Rectangle())
                    }.help("Close details").accessibilityLabel("Close details")
                }.buttonStyle(.plain)
            }
            Text(index.assignment(for: agent))
                .font(.system(size: 15, weight: .semibold)).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true).help(index.assignment(for: agent))
                .textSelection(.enabled)
            HStack(spacing: 5) {
                StationDeskState(agent: agent)
                Spacer(minLength: 0)
                if let time = agent.stationLastConfirmed {
                    Text("Last seen \(time.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 12)).monospacedDigit().foregroundStyle(StationDeskColor.secondary)
                        .lineLimit(1).help(time.formatted(date: .abbreviated, time: .standard))
                }
            }
            if agent.state == .needsInput {
                Text("Respond in the original session.").font(.system(size: 12))
                    .foregroundStyle(StationDeskColor.secondary)
            } else if agent.state == .unavailable, let confirmed = agent.events.last(where: { $0.state != .unavailable }) {
                Text("Last confirmed · \(confirmed.label)").font(.system(size: 12))
                    .foregroundStyle(StationDeskColor.secondary).lineLimit(1)
            }
            HStack(spacing: 8) {
                if let parent {
                    Text("Reports to").foregroundStyle(StationDeskColor.secondary)
                    Button { choose(parent.id) } label: {
                        HStack(spacing: 5) {
                            StationDeskPortrait(agent: parent, size: 23)
                            Text(parent.stationName).fontWeight(.medium)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).help("\(parent.stationName) · \(index.assignment(for: parent))")
                } else if !children.isEmpty {
                    Text("Team").foregroundStyle(StationDeskColor.secondary)
                    HStack(spacing: 5) {
                        ForEach(children.prefix(3)) { child in
                            Button { choose(child.id) } label: {
                                StationDeskPortrait(agent: child, size: 24)
                            }.buttonStyle(.plain).help("\(child.stationName) · \(index.assignment(for: child))")
                                .accessibilityLabel("Inspect \(child.stationName), \(child.stationActivity)")
                        }
                        if children.count > 3 {
                            Button { navigation.show(.now) } label: {
                                Text("+\(children.count - 3)").monospacedDigit().frame(minHeight: 24)
                            }.buttonStyle(.link).fixedSize().help("See all delegated agents")
                                .accessibilityLabel("Show all \(children.count) delegated agents")
                        }
                    }
                } else {
                    Text(index.projectName(for: agent)).foregroundStyle(StationDeskColor.secondary)
                }
                Spacer(minLength: 1)
                Button { navigation.show(.now) } label: {
                    HStack(spacing: 3) {
                        Text("Details")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }.frame(height: 24).contentShape(Rectangle())
                }.buttonStyle(.link).help("See recent activity, team and session details in Now (W)")
                    .accessibilityLabel("Show full details for \(agent.stationName)").fixedSize()
            }.lineLimit(1).font(.system(size: 12))
            StationConversationButton(action: conversation)
        }
        .padding(.horizontal, 15).padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StationDeskColor.raised)
    }
}

struct StationDeskInspector: View {
    let agent: WorkshopAgent
    let index: StationDeskIndex
    @Binding var navigation: StationDeskNavigation
    var tokens: Int64?
    var history: (() -> Void)?
    let conversation: (() -> Void)?
    var choose: (String) -> Void

    private var isPinned: Bool { navigation.pinned == agent.id }
    private var parent: WorkshopAgent? { agent.parentID.flatMap { index.byID[$0] } }
    private var children: [WorkshopAgent] { index.agents.filter { $0.parentID == agent.id && $0.id != agent.id } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                identity
                Divider()
                details
            }.padding(15)
        }.id(agent.id).background(StationDeskColor.raised)
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                StationDeskPortrait(agent: agent, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(agent.stationName).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    Text(agent.stationModel).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text(agent.source.displayName + " · " + (agent.parentSessionID == nil ? "Session lead" : "Subagent"))
                        .font(.system(size: 12)).foregroundStyle(StationDeskColor.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button { navigation.closeInspector() } label: {
                    Image(systemName: "xmark").frame(width: 22, height: 22)
                }.buttonStyle(.plain).accessibilityLabel("Close details").help("Close details")
            }
            Text(index.assignment(for: agent)).font(.system(size: 15, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            HStack(spacing: 8) {
                StationDeskState(agent: agent)
                if let time = agent.stationLastConfirmed {
                    Text("· \(time.formatted(date: .omitted, time: .shortened))")
                        .foregroundStyle(StationDeskColor.secondary).font(.system(size: 12))
                        .help("Last confirmed \(time.formatted(date: .abbreviated, time: .standard))")
                }
            }
            HStack(spacing: 7) {
                Button { navigation.pinned = isPinned ? nil : agent.id } label: {
                    Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash" : "pin")
                }.help(isPinned ? "Unpin agent" : "Keep this agent at the top of Now")
                if navigation.current.mode != .scene || navigation.current.path == nil { Button("See room") { navigation.choose(agent.id, in: index, mode: .scene) } }
                if navigation.current.mode != .activity { Button("Activity") { navigation.show(.activity) } }
            }.controlSize(.small)
            StationConversationButton(action: conversation)
            Group {
                if agent.state == .unavailable, let last = agent.events.last(where: { $0.state != .unavailable }) {
                    Text("Last confirmed activity · \(last.label)")
                } else if agent.state == .needsInput {
                    Text("Respond in the original session.")
                } else if agent.activity != agent.stationActivity {
                    Text(agent.activity)
                }
            }.font(.system(size: 12)).foregroundStyle(StationDeskColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let parent, parent.id != agent.id {
                teamTitle("Reports to")
                link(parent)
            }
            if !children.isEmpty {
                teamTitle("Delegated agents · \(children.count)")
                ForEach(children) { link($0) }
            }
        }
    }

    private func teamTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).padding(.top, 4)
    }

    private func link(_ other: WorkshopAgent) -> some View {
        Button { choose(other.id) } label: {
            HStack(spacing: 7) {
                StationDeskPortrait(agent: other, size: 23)
                Text(other.stationName).lineLimit(1)
                Spacer(minLength: 2)
                StationDeskState(agent: other)
            }.font(.system(size: 12)).contentShape(Rectangle())
        }.buttonStyle(.plain).help("\(other.stationName) · \(index.assignment(for: other))")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recent activity").font(.system(size: 13, weight: .semibold))
            if agent.events.isEmpty { Text("No recorded transitions").foregroundStyle(StationDeskColor.secondary) }
            ForEach(agent.events.reversed()) { event in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(event.date, style: .time).monospacedDigit().foregroundStyle(StationDeskColor.secondary).lineLimit(1)
                    Image(systemName: event.state.symbol).foregroundStyle(event.state.tint).frame(width: 13)
                        .accessibilityLabel(event.state.label)
                    Text(event.label).fixedSize(horizontal: false, vertical: true)
                }.help(event.date.formatted(date: .abbreviated, time: .standard))
            }
            Divider().padding(.vertical, 3)
            if let time = agent.stationLastConfirmed {
                metadata("Last seen", time.formatted(date: .abbreviated, time: .standard))
            }
            metadata("Project", index.projectName(for: agent))
            metadata("Session", String(agent.sessionID.prefix(8)))
            if let tokens { metadata("Recorded tokens", Format.tokens(tokens)) }
            if let history { Button("Session history…", action: history).controlSize(.small) }
        }.font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metadata(_ key: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key).foregroundStyle(StationDeskColor.secondary)
            Spacer(minLength: 5)
            Text(value).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
        }
    }
}

struct StationDeskSearch: View {
    let index: StationDeskIndex
    let open: (String) -> Void
    let select: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var cursor = 0
    @FocusState private var focused: Bool

    private enum Match: Identifiable {
        case project(WorkshopProject)
        case agent(WorkshopAgent)

        var id: String {
            switch self {
            case .project(let room): return "room/" + room.path
            case .agent(let agent): return "agent/" + agent.id
            }
        }
    }

    private var results: [Match] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let rooms = index.projects.filter { term.isEmpty || $0.name.localizedStandardContains(term) }
        return rooms.map(Match.project) + index.search(query).map(Match.agent)
    }

    var body: some View {
        let matches = results
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find a model, agent, project or task", text: $query)
                    .textFieldStyle(.plain).font(.system(size: 15)).focused($focused)
                    .onSubmit { if matches.indices.contains(cursor) { activate(matches[cursor]) } }
                    .onKeyPress(.downArrow) { step(by: 1, count: matches.count) }
                    .onKeyPress(.upArrow) { step(by: -1, count: matches.count) }
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 20, height: 20) }
                    .buttonStyle(.plain).accessibilityLabel("Close search")
            }.padding(14)
            Divider()
            if matches.isEmpty {
                Text("No matching projects or agents").foregroundStyle(.secondary).padding(25)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(matches.enumerated()), id: \.element.id) { offset, match in
                                Button { activate(match) } label: {
                                    result(match).padding(8).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(cursor == offset ? StationDeskColor.selection : .clear, in: RoundedRectangle(cornerRadius: 6))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).id(offset).onHover { if $0 { cursor = offset } }
                            }
                        }.padding(6)
                    }.frame(height: min(320, CGFloat(matches.count) * 55 + 12))
                        .onChange(of: cursor) { _, value in proxy.scrollTo(value) }
                        .onChange(of: query) { _, _ in proxy.scrollTo(0, anchor: .top) }
                }
            }
        }.frame(width: 450).onAppear { focused = true }
            .onChange(of: query) { _, _ in cursor = 0 }
            .onChange(of: matches.count) { _, count in cursor = max(0, min(cursor, count - 1)) }
            .onExitCommand { dismiss() }
    }

    private func step(by delta: Int, count: Int) -> KeyPress.Result {
        if count > 0 { cursor = (cursor + delta + count) % count }
        return .handled
    }

    private func activate(_ match: Match) {
        dismiss()
        switch match {
        case .agent(let agent): select(agent.id)
        case .project(let project): open(project.path)
        }
    }

    @ViewBuilder private func result(_ match: Match) -> some View {
        HStack(spacing: 10) {
            switch match {
            case .project(let room):
                Image(systemName: "building.2").frame(width: 33, height: 33)
                Text(index.projectLabels[room.path] ?? room.name).fontWeight(.semibold).lineLimit(1)
                Spacer()
                Text("\(room.agents.count) agents").foregroundStyle(.secondary)
            case .agent(let agent):
                StationDeskPortrait(agent: agent, size: 33)
                VStack(alignment: .leading, spacing: 3) {
                    Text(agent.stationName + " · " + agent.stationModel).fontWeight(.semibold).lineLimit(1)
                    Text(index.projectName(for: agent) + " · " + index.assignment(for: agent))
                        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 1)
                StationDeskState(agent: agent).fixedSize()
            }
        }
    }
}

private struct StationConversationButton: View {
    let action: (() -> Void)?
    var body: some View {
        Button { action?() } label: {
            HStack(spacing: 7) {
                Image(systemName: action != nil ? "text.bubble" : "lock")
                Text(action != nil ? "Conversation" : "Conversation hidden")
                Spacer()
                if action != nil { Image(systemName: "chevron.right").font(.caption) }
            }
            .font(.system(size: 12.5, weight: .semibold)).padding(.horizontal, 10).frame(height: 32)
            .background(StationDeskColor.selection, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(action == nil)
        .help(action != nil ? "Read and search recent messages (C)" : "Conversation requires a confirmed session and visible titles")
    }
}
