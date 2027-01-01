import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct DashboardView: View {
    @Environment(UsageStore.self) private var store

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 168, ideal: 202, max: 244)
        } detail: {
            VStack(spacing: 0) {
                if store.navigation.section != .workshops {
                    ReportToolbar()
                    Divider()
                }
                switch store.navigation.section {
                case .overview: OverviewView()
                case .projects: ProjectsView()
                case .branches: BranchesView()
                case .sessions: SessionsView()
                case .models: ModelsView()
                case .workshops: WorkshopView()
                }
            }
            .background(Theme.paper)
        }
        .focusedSceneValue(\.dashboardStore, store)
        .alert("TkTracker", isPresented: Binding(get: { store.operationError != nil }, set: { if !$0 { store.operationError = nil } })) {
            Button("OK") { store.operationError = nil }
        } message: { Text(store.operationError ?? "") }
    }

    @FocusState private var focusedPage: DashboardSection?

    private var sidebar: some View {
        let working = store.visibleWorkshopAgents.filter { $0.state.isWorking }.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.fill").foregroundStyle(Theme.accent)
                Text("TkTracker")
            }
            .font(.system(size: 18, weight: .bold))
            .padding(.leading, 17).frame(height: 54)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(DashboardSection.allCases) { page in
                        if page == .overview || page == .projects {
                            Text(page == .overview ? "Workspace" : "Reports")
                                .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                                .padding(.leading, 10).padding(.bottom, 3).padding(.top, page == .overview ? 6 : 16)
                                .accessibilityAddTraits(.isHeader)
                        }
                        SidebarDestination(title: page.title, icon: page.icon, selected: store.navigation.section == page,
                                           working: page == .workshops ? working : 0) {
                            store.navigation.show(page)
                        }
                        .focused($focusedPage, equals: page)
                    }
                }
                .padding(.horizontal, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onMoveCommand { direction in
                guard let focusedPage, direction == .up || direction == .down,
                      let index = DashboardSection.allCases.firstIndex(of: focusedPage) else { return }
                let next = index + (direction == .down ? 1 : -1)
                guard DashboardSection.allCases.indices.contains(next) else { return }
                let page = DashboardSection.allCases[next]
                self.focusedPage = page
                store.navigation.show(page)
            }
            .observeStation()
            VStack(alignment: .leading, spacing: 10) {
                Divider()
                Text("All time · \(Format.money(store.stats.allTimeCost))")
                    .font(.callout.weight(.medium).monospacedDigit())
                    .help("API-equivalent value for the selected sources, project and model")
                Label("Stored on this Mac", systemImage: "lock")
                    .font(.caption).foregroundStyle(.secondary)
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .buttonStyle(.plain).padding(.vertical, 4)
            }
            .padding(.horizontal, 16).padding(.bottom, 14)
        }
        .background(Theme.rail)
    }
}

struct SidebarDestination: View {
    let title: String
    let icon: String
    let selected: Bool
    var working = 0
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .foregroundStyle(selected ? Theme.accent : Color.primary.opacity(0.8))
                    .frame(width: 17)
                Text(title).fontWeight(selected ? .semibold : .regular)
                Spacer(minLength: 0)
                if working > 0 {
                    Circle().fill(Theme.positiveText).frame(width: 7, height: 7)
                    Text(working.formatted()).font(.callout.monospacedDigit())
                }
            }
            .padding(.horizontal, 10).frame(height: 34)
            .background(selected ? Theme.selection : hovered ? Theme.track : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(working > 0 ? "\(title), \(working) working now" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct DashboardStoreKey: FocusedValueKey {
    typealias Value = UsageStore
}

extension FocusedValues {
    var dashboardStore: UsageStore? {
        get { self[DashboardStoreKey.self] }
        set { self[DashboardStoreKey.self] = newValue }
    }
}

struct DashboardCommands: Commands {
    @FocusedValue(\.dashboardStore) private var store

    var body: some Commands {
        CommandMenu("Go") {
            Button("Back") { store?.navigation.back() }
                .keyboardShortcut("[").disabled(store?.navigation.canGoBack != true)
            Button("Forward") { store?.navigation.forward() }
                .keyboardShortcut("]").disabled(store?.navigation.canGoForward != true)
            Divider()
            ForEach(Array(DashboardSection.allCases.enumerated()), id: \.element) { index, section in
                Button(section.title) { store?.navigation.show(section) }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                    .disabled(store == nil)
            }
        }
    }
}

struct SourceScopePicker: View {
    @Environment(UsageStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Picker("Sources", selection: $store.sourceScope) {
            ForEach(SourceScope.allCases) { scope in
                Text(scope == .all ? "All sources" : scope.label).tag(scope)
            }
        }
        .labelsHidden().pickerStyle(.menu).frame(width: 113)
        .help("Show usage from Claude Code, Codex, or both")
    }
}

private struct ReportToolbar: View {
    @Environment(UsageStore.self) private var store
    @State private var showingFilters = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Button { store.navigation.back() } label: { Image(systemName: "chevron.left").frame(width: 20, height: 24) }
                        .disabled(!store.navigation.canGoBack).help("Back (⌘[)").accessibilityLabel("Back")
                    Button { store.navigation.forward() } label: { Image(systemName: "chevron.right").frame(width: 20, height: 24) }
                        .disabled(!store.navigation.canGoForward).help("Forward (⌘])").accessibilityLabel("Forward")
                }
                .buttonStyle(.borderless)
                Text(store.navigation.section.title).font(.title2.bold())
                Spacer(minLength: 0)
                rangeControl
                if store.showsSourceScope { SourceScopePicker() }
                Divider().frame(height: 18)
                Button { showingFilters.toggle() } label: {
                    Image(systemName: "slider.horizontal.3").frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .help("Filters and saved views").accessibilityLabel("Filters and saved views")
                .popover(isPresented: $showingFilters) { ReportFilterView().environment(store) }
                if store.navigation.section == .overview {
                    Menu {
                        Button("Export CSV…") { export(.csv) }
                        Button("Export JSON…") { export(.json) }
                    } label: { Image(systemName: "square.and.arrow.up").frame(width: 24, height: 24) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("Export the current report").accessibilityLabel("Export report")
                }
            }
            .frame(height: 54)
            if store.reportFilter.isActive || store.navigation.scope != nil {
                activeFilters.padding(.bottom, 11)
            }
        }
        .padding(.horizontal, 18)
    }

    @ViewBuilder private var rangeControl: some View {
        @Bindable var store = store
        if store.reportFilter.hasDateOverride {
            Menu {
                ForEach(StatsRange.allCases) { range in
                    Button(range.label) { store.range = range }
                }
                Divider()
                Button("Edit dates…") { showingFilters = true }
            } label: {
                Label(store.stats.rangeLabel, systemImage: "calendar").lineLimit(1)
            }.frame(maxWidth: 250)
        } else {
            Picker("Range", selection: $store.range) {
                ForEach(StatsRange.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 240)
        }
    }

    private var activeFilters: some View {
        HStack(spacing: 10) {
            if let scope = store.navigation.scope {
                filter(scope.label, icon: "bubble.left") { store.navigation.show(.sessions) }
            }
            if !store.reportFilter.project.isEmpty {
                filter(store.reportFilter.project, icon: "folder") { store.reportFilter.project = "" }
            }
            if !store.reportFilter.model.isEmpty {
                filter(ModelIdentity.displayName(store.reportFilter.model), icon: "cpu") { store.reportFilter.model = "" }
            }
            if store.reportFilter.hasDateOverride {
                filter("Custom period", icon: "calendar") { store.reportFilter.clearDates() }
            }
            Spacer(minLength: 0)
            if store.reportFilter.isActive {
                Button("Clear filters") { store.reportFilter = ReportFilter() }.buttonStyle(.link)
            }
        }.font(.callout)
    }

    private func filter(_ name: String, icon: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(name).lineLimit(1).truncationMode(.middle)
                Image(systemName: "xmark").font(.caption2.weight(.bold))
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Theme.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain).help("Remove \(name)").accessibilityLabel("Remove \(name)")
    }

    private enum ExportFormat {
        case csv, json
        var type: UTType { self == .csv ? .commaSeparatedText : .json }
        var ext: String { self == .csv ? "csv" : "json" }
    }

    private func export(_ format: ExportFormat) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.type]
        panel.nameFieldStringValue = "tktracker-\(store.stats.range.rawValue).\(format.ext)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text: String
            switch format {
            case .csv: text = store.csvForCurrentRange()
            case .json: text = try store.jsonForCurrentRange()
            }
            try Data(text.utf8).write(to: url)
        } catch {
            Diagnostics.app.error("export failed: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Export failed"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}
