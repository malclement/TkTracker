import SwiftUI
import AppKit

// Sort helpers for optional/nested fields.
extension ProjectRow {
    var lastActiveSort: Date { lastActive ?? .distantPast }
    var tokensSort: Int64 { totals.total }
}

extension SessionRow {
    var lastActiveSort: Date { lastActive ?? .distantPast }
    var tokensSort: Int64 { totals.total }
    var contextSort: Double { contextFraction }
    var durationSort: TimeInterval { duration ?? 0 }
    var branchSort: String { gitBranch ?? "" }
}

extension ModelRow {
    var tokensSort: Int64 { totals.total }
}

extension BranchRow {
    var lastActiveSort: Date { lastActive ?? .distantPast }
    var tokensSort: Int64 { totals.total }
}

// MARK: - Projects

struct ProjectsView: View {
    @Environment(UsageStore.self) private var store
    @State private var sortOrder = [KeyPathComparator(\ProjectRow.cost, order: .reverse)]
    @State private var selection = Set<ProjectRow.ID>()

    private var rows: [ProjectRow] {
        let query = store.navigation.search.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.stats.projects.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.path.localizedCaseInsensitiveContains(query)
        }.sorted(using: sortOrder)
    }

    var body: some View {
        let rows = self.rows
        let selected = rows.first { selection.contains($0.id) }
        return Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Project", value: \.name) { p in
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name).fontWeight(.medium).lineLimit(1).help(p.path)
                    Text(p.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.vertical, 2)
            }
            TableColumn("Sessions", value: \.sessions) { p in
                Text(String(p.sessions)).monospacedDigit()
            }
            .width(min: 54, ideal: 58, max: 69)
            TableColumn("Last active", value: \.lastActiveSort) { p in
                Text(p.lastActive.map { Format.timeAgo($0) } ?? "—")
                    .foregroundStyle(.secondary)
            }
            .width(min: 75, ideal: 82, max: 105)
            TableColumn("Tokens", value: \.tokensSort) { p in
                Text(Format.tokens(p.totals.total)).monospacedDigit()
            }
            .width(min: 54, ideal: 60, max: 76)
            TableColumn("Cost", value: \.cost) { p in
                Text(Format.money(p.cost)).fontWeight(.medium).monospacedDigit()
            }
            .width(min: 55, ideal: 64, max: 82)
            TableColumn("Share", value: \.share) { p in
                HStack(spacing: 7) {
                    ShareBar(fraction: p.share)
                    Text(Format.percent(p.share))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
            }
            .width(min: 72, ideal: 100, max: 170)
        }
        .tableStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .environment(\.defaultMinListRowHeight, 42)
        .contextMenu(forSelectionType: ProjectRow.ID.self) { ids in
            if let row = rows.first(where: { ids.contains($0.id) }) {
                Button("Show Sessions") { store.navigation.inspect(.project(row.projectDir)) }
                if row.path.hasPrefix("~") || row.path.hasPrefix("/") {
                    Button("Reveal in Finder") {
                        let expanded = (row.path as NSString).expandingTildeInPath
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: expanded)])
                    }
                }
            }
        } primaryAction: { ids in
            // Double-click drills into the project's sessions.
            if let row = rows.first(where: { ids.contains($0.id) }) {
                store.navigation.inspect(.project(row.projectDir))
            }
        }
        .overlay {
            if rows.isEmpty {
                ReportEmptyState(title: "No projects in this report", icon: "folder")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ReportTableBar(count: rows.count, cost: rows.reduce(0) { $0 + $1.cost },
                           prompt: "Search projects or paths", hasSelection: selected != nil) {
                if let row = selected { store.navigation.inspect(.project(row.projectDir)) }
            }
        }
        .background(Theme.paper)
    }
}

// MARK: - Sessions

struct SessionsView: View {
    @Environment(UsageStore.self) private var store
    @State private var sortOrder = [KeyPathComparator(\SessionRow.lastActiveSort, order: .reverse)]
    @State private var selection = Set<SessionRow.ID>()
    @State private var compact = true

    private var rows: [SessionRow] {
        var r = store.sessionRows
        let q = store.navigation.search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            r = r.filter {
                $0.title.lowercased().contains(q)
                    || $0.projectName.lowercased().contains(q)
                    || $0.modelShortName.lowercased().contains(q)
                    || $0.model.lowercased().contains(q)
                    || $0.source.displayName.lowercased().contains(q)
                    || ($0.gitBranch?.lowercased().contains(q) ?? false)
            }
        }
        return r.sorted(using: sortOrder)
    }

    /// Sessions from both tools are interleaved when the lens shows all —
    /// name the tool in the caption so rows stay tellable-apart.
    private var showsSourceInCaption: Bool {
        store.showsSourceScope && store.sourceScope == .all
    }

    var body: some View {
        let rows = self.rows
        let selected = rows.first { selection.contains($0.id) }
        return sessionTable(rows)
        .contextMenu(forSelectionType: SessionRow.ID.self) { ids in
            if let row = rows.first(where: { ids.contains($0.id) }) {
                if let cwd = row.cwd {
                    Button("Reveal Project in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: cwd)])
                    }
                }
                Button("Session details") { store.selectedSession = row.path }
                Button("Copy Resume Command") {
                    copyToPasteboard(row.source.resumeCommand(sessionId: row.sessionId))
                }
                Button("Copy Session ID") {
                    copyToPasteboard(row.sessionId)
                }
            }
        } primaryAction: { ids in
            store.selectedSession = rows.first { ids.contains($0.id) }?.path
        }
        .sheet(isPresented: Binding(get: { store.selectedSession != nil }, set: { if !$0 { store.selectedSession = nil } })) {
            if let digest = store.allDigests.first(where: { $0.path == store.selectedSession }) {
                SessionDetailView(digest: digest, allDigests: store.allDigests)
            } else {
                VStack(spacing: 12) {
                    Text("No session details are available for this history.")
                    Button("Done") { store.selectedSession = nil }.keyboardShortcut(.cancelAction)
                }.padding(28)
            }
        }
        .overlay {
            if rows.isEmpty {
                ReportEmptyState(title: "No sessions in this report", icon: "bubble.left")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ReportTableBar(count: rows.count, cost: rows.reduce(0) { $0 + $1.cost },
                           prompt: "Title, project, branch or model", hasSelection: selected != nil) {
                if let row = selected { store.selectedSession = row.path }
            }
        }
        .background(Theme.paper)
    }

    private func sessionLabel(_ s: SessionRow) -> some View {
        var parts = [s.projectName]
        if showsSourceInCaption { parts.append(s.source.displayName) }
        if compact, let branch = s.gitBranch { parts.append(branch) }
        if s.missing { parts.append("history") }
        return HStack(spacing: 6) {
            if s.isLive { LiveDot() }
            VStack(alignment: .leading, spacing: 1) {
                Text(s.title).fontWeight(.medium).lineLimit(1).help(s.title)
                Text(parts.joined(separator: " · ")).help(parts.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    private func sessionTable(_ rows: [SessionRow]) -> some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Session", value: \.title) { s in
                sessionLabel(s)
            }
            .width(min: 175, ideal: 190)
            TableColumn("Model", value: \.modelShortName) { s in
                HStack(spacing: 5) {
                    Swatch(color: store.colorScale.color(for: s.modelShortName, family: s.family))
                    Text(s.modelShortName)
                        .font(.callout)
                }
            }
            .width(min: 83, ideal: 90, max: 106)
            if !compact {
                TableColumn("Branch", value: \.branchSort) { s in
                    if let branch = s.gitBranch, !branch.isEmpty {
                        Text(branch)
                            .font(.callout.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(branch)
                    } else {
                        Text("—").foregroundStyle(.tertiary)
                    }
                }
                .width(min: 78, ideal: 93, max: 130)
            }
            TableColumn("Last active", value: \.lastActiveSort) { s in
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.lastActive.map { Format.timeAgo($0) } ?? "—")
                    if compact, let duration = s.duration {
                        Text(Format.duration(duration)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .width(min: 72, ideal: 78, max: 96)
            if !compact {
                TableColumn("Duration", value: \.durationSort) { s in
                    // Elapsed wall-clock, not billed time — paired with $/h so the
                    // number is read as intensity rather than as effort.
                    if let duration = s.duration {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Format.duration(duration)).monospacedDigit()
                            if let rate = s.costPerHour {
                                Text("\(Format.money(rate))/h")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    } else {
                        Text("—").foregroundStyle(.tertiary)
                    }
                }
                .width(min: 61, ideal: 68, max: 86)
            }
            TableColumn("Context", value: \.contextSort) { s in
                ContextGauge(fraction: s.contextFraction)
            }
            .width(min: 60, ideal: 66, max: 80)
            TableColumn("Tokens", value: \.tokensSort) { s in
                Text(Format.tokens(s.totals.total)).monospacedDigit()
            }
            .width(min: 54, ideal: 56, max: 70)
            TableColumn("Cost", value: \.cost) { s in
                Text(Format.money(s.cost)).fontWeight(.medium).monospacedDigit()
            }
            .width(min: 56, ideal: 60, max: 74)
        }
        .tableStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .environment(\.defaultMinListRowHeight, 42)
        .onGeometryChange(for: Bool.self) { $0.size.width < 965 } action: { compact = $0 }
    }

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

// MARK: - Branches

/// Per-branch cost. Both transcript formats already record the git branch of
/// each session; this is what that data is for — "what did this feature cost".
struct BranchesView: View {
    @Environment(UsageStore.self) private var store
    @State private var sortOrder = [KeyPathComparator(\BranchRow.cost, order: .reverse)]
    @State private var selection = Set<BranchRow.ID>()

    private var rows: [BranchRow] {
        let query = store.navigation.search.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.stats.branches.filter {
            query.isEmpty || $0.branch.localizedCaseInsensitiveContains(query) || $0.projectName.localizedCaseInsensitiveContains(query)
        }.sorted(using: sortOrder)
    }

    var body: some View {
        let rows = self.rows
        let selected = rows.first { selection.contains($0.id) }
        return Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Branch", value: \.branch) { b in
                VStack(alignment: .leading, spacing: 1) {
                    Text(b.branch)
                        .help(b.branch)
                        .font(.body.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(b.projectName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.vertical, 2)
            }
            TableColumn("Sessions", value: \.sessions) { b in
                Text(String(b.sessions)).monospacedDigit()
            }
            .width(min: 60, ideal: 66, max: 80)
            TableColumn("Last active", value: \.lastActiveSort) { b in
                Text(b.lastActive.map { Format.timeAgo($0) } ?? "—")
                    .foregroundStyle(.secondary)
            }
            .width(min: 80, ideal: 92, max: 120)
            TableColumn("Tokens", value: \.tokensSort) { b in
                Text(Format.tokens(b.totals.total)).monospacedDigit()
            }
            .width(min: 66, ideal: 76, max: 96)
            TableColumn("Cost", value: \.cost) { b in
                Text(Format.money(b.cost)).fontWeight(.medium).monospacedDigit()
            }
            .width(min: 66, ideal: 78, max: 100)
        }
        .tableStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .environment(\.defaultMinListRowHeight, 42)
        .contextMenu(forSelectionType: BranchRow.ID.self) { ids in
            if let row = rows.first(where: { ids.contains($0.id) }) {
                Button("Show Sessions") { store.navigation.inspect(.branch(project: row.projectId ?? row.projectName, name: row.branch)) }
                Button("Copy Branch Name") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(row.branch, forType: .string)
                }
            }
        } primaryAction: { ids in
            if let row = rows.first(where: { ids.contains($0.id) }) {
                store.navigation.inspect(.branch(project: row.projectId ?? row.projectName, name: row.branch))
            }
        }
        .overlay {
            if rows.isEmpty {
                ReportEmptyState(title: "No branches in this report", icon: "arrow.triangle.branch", explanation: "Branches appear when requests run inside a Git repository.")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ReportTableBar(count: rows.count, cost: rows.reduce(0) { $0 + $1.cost },
                           prompt: "Search branches or projects", hasSelection: selected != nil) {
                if let row = selected { store.navigation.inspect(.branch(project: row.projectId ?? row.projectName, name: row.branch)) }
            }
        }
        .background(Theme.paper)
    }
}

// MARK: - Models

struct ModelsView: View {
    @Environment(UsageStore.self) private var store
    @State private var sortOrder = [KeyPathComparator(\ModelRow.cost, order: .reverse)]

    @State private var selection = Set<ModelRow.ID>()

    private var rows: [ModelRow] {
        let query = store.navigation.search.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.stats.models.filter {
            query.isEmpty || $0.model.localizedCaseInsensitiveContains(query) || $0.shortName.localizedCaseInsensitiveContains(query)
        }.sorted(using: sortOrder)
    }

    var body: some View {
        let rows = self.rows
        let selected = rows.first { selection.contains($0.id) }
        return Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Model", value: \.shortName) { m in
                HStack(spacing: 7) {
                    Swatch(color: store.colorScale.color(for: m.shortName, family: m.family))
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(m.shortName).fontWeight(.medium).lineLimit(1)
                            if !m.hasPricing {
                                Text("no pricing")
                                    .font(.caption2)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Theme.warning.opacity(0.2)))
                            }
                        }
                        Text(m.model).lineLimit(1).truncationMode(.middle).help(m.model)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
            .width(min: 126, ideal: 150)
            TableColumn("Input") { m in
                Text(Format.tokens(m.totals.input)).monospacedDigit()
            }
            .width(min: 46, ideal: 56, max: 70)
            TableColumn("Output") { m in
                Text(Format.tokens(m.totals.output)).monospacedDigit()
            }
            .width(min: 46, ideal: 56, max: 70)
            TableColumn("Cache r / w") { m in
                Text("\(Format.tokens(m.totals.cacheRead)) / \(Format.tokens(m.totals.cacheWrite))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 78, ideal: 99, max: 126)
            TableColumn("Msgs", value: \.totals.messages) { m in
                Text(String(m.totals.messages)).monospacedDigit()
            }
            .width(min: 40, ideal: 46, max: 60)
            TableColumn("Cost", value: \.cost) { m in
                Text(Format.money(m.cost)).fontWeight(.medium).monospacedDigit()
            }
            .width(min: 52, ideal: 63, max: 86)
            TableColumn("Share", value: \.share) { m in
                HStack(spacing: 7) {
                    ShareBar(fraction: m.share, color: store.colorScale.color(for: m.shortName, family: m.family))
                    Text(Format.percent(m.share))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
            }
            .width(min: 68, ideal: 76, max: 135)
        }
        .tableStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .environment(\.defaultMinListRowHeight, 42)
        .contextMenu(forSelectionType: ModelRow.ID.self) { ids in
            if let id = ids.first {
                Button("Show Sessions") { store.navigation.inspect(.model(id)) }
            }
        } primaryAction: { ids in
            if let id = ids.first { store.navigation.inspect(.model(id)) }
        }
        .overlay {
            if rows.isEmpty {
                ReportEmptyState(title: "No models in this report", icon: "cpu")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ReportTableBar(count: rows.count, cost: rows.reduce(0) { $0 + $1.cost },
                           prompt: "Search models", hasSelection: selected != nil) {
                if let row = selected { store.navigation.inspect(.model(row.model)) }
            }
        }
        .background(Theme.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                Text("API-equivalent estimates use standard rates for missing tiers. Unpriced models make totals partial. Review rates in Settings → Pricing.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            .background(.bar)
        }
    }
}
