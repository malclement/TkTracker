import SwiftUI

struct Eyebrow: View {
    let text: String
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Text(text)
                .font(.headline)
        }
    }
}

/// Tinted capsule badge for compact state (deltas, burn rate, live count).
struct Chip: View {
    let text: String
    var tint: Color = Theme.accent
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 3.5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(tint.opacity(0.14)))
        .lineLimit(1)
        .fixedSize()
    }
}

struct StatTile: View {
    let label: String
    let value: String
    var icon: String? = nil
    var sub: String? = nil
    /// Signed fraction rendered as a tinted delta chip; up = spending more.
    var delta: Double? = nil
    var deltaLabel: String = "vs yesterday"

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Eyebrow(text: label, icon: icon)
            Text(value)
                .font(Theme.metric(24))
                .contentTransition(.numericText())
            // Pins the footnote to the bottom edge when a neighbour is taller.
            Spacer(minLength: 0)
            Group {
                if let delta {
                    HStack(spacing: 5) {
                        Chip(
                            text: Format.signedPercent(delta),
                            tint: delta >= 0 ? Theme.serious : Theme.good,
                            icon: delta >= 0 ? "arrow.up.right" : "arrow.down.right"
                        )
                        Text(deltaLabel)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                } else if let sub {
                    Text(sub)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .frame(height: 16)
        }
        // Fill the row's height so side-by-side tiles share one card edge.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(padding: 14)
        // Read as one statement rather than four unrelated fragments.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        var parts = [value]
        if let delta {
            parts.append("\(Format.signedPercent(delta)) \(deltaLabel)")
        } else if let sub {
            parts.append(sub)
        }
        return parts.joined(separator: ", ")
    }
}

/// Horizontal proportion bar — table share columns, plan allowance gauges.
struct ShareBar: View {
    let fraction: Double
    var color: Color = Theme.accent
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule()
                    .fill(Theme.gaugeFill(color))
                    .frame(width: geo.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: height)
        // The adjacent percentage carries the number; the bar is decoration.
        .accessibilityHidden(true)
    }
}

/// Context-window fill for a session; color escalates as compaction nears.
struct ContextGauge: View {
    let fraction: Double

    var body: some View {
        HStack(spacing: 6) {
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule()
                    .fill(Theme.gaugeFill(Theme.contextColor(fraction)))
                    .frame(width: max(2, 36 * fraction))
            }
            .frame(width: 36, height: 4)
            Text(Format.percent(fraction))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Context window")
        .accessibilityValue("\(Format.percent(fraction)) full")
    }
}

/// Color key beside a model name. Purely a repeat of the adjacent label —
/// identity is never carried by color alone, so it is hidden from VoiceOver.
struct Swatch: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
            .fill(color)
            .frame(width: 9, height: 9)
            .accessibilityHidden(true)
    }
}

struct LiveDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        Circle()
            .fill(Theme.good)
            .frame(width: 7, height: 7)
            .shadow(color: Theme.good.opacity(0.55), radius: pulsing ? 3.5 : 1.5)
            .opacity(pulsing ? 0.45 : 1)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 1.1).repeatForever(autoreverses: true),
                value: pulsing
            )
            .onAppear { pulsing = !reduceMotion }
    }
}

/// 24-hour activity meter for the popover: violet haze for past hours,
/// full accent for the hour underway, recessed stubs where nothing ran.
struct HourSparkline: View {
    let points: [HourPoint]
    var currentHour: Date

    var body: some View {
        let peak = max(points.map(\.cost).max() ?? 0, 0.0001)
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(points) { p in
                    let h = max(3, 40 * p.cost / peak)
                    bar(for: p)
                        .frame(height: h)
                        .frame(maxWidth: .infinity, alignment: .bottom)
                }
            }
            .frame(height: 42, alignment: .bottom)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Theme.track)
                    .frame(height: 1)
                    .offset(y: 2)
            }
            HStack {
                Text("24h ago")
                Spacer()
                Text("now")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hourly spend, last 24 hours")
    }

    @ViewBuilder
    private func bar(for p: HourPoint) -> some View {
        let shape = RoundedRectangle(cornerRadius: 1.5, style: .continuous)
        if p.date == currentHour {
            shape.fill(Theme.gaugeFill(Theme.accent))
        } else if p.cost > 0 {
            shape.fill(Theme.accent.opacity(0.30))
        } else {
            shape.fill(Theme.track)
        }
    }
}

/// Time progress through the current 5-hour billing block,
/// drawn as five segments — one per hour.
struct BlockGauge: View {
    let block: BlockInfo
    let now: Date

    var body: some View {
        let elapsed = min(1, max(0, now.timeIntervalSince(block.start) / StatsBuilder.blockLength))
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Eyebrow(text: "Current 5h block", icon: "clock")
                Spacer()
                Text(Format.money(block.cost))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .contentTransition(.numericText(value: block.cost))
            }
            HStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { hour in
                    let fill = min(1, max(0, elapsed * 5 - Double(hour)))
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.track)
                            if fill > 0 {
                                Capsule()
                                    .fill(Theme.gaugeFill(Theme.accent))
                                    .frame(width: max(3, geo.size.width * fill))
                            }
                        }
                    }
                    .frame(height: 6)
                }
            }
            .help("Each segment is one hour of the block")
            HStack {
                Text("\(Format.tokens(block.totals.total)) tokens · \(block.totals.messages) msgs")
                Spacer()
                Text(block.isActive
                     ? "\(Format.duration(block.end.timeIntervalSince(now))) left"
                     : "ended")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

struct EmptyDataView: View {
    let scanning: Bool
    /// Tracked source roots, e.g. ("Claude Code", "~/.claude/projects").
    let roots: [(name: String, path: String)]

    var body: some View {
        VStack(spacing: 9) {
            if scanning {
                ProgressView()
                Text("Scanning sessions…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "tray")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.track))
                Text(roots.count == 1
                     ? "No \(roots[0].name) sessions found"
                     : "No sessions found")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(roots, id: \.path) { root in
                        Text(roots.count == 1 ? root.path : "\(root.name)  \(root.path)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ReportMetric: View {
    let value: String
    let label: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(Theme.metric(30, weight: .bold)).frame(height: 42, alignment: .bottom)
                .minimumScaleFactor(0.7).contentTransition(.numericText())
            Text(label).foregroundStyle(.secondary)
            if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct ReportLinkStyle: ButtonStyle {
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.accentColor.opacity(configuration.isPressed ? 0.16 : (hovered ? 0.08 : 0)))
                    .padding(-4)
            }
            .onHover { hovered = $0 }
    }
}

struct ReportEmptyState: View {
    @Environment(UsageStore.self) private var store
    let title: String
    let icon: String
    var explanation: String = "Try a longer period or change the source."

    var body: some View {
        if !store.hasScanned {
            ProgressView("Reading local usage…").controlSize(.small)
        } else if !store.navigation.search.isEmpty {
            ContentUnavailableView {
                Label("No matching results", systemImage: "magnifyingglass")
            } description: {
                Text("No results for “\(store.navigation.search)” in this report.")
            } actions: {
                Button("Clear search") { store.navigation.search = "" }
            }
        } else {
            ContentUnavailableView {
                Label(title, systemImage: icon)
            } description: {
                Text(explanation)
            } actions: {
                if store.navigation.scope != nil {
                    Button("All sessions") { store.navigation.show(.sessions) }
                } else if store.reportFilter.isActive {
                    Button("Clear filters") { store.reportFilter = ReportFilter() }
                } else if store.range != .all {
                    Button("Show all time") { store.range = .all }
                } else if store.showsSourceScope && store.sourceScope != .all {
                    Button("Show all sources") { store.sourceScope = .all }
                } else {
                    SettingsLink { Text("Check sources in Settings") }
                }
            }
        }
    }
}
