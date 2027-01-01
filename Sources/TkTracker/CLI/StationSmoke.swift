import AppKit
import Metal

/// Run inside the packaged executable. A debug snapshot takes a different
/// path through the optimizer and never acquires a CAMetalDrawable.
@MainActor
enum StationSmoke {
    // Let StationStage draw without ever ordering a window onto the desktop.
    private final class Host: NSWindow {
        override var occlusionState: NSWindow.OcclusionState { .visible }
    }

    static func run() -> Int32 {
        guard MTLCreateSystemDefaultDevice() != nil else {
            print("Workshops smoke skipped (no Metal device)")
            return 0
        }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let appearance = StationAppearance.shared
        appearance.replay = true  // Never save settings during a probe.
        appearance.settings = .init()
        let rect = NSRect(x: 0, y: 0, width: 480, height: 360)
        let host = Host(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        let stage = StationStageView(frame: rect)
        host.contentView = stage
        stage.layoutSubtreeIfNeeded()
        defer {
            stage.stop()
            host.contentView = nil
        }

        let agents = WorkshopDemo.teamwork(now: .now)
        var frames = 0
        stage.onPresent = { _ in frames += 1 }
        for size in [StationRoomSize.standard, .compact, .spacious] {
            let cast = size == .compact ? Array(agents.prefix(1)) : agents
            var layout = StationLayout(projects: [], path: nil, page: 0, preview: cast)
            layout.theme = size == .compact ? .nook : .observatory
            layout.resize(size)
            let camera = StationCamera(layout: layout, size: rect.size)
            // Exercise both allocation on a room change and repeated matrix
            // uploads to the same buffer as the team moves.
            let animate = size == .spacious
            let target = frames + (animate ? 6 : 1)
            appearance.lastGPU = nil
            stage.apply(layout, camera: camera, reducedMotion: !animate)
            let deadline = ProcessInfo.processInfo.systemUptime + 20
            while frames < target || appearance.lastGPU == nil {
                guard ProcessInfo.processInfo.systemUptime < deadline else {
                    print("Workshops smoke failed to render \(size.rawValue) on Metal")
                    return 1
                }
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
        }
        print("Workshops smoke OK: \(frames) Metal frames, standard, compact and spacious")
        return 0
    }
}
