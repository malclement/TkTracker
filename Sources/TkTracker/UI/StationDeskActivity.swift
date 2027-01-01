import SwiftUI

/// A mark is a recorded transition. Silent periods are left empty, including
/// the period between the newest event and an unconfirmed current state.
struct StationDeskActivity: View {
    let index: StationDeskIndex
    @Binding var navigation: StationDeskNavigation
    var sampleTime: Date?
    let choose: (String) -> Void
    @State private var span = 15
    @State private var hoverID: String?

    private var projects: [WorkshopProject] {
        index.projects.filter { navigation.current.path == nil || $0.path == navigation.current.path }
    }
    private func rows(_ project: WorkshopProject) -> [WorkshopAgent] {
        project.agents.filter { !navigation.current.requestsOnly || $0.state == .needsInput }
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 525
            let rooms = projects.filter { !rows($0).isEmpty }
            TimelineView(.periodic(from: .now, by: 15)) { context in
                let time = sampleTime ?? context.date
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Text("Activity").font(.system(size: 16, weight: .semibold))
                        Picker("Time window", selection: $span) {
                            Text("15 min").tag(15)
                            Text("1 hour").tag(60)
                            Text("6 hours").tag(360)
                            Text("24 hours").tag(1440)
                        }.labelsHidden().frame(width: 92).controlSize(.small)
                        Spacer(minLength: 0)
                        Toggle(isOn: Binding(get: { navigation.current.requestsOnly }, set: { _ in navigation.toggleRequests() })) {
                            Label("Requests only", systemImage: "hand.raised")
                        }.toggleStyle(.button).controlSize(.small)
                    }.padding(.horizontal, 12).padding(.vertical, 11)
                    HStack(spacing: 8) {
                        Text("Agent & model").frame(width: compact ? 117 : 154, alignment: .leading)
                        HStack(spacing: 0) {
                            Text(time.addingTimeInterval(-Double(span * 60)), style: .time)
                            Spacer(minLength: 0)
                            Text(time, style: .time)
                        }.monospacedDigit()
                        Text("Latest activity").frame(width: compact ? 110 : 135, alignment: .trailing)
                    }.font(.system(size: 12, weight: .medium)).foregroundStyle(StationDeskColor.secondary)
                        .padding(.horizontal, 12).padding(.vertical, 7).background(StationDeskColor.panel)
                    Divider()
                    if rooms.isEmpty {
                        VStack(spacing: 8) {
                            Text("No requests here.")
                            Button("Show everyone") { navigation.toggleRequests() }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(alignment: .leading, spacing: 0) {
                                    ForEach(rooms) { room in
                                        Button { navigation.open(room.path) } label: {
                                            HStack(spacing: 7) {
                                                Image(systemName: "building.2")
                                                Text(index.projectLabels[room.path] ?? room.name).fontWeight(.semibold).lineLimit(1)
                                                Text("\(room.sessions.count) \(room.sessions.count == 1 ? "session" : "sessions")")
                                                    .foregroundStyle(StationDeskColor.secondary)
                                                Spacer()
                                                Image(systemName: "chevron.right").font(.caption)
                                            }.font(.system(size: 12)).padding(12).contentShape(Rectangle())
                                        }.buttonStyle(.plain).help("See \(room.name) in the Station")
                                        ForEach(rows(room)) { agent in
                                            row(agent, now: time, compact: compact).id(agent.id)
                                        }
                                        Divider()
                                    }
                                }
                            }.onChange(of: navigation.current.selection, initial: true) { _, selected in
                                if let selected { proxy.scrollTo(selected, anchor: .center) }
                            }
                        }
                    }
                    Text("Each mark is a recorded change · Up to 12 per agent")
                        .font(.system(size: 12)).foregroundStyle(StationDeskColor.secondary)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                }
            }
        }.background(StationDeskColor.base)
    }

    private func row(_ agent: WorkshopAgent, now: Date, compact: Bool) -> some View {
        let selected = navigation.current.selection == agent.id
        return Button { choose(agent.id) } label: {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    StationDeskPortrait(agent: agent, size: compact ? 22 : 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(agent.stationName).fontWeight(.medium)
                        Text(agent.stationModel).foregroundStyle(StationDeskColor.secondary)
                    }.font(.system(size: 12)).lineLimit(1)
                }
                .padding(.leading, agent.parentID == nil ? 0 : (compact ? 8 : 13))
                .frame(width: compact ? 117 : 154, alignment: .leading)
                track(agent, now: now)
                if compact {
                    Text(agent.stationActivity).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(agent.state.tint).lineLimit(2).multilineTextAlignment(.trailing)
                        .frame(width: 110, alignment: .trailing)
                } else {
                    StationDeskState(agent: agent).frame(width: 135, alignment: .trailing)
                }
            }.padding(.horizontal, 12).padding(.vertical, 7)
                .background(selected ? StationDeskColor.selection : hoverID == agent.id ? StationDeskColor.hover : .clear)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hoverID = $0 ? agent.id : nil }
            .accessibilityLabel("\(agent.stationName), \(agent.stationModel), \(agent.stationAssignment), \(agent.stationActivity)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help("\(agent.stationName) · \(agent.stationAssignment)\n\(agent.stationActivity)")
    }

    private func track(_ agent: WorkshopAgent, now: Date) -> some View {
        let start = now.addingTimeInterval(-Double(span * 60))
        let events = agent.events.filter { $0.date >= start && $0.date <= now }
        return GeometryReader { geometry in
            let width = max(0, geometry.size.width - 8)
            ZStack(alignment: .leading) {
                Rectangle().fill(StationDeskColor.rule).frame(height: 1)
                ForEach(0..<5, id: \.self) { mark in
                    Rectangle().fill(StationDeskColor.rule).frame(width: 1, height: 14)
                        .offset(x: 4 + width * Double(mark) / 4)
                }
                ForEach(events) { event in
                    let fraction = event.date.timeIntervalSince(start) / Double(span * 60)
                    RoundedRectangle(cornerRadius: 2).fill(event.state.tint)
                        .frame(width: 6, height: event.state == .needsInput ? 20 : 12)
                        .offset(x: 1 + width * fraction)
                        .help(event.date.formatted(date: .omitted, time: .standard) + " · " + event.label)
                }
            }.frame(maxHeight: .infinity, alignment: .center)
        }.frame(height: 24).accessibilityHidden(true)
    }
}
