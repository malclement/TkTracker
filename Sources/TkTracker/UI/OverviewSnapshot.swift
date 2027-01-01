#if DEBUG
import SwiftUI
import AppKit

/// Renders a dashboard page offscreen from a real scan, for checking layout
/// without a window grant:
///   swift run TkTracker --overview-snapshot out.png [--page name] [--light] [--width W] [--height H] [--range today|week|month|quarter|all]
/// Run it with CFFIXED_USER_HOME pointing at a scratch home so the scan cache
/// and history archive don't touch the real app's Application Support.
/// --fixtures bypasses configured accounts and archives. Set CLAUDE_CONFIG_DIR
/// and CODEX_HOME to sample roots. --exercise drives the hidden report tables.
enum OverviewSnapshot {
    static func run(arguments: [String]) -> Int32 {
        guard let path = arguments.first else {
            print("usage: --overview-snapshot out.png [--page name] [--light] [--width W] [--height H] [--range R]")
            return 2
        }
        func value(_ flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        let size = CGSize(width: Double(value("--width") ?? "") ?? 900, height: Double(value("--height") ?? "") ?? 1500)
        return MainActor.assumeIsolated {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            let store = UsageStore.shared
            let range = value("--range").flatMap(StatsRange.init(rawValue:))
            if arguments.contains("--fixtures") {
                guard let claude = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"], !claude.isEmpty,
                      let codex = ProcessInfo.processInfo.environment["CODEX_HOME"], !codex.isEmpty else { return 2 }
                let samples = UsageSource.allCases.flatMap { source in
                    let core = ScanCore(source: source, root: ScanCore.defaultRoot(for: source),
                                        cacheURL: ScanCore.defaultCacheURL(for: source), profileId: source.rawValue)
                    return core.refreshed(digests: [:], claims: ClaimMap()).digests.values
                }
                store.loadPreview(samples.sorted { $0.path < $1.path }, range: range ?? .today)
            } else {
                if let range { store.range = range }
                Task { await store.startIfNeeded() }
            }
            let deadline = Date().addingTimeInterval(90)
            while !store.hasScanned, Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            }
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: arguments.contains("--light") ? .aqua : .darkAqua)
            guard store.hasScanned else { return 1 }
            print("Rendered \(store.stats.sessions.count) sessions across \(store.stats.projects.count) projects")
            if arguments.contains("--custom") { store.reportFilter.selectPeriod(.custom) }
            if let raw = value("--pane"), let pane = SettingsPane(rawValue: raw) { store.settingsPane = pane }
            let view: AnyView
            switch value("--page") {
            case nil: view = AnyView(OverviewView())
            case "filters": view = AnyView(ReportFilterView())
            case "menu": view = AnyView(MenuBarView())
            case "settings": view = AnyView(SettingsView())
            case "detail":
                guard let digest = store.allDigests.first else { return 1 }
                view = AnyView(SessionDetailView(digest: digest, allDigests: store.allDigests))
            case let name?:
                guard let section = DashboardSection(rawValue: name) else { return 2 }
                store.navigation.show(section)
                if arguments.contains("--empty") { store.navigation.search = "No matching repository" }
                if arguments.contains("--drill"), let branch = store.stats.branches.first, let key = branch.projectId {
                    store.navigation.inspect(.branch(project: key, name: branch.branch))
                }
                view = AnyView(DashboardView())
            }
            let host = NSHostingView(rootView: view.environment(store)
                .environment(\.colorScheme, arguments.contains("--light") ? .light : .dark)
                .frame(width: size.width, height: size.height).background(.background))
            host.frame = CGRect(origin: .zero, size: size)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.55))
            if arguments.contains("--exercise") {
                guard arguments.contains("--fixtures"), value("--page") == "overview" else { return 2 }
                guard exerciseReports(in: host, store: store) else { return 1 }
            }
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return 1 }
            host.cacheDisplay(in: host.bounds, to: rep)
            guard let data = rep.representation(using: .png, properties: [:]) else { return 1 }
            do { try data.write(to: URL(fileURLWithPath: path)) } catch { return 1 }
            return 0
        }
    }

    /// Run with --fixtures --page overview --exercise and sample roots that
    /// contain projects, branches and models in the selected period.
    @MainActor private static func exerciseReports(in host: NSView, store: UsageStore) -> Bool {
        func table(in view: NSView) -> NSTableView? {
            if let table = view as? NSTableView { return table }
            for child in view.subviews {
                if let found = table(in: child) { return found }
            }
            return nil
        }

        func settle() {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        }

        guard let window = host.window, !window.isVisible else { return false }
        for page in [DashboardSection.projects, .branches, .models] {
            store.navigation.show(page)
            settle()
            guard let report = table(in: host), report.numberOfRows > 0,
                  report.bounds.width <= report.visibleRect.width + 1 else {
                print("Missing or clipped report: \(page.title)")
                return false
            }
            report.selectRowIndexes([0], byExtendingSelection: false)
            settle()
            let rect = report.rect(ofRow: 0)
            let location = report.convert(CGPoint(x: rect.midX, y: rect.midY), to: nil)
            func event(_ type: NSEvent.EventType) -> NSEvent? {
                NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                  context: nil, eventNumber: 1, clickCount: 2, pressure: 1)
            }
            guard let down = event(.leftMouseDown), let up = event(.leftMouseUp) else { return false }
            NSApp.postEvent(up, atStart: true)
            report.mouseDown(with: down)
            settle()
            guard store.navigation.scope != nil, let sessions = table(in: host),
                  sessions.numberOfRows > 0, sessions.numberOfRows == store.sessionRows.count,
                  sessions.bounds.width <= sessions.visibleRect.width + 1 else {
                print("Could not open matching sessions from \(page.title)")
                return false
            }
            print("\(page.title) → \(sessions.numberOfRows) matching sessions")
            store.navigation.search = UUID().uuidString
            settle()
            guard table(in: host)?.numberOfRows == 0 else { return false }
            store.navigation.back()
            settle()
            guard store.navigation.section == page, store.navigation.search.isEmpty else { return false }
            store.navigation.forward()
            settle()
            guard store.navigation.section == .sessions, table(in: host)?.numberOfRows == 0 else { return false }
        }
        store.navigation.show(.overview)
        settle()
        print("Report actions, table widths, empty searches and navigation history OK")
        return true
    }
}
#endif
