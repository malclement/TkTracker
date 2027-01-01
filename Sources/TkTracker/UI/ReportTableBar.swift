import SwiftUI

struct ReportTableBar: View {
    @Environment(UsageStore.self) private var store
    @FocusState private var searching: Bool
    let count: Int
    let cost: Double
    let prompt: String
    let hasSelection: Bool
    let open: () -> Void

    var body: some View {
        @Bindable var store = store
        let sessions = store.navigation.section == .sessions
        let section = store.navigation.section.title.lowercased()
        let unit = count == 1 ? String(section.dropLast(section == "branches" ? 2 : 1)) : section
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Button { searching = true } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).keyboardShortcut("f")
                    .accessibilityLabel("Find in report")
                TextField(prompt, text: $store.navigation.search)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .onExitCommand {
                        if store.navigation.search.isEmpty { searching = false }
                        else { store.navigation.search = "" }
                    }
                if !store.navigation.search.isEmpty {
                    Button { store.navigation.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 9).frame(minWidth: 130, maxWidth: 265, minHeight: 28)
            .background(Theme.track, in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                if searching { RoundedRectangle(cornerRadius: 7).stroke(.tint, lineWidth: 2) }
            }
            Spacer(minLength: 0)
            Text("\(count.formatted()) \(unit) · \(Format.money(cost))\(store.stats.coverage.isIncomplete ? " partial" : "")")
                .monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            Button(action: open) {
                Label(sessions ? "Session details" : "Show sessions", systemImage: sessions ? "sidebar.right" : "arrow.right")
            }
            .disabled(!hasSelection)
            .help(sessions ? "Select a session to inspect its full history" : "Select a row to see its contributing sessions")
        }
        .padding(.horizontal, 18).padding(.vertical, 11)
        .background(Theme.paper)
    }
}
