import AppKit
import Metal
import QuartzCore
import RealityKit
import SwiftUI

struct StationStage: NSViewRepresentable {
    let layout: StationLayout
    let camera: StationCamera
    let reducedMotion: Bool
    let following: String?
    @Binding var visit: StationVisit.Frame?

    func makeNSView(context: Context) -> StationStageView { StationStageView(frame: .zero) }
    func updateNSView(_ view: StationStageView, context: Context) {
        view.onPresent = { [binding = $visit] frame in
            if binding.wrappedValue != frame { binding.wrappedValue = frame }
        }
        view.apply(layout, camera: camera, reducedMotion: reducedMotion, following: following)
    }
    static func dismantleNSView(_ view: StationStageView, coordinator: ()) { view.stop() }
}

/// One renderer per visible viewport. Idle rooms and hidden windows don't
/// generate frames. Interaction and animation coalesce into one in-flight frame.
final class StationStageView: NSView {
    private let metal = CAMetalLayer()
    private var world: StationWorld?
    private var room: StationLayout?
    private var lens: StationCamera?
    private var reduced = false
    private var following: String?
    var onPresent: ((StationVisit.Frame?) -> Void)?
    private var loading: Task<Void, Never>?
    private var timer: Timer?
    private var dirty = true
    private var busy = false
    private var stopped = false
    private var status = NSTextField(labelWithString: "Opening the workshop…")
    #if DEBUG
    private let capturing = ProcessInfo.processInfo.arguments.contains("--workshops-snapshot")
    private let moment: Double? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--moment"), args.indices.contains(i+1),
              let seconds = Double(args[i+1]), seconds.isFinite else { return nil }
        return max(0, seconds)
    }()
    private let still = NSImageView()
    private(set) var hasSnapshot = false
    var readyForCapture: Bool { hasSnapshot && !dirty && !busy }
    #else
    private let capturing = false
    private let moment: Double? = nil
    #endif

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        metal.device = MTLCreateSystemDefaultDevice()
        metal.pixelFormat = StationWorld.pixelFormat
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.framebufferOnly = false
        metal.isOpaque = true
        metal.magnificationFilter = .nearest
        metal.isHidden = true
        layer?.addSublayer(metal)
        #if DEBUG
        if capturing {
            still.imageScaling = .scaleAxesIndependently
            addSubview(still)
        }
        #endif
        status.alignment = .center
        status.textColor = .white
        status.font = .systemFont(ofSize: 13, weight: .medium)
        addSubview(status)
        loading = Task { [weak self] in
            do {
                let kit = try await StationKit.shared.value
                guard !Task.isCancelled, let self else { return }
                self.world = try StationWorld(kit: kit)
                self.drawIfNeeded()
            } catch {
                if !Task.isCancelled { self?.failed(error) }
            }
        }
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metal.frame = bounds
        CATransaction.commit()
        #if DEBUG
        if capturing { still.frame = bounds }
        #endif
        status.frame = NSRect(x: 0, y: bounds.midY - 12, width: bounds.width, height: 24)
    }

    func apply(_ layout: StationLayout, camera: StationCamera, reducedMotion: Bool, following id: String? = nil) {
        guard !stopped, camera.size.width >= 2, camera.size.height >= 2 else { return }
        guard room != layout || lens != camera || reducedMotion != reduced || following != id else { return }
        following = id
        room = layout
        lens = camera
        reduced = reducedMotion
        dirty = true
        drawIfNeeded()
    }

    private var visible: Bool {
        capturing || (window?.occlusionState.contains(.visible) == true && !isHiddenOrHasHiddenAncestor)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        if let window {
            center.addObserver(self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
        visibilityChanged()
    }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); visibilityChanged() }
    override func viewDidHide() { super.viewDidHide(); visibilityChanged() }
    override func viewDidUnhide() { super.viewDidUnhide(); visibilityChanged() }

    @objc private func visibilityChanged() {
        dirty = true
        if visible { drawIfNeeded() } else { cancelTimer() }
    }

    private func cancelTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func drawIfNeeded() {
        guard !stopped, !busy, visible, let world, let room, let lens else { return }
        guard let device = metal.device else { failed(StationKit.Failure.unavailable); return }
        let seconds = capturing ? (moment ?? 0) : CACurrentMediaTime()
        let stillFrame = reduced || (capturing && moment == nil)
        if dirty {
            world.arrange(room, seconds: capturing ? 0 : seconds, reducedMotion: stillFrame)
            world.aim(lens)
        }
        let factor = min(2, window?.backingScaleFactor ?? 1, 2400 / max(lens.size.width, lens.size.height))
        let width = max(2, Int((lens.size.width * factor).rounded()))
        let height = max(2, Int((lens.size.height * factor).rounded()))
        let output: MTLTexture
        let drawable: CAMetalDrawable?
        if capturing {
            // AppKit can't cache a live Metal layer. Use the same render pass
            // and camera with a readable texture in the headless QA tool.
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: metal.pixelFormat,
                width: width, height: height, mipmapped: false)
            descriptor.usage = [.renderTarget, .shaderRead, .shaderWrite]
            descriptor.storageMode = .shared
            guard let texture = device.makeTexture(descriptor: descriptor) else { failed(StationKit.Failure.unavailable); return }
            output = texture
            drawable = nil
        } else {
            let pixels = CGSize(width: width, height: height)
            if metal.drawableSize != pixels { metal.drawableSize = pixels }
            guard let surface = metal.nextDrawable() else {
                // AppKit may not have supplied a drawable yet during attachment.
                scheduleFrames()
                return
            }
            drawable = surface
            output = surface.texture
        }
        dirty = false
        busy = true
        do {
            try world.render(to: output, seconds: seconds, reducedMotion: stillFrame, following: following) { [weak self] in
                drawable?.present()
                Task { @MainActor [weak self] in
                    guard let self, !self.stopped else { return }
                    self.busy = false
                    self.status.isHidden = true
                    if self.room == room && self.lens == lens { self.onPresent?(self.world?.visit) }
                    #if DEBUG
                    if self.capturing {
                        // Read exactly what the layer presents, without
                        // another color conversion or vertical flip.
                        if let frame = StationWorld.image(from: output) {
                            self.still.image = NSImage(cgImage: frame, size: lens.size)
                            self.hasSnapshot = true
                        }
                    } else { self.metal.isHidden = false }
                    #else
                    self.metal.isHidden = false
                    #endif
                    if self.dirty { self.drawIfNeeded() }
                    else if self.visible && !self.capturing && self.world?.hasMotion == true { self.scheduleFrames() }
                    else { self.cancelTimer() }
                }
            }
        } catch { failed(error) }
    }

    private func scheduleFrames() {
        guard timer == nil, !capturing, visible else { return }
        let frame = Timer(timeInterval: 1 / 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.drawIfNeeded() }
        }
        RunLoop.main.add(frame, forMode: .common)
        timer = frame
    }

    private func failed(_ error: Error) {
        stop()
        metal.isHidden = true
        status.stringValue = "The 3D view is unavailable. Open Now to inspect your agents."
        status.isHidden = false
        NSLog("Workshops rendering failed: %@", String(describing: error))
    }

    func stop() {
        stopped = true
        onPresent = nil
        loading?.cancel()
        loading = nil
        cancelTimer()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        world = nil
    }
}
