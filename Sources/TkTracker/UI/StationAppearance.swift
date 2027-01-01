import Metal
import SwiftUI

@MainActor @Observable
final class StationAppearance {
    static let shared = StationAppearance()
    private let defaults: UserDefaults?
    var rooms: StationRoomPolicy { didSet { save(rooms, "workshop.roomPolicy") } }
    var settings: StationRenderSettings { didSet { save(settings, "workshop.render") } }
    var hasMetal: Bool?
    var hasRays = false
    var lastGPU: Double?
    var effective: StationQuality?
    var forcedRoom: StationAsset?
    var forcedSide: StationAsset?
    var replay = false
    var replaySize: StationRoomSize = .standard
    func size(for layout: StationLayout) -> StationRoomSize {
        replay ? replaySize : rooms.sizes[StationRoomPolicy.key(layout.roomScope)] ?? .automatic
    }

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        rooms = defaults?.data(forKey: "workshop.roomPolicy").flatMap {
            try? JSONDecoder().decode(StationRoomPolicy.self, from: $0)
        } ?? StationRoomPolicy()
        settings = defaults?.data(forKey: "workshop.render").flatMap {
            try? JSONDecoder().decode(StationRenderSettings.self, from: $0)
        } ?? StationRenderSettings()
    }

    private func save<Value: Encodable>(_ value: Value, _ key: String) {
        guard !replay, let data = try? JSONEncoder().encode(value) else { return }
        defaults?.set(data, forKey: key)
    }

    func room(_ layout: StationLayout, selected: String?, at date: Date) -> StationRoomPolicy.Decision {
        if let forcedRoom { return .init(theme: forcedRoom, reason: .fixed) }
        let seats = layout.seats.map(\.agent)
        let path = layout.project?.path
        if replay {
            return .init(theme: layout.theme, reason: path == nil ? .live : .office)
        }
        if layout.demoLive {
            if let fixed = rooms.choice(for: layout.roomScope) { return .init(theme: fixed, reason: .fixed) }
            return .init(theme: layout.theme, reason: .live)
        }
        var policy = rooms
        if layout.project?.lead.profileID == "demo" { policy.enabled = false }
        return policy.resolve(path: path, occupants: seats.map(\.projectPath),
                             selected: seats.first { $0.id == selected }?.projectPath, standard: layout.theme, date: date)
    }

    func apply(_ base: StationLayout, selected: String?, at date: Date) -> StationLayout {
        var result = base
        result.theme = room(base, selected: selected, at: date).theme
        result.resize(size(for: base))
        result.sideOverride = forcedSide ?? rooms.sides[StationRoomPolicy.key(base.roomScope)].flatMap(StationAsset.init(rawValue:))
        return result
    }

    #if DEBUG
    func configure(arguments: [String]) -> Bool {
        replay = true
        rooms = StationRoomPolicy()
        settings = StationRenderSettings()
        func value(_ key: String) -> String? {
            guard let i = arguments.firstIndex(of: key) else { return nil }
            return arguments.indices.contains(i+1) ? arguments[i+1] : ""
        }
        forcedRoom = nil
        forcedSide = nil
        if let name = value("--side") {
            guard let side = [StationAsset.annex, .terrace].first(where: { $0.rawValue.lowercased() == name.lowercased() }) else { return false }
            forcedSide = side
        }
        replaySize = .standard
        if let raw = value("--size") {
            guard let size = StationRoomSize(rawValue: raw) else { return false }
            replaySize = size
        }
        if let name = value("--room") {
            guard let room = StationAsset.rooms.first(where: { $0.rawValue.lowercased() == name.lowercased() }) else { return false }
            forcedRoom = room
        }
        if let name = value("--quality") {
            guard let q = StationQuality(rawValue: name) else { return false }
            settings.quality = q
        }
        if let name = value("--lighting") {
            guard let mood = StationMood(rawValue: name) else { return false }
            settings.mood = mood
        }
        if let name = value("--pass") {
            guard let pass = StationPass(rawValue: name) else { return false }
            settings.pass = pass
        }
        if let name = value("--exposure") {
            guard let ev = Float(name), (-2...2).contains(ev) else { return false }
            settings.exposure = ev
        }
        settings.decorMotion = !arguments.contains("--no-decor-motion")
        settings.bloom = !arguments.contains("--no-bloom")
        settings.shadows = !arguments.contains("--no-shadows")
        settings.shafts = !arguments.contains("--no-shafts")
        if arguments.contains("--no-bounce") { settings.indirect = 0 }
        return true
    }
    #endif
}

private extension StationLayout {
    var demoLive: Bool { isLive && seats.first?.agent.profileID == "demo" }
    var roomScope: String? { demoLive ? "/Demo/.live" : project?.path }
}

/// The same picker edits the live floor or an individual project. Project
/// pins survive navigation into a team and do not contain a session ID.
struct StationRoomButton: View {
    let layout: StationLayout
    let selected: String?
    let compact: Bool
    @State private var showing = false
    private var appearance: StationAppearance { .shared }

    var body: some View {
        TimelineView(.everyMinute) { tick in
            let current = appearance.room(layout, selected: selected, at: tick.date)
            Button { showing.toggle() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "house")
                    if !compact { Text(current.theme.title).lineLimit(1) }
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                }.contentShape(Rectangle()).frame(minHeight: 28)
            }.buttonStyle(.plain)
                .accessibilityLabel("Room and lighting, " + current.theme.title)
                .help("Choose room, lighting and working hours")
                .popover(isPresented: $showing, arrowEdge: .top) {
                    StationRoomPanel(layout: layout, decision: current)
                }
        }
    }
}

struct StationRoomPanel: View {
    let layout: StationLayout
    let decision: StationRoomPolicy.Decision
    @State var tab = 0
    @State private var browsing: StationAsset.Collection?
    @Bindable private var appearance = StationAppearance.shared
    private var path: String? { layout.project?.path }
    private var key: String { StationRoomPolicy.key(layout.roomScope) }
    private var showsExtension: Bool {
        var copy = layout
        copy.resize(appearance.size(for: layout))
        return copy.roomSize == .spacious
    }
    private var manual: StationAsset? { appearance.forcedRoom ?? appearance.rooms.choice(for: layout.roomScope) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Room settings", selection: $tab) {
                Text("Rooms").tag(0)
                Text("Lighting").tag(1)
                Text("Work hours").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
            switch tab {
            case 0: rooms
            case 1: lighting
            default: hours
            }
        }
        .padding(16).frame(width: 414).lineLimit(nil)
        .font(.system(size: 12)).foregroundStyle(.primary)
    }

    private var rooms: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(layout.project?.name ?? "Live").fontWeight(.semibold).lineLimit(1)
                    Text(decision.reason.rawValue).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Automatic", isOn: Binding(get: { manual == nil }, set: {
                    appearance.rooms.pinned[key] = $0 ? nil : decision.theme.rawValue
                })).toggleStyle(.switch).controlSize(.small)
            }
            Picker("Size", selection: Binding(get: { appearance.size(for: layout) }, set: {
                appearance.rooms.sizes[key] = $0 == .automatic ? nil : $0
            })) {
                ForEach(StationRoomSize.allCases, id: \.self) { size in
                    Text(size == .automatic ? "Auto" : size.rawValue.capitalized)
                        .tag(size).disabled(size == .compact && !layout.soloSpace)
                }
            }.pickerStyle(.segmented)
                .help("Auto fits the team. Compact holds one desk. Spacious adds a lounge or terrace.")
            if showsExtension {
                Picker("Side room", selection: Binding(get: {
                    appearance.forcedSide?.rawValue ?? appearance.rooms.sides[key] ?? ""
                }, set: { appearance.rooms.sides[key] = $0.isEmpty ? nil : $0 })) {
                    Text("Auto · " + (decision.theme.extensionRoom == .annex ? "Coffee lounge" : "Garden terrace")).tag("")
                    Text("Coffee lounge").tag(StationAsset.annex.rawValue)
                    Text("Garden terrace").tag(StationAsset.terrace.rawValue)
                }.controlSize(.small)
            }
            if appearance.size(for: layout) == .compact && !layout.soloSpace {
                Text("Using Standard until only one desk is needed.").foregroundStyle(.secondary)
            }
            let collection = browsing ?? decision.theme.collection
            HStack(spacing: 14) {
                ForEach(StationAsset.Collection.allCases, id: \.self) { shelf in
                    let active = collection == shelf
                    Button { browsing = shelf } label: {
                        Text(shelf.rawValue)
                            .fontWeight(active ? .semibold : .regular)
                            .foregroundStyle(active ? .primary : .secondary)
                            .padding(.vertical, 6)
                            .overlay(alignment: .bottom) {
                                if active { Capsule().fill(.mint).frame(height: 2) }
                            }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(active ? .isSelected : [])
                }
                Spacer()
                Text("\(StationAsset.rooms.count) rooms").foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 12) {
                ForEach(collection.rooms, id: \.self) { (room: StationAsset) in
                    let chosen = decision.theme == room
                    Button { appearance.rooms.pinned[key] = room.rawValue } label: {
                        VStack(spacing: 5) {
                            RoomSample(theme: room)
                                .overlay(alignment: .topTrailing) {
                                    if chosen {
                                        Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                            .foregroundStyle(.black, Color.mint)
                                            .font(.system(size: 15)).padding(4)
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(chosen ? Color.mint : .clear, lineWidth: 2))
                            Text(room.title).fontWeight(chosen ? .semibold : .regular)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            if let path {
                Divider()
                Toggle("Treat as a private project", isOn: Binding(get: { appearance.rooms.isPrivate(path) }, set: {
                    appearance.rooms.privateProjects[key] = $0
                    appearance.rooms.pinned[key] = nil
                }))
            }
        }
    }

    @ViewBuilder private var lighting: some View {
        if appearance.hasMetal == false {
            Text("RealityKit fallback is active. The Metal lighting controls are unavailable on this device.")
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Lighting", selection: $appearance.settings.mood) {
                    ForEach(StationMood.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Quality", selection: $appearance.settings.quality) {
                    ForEach(StationQuality.allCases.filter { !$0.traces || appearance.hasRays }, id: \.self) {
                        Text($0.rawValue.capitalized).tag($0)
                    }
                }
                HStack {
                    Text("Exposure")
                    Slider(value: $appearance.settings.exposure, in: -2...2, step: 0.1).accessibilityLabel("Exposure")
                    Text(String(format: "%+.1f EV", appearance.settings.exposure)).monospacedDigit().frame(width: 58)
                }
                HStack {
                    Text("Bounce")
                    Slider(value: $appearance.settings.indirect, in: 0...2, step: 0.05).accessibilityLabel("Diffuse bounce")
                    Text("\(Int((appearance.settings.indirect*100).rounded()))%").monospacedDigit().frame(width: 58)
                }
                HStack(spacing: 15) {
                    Toggle("Shadows", isOn: $appearance.settings.shadows)
                    Toggle("Light shafts", isOn: $appearance.settings.shafts)
                        .disabled(!appearance.settings.shadows || appearance.effective == .performance)
                    Toggle("Bloom", isOn: $appearance.settings.bloom)
                }
                Toggle("Animate décor while agents work", isOn: $appearance.settings.decorMotion)
                    .help("Pauses in quiet rooms and with Reduce Motion.")
                Divider()
                Picker("Inspect", selection: $appearance.settings.pass) {
                    ForEach(StationPass.allCases.filter { $0 != .rays || appearance.effective?.traces == true }, id: \.self) {
                        Text($0 == .shadowMap ? "Shadow map" : $0.rawValue.capitalized).tag($0)
                    }
                }
                HStack {
                    if let q = appearance.effective {
                        Text(q.rawValue.capitalized + (q.traces ? " · Ray reflections" : " · Raster"))
                        if let ms = appearance.lastGPU {
                            Text(String(format: "GPU %.1f ms", ms)).monospacedDigit()
                        }
                    }
                    Spacer()
                    Button("Reset") { appearance.settings = StationRenderSettings() }
                }.foregroundStyle(.secondary)
            }
        }
    }

    private var hours: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Use a home office outside work hours", isOn: $appearance.rooms.enabled)
            HStack {
                time("From", $appearance.rooms.start)
                Spacer()
                time("Until", $appearance.rooms.end)
            }
            HStack(spacing: 5) {
                ForEach([2,3,4,5,6,7,1], id: \.self) { (day: Int) in
                    let chosen = appearance.rooms.days.contains(day)
                    Button {
                        if chosen { appearance.rooms.days.remove(day) } else { appearance.rooms.days.insert(day) }
                    } label: {
                        Text(Calendar.current.shortWeekdaySymbols[day-1]).frame(maxWidth: .infinity, minHeight: 28)
                            .foregroundStyle(chosen ? Color.black : Color.primary)
                            .background(chosen ? Color.mint : Color.secondary.opacity(0.13),
                                        in: RoundedRectangle(cornerRadius: 5))
                    }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            Divider()
            Text("Home offices").fontWeight(.semibold)
            home("Day · 07:00–18:00", daytime: true)
            home("Night · 18:00–07:00", daytime: false)
            Text("Automatic rooms follow your Mac’s local time. Private projects use a home office even during work hours.")
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
            Text("Folders under private-repositories are detected locally. You can mark other projects private in Rooms.")
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
            Button("Restore weekdays, 09:00–18:00") {
                appearance.rooms.days = Set(2...6)
                appearance.rooms.start = 540
                appearance.rooms.end = 1080
                appearance.rooms.enabled = true
            }
        }
    }

    private func home(_ title: String, daytime: Bool) -> some View {
        Picker(title, selection: Binding(get: { appearance.rooms.home(daytime: daytime) }, set: { room in
            if daytime { appearance.rooms.dayHome = room.rawValue }
            else { appearance.rooms.nightHome = room.rawValue }
        })) {
            ForEach(StationAsset.Collection.home.rooms, id: \.self) { room in
                Text(room.title).tag(room)
            }
        }.controlSize(.small)
    }

    private func time(_ title: String, _ minutes: Binding<Int>) -> some View {
        let calendar = Calendar.current
        return DatePicker(title, selection: Binding(get: {
            calendar.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60,
                          second: 0, of: Date()) ?? Date()
        }, set: { minutes.wrappedValue = calendar.component(.hour, from: $0)*60 + calendar.component(.minute, from: $0) }),
                          displayedComponents: .hourAndMinute)
    }
}

struct RoomSample: View {
    #if DEBUG
    @MainActor static var captured = Set<StationAsset>()
    #endif
    let theme: StationAsset
    @State private var image: CGImage?
    @State private var failed = false
    var body: some View {
        ZStack {
            Color(red: 0.065, green: 0.095, blue: 0.144)
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() }
            else if failed { Image(systemName: "photo").foregroundStyle(.secondary) }
            else { ProgressView().controlSize(.mini) }
        }.aspectRatio(4/3, contentMode: .fit)
        .task(id: theme) {
            let photo = try? await RoomPhotographer.shared.sample(theme)
            guard !Task.isCancelled else { return }
            image = photo
            failed = photo == nil
            #if DEBUG
            if photo != nil && StationAppearance.shared.replay { Self.captured.insert(theme) }
            #endif
        }
    }
}
