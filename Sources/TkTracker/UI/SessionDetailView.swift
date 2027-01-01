import SwiftUI
import Charts

struct SessionDetailView: View {
    let digest: FileDigest
    let allDigests: [FileDigest]
    @Environment(\.dismiss) private var dismiss
    @State private var targetModel = "gpt-5.6-terra"

    private var records: [HourBucket] { digest.accountingBuckets.sorted { $0.epoch < $1.epoch } }
    private var family: [(digest: FileDigest, depth: Int)] {
        var result: [(FileDigest, Int)] = []
        var seen = Set<String>()
        func visit(_ d: FileDigest, _ depth: Int) {
            guard depth < 32, seen.insert(d.path).inserted else { return }
            result.append((d, depth))
            for child in allDigests.filter({ $0.parentSessionId == d.sessionId && $0.source == d.source && $0.profileId == d.profileId }).sorted(by: { $0.sessionId < $1.sessionId }) { visit(child, depth + 1) }
        }
        visit(digest, 0)
        return result
    }
    private var simulation: Double? {
        var amount = 0.0
        for record in records {
            guard PricingCatalog.shared.pricing(for: targetModel, context: record.context) != nil else { return nil }
            amount += Pricing.cost(model: targetModel, totals: record.totals, context: record.context)
        }
        return amount
    }
    private var timeline: [TimelinePoint] {
        var cumulative = 0.0
        let all = records
        let stride = max(1, all.count / 800)
        return all.enumerated().compactMap { i, record in
            cumulative += record.cost
            guard i % stride == 0 || i == all.count - 1 else { return nil }
            return TimelinePoint(id: i, date: Date(timeIntervalSince1970: record.epoch), cost: cumulative, context: record.contextTokens)
        }
    }
    private enum Pane: String, CaseIterable {
        case activity = "Activity"
        case agents = "Agent tree"
        case compare = "Compare rates"
        case requests = "Requests"
    }
    @State private var pane = Pane.activity

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(digest.title ?? "Session details").font(.title2.bold()).lineLimit(2)
                    Text("\(digest.source.displayName)  ·  \(digest.projectKey)")
                        .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        .truncationMode(.middle).textSelection(.enabled).help(digest.projectKey)
                    Text(digest.sessionId).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(20)
            Divider()
            HStack(alignment: .top, spacing: 18) {
                ReportMetric(value: Format.money(digest.cost), label: "Full session", detail: "API-equivalent value")
                Divider()
                ReportMetric(value: Format.money(family.reduce(0) { $0 + $1.digest.cost }),
                             label: "Including subagents", detail: family.count == 1 ? "No subagents" : "\(family.count) session files")
                Divider()
                ReportMetric(value: Format.tokens(digest.totals.total), label: "Tokens", detail: "\(digest.totals.messages) requests")
            }
            .fixedSize(horizontal: false, vertical: true).padding(20)
            if records.contains(where: { PricingCatalog.shared.pricing(for: $0.model, context: $0.context) == nil }) {
                NoticeBanner(text: "Partial value. Some requests have no verified price.").padding(.horizontal, 20).padding(.bottom, 10)
            }
            if digest.records == nil {
                NoticeBanner(text: "This archive retains hourly totals only. Individual request times and earlier model or branch changes are unavailable.")
                    .padding(.horizontal, 20).padding(.bottom, 10)
            }
            Picker("Session details", selection: $pane) {
                ForEach(Pane.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.bottom, 12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch pane {
                    case .activity: activity
                    case .agents: agents
                    case .compare: compare
                    case .requests: requests
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }.id(pane)
        }
        .background(Theme.paper)
        .frame(minWidth: 700, idealWidth: 830, minHeight: 500, idealHeight: 720)
    }

    private var activity: some View {
        let points = timeline
        return VStack(alignment: .leading, spacing: 12) {
            Text("Cumulative API-equivalent value").font(Theme.sectionTitle)
            Chart(points) { point in
                LineMark(x: .value("Time", point.date), y: .value("USD", point.cost))
                if points.count == 1 { PointMark(x: .value("Time", point.date), y: .value("USD", point.cost)) }
            }
            .foregroundStyle(Theme.accent).frame(height: 154).accessibilityLabel("Cumulative session value over time")
            Text("Prompt context").font(Theme.sectionTitle)
            if points.contains(where: { $0.context != nil }) {
                Chart(points) { point in
                    if let context = point.context {
                        LineMark(x: .value("Time", point.date), y: .value("Tokens", context))
                        if points.count == 1 { PointMark(x: .value("Time", point.date), y: .value("Tokens", context)) }
                    }
                }
                .foregroundStyle(Theme.accent).frame(height: 128).accessibilityLabel("Request context tokens over time")
            } else {
                Text("This session has no recorded context sizes.").foregroundStyle(.secondary)
            }
            ForEach(Array((digest.markers ?? []).enumerated()), id: \.offset) { _, marker in
                Text("\(marker.kind) · \(Date(timeIntervalSince1970: marker.timestamp).formatted())").font(.caption)
            }
        }
    }

    private var agents: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Agent tree").font(Theme.sectionTitle)
            if let parent = digest.parentSessionId { Text("Parent session: " + parent).font(.caption.monospaced()) }
            ForEach(family, id: \.digest.path) { node in
                HStack {
                    Text(node.digest.title ?? node.digest.sessionId).lineLimit(1)
                        .padding(.leading, CGFloat(node.depth) * 18)
                    Spacer()
                    Text(Format.money(node.digest.cost)).monospacedDigit()
                }
            }
        }
    }

    private var compare: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Model cost simulation").font(Theme.sectionTitle)
            Picker("Reprice with", selection: $targetModel) {
                ForEach(PricingCatalog.shared.knownModels, id: \.self) { Text(ModelIdentity.displayName($0)).tag($0) }
            }
            if let simulation {
                Text("\(Format.money(simulation)) at the selected model's rates (difference \(Format.money(simulation - digest.cost)))").monospacedDigit()
            } else { Text("This model has no verified price for one or more observed service tiers.").foregroundStyle(.orange) }
            Text("Fixed token counts, cache categories and observed tiers. This compares rates; models can tokenize differently, require different output lengths and produce different results. Missing tiers use standard rates.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var requests: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(digest.records == nil ? "Recent hourly totals" : "Recent requests").font(Theme.sectionTitle)
            ForEach(Array(records.suffix(100).enumerated()), id: \.offset) { _, record in
                HStack {
                    Text(Date(timeIntervalSince1970: record.epoch), style: .time).frame(width: 80, alignment: .leading)
                    Text(ModelIdentity.displayName(record.model)).frame(maxWidth: .infinity, alignment: .leading)
                    Text(record.branch ?? "—").lineLimit(1)
                    Text(record.context?.tier.rawValue ?? "unknown").foregroundStyle(.secondary)
                    Text(PricingCatalog.shared.pricing(for: record.model, context: record.context) == nil ? "Unpriced" : Format.money(record.cost)).monospacedDigit()
                }.font(.caption)
            }
        }
    }

    private struct TimelinePoint: Identifiable {
        var id: Int
        var date: Date
        var cost: Double
        var context: Int64?
    }
}
