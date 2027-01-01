import SwiftUI

struct MenuBarView: View {
    @Environment(UsageStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsCosts = false

    var body: some View {
        let stats = store.stats
        let live = stats.activeSessions > 0
        VStack(alignment: .leading, spacing: 0) {
            header(stats)

            if !store.visibleDataDirExists || (stats.allTimeCost == 0 && stats.totals.messages == 0 && !store.hasScanned) {
                EmptyDataView(
                    scanning: store.isScanning,
                    roots: store.trackedRoots.map {
                        ($0.name, ($0.path as NSString).abbreviatingWithTildeInPath)
                    }
                )
                .frame(height: 140)
            } else {
                hero(stats)
                if stats.coverage.isIncomplete {
                    Text("Partial API value · some models have no price").font(.caption2).foregroundStyle(.orange).padding(.horizontal, 16)
                }
                HourSparkline(points: stats.hourly24, currentHour: currentHour)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                if let block = stats.block, block.isActive {
                    Divider().padding(.vertical, 10)
                    BlockGauge(block: block, now: stats.generatedAt)
                        .padding(.horizontal, 16)
                }
            }

            Divider().padding(.vertical, 10)
            sessionPanel(stats)
            Divider().padding(.top, 10)
            footer(stats)
        }
        .padding(.vertical, 12)
        .frame(width: 380)
        .background(alignment: .top) { glow(live) }
        .observeStation(when: !showsCosts)
    }

    private var currentHour: Date {
        Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970 / 3600) * 3600)
    }

    /// The popover's tell: a soft accent wash that breathes in while
    /// sessions are burning tokens and fades out when the desk goes quiet.
    private func glow(_ live: Bool) -> some View {
        RadialGradient(
            colors: [Theme.accent.opacity(0.16), .clear],
            center: UnitPoint(x: 0.5, y: -0.2),
            startRadius: 12,
            endRadius: 240
        )
        .frame(height: 190)
        .opacity(live ? 1 : 0)
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.2), value: live)
        .allowsHitTesting(false)
    }

    private func header(_ stats: DashboardStats) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "chart.bar.fill").foregroundStyle(Theme.accent)
            Text("TkTracker").font(.headline)
            Spacer()
            if store.showsSourceScope {
                sourceScopeMenu
            }
            if stats.activeSessions > 0 {
                HStack(spacing: 4.5) {
                    LiveDot()
                    Text("\(stats.activeSessions) recent")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(Theme.good)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Theme.good.opacity(0.12)))
            }
            if store.isScanning {
                ProgressView().controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    /// Compact lens switcher: every figure in the popover (and the menu bar)
    /// follows it, so what you see always agrees about what it covers.
    private var sourceScopeMenu: some View {
        @Bindable var store = store
        return Menu {
            Picker("Sources", selection: $store.sourceScope) {
                ForEach(SourceScope.allCases) { scope in
                    Text(scope == .all ? "All sources" : scope.label).tag(scope)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 8.5, weight: .bold))
                Text(store.sourceScope == .all ? "All sources" : store.sourceScope.label)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(store.sourceScope == .all ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.accent))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Show usage from Claude Code, Codex, or both")
    }

    private func hero(_ stats: DashboardStats) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(Format.money(stats.todayCost))
                    .font(Theme.metric(34, weight: .bold))
                    .contentTransition(.numericText(value: stats.todayCost))
                    .animation(reduceMotion ? nil : .snappy(duration: 0.4), value: stats.todayCost)
                Text("Today").font(.headline).foregroundStyle(.secondary)
                Spacer()
                Text(Date.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !store.reportFilter.project.isEmpty || !store.reportFilter.model.isEmpty {
                Button("Filtered usage · Show all") {
                    var filter = store.reportFilter
                    filter.project = ""
                    filter.model = ""
                    store.reportFilter = filter
                }.buttonStyle(.link).font(.caption)
            }
            Text("\(Format.tokens(stats.todayTotals.total)) tokens · \(stats.todayTotals.messages) messages")
                .font(.caption)
                .foregroundStyle(.secondary)

            // Both tools burning today: show how the figure splits.
            let claudeToday = stats.todayCost(for: .claude)
            let codexToday = stats.todayCost(for: .codex)
            if store.sourceScope == .all, claudeToday > 0.0005, codexToday > 0.0005 {
                Text("Claude Code \(Format.money(claudeToday)) · Codex \(Format.money(codexToday))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            let showBurn = stats.activeSessions > 0 && stats.burnRatePerHour > 0.01
            if showBurn || store.isOverBudget {
                HStack(spacing: 6) {
                    if showBurn {
                        Chip(
                            text: "\(Format.money(stats.burnRatePerHour))/h",
                            tint: Theme.serious,
                            icon: "flame.fill"
                        )
                        .help("Trailing-hour burn rate while sessions are active")
                    }
                    if store.isOverBudget {
                        Chip(
                            text: "Over \(Format.money(store.dailyBudget)) budget",
                            tint: Theme.critical,
                            icon: "exclamationmark.triangle.fill"
                        )
                        .help("Today's spend has crossed the daily budget set in Settings")
                    }
                }
                .padding(.top, 6)
            }
        }
        .padding(.horizontal, 16)
    }

    private func sessionPanel(_ stats: DashboardStats) -> some View {
        let index = StationDeskIndex(store.visibleWorkshopAgents)
        let rows = index.rows(matching: StationDeskFilters())
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Sessions", selection: $showsCosts) {
                    Text("Now").tag(false)
                    Text("Session costs").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                Button { openStation() } label: {
                    HStack(spacing: 4) {
                        Text("Workshops")
                        Image(systemName: "arrow.up.right")
                    }
                }
                .buttonStyle(.link)
            }
            .padding(.horizontal, 16)

            if showsCosts {
                liveSection(stats)
            } else if !store.workshops.hasLoaded {
                Text("Checking open sessions…").font(.callout).foregroundStyle(.secondary).padding(.horizontal, 16)
            } else {
                if store.workshops.hasUncertainty {
                    Label("Couldn’t verify all sessions", systemImage: "questionmark.circle")
                        .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16)
                } else if rows.isEmpty {
                    Text("No open sessions detected.").font(.callout).foregroundStyle(.secondary).padding(.horizontal, 16)
                }
                if !rows.isEmpty {
                    HStack {
                        Text("\(rows.count) \(rows.count == 1 ? "agent" : "agents") · \(rows.filter { $0.state.isWorking }.count) working")
                        Spacer()
                        if !index.requests.isEmpty {
                            Label(index.requests.count == 1 ? "1 needs you" : "\(index.requests.count) need you", systemImage: "hand.raised.fill")
                                .foregroundStyle(WorkshopState.needsInput.tint)
                        }
                    }
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.horizontal, 16)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { agent in
                                StationLiveMenuRow(agent: agent, project: index.projectName(for: agent),
                                                   title: store.privacyPolicy.omitTitles ? "Title hidden" : index.assignment(for: agent)) {
                                    openStation(agent.id)
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: CGFloat(min(rows.count, 3)) * StationLiveMenuRow.height)
                }
            }
        }
    }

    private func openStation(_ id: String? = nil) {
        store.workshopFocusID = id
        store.navigation.show(.workshops)
        openWindow(id: "dashboard")
        WindowFocus.promote()
    }

    private func liveSection(_ stats: DashboardStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if stats.liveSessions.isEmpty {
                Text("No active sessions — costs update live while \(liveToolNames) runs.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(stats.liveSessions) { session in
                    HStack(spacing: 8) {
                        LiveDot()
                        VStack(alignment: .leading, spacing: 1) {
                            Text(store.privacyPolicy.omitTitles ? "Title hidden" : session.title)
                                .font(.callout.weight(.medium))
                                .lineLimit(1)
                            Text("\(session.projectName) · \(session.modelShortName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(Format.money(session.cost))
                                .font(.callout.weight(.medium).monospacedDigit())
                                .contentTransition(.numericText(value: session.cost))
                            ContextGauge(fraction: session.contextFraction)
                        }
                    }
                }
                .animation(reduceMotion ? nil : .snappy(duration: 0.4), value: stats.liveSessions.map(\.cost))
            }
        }
        .padding(.horizontal, 16)
    }

    private var liveToolNames: String {
        let visible = store.visibleSources
        if visible == [.claude] { return "Claude Code" }
        if visible == [.codex] { return "Codex" }
        return "Claude Code or Codex"
    }

    private func footer(_ stats: DashboardStats) -> some View {
        HStack(spacing: 10) {
            Button {
                store.navigation.show(.overview)
                openWindow(id: "dashboard")
                WindowFocus.promote()
            } label: {
                Label("Overview", systemImage: "chart.pie")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("d", modifiers: .command)

            Text("All time \(Format.money(stats.allTimeCost))")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            SettingsLink {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings")

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("q", modifiers: .command)
            .help("Quit TkTracker")
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }
}

private struct StationLiveMenuRow: View {
    static let height: CGFloat = 66
    @Environment(UsageStore.self) private var store
    let agent: WorkshopAgent
    let project: String
    let title: String
    let select: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 9) {
                Image(decorative: StationPeople.portrait(for: agent.id), scale: 1)
                    .interpolation(.none).resizable()
                    .frame(width: 30, height: 30).clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(agent.stationName).fontWeight(.semibold)
                        Text(agent.stationModel).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        if let date = agent.stationLastConfirmed {
                            Text(Format.timeAgo(date, now: store.workshops.observedAt ?? .now))
                                .monospacedDigit().foregroundStyle(.secondary)
                                .help("Last confirmed \(date.formatted())")
                        }
                    }
                    Text(title).font(.body.weight(.medium))
                    HStack(spacing: 8) {
                        Label(agent.stationActivity, systemImage: agent.stationSymbol)
                            .foregroundStyle(agent.state.tint)
                            .layoutPriority(1)
                        Text(project).foregroundStyle(.secondary).truncationMode(.middle)
                    }
                }
                .font(.callout)
                .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .frame(height: Self.height)
            .background(hovered ? Color.primary.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help("\(agent.stationName) · \(agent.stationModel) · \(project)\n\(title)\nOpen in Workshops")
        .accessibilityHint("Open this agent in Workshops")
    }
}
