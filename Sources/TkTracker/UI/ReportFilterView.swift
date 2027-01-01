import SwiftUI

struct ReportFilterView: View {
    @Environment(UsageStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var viewName = ""

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 0) {
            HStack {
                Text("Report filters").font(.title3.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }.padding(16)
            Divider()
            Form {
                Section("Period") {
                    Picker("Period", selection: Binding(get: { store.reportFilter.period }, set: {
                        store.reportFilter.selectPeriod($0)
                    })) {
                        Text(store.range.label).tag(ReportFilter.Period.preset)
                        Text("This month").tag(ReportFilter.Period.month)
                        Text("Custom dates").tag(ReportFilter.Period.custom)
                    }.pickerStyle(.segmented).labelsHidden()
                    if store.reportFilter.period == .custom {
                        DatePicker("From", selection: dateBinding(start: true), displayedComponents: .date)
                        DatePicker("Through", selection: dateBinding(start: false), displayedComponents: .date)
                    }
                }
                Section("Usage") {
                    Picker("Project", selection: $store.reportFilter.project) {
                        Text("All projects").tag("")
                        ForEach(projects, id: \.self) { path in
                            Text((path as NSString).abbreviatingWithTildeInPath).tag(path)
                        }
                    }
                    Picker("Model", selection: $store.reportFilter.model) {
                        Text("All models").tag("")
                        ForEach(store.allModels, id: \.self) { Text(ModelIdentity.displayName($0)).tag($0) }
                    }
                }
                Section("Saved filters") {
                    HStack {
                        TextField("Name this view", text: $viewName)
                        Button("Save") {
                            store.saveCurrentFilter(named: viewName.trimmingCharacters(in: .whitespacesAndNewlines))
                            viewName = ""
                        }.disabled(viewName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    ForEach(store.savedFilters) { saved in
                        HStack {
                            Button(saved.name) { store.reportFilter = saved }
                                .buttonStyle(.link).lineLimit(1)
                            Spacer()
                            Button { store.removeSavedFilter(saved) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).accessibilityLabel("Remove \(saved.name)")
                        }
                    }
                }
            }.formStyle(.grouped)
            Divider()
            HStack {
                Text("Changes apply to all reports.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Clear filters") { store.reportFilter = ReportFilter() }.disabled(!store.reportFilter.isActive)
            }.padding(14)
        }.frame(width: 415, height: 535)
    }

    private var projects: [String] { Array(Set(store.allDigests.map(\.projectKey))).sorted() }

    private func dateBinding(start: Bool) -> Binding<Date> {
        Binding(get: {
            start ? (store.reportFilter.start ?? Date()) : (store.reportFilter.end ?? Date()).addingTimeInterval(-1)
        }, set: { date in
            store.reportFilter.setDay(date, start: start)
        })
    }
}
