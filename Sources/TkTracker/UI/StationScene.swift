import SwiftUI

/// The room, camera, label positions and hit regions are derived from the same
/// seating plan. Only the 3D layer renders at the scene's pixel density.
struct StationScene: View {
    let index: StationDeskIndex
    private var projects: [WorkshopProject] { index.projects }
    let focusedPath: String?
    let selectedID: String?
    let showLabels: Bool
    let zoomStep: Int
    let cameraReset: Int
    let clearSelection: () -> Void
    let onSelect: (String) -> Void
    var cameraAngle: Int = 0
    var page = 0
    var focusRequest = 0
    @Binding var highlighted: String?
    var onPage: (Int, WorkshopProject?) -> Void = { _, _ in }

    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var fitted = false
    @State private var pan = CGSize.zero
    @State private var scale: CGFloat = 1
    @GestureState private var drag = CGSize.zero
    @GestureState private var magnification: CGFloat = 1

    private var selectedPage: Int? {
        StationLayout.page(containing: selectedID, projects: projects, path: focusedPath)
    }

    var body: some View {
        TimelineView(.everyMinute) { tick in scene(at: tick.date) }
    }

    private func scene(at date: Date) -> some View {
        let base = StationLayout(projects: projects, path: focusedPath, page: selectedPage ?? page)
        let layout = StationAppearance.shared.apply(base, selected: selectedID, at: date)
        return VStack(spacing: 0) {
            GeometryReader { proxy in
                let base = StationCamera(layout: layout, size: proxy.size, angle: cameraAngle)
                let seat = fitted ? nil : layout.seats.first { $0.id == selectedID }
                let unit = pow(1.24, CGFloat(zoomStep)) * (seat == nil ? 1 : layout.dense ? 1.85 : 1.47)
                let camera = lens(base.focus(on: seat, zoom: unit * scale * magnification))
                let motion: Animation? = reducedMotion ? nil : .easeInOut(duration: 0.32)
                StationViewport(index: index, layout: layout, camera: camera, following: seat?.id, selectedID: selectedID, labels: showLabels,
                                reduced: reducedMotion, highlighted: $highlighted, clearSelection: clearSelection, onSelect: onSelect)
                    .animation(motion, value: cameraAngle)
                    .animation(motion, value: zoomStep)
                    .animation(motion, value: selectedID)
                    .animation(motion, value: cameraReset)
                    .animation(motion, value: focusedPath)
                    .simultaneousGesture(DragGesture(minimumDistance: 5)
                        .updating($drag) { value, state, _ in state = value.translation }
                        .onEnded { value in
                            var final = camera
                            final.pan(CGSize(width: pan.width + value.translation.width, height: pan.height + value.translation.height))
                            pan = final.offset
                        })
                    .simultaneousGesture(MagnifyGesture()
                        .updating($magnification) { value, state, _ in state = value.magnification }
                        .onEnded { value in
                            scale = min(3.35, max(0.78, unit * scale * value.magnification)) / unit
                            pan = camera.offset
                        })
            }
            .clipped()
            if layout.pages > 1 {
                paging(layout)
            } else if layout.isLive && layout.seats.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: "moon.stars")
                    Text("No active turns").fontWeight(.medium)
                    if let recent = index.agents.filter({ $0.stationLastConfirmed != nil })
                        .max(by: { ($0.stationLastConfirmed ?? .distantPast) < ($1.stationLastConfirmed ?? .distantPast) }) {
                        Button { onSelect(recent.id) } label: {
                            Text("Last seen · \(recent.stationName)").lineLimit(1)
                            Image(systemName: "arrow.right")
                        }.buttonStyle(.plain).foregroundStyle(StationDeskColor.amber)
                    }
                }.font(.system(size: 12)).foregroundStyle(.white).padding(.bottom, 14)
            }
        }
        .background(Color(red: 0.065, green: 0.095, blue: 0.144))
        .environment(\.colorScheme, .dark)
        .onChange(of: layout.roomSize) { pan = .zero }
        .onChange(of: focusedPath) { reset(fit: false) }
        .onChange(of: selectedID) { reset(fit: false) }
        .onChange(of: cameraReset) { reset(fit: true) }
        .onChange(of: page) { reset(fit: false) }
        .onChange(of: focusRequest) { reset(fit: false) }
    }

    private func lens(_ original: StationCamera) -> StationCamera {
        var camera = original
        camera.pan(CGSize(width: pan.width + drag.width, height: pan.height + drag.height))
        return camera
    }

    private func reset(fit: Bool) {
        fitted = fit
        pan = .zero
        scale = 1
    }

    private func paging(_ layout: StationLayout) -> some View {
        HStack(spacing: 14) {
            Button { onPage(layout.page - 1, layout.project) } label: {
                Image(systemName: "chevron.left").frame(width: 26, height: 24)
            }.disabled(layout.page == 0).accessibilityLabel("Previous desks")
            Text("Desks \(layout.page + 1) / \(layout.pages)").monospacedDigit()
            Button { onPage(layout.page + 1, layout.project) } label: {
                Image(systemName: "chevron.right").frame(width: 26, height: 24)
            }.disabled(layout.page + 1 >= layout.pages).accessibilityLabel("Next desks")
        }
        .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
        .padding(.bottom, 8)
    }
}

private struct StationViewport: View, Animatable {
    let index: StationDeskIndex
    let layout: StationLayout
    var camera: StationCamera
    let following: String?
    let selectedID: String?
    let labels: Bool
    let reduced: Bool
    @Binding var highlighted: String?
    let clearSelection: () -> Void
    let onSelect: (String) -> Void
    @State private var hover: String?
    @State private var visit: StationVisit.Frame?
    @State private var pointer: CGPoint?

    // Interpolate the lens itself, so the hit regions follow it even in flight.
    var animatableData: LensValues {
        get { LensValues(camera) }
        set { newValue.apply(to: &camera) }
    }

    var body: some View {
        let frame = reduced ? nil : visit
        let people = layout.presenting(frame)
        let lens = camera.following(frame, id: following, in: layout)
        ZStack(alignment: .topLeading) {
            StationStage(layout: layout, camera: camera, reducedMotion: reduced, following: following,
                         settings: StationAppearance.shared.settings, visit: $visit)
                .frame(width: camera.size.width, height: camera.size.height).allowsHitTesting(false)
            Color.clear.contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { event in
                    if let person = lens.person(at: event.location, in: people) { onSelect(person.id) }
                    else if selectedID != nil { clearSelection() }
                })
            ForEach(lens.nameplates(in: people, labels: labels, selected: selectedID, hover: hover ?? highlighted)) { badge in
                personLabel(badge)
            }
            if let hover, let agent = layout.seats.first(where: { $0.id == hover })?.agent {
                tooltip(agent).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(10).allowsHitTesting(false)
            }
        }
        .onContinuousHover { phase in
            if case .active(let point) = phase {
                pointer = point
                hover = lens.person(at: point, in: people)?.id
            } else { pointer = nil; hover = nil }
        }
        .onChange(of: frame?.position) {
            if let pointer { hover = lens.person(at: pointer, in: people)?.id }
        }
        .onChange(of: hover) { old, new in
            if let new { highlighted = new }
            else if highlighted == old { highlighted = nil }
        }
        .onChange(of: layout.page) { hover = nil; visit = nil }
        .onChange(of: selectedID) { hover = nil }
        .onChange(of: layout.project?.id) { hover = nil; visit = nil }
    }

    private static let gold = Color(nsColor: NSColor(hex: 0xFFCA72))
    private static let mint = Color(nsColor: NSColor(hex: 0x7CE3C7))
    private static let ink = Color(nsColor: NSColor(hex: 0x13202B)).opacity(0.97)

    private func personLabel(_ badge: StationCamera.Nameplate) -> some View {
        let a = badge.seat.agent
        let frame = badge.frame
        let active = a.id == selectedID || a.id == highlighted
        let request = a.state == .needsInput
        let together = visit?.conferring == true && (a.id == visit?.visitor || a.id == visit?.colleague)
        return Button { onSelect(a.id) } label: {
            VStack(spacing: 1) {
                HStack(spacing: 5) {
                    Image(systemName: together ? "person.2.fill" : a.stationSymbol)
                        .foregroundStyle(active ? Self.ink : request ? Self.gold : (a.state.isWorking || together) ? Self.mint : .white)
                    Text(a.stationName).lineLimit(1).truncationMode(.middle)
                }.font(.system(size: 11.5, weight: .semibold))
                if frame.height > 23 {
                    Text(index.projectName(for: a)).font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1).truncationMode(.middle).foregroundStyle(active ? Self.ink : Color(nsColor: NSColor(hex: 0xC4D8E9)))
                }
            }
            .padding(.horizontal, frame.height > 23 ? 14 : 8).frame(height: frame.height)
            .foregroundStyle(active ? Self.ink : request ? Self.gold : .white)
            .background(active ? Color(nsColor: NSColor(hex: 0xFFF0D6)) : Self.ink, in: Capsule())
            .overlay(Capsule().strokeBorder(request ? Self.gold : together ? Self.mint : .white.opacity(active ? 1 : 0.42), lineWidth: active || request || together ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: frame.width)
        .position(x: frame.midX, y: frame.midY)
        .accessibilityLabel("\(a.stationName), \(a.stationModel), \(index.projectName(for: a)), \(index.assignment(for: a)), \(a.stationActivity)")
    }

    private func tooltip(_ agent: WorkshopAgent) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(agent.stationName) · \(agent.stationModel)").font(.caption).lineLimit(1)
            Text(index.projectName(for: agent)).font(.caption).foregroundStyle(StationDeskColor.secondary).lineLimit(1)
            Text(index.assignment(for: agent)).font(.callout.weight(.semibold)).lineLimit(2)
            Label(agent.stationActivity, systemImage: agent.stationSymbol)
                .font(.caption).foregroundStyle(agent.state == .needsInput ? Self.gold : agent.state.isWorking ? Self.mint : .white)
        }.foregroundStyle(.white).padding(11).background(Self.ink, in: RoundedRectangle(cornerRadius: 9))
            .frame(maxWidth: 295, alignment: .leading)
    }
}

private struct LensValues: VectorArithmetic {
    var values: SIMD8<Double>
    static let zero = LensValues(values: .zero)
    private init(values: SIMD8<Double>) { self.values = values }
    init(_ lens: StationCamera) {
        values = SIMD8(Double(lens.azimuth), Double(lens.elevation), Double(lens.focus.x), Double(lens.focus.y),
                       Double(lens.focus.z), lens.zoom, lens.offset.width, lens.offset.height)
    }
    func apply(to lens: inout StationCamera) {
        lens.azimuth = Float(values[0])
        lens.elevation = Float(values[1])
        lens.focus = [Float(values[2]), Float(values[3]), Float(values[4])]
        lens.zoom = values[5]
        lens.offset = CGSize(width: values[6], height: values[7])
    }
    static func + (a: Self, b: Self) -> Self { .init(values: a.values + b.values) }
    static func - (a: Self, b: Self) -> Self { .init(values: a.values - b.values) }
    mutating func scale(by rhs: Double) { values *= rhs }
    var magnitudeSquared: Double { (values * values).sum() }
}
