import SwiftUI

enum StationDeskColor {
    static let base = dynamic(0xF9FAFC, 0x141C25)
    static let panel = dynamic(0xF0F4F7, 0x18232E)
    static let raised = dynamic(0xE8EEF4, 0x1C2A36)
    static let secondary = dynamic(0x485D6D, 0xB6C7D3)
    static let rule = dynamic(0xD6E0E7, 0x32424E)
    static let hover = dynamic(0xDAE6ED, 0x243744)
    static let selection = dynamic(0xCFE1ED, 0x304858)
    static let request = dynamic(0xFFF0D3, 0x332D24)
    static let amber = Color(nsColor: NSColor(hex: 0xFFC368))

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

struct StationDeskPortrait: View {
    let agent: WorkshopAgent
    var size: CGFloat = 35

    var body: some View {
        Image(decorative: StationPeople.portrait(for: agent.id), scale: 1)
            .interpolation(.none).resizable().frame(width: size, height: size)
            .background(StationDeskColor.hover)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(agent.state == .needsInput ? StationDeskColor.amber : .primary.opacity(0.13),
                                           lineWidth: agent.state == .needsInput ? 1.5 : 0.6))
    }
}

struct StationDeskState: View {
    let agent: WorkshopAgent

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: agent.stationSymbol).accessibilityHidden(true)
            Text(agent.stationActivity)
        }.font(.system(size: 12, weight: agent.state == .needsInput ? .semibold : .medium))
            .foregroundStyle(agent.state.tint).lineLimit(1)
    }
}

struct StationDeskWork: View {
    let index: StationDeskIndex
    @Binding var navigation: StationDeskNavigation
    @Binding var highlighted: String?
    @State private var showInactive = false
    var sampleTime: Date?
    var expanded: Bool
    var choose: (String) -> Void

    private var filters: StationDeskFilters {
        var local = navigation.filters
        if navigation.current.path != nil { local.project = nil }
        return local
    }
    private var hasFilters: Bool { filters != StationDeskFilters() }
    private var showOthers: Bool { !expanded && !hasFilters && navigation.current.selection != nil }

    var body: some View {
        let entries = index.rows(matching: filters, pinned: navigation.pinned)
        let agents = showOthers ? entries.filter { $0.id != navigation.current.selection } : entries
        GeometryReader { geo in
            let table = expanded && geo.size.width >= 674
            VStack(alignment: .leading, spacing: 0) {
                if table {
                    HStack(spacing: 12) {
                        heading(agents)
                        controls(compact: false).frame(maxWidth: 375)
                    }.padding(.horizontal, 16).padding(.vertical, 12)
                } else {
                    VStack(alignment: .leading, spacing: 9) {
                        heading(agents)
                        controls(compact: geo.size.width < 333)
                    }.padding(.horizontal, 12).padding(.vertical, 10)
                }
                Divider()
                if hasFilters, let id = navigation.current.selection, let selected = index.byID[id], !index.matches(selected, filters: filters) {
                    Label("Selection outside filters", systemImage: "line.3.horizontal.decrease.circle")
                        .foregroundStyle(StationDeskColor.secondary).font(.system(size: 12))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                    Divider()
                }
                if table {
                    HStack(spacing: 9) {
                        Text("Agent & model").frame(width: 149, alignment: .leading)
                        Text("Assignment").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Project").frame(width: 98, alignment: .leading)
                        Text("Latest activity").frame(width: 139, alignment: .leading)
                        Text("Last seen").frame(width: 71, alignment: .trailing)
                    }.font(.system(size: 12, weight: .medium)).foregroundStyle(StationDeskColor.secondary)
                        .padding(.horizontal, 16).padding(.vertical, 8).background(StationDeskColor.base)
                    Divider()
                }
                if agents.isEmpty {
                    VStack(spacing: 10) {
                        Text("No matching sessions").foregroundStyle(StationDeskColor.secondary)
                        Button("Clear filters") { navigation.filters = .init() }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    TimelineView(.periodic(from: .now, by: 15)) { context in
                        rows(agents, table: table, now: sampleTime ?? context.date, fixPin: geo.size.height > 315)
                    }
                }
            }
        }.background(StationDeskColor.panel)
    }

    private func heading(_ agents: [WorkshopAgent]) -> some View {
        HStack(spacing: 8) {
            Text(expanded ? "Current work" : "Now").font(.system(size: 16, weight: .semibold))
            let count = agents.count
            let working = agents.filter(\.state.isWorking).count
            let others = count == 1 ? "1 other agent" : "\(count) other agents"
            Text(showOthers ? "\(others) · \(working) working" : "\(working) working · \(count) \(hasFilters ? "shown" : "total")")
                .monospacedDigit().foregroundStyle(StationDeskColor.secondary)
            Spacer(minLength: 0)
            if hasFilters {
                Button("Clear") { navigation.filters = .init() }
                    .buttonStyle(.link).accessibilityLabel("Clear work filters")
            }
            if !expanded {
                Button { navigation.show(.now) } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 20, height: 20)
                }.buttonStyle(.plain).help("Expand current work (W)").accessibilityLabel("Expand current work")
            }
        }.font(.system(size: 12)).lineLimit(1)
    }

    private func controls(compact: Bool) -> some View {
        HStack(spacing: 5) {
            if navigation.current.path == nil {
                control(filters.project.flatMap { index.projectLabels[$0] } ?? (compact ? "Projects" : "All projects"), name: "Project", active: filters.project != nil) {
                    Picker("Project", selection: $navigation.filters.project) {
                        Text("All projects").tag(String?.none)
                        ForEach(index.projects) { room in
                            Text(index.projectLabels[room.path] ?? room.name).tag(Optional(room.path))
                        }
                    }.pickerStyle(.inline)
                }
            }
            control(filters.model ?? (compact ? "Models" : "All models"), name: "Model", active: filters.model != nil) {
                Picker("Model", selection: $navigation.filters.model) {
                    Text("All models").tag(String?.none)
                    ForEach(index.models, id: \.self) { model in Text(model).tag(Optional(model)) }
                }.pickerStyle(.inline)
            }
            control(compact && filters.status == .all ? "States" : filters.status.rawValue, name: "Status", active: filters.status != .all) {
                Picker("Status", selection: $navigation.filters.status) {
                    ForEach(StationDeskStatus.allCases, id: \.self) { status in Text(status.rawValue).tag(status) }
                }.pickerStyle(.inline)
            }
        }
    }

    private func control<Content: View>(_ title: String, name: String, active: Bool,
                                        @ViewBuilder content: () -> Content) -> some View {
        Menu(content: content) {
            Text(title).lineLimit(1).truncationMode(.middle)
        }
        .menuStyle(.borderlessButton).controlSize(.small)
        .foregroundStyle(active ? WorkshopState.working.tint : StationDeskColor.secondary)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 25)
        .background(StationDeskColor.raised, in: RoundedRectangle(cornerRadius: 5))
        .overlay {
            RoundedRectangle(cornerRadius: 5).strokeBorder(active ? WorkshopState.working.tint : StationDeskColor.rule)
                .allowsHitTesting(false)
        }
        .accessibilityLabel("\(name), \(title)").help("Filter by \(name.lowercased()) · \(title)")
    }

    @ViewBuilder
    private func rows(_ agents: [WorkshopAgent], table: Bool, now: Date, fixPin: Bool) -> some View {
        let fixed = fixPin && agents.count > 1 && agents.first?.id == navigation.pinned
        if fixed, let first = agents.first { row(first, table: table, now: now) }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    let visible = Array(agents.dropFirst(fixed ? 1 : 0))
                    if !expanded && !hasFilters && navigation.current.mode == .scene && navigation.current.path == nil {
                        liveRows(visible, now: now)
                    } else {
                        ForEach(visible) { agent in
                            row(agent, table: table, now: now).id(agent.id)
                        }
                    }
                }
            }
            .onChange(of: navigation.current.selection, initial: true) { _, selected in
                if !showOthers, let selected, agents.contains(where: { $0.id == selected }) {
                    proxy.scrollTo(selected, anchor: .center)
                }
            }
            .onChange(of: filters) { _, _ in
                if let first = agents.dropFirst(fixed ? 1 : 0).first { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
    }

    @ViewBuilder private func liveRows(_ agents: [WorkshopAgent], now: Date) -> some View {
        let active = agents.filter(\.isOnLiveFloor)
        let others = agents.filter { !$0.isOnLiveFloor }
        ForEach(active) { agent in row(agent, table: false, now: now).id(agent.id) }
        if !others.isEmpty {
            Button { showInactive.toggle() } label: {
                HStack(spacing: 7) {
                    Image(systemName: showInactive ? "chevron.down" : "chevron.right")
                        .frame(width: 11).font(.system(size: 10, weight: .semibold))
                    Text("Other sessions").fontWeight(.medium)
                    Text("\(others.count)").monospacedDigit()
                    Spacer()
                }
                .font(.system(size: 12.5)).foregroundStyle(StationDeskColor.secondary)
                .padding(.horizontal, 14).frame(height: 37)
                .background(StationDeskColor.base).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showInactive ? "Expanded" : "Collapsed")
            .help("Finished, idle, interrupted and unconfirmed sessions")
            if showInactive {
                ForEach(others) { agent in row(agent, table: false, now: now).id(agent.id) }
            }
        }
        let changes = index.recentChanges(at: now)
        if !changes.isEmpty && (!showInactive || others.isEmpty) {
            Divider()
            HStack {
                Text("Recent changes").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("Activity") { navigation.show(.activity) }.buttonStyle(.link)
                    .font(.system(size: 12)).help("Open the activity timeline (V)")
            }.padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 6)
            ForEach(changes) { change in
                Button { choose(change.agent.id) } label: {
                    HStack(spacing: 9) {
                        StationDeskPortrait(agent: change.agent, size: 25)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(change.agent.stationName).fontWeight(.medium)
                                Text(index.projectName(for: change.agent))
                                    .foregroundStyle(StationDeskColor.secondary).truncationMode(.middle)
                            }
                            Text(change.event.label).foregroundStyle(change.event.state.tint)
                        }
                        Spacer(minLength: 0)
                        Text(change.event.date, format: .dateTime.hour().minute())
                            .monospacedDigit().foregroundStyle(StationDeskColor.secondary)
                    }
                    .font(.system(size: 12)).lineLimit(1)
                    .padding(.horizontal, 14).padding(.vertical, 7).contentShape(Rectangle())
                    .background(highlighted == change.agent.id ? StationDeskColor.hover : .clear)
                }
                .buttonStyle(.plain)
                .help("\(change.event.date.formatted()) · \(index.assignment(for: change.agent))")
            }
        }
    }

    private func row(_ agent: WorkshopAgent, table: Bool, now: Date) -> some View {
        StationDeskWorkRow(agent: agent, project: index.projectName(for: agent), assignment: index.assignment(for: agent), now: now, table: table,
                           highlighted: highlighted == agent.id, selected: navigation.current.selection == agent.id, pinned: navigation.pinned == agent.id,
                           action: { choose(agent.id) })
            .onHover { inside in
                if inside { highlighted = agent.id }
                else if highlighted == agent.id { highlighted = nil }
            }
    }
}

private struct StationDeskWorkRow: View {
    let agent: WorkshopAgent
    let project: String
    let assignment: String
    let now: Date
    let table: Bool
    let highlighted: Bool
    let selected: Bool
    let pinned: Bool
    let action: () -> Void

    private var background: Color {
        if selected { return StationDeskColor.selection }
        if highlighted { return StationDeskColor.hover }
        if agent.state == .needsInput { return StationDeskColor.request }
        return pinned ? StationDeskColor.raised : .clear
    }

    var body: some View {
        Button(action: action) {
            Group {
                if table { wideRow } else { compactRow }
            }
            .padding(.vertical, table ? 12 : 10).padding(.horizontal, table ? 16 : 12)
            .background(background).contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(StationDeskColor.rule).frame(height: 1) }
        }.buttonStyle(.plain)
            .accessibilityLabel("\(agent.stationName), \(agent.stationModel), \(project), \(assignment), \(agent.stationActivity), \(age)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help("\(agent.stationName) · \(agent.stationModel) · \(project)\n\(assignment)\n\(agent.stationActivity) · \(age)")
    }

    private var name: some View {
        HStack(spacing: 4) {
            Text(agent.stationName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            if pinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(WorkshopState.needsInput.tint) }
        }
    }
    private var model: some View {
        Text(agent.stationModel).font(.system(size: 12)).lineLimit(1).foregroundStyle(StationDeskColor.secondary)
    }
    private var title: some View {
        Text(assignment).font(.system(size: 13, weight: .medium))
            .foregroundStyle(agent.state == .completed || agent.state == .idle ? StationDeskColor.secondary : .primary)
            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
    }
    private var projectLabel: some View {
        Text(project).font(.system(size: 12)).foregroundStyle(StationDeskColor.secondary).lineLimit(1).truncationMode(.middle)
    }
    private var age: String {
        guard let date = agent.stationLastConfirmed else { return "Unknown" }
        if agent.state == .unavailable { return date.formatted(date: .omitted, time: .shortened) }
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "Just now" }
        if seconds < 3600 { return "\(seconds / 60)m ago" }
        if seconds < 86400 { return "\(seconds / 3600)h ago" }
        return "\(seconds / 86400)d ago"
    }
    private var time: some View {
        Text((agent.state == .unavailable && !table && agent.stationLastConfirmed != nil ? "Last seen " : "") + age)
            .font(.system(size: 12)).monospacedDigit().foregroundStyle(StationDeskColor.secondary).lineLimit(1)
    }
    private var wideRow: some View {
        HStack(spacing: 9) {
            HStack(spacing: 9) {
                StationDeskPortrait(agent: agent)
                VStack(alignment: .leading, spacing: 3) { name; model }
            }.frame(width: 149, alignment: .leading)
            title.frame(maxWidth: .infinity, alignment: .leading)
            projectLabel.frame(width: 98, alignment: .leading)
            StationDeskState(agent: agent).frame(width: 139, alignment: .leading)
            time.frame(width: 71, alignment: .trailing)
        }
    }
    private var compactRow: some View {
        HStack(alignment: .top, spacing: 10) {
            StationDeskPortrait(agent: agent).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    name.layoutPriority(2)
                    model.layoutPriority(1)
                    Spacer(minLength: 0)
                    projectLabel
                }
                title
                HStack(spacing: 4) {
                    StationDeskState(agent: agent)
                    Spacer(minLength: 0)
                    time
                }
            }
        }
    }
}
