import SwiftUI
import AppKit

extension WorkshopState {
    var tint: Color { Color(nsColor: ink) }
    var ink: NSColor {
        let pair: (UInt32, UInt32)
        switch self {
        case .working, .usingTool: pair = (0x167463, 0x77CBB4)
        case .needsInput: pair = (0x92551D, 0xE4B166)
        case .waitingForAgents: pair = (0x7560AD, 0xBBA7E4)
        case .completed: pair = (0x377842, 0x8ACB92)
        case .interrupted: pair = (0xA34C46, 0xE3A09A)
        case .idle, .unavailable: return .secondaryLabelColor
        }
        return NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? pair.1 : pair.0)
        }
    }
}

struct WorkshopView: View {
    @Environment(UsageStore.self) private var store
    @State private var navigation: StationDeskNavigation
    private let snapshotAgents: [WorkshopAgent]?
    @State private var demo: Bool
    @State private var demoStep: Int
    @State private var demoCrowd: Int
    @State private var demoTime = Date()
    @State private var teamwork = false
    @State private var playing = false
    @State private var hiddenTitles = false
    @State private var searching = false
    @State private var showingInfo = false
    @State private var detail: FileDigest?
    @State private var conversationID: String?
    @State private var expandedConversation = false
    @State private var closedSession = false
    @State private var highlighted: String?

    init(demo: Bool = false, demoStep: Int = 0, mode: StationDeskMode = .scene,
         selectedID: String? = nil, focusedPath: String? = nil, crowd: Int = 0, overview: Bool = false, teamID: String? = nil, teamwork: Bool = false, conversation: Bool = false, snapshotAgents: [WorkshopAgent]? = nil) {
        self.snapshotAgents = snapshotAgents
        _demo = State(initialValue: demo)
        _teamwork = State(initialValue: teamwork)
        _conversationID = State(initialValue: conversation ? selectedID : nil)
        _demoStep = State(initialValue: demoStep)
        _demoCrowd = State(initialValue: crowd)
        var start = StationDeskNavigation()
        start.current = StationDeskRoute(mode: mode, path: focusedPath, selection: selectedID, overview: overview, teamID: teamID)
        _navigation = State(initialValue: start)
    }

    private var titlesOff: Bool { hiddenTitles || (!demo && store.privacyPolicy.omitTitles) }

    private var index: StationDeskIndex {
        let agents: [WorkshopAgent]
        if !demo { agents = store.visibleWorkshopAgents }
        else if teamwork { agents = WorkshopDemo.teamwork(now: demoTime) }
        else { agents = snapshotAgents ?? WorkshopDemo.agents(step: demoStep, now: sampleTime ?? demoTime, crowd: demoCrowd) }
        guard titlesOff else { return StationDeskIndex(agents) }
        return StationDeskIndex(agents.map { row in
            var item = row
            item.title = "Title hidden"
            return item
        })
    }

    private var loaded: Bool { demo || store.workshops.hasLoaded }
    private var mode: StationDeskMode { navigation.current.mode }
    private var sampleTime: Date? { demo ? demoTime.addingTimeInterval(Double(demoStep % 5) * 60) : nil }

    var body: some View {
        let index = index
        GeometryReader { geo in
            VStack(spacing: 0) {
                header(index, compact: geo.size.width < 820)
                Divider()
                if index.agents.isEmpty && mode == .scene && loaded && !navigation.current.overview {
                    primary(index).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if index.agents.isEmpty {
                    emptyState
                } else {
                    StationScopeBar(index: index, navigation: $navigation, choose: { select($0, in: index) })
                    Divider()
                    if mode == .scene && navigation.current.overview {
                        StationOverview(index: index, open: { navigation.open($0) },
                                        team: { navigation.team($0, in: index) }, select: { select($0, in: index) },
                                        directory: index.projects.first { $0.id == navigation.current.path },
                                        browse: { navigation.directory($0) })
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        workspace(index.scoped(to: navigation.current), size: geo.size)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                Divider()
                footer(index, compact: geo.size.width < 880, width: geo.size.width)
            }
        }
        .background(StationDeskColor.base)
        .navigationTitle("Workshops")
        .toolbar { toolbar }
        .observeStation(when: !demo)
        .onChange(of: index.agents, initial: true) { _, _ in
            if let highlighted, index.byID[highlighted] == nil { self.highlighted = nil }
            reconcile(index)
        }
        .onChange(of: store.workshopFocusID, initial: true) { _, _ in reconcile(index) }
        .onChange(of: navigation.current) { _, route in
            highlighted = nil
            if conversationID != route.selection { closeConversation() }
        }
        .onChange(of: store.privacyPolicy) { closeConversation() }
        .onChange(of: store.profiles) { closeConversation() }
        .onChange(of: loaded) { _, _ in reconcile(index) }
        .onChange(of: titlesOff) { _, disabled in if disabled { detail = nil; searching = false; closeConversation() } }
        .sheet(item: $detail) { digest in
            let family = store.allDigests.filter { $0.source == digest.source && $0.profileId == digest.profileId }
            SessionDetailView(digest: sessionDigest(digest), allDigests: family.map(sessionDigest))
        }
        .task(id: playing) {
            guard playing && demo else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
                guard !Task.isCancelled else { return }
                if !searching && !showingInfo { nextDemoStep() }
                if demoStep == 4 { playing = false; return }
            }
        }
        .background {
            if !searching && !showingInfo && detail == nil && conversationID == nil && !index.agents.isEmpty { shortcuts(index) }
        }
    }

    private func sessionDigest(_ digest: FileDigest) -> FileDigest {
        var privacy = store.privacyPolicy
        privacy.omitTitles = titlesOff
        return privacy.apply(digest)
    }

    private func reconcile(_ index: StationDeskIndex) {
        if store.workshopFocusID != nil && demo { setDemo(false); return }
        guard loaded else { return }
        if let selected = navigation.current.selection, index.byID[selected] == nil { closedSession = true }
        navigation.reconcile(index)
        guard !demo, let destination = store.workshopFocusID else { return }
        store.workshopFocusID = nil
        guard index.byID[destination] != nil else { closedSession = true; return }
        detail = nil
        searching = false
        navigation.filters = .init()
        closedSession = false
        navigation.choose(destination, in: index, mode: .scene)
    }

    private func select(_ id: String, in index: StationDeskIndex) {
        closedSession = false
        navigation.choose(id, in: index, keepLive: true)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 12) {
                if store.showsSourceScope && !demo { SourceScopePicker() }
                Toggle("Demo", isOn: Binding(get: { demo }, set: setDemo))
                    .toggleStyle(.switch).controlSize(.small).help("Explore sample projects and agents")
                Button { showingInfo.toggle() } label: { Image(systemName: "info.circle") }
                    .accessibilityLabel("About Workshops and keyboard shortcuts")
                    .popover(isPresented: $showingInfo) { info }
            }
        }
    }

    private func header(_ index: StationDeskIndex, compact: Bool) -> some View {
        HStack(spacing: compact ? 6 : 12) {
            HStack(spacing: 2) {
                iconButton("chevron.left", navigation.canGoBack ? "Back in Workshops (Esc)" : "Back to previous page") {
                    if navigation.canGoBack { navigation.history() } else { store.navigation.back() }
                }.disabled(!navigation.canGoBack && !store.navigation.canGoBack)
                iconButton("chevron.right", "Forward") {
                    if navigation.canGoForward { navigation.history(forward: true) } else { store.navigation.forward() }
                }.disabled(!navigation.canGoForward && !store.navigation.canGoForward)
            }
            breadcrumbs(index, compact: compact)
            Spacer(minLength: 0)
            Picker("View", selection: Binding(get: { mode }, set: { navigation.show($0) })) {
                ForEach(StationDeskMode.allCases, id: \.self) { item in
                    Label(item.rawValue, systemImage: item.icon).tag(item)
                }
            }.pickerStyle(.segmented).labelsHidden().frame(width: compact ? 192 : 235)
            iconButton("magnifyingglass", "Find a model, project, agent or task (/)") {
                searching = true
            }.popover(isPresented: $searching, arrowEdge: .bottom) {
                StationDeskSearch(index: index, open: { navigation.open($0) }, select: { select($0, in: index) })
            }
            let count = index.requests.count
            if count > 0 {
                Button {
                    closedSession = false
                    navigation.nextRequest(in: index)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "hand.raised.fill")
                        Text(count == 1 ? "1 needs you" : "\(count) need you")
                    }.font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(nsColor: NSColor(hex: 0x362300)))
                        .padding(.horizontal, 10).frame(height: 29)
                        .background(StationDeskColor.amber, in: RoundedRectangle(cornerRadius: 6))
                }.buttonStyle(.plain).help("Next request across all projects (N)")
            }
        }.padding(.horizontal, compact ? 12 : 18).frame(height: 54).background(Theme.paper)
    }

    @ViewBuilder private func breadcrumbs(_ index: StationDeskIndex, compact: Bool) -> some View {
        let path = navigation.current.path
        let agent = navigation.current.selection.flatMap { index.byID[$0] }
        HStack(spacing: 7) {
            if compact && path != nil {
                iconButton("square.grid.2x2", "All projects") { navigation.global() }
            } else {
                Button("Workshops") { navigation.global() }.font(.title2.bold()).help("All projects (G)")
            }
            if path == nil && mode == .scene && !compact {
                crumb
                Text(navigation.current.overview ? "Global" : "Live")
            }
            if let path, let project = index.projectLabels[path] {
                crumb
                Button(project) { navigation.open(path) }.truncationMode(.middle).help(path)
            }
            if navigation.current.overview && path != nil && !compact {
                crumb
                Text("Teams & sessions")
            }
            if let id = navigation.current.teamID, let lead = index.byID[id], !compact {
                crumb
                Button("\(lead.stationName)’s team") { navigation.team(id, in: index) }
            }
            if let agent, !compact {
                crumb
                Text(agent.stationName).foregroundStyle(StationDeskColor.secondary)
            }
        }.lineLimit(1).font(.system(size: 13, weight: .semibold)).buttonStyle(.plain)
    }

    private var crumb: some View {
        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
            .foregroundStyle(StationDeskColor.secondary).accessibilityHidden(true)
    }

    private func iconButton(_ symbol: String, _ description: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 25, height: 25).contentShape(Rectangle())
        }.buttonStyle(.plain).help(description).accessibilityLabel(description)
    }

    private func closeConversation() {
        conversationID = nil
        expandedConversation = false
    }

    private func openConversation(_ agent: WorkshopAgent) -> (() -> Void)? {
        guard !titlesOff, agent.presenceConfirmed else { return nil }
        return {
            playing = false
            expandedConversation = false
            conversationID = agent.id
        }
    }

    @ViewBuilder private func workspace(_ index: StationDeskIndex, size: CGSize) -> some View {
        let selection = navigation.current.selection.flatMap { index.byID[$0] }
        let railWidth = min(366, max(286, size.width * 0.304))
        let reading = selection != nil && conversationID == selection?.id && !titlesOff
        HStack(spacing: 0) {
            if !reading || !expandedConversation {
                if mode == .now { work(index, expanded: true) }
                else { primary(index) }
            }
            if reading, let selection {
                if !expandedConversation { Divider() }
                let profile = store.profiles.first { $0.id == selection.profileID && $0.source == selection.source && $0.enabled }
                StationConversationView(agent: selection, index: index, profile: profile,
                                        policy: demo ? PrivacyPolicy() : store.privacyPolicy, demoTime: sampleTime,
                                        expanded: $expandedConversation, close: closeConversation)
                    .id(selection.id)
                    .frame(width: expandedConversation ? nil : min(510, max(326, size.width * 0.39)))
            } else if mode == .now {
                if let selection {
                    Divider()
                    inspector(selection, in: index).frame(width: min(332, max(255, size.width * 0.29)))
                }
            } else {
                Divider()
                VStack(spacing: 0) {
                    if let selection, index.agents.count == 1 {
                        inspector(selection, in: index)
                    } else {
                        if let selection {
                            StationDeskSelection(agent: selection, index: index, navigation: $navigation,
                                                 conversation: openConversation(selection), choose: { select($0, in: index) })
                            Divider()
                        }
                        work(index, expanded: false)
                    }
                }
                .frame(width: railWidth).background(StationDeskColor.panel)
            }
        }
    }

    @ViewBuilder private func primary(_ index: StationDeskIndex) -> some View {
        if mode == .scene {
            StationScene(index: index, focusedPath: navigation.current.path, selectedID: navigation.current.selection,
                         showLabels: navigation.labels, zoomStep: navigation.current.zoom, cameraReset: navigation.cameraReset,
                         clearSelection: { navigation.closeInspector() }, onSelect: { select($0, in: index) },
                         cameraAngle: navigation.current.angle, page: navigation.current.page,
                         focusRequest: navigation.focusRequest, highlighted: $highlighted, onPage: { number, project in
                             if let project { navigation.page(number, in: project) }
                             else { navigation.livePage(number, in: index) }
                         })
                .id(navigation.current.teamID)
                .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
        } else {
            StationDeskActivity(index: index, navigation: $navigation, sampleTime: sampleTime, choose: { select($0, in: index) })
        }
    }

    private func work(_ index: StationDeskIndex, expanded: Bool) -> some View {
        StationDeskWork(index: index, navigation: $navigation, highlighted: $highlighted, sampleTime: sampleTime, expanded: expanded,
                        choose: { select($0, in: index) })
    }

    private func inspector(_ agent: WorkshopAgent, in index: StationDeskIndex) -> some View {
        let digest = demo ? nil : store.allDigests.first {
            $0.path == agent.digestPath && $0.source == agent.source && ($0.profileId ?? $0.source.rawValue) == agent.profileID
        }
        let tokens = demo ? WorkshopDemo.tokens(for: [agent])[agent.id].map(Int64.init) : digest?.totals.total
        let history: (() -> Void)? = digest != nil ? { detail = digest } : nil
        return StationDeskInspector(agent: agent, index: index, navigation: $navigation, tokens: tokens, history: history, conversation: openConversation(agent),
                                    choose: { select($0, in: index) })
    }

    private func footer(_ index: StationDeskIndex, compact: Bool, width: CGFloat) -> some View {
        HStack(spacing: compact ? 7 : 12) {
            if closedSession && !demo {
                Button { closedSession = false } label: { Label("Session no longer visible", systemImage: "xmark.circle") }
                    .buttonStyle(.plain).help("Dismiss")
            } else if !demo && store.workshops.hasUncertainty {
                Button { showingInfo = true } label: { Label("Some status unavailable", systemImage: "questionmark.circle") }
                    .buttonStyle(.plain)
            } else if demo {
                demoControls(compact: compact)
            } else {
                Label("Live on this Mac", systemImage: "dot.radiowaves.left.and.right")
            }
            if !compact && !index.agents.isEmpty {
                Text("\(index.projects.count) \(index.projects.count == 1 ? "project" : "projects") · \(index.agents.count) \(index.agents.count == 1 ? "agent" : "agents")")
            }
            Spacer(minLength: 0)
            if let pinned = navigation.pinned.flatMap({ index.byID[$0] }) {
                Button { select(pinned.id, in: index) } label: {
                    Label(pinned.stationName, systemImage: "pin.fill").foregroundStyle(WorkshopState.needsInput.tint)
                }.buttonStyle(.plain).help("\(index.assignment(for: pinned)) · \(pinned.stationActivity)")
            }
            if mode == .scene, !navigation.current.overview, !expandedConversation {
                let route = navigation.current
                let projects = index.scoped(to: route).projects
                let page = StationLayout.page(containing: route.selection, projects: projects, path: route.path)
                StationRoomButton(layout: StationLayout(projects: projects, path: route.path, page: page ?? route.page),
                                  selected: route.selection, compact: width < 1030)
                Divider().frame(height: 16)
                cameraControls
                Divider().frame(height: 16)
                iconButton(navigation.labels ? "tag.fill" : "tag", navigation.labels ? "Hide scene labels" : "Show scene labels") {
                    navigation.labels.toggle()
                }
            }
            let hidesByPolicy = !demo && store.privacyPolicy.omitTitles
            iconButton(titlesOff ? "eye.slash" : "eye", hidesByPolicy ? "Titles hidden in Privacy settings" : titlesOff ? "Show titles" : "Hide titles") { hiddenTitles.toggle() }
                .disabled(!demo && store.privacyPolicy.omitTitles)
        }.font(.system(size: 12, weight: .medium)).lineLimit(1).foregroundStyle(StationDeskColor.secondary)
            .padding(.horizontal, 14).frame(height: 41)
    }

    private var cameraControls: some View {
        HStack(spacing: 4) {
            iconButton("rotate.left", "Rotate left ([)") { navigation.rotate(-1) }
                .disabled(navigation.current.angle <= -2)
            iconButton("rotate.right", "Rotate right (])") { navigation.rotate(1) }
                .disabled(navigation.current.angle >= 2)
            Divider().frame(height: 14).padding(.horizontal, 4)
            iconButton("minus.magnifyingglass", "Zoom out") { navigation.current.zoom -= 1 }
                .disabled(navigation.current.zoom <= -2)
            Button("Fit") { navigation.fit() }
                .buttonStyle(.plain).frame(width: 30).help("Reset angle, zoom and pan (0)")
            iconButton("plus.magnifyingglass", "Zoom in") { navigation.current.zoom += 1 }
                .disabled(navigation.current.zoom >= 3)
        }.fixedSize()
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            if loaded {
                Image(systemName: "building.2").font(.system(size: 35, weight: .light)).foregroundStyle(.secondary)
                Text(store.workshops.hasUncertainty ? "Waiting for a reliable update" : "The Station is quiet")
                    .font(.title3.weight(.medium))
                Text("Open a Claude Code or Codex session to see its agents here.")
                    .multilineTextAlignment(.center).foregroundStyle(StationDeskColor.secondary)
                Button("Explore a demo") { setDemo(true) }.padding(.top, 5)
            } else {
                ProgressView().controlSize(.small)
                Text("Looking for your agents…")
            }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func setDemo(_ value: Bool) {
        closeConversation()
        playing = false
        teamwork = false
        demoStep = 0
        demoCrowd = 0
        demoTime = Date()
        navigation = StationDeskNavigation()
        closedSession = false
        searching = false
        detail = nil
        demo = value
    }

    private func nextDemoStep() {
        demoStep = (demoStep + 1) % 5
    }

    private func showTeamwork() {
        setDemo(true)
        teamwork = true
        navigation.open("/Demo/TrailForge")
    }

    private func demoControls(compact: Bool) -> some View {
        HStack(spacing: 6) {
            Text("Demo").fontWeight(.semibold).foregroundStyle(WorkshopState.needsInput.tint)
            if teamwork {
                Label("Teamwork", systemImage: "person.2.fill")
                Button("All samples") { setDemo(true) }.buttonStyle(.link)
            } else {
                sampleControls(compact: compact)
            }
        }
    }

    private func sampleControls(compact: Bool) -> some View {
        HStack(spacing: 6) {
            iconButton(playing ? "pause.fill" : "play.fill", playing ? "Pause demo" : "Play demo") {
                if !playing && demoStep == 4 { demoStep = 0 }
                playing.toggle()
            }
            iconButton("forward.end", "Next event") { playing = false; nextDemoStep() }
            Menu {
                Button("Watch teamwork", systemImage: "person.2") { showTeamwork() }
                Button(demoCrowd == 0 ? "Try 53 agents in TkTracker" : "Leave large team") {
                    demoCrowd = demoCrowd == 0 ? 49 : 0
                    navigation = StationDeskNavigation()
                    navigation.open("/Demo/TkTracker")
                    navigation.show(.activity)
                }
                Button("Reset demo") { setDemo(true) }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Demo options")
            if !compact {
                if demoStep == 0 {
                    Button("Teamwork", systemImage: "person.2") { showTeamwork() }
                        .buttonStyle(.link).help("Watch a lead visit two teammates")
                } else { Text(WorkshopDemo.caption(step: demoStep)).lineLimit(1) }
            }
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Workshops · The Station").font(.headline)
            Text("Global shows projects. Open a project or browse its teams and independent sessions. Live shows active sessions across projects. Drag to pan, pinch to zoom and use Fit to reset.")
            Text("Visits illustrate work between a lead and a delegate on this page. Gestures are illustrative. Reduce Motion keeps everyone in place.")
            Text("Now shows session titles and the latest observed action. Filters only affect Now. Unavailable means activity could not be verified. Silence never implies completion.")
            Text("Select a person and press C for recent messages. Hiding titles also hides conversations. A raised hand means the session needs your input or approval.")
            Text("Activity marks recorded changes, with up to 12 per agent.")
            Text("Messages load locally on demand. Reply in Orca sends only your draft to a chat you choose. Use Continue to resume a supported session in Terminal.")
            Divider()
            Text("Shortcuts").font(.headline)
            Text("/  Search     N  Next request     W  Current work\nV  Scene or activity     ← →  Switch focus     Esc  Back\nG  Global     L  Live     [  ]  Rotate camera     0  Fit room")
        }.font(.callout).padding(19).frame(width: 364)
    }

    private func shortcuts(_ index: StationDeskIndex) -> some View {
        Group {
            Button("Find") { searching = true }.keyboardShortcut("/", modifiers: [])
            Button("Find agent") { searching = true }.keyboardShortcut("k", modifiers: .command)
            Button("Next request") {
                closedSession = false
                navigation.nextRequest(in: index)
            }.keyboardShortcut("n", modifiers: []).disabled(index.requests.isEmpty)
            if let agent = navigation.current.selection.flatMap({ index.byID[$0] }), let read = openConversation(agent) {
                Button("Conversation", action: read).keyboardShortcut("c", modifiers: [])
            }
            Button("Global overview") { navigation.global() }.keyboardShortcut("g", modifiers: [])
            Button("Live room") { navigation.live() }.keyboardShortcut("l", modifiers: [])
            Button("Current work") { navigation.toggleNow() }.keyboardShortcut("w", modifiers: [])
            Button("Scene or activity") { navigation.show(mode == .scene ? .activity : .scene) }.keyboardShortcut("v", modifiers: [])
            Button("Previous") { navigation.move(-1, in: index) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("Next") { navigation.move(1, in: index) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("Back") {
                if navigation.canGoBack { navigation.history() } else { navigation.closeInspector() }
            }.keyboardShortcut(.escape, modifiers: []).disabled(!navigation.canGoBack && navigation.current.selection == nil)
            if mode == .scene && !navigation.current.overview {
                Button("Rotate left") { navigation.rotate(-1) }.keyboardShortcut("[", modifiers: [])
                Button("Rotate right") { navigation.rotate(1) }.keyboardShortcut("]", modifiers: [])
                Button("Fit room") { navigation.fit() }.keyboardShortcut("0", modifiers: [])
            }
        }.frame(width: 0, height: 0).opacity(0).allowsHitTesting(false).accessibilityHidden(true)
    }
}
