import AppKit
import SwiftUI

extension View {
    /// MenuBarExtra can retain its content while closed. Scope monitoring to
    /// visible windows, and let the store share the probe when both are open.
    func observeStation(when enabled: Bool = true) -> some View {
        modifier(StationLiveObservation(enabled: enabled))
    }
}

private struct StationLiveObservation: ViewModifier {
    @Environment(UsageStore.self) private var store
    @State private var visible = false
    let enabled: Bool

    func body(content: Content) -> some View {
        let observing = enabled && visible
        content
            .background { StationLiveVisibility(visible: $visible).allowsHitTesting(false).accessibilityHidden(true) }
            .task(id: observing) {
                if observing { await store.observeWorkshops() }
            }
    }
}

struct StationLiveVisibility: NSViewRepresentable {
    @Binding var visible: Bool

    func makeNSView(context: Context) -> Probe {
        let view = Probe()
        view.report = { visible = $0 }
        return view
    }

    func updateNSView(_ view: Probe, context: Context) {}

    static func dismantleNSView(_ view: Probe, coordinator: ()) {
        view.report = nil
        NotificationCenter.default.removeObserver(view)
    }

    final class Probe: NSView {
        var report: ((Bool) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            if let window {
                center.addObserver(self, selector: #selector(windowChanged(_:)), name: NSWindow.didChangeOcclusionStateNotification, object: window)
                center.addObserver(self, selector: #selector(windowChanged(_:)), name: NSWindow.willCloseNotification, object: window)
            }
            updateVisibility()
        }

        override func viewDidHide() {
            super.viewDidHide()
            updateVisibility()
        }

        override func viewDidUnhide() {
            super.viewDidUnhide()
            updateVisibility()
        }

        @objc private func windowChanged(_ notification: Notification) {
            updateVisibility()
        }

        private func updateVisibility() {
            // Moving windows can happen during a SwiftUI update. Defer the
            // binding write and recheck the *current* host after the move.
            Task { @MainActor [weak self] in
                guard let self else { return }
                let shown = self.window.map { $0.isVisible && $0.occlusionState.contains(.visible) } ?? false
                self.report?(shown && !self.isHiddenOrHasHiddenAncestor)
            }
        }
    }
}
