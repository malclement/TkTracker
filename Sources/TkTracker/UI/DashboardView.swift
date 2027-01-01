import SwiftUI
import AppKit
import Charts

extension ChartUnit {
    var calendarComponent: Calendar.Component {
        switch self {
        case .hour: return .hour
        case .day: return .day
        case .week: return .weekOfYear
        }
    }
}

// MARK: - Overview

private enum ChartMetric: String, CaseIterable, Identifiable {
    case cost = "Cost"
    case tokens = "Tokens"
    var id: String { rawValue }
}

struct OverviewView: View {
    @Environment(UsageStore.self) private var store
    @State private var metric: ChartMetric = .cost
    @State private var selectedDate: Date?
    @State private var donutAngle: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let stats = store.stats
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                banners
                summary(stats)
                if stats.coverage.isIncomplete {
                    NoticeBanner(text: stats.coverage.note)
                }
                Divider()
                spendChart(stats)
                if !stats.chart.isEmpty {
                    Divider()
                    HStack(alignment: .top, spacing: 20) {
                        topProjects(stats)
                        Divider()
                        modelDonut(stats)
                    }.fixedSize(horizontal: false, vertical: true)
                    Divider()
                }
                if !stats.coverage.isIncomplete && !stats.coverage.note.isEmpty {
                    Label(stats.coverage.note, systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.secondary)
                }
                HStack(alignment: .top, spacing: 20) {
                    cacheCard(stats)
                    Divider()
                    blockCard(stats)
                }.fixedSize(horizontal: false, vertical: true)
                if stats.blockGauge != nil || stats.weeklyGauge != nil || stats.planValueMultiple != nil { allowanceCard(stats) }
                AccountsCard()
                BudgetsCard()
                if !stats.heatmap.isEmpty { ActivityHeatmap(cells: stats.heatmap).card() }
                if let note = coverageNote(stats) {
                    Label(note, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 19)
            .frame(maxWidth: 1400)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.paper)
        .onChange(of: stats.generatedAt) { _, _ in
            selectedDate = nil
            donutAngle = nil
        }
    }

    private func summary(_ stats: DashboardStats) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Format.money(stats.cost)).font(Theme.metric(35, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText())
                Text(stats.coverage.isIncomplete ? "API value (partial)" : "API-equivalent value")
                    .foregroundStyle(.secondary)
                if let comparison = spendComparison(stats) {
                    HStack(spacing: 4) {
                        Text(Format.signedPercent(comparison.delta)).fontWeight(.semibold)
                            .foregroundStyle(comparison.delta > 0 ? Theme.increaseText : Theme.positiveText)
                        Text(comparison.label).foregroundStyle(.secondary)
                    }.font(.caption).lineLimit(1).help(comparison.label)
                }
            }
            .frame(minWidth: 176, maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Divider()
            ReportMetric(value: Format.tokens(stats.totals.total), label: "Total tokens",
                         detail: "\(Format.tokens(stats.totals.input)) in · \(Format.tokens(stats.totals.output)) out")
            Divider()
            Button { store.navigation.show(.sessions) } label: {
                ReportMetric(value: stats.sessions.count.formatted(), label: "Sessions",
                             detail: stats.activeSessions > 0 ? "\(stats.activeSessions) recent" : nil)
            }.buttonStyle(ReportLinkStyle()).help("Show sessions")
            Divider()
            Button { store.navigation.show(.projects) } label: {
                ReportMetric(value: stats.projects.count.formatted(), label: "Projects")
            }.buttonStyle(ReportLinkStyle()).help("Show projects")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func spendComparison(_ stats: DashboardStats) -> (delta: Double, label: String)? {
        if stats.isTodayView { return stats.todayVsYesterday.map { ($0, "vs yesterday by now") } }
        guard let previous = stats.previousPeriodCost, previous > 0.01 else { return nil }
        return ((stats.cost - previous) / previous, "vs previous period")
    }

    private func sectionHeading(_ title: String, page: DashboardSection) -> some View {
        HStack {
            Text(title).font(Theme.sectionTitle)
            Spacer()
            Button { store.navigation.show(page) } label: {
                HStack(spacing: 3) {
                    Text("View all")
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                }
            }.buttonStyle(.link).accessibilityLabel("View all \(page.title.lowercased())")
        }
    }

    private func topProjects(_ stats: DashboardStats) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeading("Top projects", page: .projects)
            ForEach(stats.projects.prefix(5)) { project in
                Button { store.navigation.inspect(.project(project.projectDir)) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "folder").foregroundStyle(.secondary)
                        Text(project.name).lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ShareBar(fraction: project.share, height: 6).frame(maxWidth: .infinity)
                        Text(Format.money(project.cost)).monospacedDigit().frame(width: 68, alignment: .trailing)
                    }
                    .frame(minHeight: 23)
                }
                .buttonStyle(ReportLinkStyle())
                .help("Show sessions in \(project.path)")
                .accessibilityLabel("\(project.name), \(Format.money(project.cost)), show sessions")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Scan problems and update availability, above everything else — a wrong
    /// number is worse than a missing one, so say when the data is incomplete.
    @ViewBuilder
    private var banners: some View {
        if let problem = store.scanHealth.problemSummary {
            NoticeBanner(
                text: "\(problem). Figures below may be incomplete.",
                actionTitle: "Details",
                action: { store.settingsPane = .advanced; openSettings() }
            )
        }
        if case .available(let version, let url, _) = store.updateChecker.state {
            NoticeBanner(
                text: "TkTracker \(version) is available.",
                icon: "arrow.down.circle.fill",
                tint: Theme.accent,
                actionTitle: "Release notes",
                action: { NSWorkspace.shared.open(url) }
            )
        }
    }

    /// Plan allowance gauges. Only rendered when the user configured a limit.
    private func allowanceCard(_ stats: DashboardStats) -> some View {
        HStack(alignment: .top, spacing: 20) {
            if let multiple = stats.planValueMultiple {
                ReportMetric(value: Format.multiple(multiple), label: "Plan value",
                             detail: "\(Format.money(stats.rollingMonthCost)) vs \(Format.money(store.plan.monthlyCost)) · 30 days")
            }
            if let gauge = stats.blockGauge {
                AllowanceGauge(
                    title: "5-hour block",
                    gauge: gauge,
                    exhaustsAt: gauge.exhaustion(ratePerHour: stats.burnRatePerHour, now: stats.generatedAt),
                    footnote: stats.block.map {
                        "Window ends \($0.end.formatted(date: .omitted, time: .shortened))"
                    }
                )
            }
            if let gauge = stats.weeklyGauge {
                AllowanceGauge(
                    title: "This week",
                    gauge: gauge,
                    footnote: "Rolling 7 days · \(Format.money(gauge.remaining)) of allowance left"
                )
            }
        }
        .card()
    }

    private func coverageNote(_ stats: DashboardStats) -> String? {
        guard let since = stats.dataSince else { return nil }
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        var note = "Usage history since \(f.string(from: since))."
        if stats.hasEstimatedHistory {
            note += " Days before the oldest surviving transcript are estimated from Claude Code's"
                + " stats cache — Claude Code prunes transcripts after ~30 days (cleanupPeriodDays)."
                + " Toggle in Settings."
        }
        return note
    }

    // MARK: Spend chart

    private func spendChart(_ stats: DashboardStats) -> some View {
        let names = presentModelNames(stats)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Usage by model").font(Theme.sectionTitle)
                if stats.isTodayView, let projected = stats.projectedTodayCost {
                    Text("Projected today · \(Format.money(projected))")
                        .font(.callout).foregroundStyle(.secondary)
                        .help("Based on the usual share of daily usage by this time over the last three weeks.")
                }
                Spacer()
                Picker("Metric", selection: $metric) {
                    ForEach(ChartMetric.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }

            Chart {
                ForEach(stats.chart) { point in
                    BarMark(
                        x: .value("Date", point.date, unit: stats.chartUnit.calendarComponent),
                        y: .value(metric.rawValue, metric == .cost ? point.cost : Double(point.tokens)),
                        width: .ratio(0.79)
                    )
                    .foregroundStyle(by: .value("Model", point.modelName))
                    .cornerRadius(2.5)
                }
                if let selectedDate, let summary = selectionSummary(stats, at: selectedDate) {
                    RuleMark(x: .value("Selected", summary.date, unit: stats.chartUnit.calendarComponent))
                        .foregroundStyle(.quaternary)
                        .zIndex(-1)
                        .annotation(
                            position: .top,
                            spacing: 6,
                            overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                        ) {
                            selectionCard(summary)
                        }
                }
            }
            .chartForegroundStyleScale(
                domain: names,
                range: names.map { store.colorScale.color(for: $0) }
            )
            .chartLegend(names.count > 1 ? .visible : .hidden)
            .chartLegend(position: .bottom, alignment: .center, spacing: 12)
            .chartXSelection(value: $selectedDate)
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.8, dash: [2, 3])).foregroundStyle(.quaternary)
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            // Compact form: "$50" not "$50,00", so tick labels share one precision.
                            Text(metric == .cost ? (v == 0 ? "$0" : Format.moneyCompact(v)) : Format.tokens(Int64(v)))
                                .font(.caption)
                        }
                    }.foregroundStyle(Theme.chartInk)
                }
            }
            .chartXAxis {
                AxisMarks { value in
                    // A format-style label ignores foregroundStyle and picks up the
                    // accent; a Text label keeps axis ink neutral.
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(date, format: stats.chartUnit == .hour
                                 ? .dateTime.hour()
                                 : .dateTime.day().month(.abbreviated))
                                .font(.caption)
                        }
                    }.foregroundStyle(Theme.chartInk)
                }
            }
            .frame(height: 242)
            .overlay {
                if stats.chart.isEmpty {
                    ReportEmptyState(title: "No usage in this range", icon: "chart.bar")
                }
            }
            .accessibilityLabel(metric == .cost ? "Spend by model over time" : "Tokens by model over time")
            .accessibilityValue(chartSummary(stats))
        }
    }

    /// Charts are unreadable to VoiceOver by default. Summarize the shape rather
    /// than enumerating every bar.
    private func chartSummary(_ stats: DashboardStats) -> String {
        guard !stats.chart.isEmpty else { return "no data in this range" }
        let unit = stats.chartUnit == .hour ? "hour" : (stats.chartUnit == .week ? "week" : "day")
        let top = stats.models.prefix(3).map { "\($0.shortName) \(Format.money($0.cost))" }
        return "\(stats.chart.count) \(unit) segments, total \(Format.money(stats.cost)). "
            + "Top models: \(top.joined(separator: ", "))."
    }

    private func presentModelNames(_ stats: DashboardStats) -> [String] {
        let present = Set(stats.chart.map(\.modelName))
        return stats.modelPalette.map(\.name).filter(present.contains)
    }

    private struct SelectionSummary {
        let date: Date
        let rows: [(name: String, cost: Double, tokens: Int64)]
        var totalCost: Double { rows.reduce(0) { $0 + $1.cost } }
        var totalTokens: Int64 { rows.reduce(0) { $0 + $1.tokens } }
    }

    private func selectionSummary(_ stats: DashboardStats, at date: Date) -> SelectionSummary? {
        let dates = Set(stats.chart.map(\.date))
        guard let nearest = dates.min(by: {
            abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date))
        }) else { return nil }
        let width = stats.chartUnit.seconds
        guard abs(nearest.timeIntervalSince(date)) <= width else { return nil }
        let index = Dictionary(uniqueKeysWithValues: stats.modelPalette.enumerated().map { ($1.name, $0) })
        let rows = stats.chart
            .filter { $0.date == nearest }
            .map { (name: $0.modelName, cost: $0.cost, tokens: $0.tokens) }
            .sorted { (index[$0.name] ?? 99) < (index[$1.name] ?? 99) }
        return SelectionSummary(date: nearest, rows: rows)
    }

    private func selectionCard(_ summary: SelectionSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(selectionDateLabel(summary.date))
                .font(.caption.weight(.semibold))
            ForEach(summary.rows, id: \.name) { row in
                HStack(spacing: 5) {
                    Swatch(color: store.colorScale.color(for: row.name))
                    Text(row.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(metric == .cost ? Format.money(row.cost) : Format.tokens(row.tokens))
                        .font(.caption.monospacedDigit())
                }
            }
            Divider()
            HStack {
                Text("Total").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Text(metric == .cost ? Format.money(summary.totalCost) : Format.tokens(summary.totalTokens))
                    .font(.caption.weight(.semibold).monospacedDigit())
            }
        }
        .padding(9)
        .frame(minWidth: 130)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Theme.cardStroke, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.10), radius: 6, x: 0, y: 2)
    }

    private func selectionDateLabel(_ date: Date) -> String {
        switch store.stats.chartUnit {
        case .hour:
            return date.formatted(.dateTime.hour().minute())
        case .day:
            return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        case .week:
            return "Week of " + date.formatted(.dateTime.day().month(.abbreviated))
        }
    }

    // MARK: Donut + side cards

    private func modelDonut(_ stats: DashboardStats) -> some View {
        let byName = Dictionary(grouping: stats.models.filter { $0.cost > 0 }, by: \.shortName)
            .map { (name: $0.key, cost: $0.value.reduce(0) { $0 + $1.cost }) }
        let index = Dictionary(uniqueKeysWithValues: stats.modelPalette.enumerated().map { ($1.name, $0) })
        let slices = byName.sorted { (index[$0.name] ?? 99) < (index[$1.name] ?? 99) }
        let names = slices.map(\.name)
        let selected = selectedSlice(in: slices)

        return VStack(alignment: .leading, spacing: 10) {
            sectionHeading("Model share", page: .models)
            if slices.isEmpty {
                Text("No spend in range")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 150)
            } else {
                HStack(spacing: 13) {
                    Chart(slices, id: \.name) { slice in
                        SectorMark(
                            angle: .value("Cost", slice.cost),
                            innerRadius: .ratio(0.64),
                            outerRadius: .ratio(selected == nil || selected?.name == slice.name ? 1.0 : 0.92),
                            angularInset: 1.4
                        )
                        .cornerRadius(2.5)
                        .foregroundStyle(by: .value("Model", slice.name))
                        .opacity(selected == nil || selected?.name == slice.name ? 1 : 0.35)
                    }
                    .chartForegroundStyleScale(
                        domain: names,
                        range: names.map { store.colorScale.color(for: $0) }
                    )
                    .chartLegend(.hidden)
                    .chartAngleSelection(value: $donutAngle)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: selected?.name)
                    .frame(minWidth: 100, idealWidth: 138, maxWidth: 145, minHeight: 134, maxHeight: 145)
                    .overlay {
                        VStack(spacing: 0) {
                            Text(selected.map { Format.money($0.cost) } ?? String(names.count))
                                .font(Theme.metric(17))
                                .contentTransition(.numericText())
                            Text(selected?.name ?? (names.count == 1 ? "model" : "models"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: 86)
                        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: selected?.name)
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(stats.models.filter { $0.cost > 0 }.prefix(5)) { model in
                            Button { store.navigation.inspect(.model(model.model)) } label: {
                                HStack(spacing: 6) {
                                    Swatch(color: store.colorScale.color(for: model.shortName, family: model.family))
                                    Text(model.shortName).lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text(Format.percent(model.share)).monospacedDigit()
                                }.frame(minHeight: 21)
                            }
                            .buttonStyle(ReportLinkStyle())
                            .opacity(selected == nil || selected?.name == model.shortName ? 1 : 0.55)
                            .help("\(model.model) · \(Format.money(model.cost)) · Show sessions")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Maps the donut's angle selection back to a slice via cumulative cost.
    private func selectedSlice(in slices: [(name: String, cost: Double)])
        -> (name: String, cost: Double)? {
        guard let donutAngle else { return nil }
        var cumulative = 0.0
        for slice in slices {
            cumulative += slice.cost
            if donutAngle <= cumulative { return slice }
        }
        return slices.last
    }

    private func cacheCard(_ stats: DashboardStats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: "Prompt cache", icon: "bolt.fill")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Format.percent(stats.cacheHitRate))
                    .font(Theme.metric(22))
                    .contentTransition(.numericText())
                Text("of prompt tokens read from cache")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ShareBar(fraction: stats.cacheHitRate, color: Theme.good)
            if stats.cacheSavings > 0.005 {
                Text("≈\(Format.money(stats.cacheSavings)) saved vs uncached input")
                    .font(.caption2)
                    .foregroundStyle(Theme.positiveText)
            } else if stats.cacheSavings < -0.005 {
                Text("Cache writes cost more than reads saved")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockCard(_ stats: DashboardStats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let block = stats.block {
                BlockGauge(block: block, now: stats.generatedAt)
            } else {
                Eyebrow(text: "Current 5h block", icon: "clock")
                Text("No activity yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
