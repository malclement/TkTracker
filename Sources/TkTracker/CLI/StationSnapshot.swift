#if DEBUG
import AppKit
import SwiftUI

/// Offscreen QA of the shipped SwiftUI hierarchy with demo observations only.
/// The app never orders a window on screen or starts a usage scan.
enum StationSnapshot {
    @MainActor
    static func run(arguments: [String]) -> Int32 {
        guard let output = arguments.first, StationAppearance.shared.configure(arguments: arguments) else {
            print("usage: --workshops-snapshot out.png [--chrome] [--follow --island N] [--agent SESSION] [--mode now|activity] [--step N] [--crowd N] [--width W --height H] [--light] [--angle N] [--zoom N] [--no-labels] [--live] [--live-count N] [--teamwork] [--moment SECONDS] [--global] [--team SESSION] [--conversation] [--reply] [--room NAME] [--size automatic|compact|standard|spacious] [--side Annex|Terrace] [--quality NAME] [--lighting NAME] [--exposure EV] [--pass NAME] [--no-shadows] [--no-bloom] [--no-decor-motion] [--no-bounce] [--no-shafts] [--panel rooms|lighting|hours]")
            return 2
        }
        func arg(_ flag: String) -> String? {
            guard let i = arguments.firstIndex(of: flag), arguments.indices.contains(i + 1) else { return nil }
            return arguments[i + 1]
        }
        func number(_ flag: String, _ fallback: Int = 0) -> Int { arg(flag).flatMap(Int.init) ?? fallback }
        let overview = arguments.contains("--global")
        let panel = arg("--panel").flatMap { ["rooms", "lighting", "hours"].firstIndex(of: $0) }
        if arguments.contains("--panel") && panel == nil { return 2 }
        let chrome = panel != nil || arguments.contains("--chrome") || arg("--mode") != nil || overview || arg("--team") != nil
        let size = CGSize(width: min(3200, max(260, number("--width", chrome ? 1180 : 830))),
                          height: min(2400, max(180, number("--height", chrome ? 750 : 540))))
        let light = arguments.contains("--light")
        let step = max(0, number("--step")) % 5
        let crowd = max(0, min(300, number("--crowd")))
        let now = Date()
        var samples = arguments.contains("--teamwork") ? WorkshopDemo.teamwork(now: now)
            : WorkshopDemo.agents(step: step, now: now, crowd: crowd)
        if let count = arg("--live-count").flatMap(Int.init) {
            var remaining = max(0, count)
            for i in samples.indices where samples[i].isOnLiveFloor {
                if remaining > 0 { remaining -= 1; continue }
                samples[i].state = .completed
                samples[i].tool = nil
                samples[i].activity = WorkshopState.completed.label
                samples[i].lastActivity = now
                samples[i].events.append(WorkshopEvent(id: "fixture-end", date: now, state: .completed, label: WorkshopState.completed.label))
            }
        }
        let index = StationDeskIndex(samples)
        let agent = index.agents.first { $0.sessionID == arg("--agent") }
        let project = index.projects.indices.contains(number("--island")) ? index.projects[number("--island")].path : nil
        let teamID = index.agents.first { $0.sessionID == arg("--team") }.flatMap { index.teamByMember[$0.id] }
        let room = arguments.contains("--live") ? nil : teamID.flatMap { index.roomByID[$0] } ?? agent.flatMap { index.roomByID[$0.id] } ?? (arguments.contains("--follow") ? project : nil)
        let mode = StationDeskMode.allCases.first { $0.rawValue.lowercased() == arg("--mode") } ?? .scene
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let view: AnyView
        if chrome {
            view = AnyView(WorkshopView(demo: true, demoStep: step, mode: mode, selectedID: agent?.id, focusedPath: room, crowd: crowd, overview: overview, teamID: teamID, teamwork: arguments.contains("--teamwork"), conversation: arguments.contains("--conversation"), snapshotAgents: samples)
                .environment(UsageStore.shared))
        } else {
            view = AnyView(StationScene(index: index, focusedPath: room, selectedID: agent?.id,
                                        showLabels: !arguments.contains("--no-labels"), zoomStep: max(-2, min(number("--zoom"), 3)),
                                        cameraReset: 0, clearSelection: {}, onSelect: { _ in }, cameraAngle: number("--angle"), highlighted: .constant(nil)))
        }
        let frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
        let content = view.overlay(alignment: .bottomTrailing) {
            if let panel {
                let base = StationLayout(projects: index.projects, path: room, page: 0)
                let decision = StationAppearance.shared.room(base, selected: agent?.id, at: now)
                StationRoomPanel(layout: base, decision: decision, tab: panel)
                    .background(StationDeskColor.panel, in: RoundedRectangle(cornerRadius: 12))
                    .shadow(radius: 12).padding(.trailing, 24).padding(.bottom, 46)
            }
        }
        let host = NSHostingView(rootView: content.environment(\.colorScheme, light ? .light : .dark)
            .frame(width: size.width, height: size.height))
        host.frame = frame
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func stage(in view: NSView) -> StationStageView? {
            if let stage = view as? StationStageView { return stage }
            for child in view.subviews { if let stage = stage(in: child) { return stage } }
            return nil
        }
        func ready() -> Bool {
            if panel == 0 {
                let base = StationLayout(projects: index.projects, path: room, page: 0)
                let theme = StationAppearance.shared.room(base, selected: agent?.id, at: now).theme
                if !RoomSample.captured.isSuperset(of: theme.collection.rooms) { return false }
            }
            if mode != .scene { return true }
            if overview {
                let count = index.projects.first(where: { $0.path == room })?.sessions.count ?? index.projects.count
                return StationRoomPreview.captured.count >= min(3, count)
            }
            return stage(in: host)?.readyForCapture == true
        }
        let deadline = Date().addingTimeInterval(18)
        repeat {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            host.layoutSubtreeIfNeeded()
            if ready() { break }
        } while Date() < deadline
        if !ready() {
            print("Workshops did not render a Metal frame")
            return 1
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: frame) else { return 1 }
        host.cacheDisplay(in: frame, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return 1 }
        do { try data.write(to: URL(fileURLWithPath: output)); return 0 } catch { print(error); return 1 }
    }
}
#endif
