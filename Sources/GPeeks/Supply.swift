import CoreLocation
import SwiftUI

/// Several supply categories share a waypoint type so a suggestion can be saved on any device.
enum SupplyKind: String, CaseIterable, Identifiable, Codable {
    case water, shop, food, lodging, camping, hut, fuel, toilet, caravan, shelter

    var id: String { rawValue }

    var waypoint: WaypointKind {
        switch self {
        case .water: .water
        case .shop: .shop
        case .food: .food
        case .lodging, .hut, .shelter: .lodging
        case .camping, .caravan: .camping
        case .fuel: .fuel
        case .toilet: .toilet
        }
    }

    var title: String {
        switch self {
        case .camping: L("Campsite")
        case .caravan: L("Caravan Site")
        case .hut: L("Hut")
        case .shelter: L("Shelter")
        default: waypoint.title
        }
    }

    var systemImage: String {
        switch self {
        case .caravan: "car.side.fill"
        case .hut: "house.fill"
        case .shelter: "house.lodge.fill"
        default: waypoint.systemImage
        }
    }
}

/// A place from OpenStreetMap near the track where an athlete gets water, food or a bed: a
/// suggestion, not part of the file until it is taken over as a waypoint.
struct SupplyPlace: Identifiable, Codable, Equatable {
    /// The node's id in OpenStreetMap; for a way its id, negative.
    let id: Int64
    var kind: SupplyKind
    var alternative: SupplyKind? = nil
    /// Empty where OpenStreetMap has no name for it.
    let name: String
    /// OpenStreetMap's opening_hours, as written there.
    let hours: String?
    /// How much there is to get, see SupplyLoader.rank.
    let rank: Int
    let latitude: Double
    let longitude: Double
    /// Metres along the track to the point nearest to the place.
    let distance: Double
    /// Metres from that point to the place.
    let offset: Double
    /// Calculated from the current plan and absent without a start time.
    var arrival: Date? = nil

    private enum CodingKeys: String, CodingKey {
        case id, kind, alternative, name, hours, rank, latitude, longitude, distance, offset
    }

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    var title: String { name.isEmpty ? kind.title : name }
}

extension WaypointKind: Codable {}

/// Finds the places for supply along a track in the OpenStreetMap extracts on this Mac, the
/// ones the surface is read from. The track is never sent anywhere.
enum SupplyLoader {
    /// The kinds that are looked for, in the order of the panel.
    static let kinds = SupplyKind.allCases
    static let defaultKinds: [SupplyKind] = [.water, .shop, .fuel]
    static let maximumReach = 25_000.0
    static let reachChoices = [100.0, 500, 1000, 5000, 10_000, maximumReach]
    static let defaultReach = 500.0
    // The three shortest distances share one search.
    static let baseReach = 1000.0

    /// What a node's or way's OpenStreetMap tags say it is, if it is something to look for.
    static func kind(tags: [String: String]) -> SupplyKind? {
        if let access = tags["access"], access == "private" || access == "no" { return nil }
        switch tags["amenity"] ?? "" {
        case "drinking_water", "water_point": return .water
        case "fountain" where tags["drinking_water"] == "yes": return .water
        case "shelter" where tags["shelter_type"] != "public_transport": return .shelter
        case "fuel": return .fuel
        case "toilets": return .toilet
        case "restaurant", "cafe", "fast_food", "pub", "biergarten", "ice_cream", "food_court": return .food
        default: break
        }
        switch tags["shop"] ?? "" {
        case "supermarket", "convenience", "general", "bakery", "kiosk", "greengrocer", "farm", "deli": return .shop
        default: break
        }
        switch tags["tourism"] ?? "" {
        case "hotel", "motel", "guest_house", "hostel": return .lodging
        case "alpine_hut", "wilderness_hut": return .hut
        case "camp_site", "caravan_site":
            if tags["tourism"] == "caravan_site", tags["caravans"] != "no" { return .caravan }
            if tags["tents"] != "no" { return .camping }
            if tags["caravans"] != "no" { return .caravan }
            return nil
        default: break
        }
        if tags["man_made"] == "water_tap", tags["drinking_water"] != "no" { return .water }
        if tags["natural"] == "spring" || tags["man_made"] == "water_well", tags["drinking_water"] == "yes" {
            return .water
        }
        return nil
    }

    /// How much a place has to offer, from 1 to 4: OpenStreetMap knows no size, but it knows
    /// a supermarket from a kiosk, and a brand says that it is one of a chain. Where flags
    /// lie on each other, the one of the higher rank is on top.
    static func rank(tags: [String: String]) -> Int {
        var rank = 1
        switch tags["shop"] ?? "" {
        case "supermarket": rank = 3
        case "convenience", "general": rank = 2
        default: break
        }
        switch tags["amenity"] ?? "" {
        case "fuel", "restaurant", "fast_food": rank = max(rank, 2)
        default: break
        }
        if tags["brand"] != nil, tags["shop"] != nil || tags["amenity"] != nil { rank += 1 }
        return rank
    }

    /// A point of the track: where it is and how far along.
    typealias TrackPlace = (latitude: Double, longitude: Double, distance: Double)

    /// A wide search can cross a regional border even when the track stays on one side.
    static func regionSamples(along points: [TrackPlace], reach: Double) -> [(latitude: Double, longitude: Double)] {
        var samples: [(Double, Double)] = []
        var last = -Double.infinity
        var lastRing = -Double.infinity
        for (index, point) in points.enumerated() {
            let end = index == points.count - 1
            if point.distance - last >= 1000 || end {
                samples.append((point.latitude, point.longitude))
                last = point.distance
            }
            guard reach > baseReach, point.distance - lastRing >= reach / 2 || end else { continue }
            lastRing = point.distance
            let radius = reach / 111_195
            let scale = max(0.01, cos(point.latitude * .pi / 180))
            for direction in 0..<8 {
                let angle = Double(direction) * .pi / 4
                samples.append((point.latitude + radius * cos(angle), point.longitude + radius * sin(angle) / scale))
            }
        }
        return samples
    }

    /// All places within reach of the track, in route order. Reports progress from 0 to 1.
    static func load(
        points: [TrackPlace], files: [URL], reach: Double = baseReach, progress: @escaping @Sendable (Double) -> Void
    ) async throws
        -> [SupplyPlace]
    {
        let activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated, reason: "Reading the places along the track")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        guard !points.isEmpty else { return [] }

        // Pad the search by the sampling interval so it also covers skipped track points.
        let interval = reach / 5
        var sparse: [(latitude: Double, longitude: Double)] = []
        var last = -Double.infinity
        for point in points where point.distance - last >= interval {
            sparse.append((point.latitude, point.longitude))
            last = point.distance
        }
        var raw: [OSMFile.Place] = []
        for (number, file) in files.enumerated() {
            try Task.checkCancellation()
            raw += try OSMFile.places(in: file, near: sparse, reach: reach + interval) { value in
                progress((Double(number) + value) / Double(files.count))
            }
        }
        try Task.checkCancellation()
        return placed(raw, along: points, reach: reach)
    }

    /// The places read within reach of the track, each at the point of the track nearest to it,
    /// in route order; each id once.
    static func placed(_ raw: [OSMFile.Place], along points: [TrackPlace], reach: Double = baseReach) -> [SupplyPlace] {
        // The track's points in a grid, to find the nearest one to each place.
        struct Cell: Hashable { let x: Int32, y: Int32 }
        let size = max(0.01, reach / 111_195)
        var grid: [Cell: [Int32]] = [:]
        for (index, point) in points.enumerated() {
            grid[
                Cell(
                    x: Int32((point.longitude / size).rounded(.down)), y: Int32((point.latitude / size).rounded(.down))),
                default: []
            ].append(Int32(index))
        }
        var seen = Set<Int64>()
        var places: [SupplyPlace] = []
        for place in raw where seen.insert(place.id).inserted {
            let scale = cos(place.latitude * .pi / 180)
            let cx = Int32((place.longitude / size).rounded(.down))
            let cy = Int32((place.latitude / size).rounded(.down))
            let nx = Int32((reach / (size * 111_195 * max(0.01, scale))).rounded(.up))
            var best = Double.infinity
            var nearest = -1
            for x in (cx - nx)...(cx + nx) {
                for y in (cy - 1)...(cy + 1) {
                    for index in grid[Cell(x: x, y: y)] ?? [] {
                        let point = points[Int(index)]
                        let dLat = point.latitude - place.latitude
                        let dLon = (point.longitude - place.longitude) * scale
                        let d = dLat * dLat + dLon * dLon
                        if d < best {
                            best = d
                            nearest = Int(index)
                        }
                    }
                }
            }
            let offset = best.squareRoot() * 111_195
            guard nearest >= 0, offset <= reach else { continue }
            places.append(
                SupplyPlace(
                    id: place.id, kind: place.kind, alternative: place.alternative, name: place.name,
                    hours: place.hours, rank: place.rank,
                    latitude: place.latitude, longitude: place.longitude,
                    distance: points[nearest].distance, offset: offset))
        }
        return places.sorted { ($0.distance, $0.offset) < ($1.distance, $1.offset) }
    }

    /// Those that are not within about 50 m of one of the waypoints: such a place has been
    /// taken over as a waypoint, or the athlete knew of it already.
    static func notTaken(_ places: [SupplyPlace], waypoints: [CLLocationCoordinate2D]) -> [SupplyPlace] {
        places.filter { place in
            !waypoints.contains {
                abs($0.latitude - place.latitude) < 0.00045 && abs($0.longitude - place.longitude) < 0.0007
            }
        }
    }

    /// The longest part of a track of this length without a place, the start and the finish
    /// being its ends; the first of equal ones. Nil without any place.
    static func longestGap(between distances: [Double], length: Double) -> ClosedRange<Double>? {
        guard !distances.isEmpty else { return nil }
        let stops = ([0] + distances + [length]).sorted()
        var gap = 0.0...0.0
        for (from, to) in zip(stops, stops.dropFirst()) where to - from > gap.upperBound - gap.lowerBound {
            gap = from...to
        }
        return gap
    }

    /// Those of the kinds wanted and near enough: every one of them, for the user to pick from.
    static func chosen(from places: [SupplyPlace], kinds: Set<SupplyKind>, reach: Double) -> [SupplyPlace] {
        places.compactMap { place in
            guard place.offset <= reach else { return nil }
            if kinds.contains(place.kind) { return place }
            guard let alternative = place.alternative, kinds.contains(alternative) else { return nil }
            var match = place
            match.kind = alternative
            match.alternative = place.kind
            return match
        }
    }

    // MARK: Results kept on disk

    // A cached array from a six-category search lacks campsites and cannot distinguish huts.
    struct Cache: Codable {
        let places: [SupplyPlace]
        var reach: Double?

        func covers(_ distance: Double) -> Bool {
            // Caches without a recorded distance cover the first kilometre.
            distance <= (reach ?? baseReach)
        }
    }

    static func cached(for track: GPXTrack) -> Cache? {
        guard let url = SurfaceLoader.cacheURL(for: track, folder: "supply"), let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(Cache.self, from: data)
    }

    static func store(_ cache: Cache, for track: GPXTrack) {
        guard let url = SurfaceLoader.cacheURL(for: track, folder: "supply"),
            let data = try? JSONEncoder().encode(cache)
        else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

/// What the supply's panel chooses, kept with the app and not with the file.
enum SupplySettings {
    static let showKey = "showSupply"
    static let kindsKey = "supplyCategories"
    static let legacyKindsKey = "supplyKinds"
    static let pinsKey = "supplyPinnedKinds"
    static let reachKey = "supplyReach"
    static let defaultPins = encode([.water, .shop, .food, .lodging, .camping, .hut])

    static func kinds(_ text: String) -> Set<SupplyKind> {
        Set(text.split(separator: ",").compactMap { SupplyKind(rawValue: String($0)) })
    }

    static func encode(_ kinds: Set<SupplyKind>) -> String {
        SupplyLoader.kinds.filter(kinds.contains).map(\.rawValue).joined(separator: ",")
    }

    /// Earlier versions included both kinds of hut under Lodging.
    static func initialKinds(legacy: String?) -> String {
        guard let legacy else { return encode(Set(SupplyLoader.defaultKinds)) }
        var selection = kinds(legacy)
        if selection.contains(.lodging) { selection.insert(.hut) }
        return encode(selection)
    }

    static var defaultKinds: String { initialKinds(legacy: UserDefaults.standard.string(forKey: legacyKindsKey)) }
    static var kinds: Set<SupplyKind> { kinds(UserDefaults.standard.string(forKey: kindsKey) ?? defaultKinds) }

    static func includes(_ kind: SupplyKind, in text: Binding<String>) -> Binding<Bool> {
        Binding(
            get: { kinds(text.wrappedValue).contains(kind) },
            set: { on in
                var selection = kinds(text.wrappedValue)
                if on { selection.insert(kind) } else { selection.remove(kind) }
                text.wrappedValue = encode(selection)
            })
    }

    struct Categories {
        let pinned: [SupplyKind]
        let others: [SupplyKind]
        let hidden: Int

        init(pins: String, selection: String, expanded: Bool) {
            let favorites = kinds(pins)
            let selected = kinds(selection)
            pinned = SupplyLoader.kinds.filter(favorites.contains)
            let rest = SupplyLoader.kinds.filter { !favorites.contains($0) }
            others = expanded ? rest : rest.filter(selected.contains)
            hidden = rest.count - others.count
        }
    }

    static func selectedReach(_ stored: Double) -> Double {
        SupplyLoader.reachChoices.contains(stored) ? stored : SupplyLoader.defaultReach
    }

    static var reach: Double { selectedReach(UserDefaults.standard.double(forKey: reachKey)) }
    static var shown: Bool { UserDefaults.standard.bool(forKey: showKey) }
}

struct SupplyCategoryGrid: View {
    let categories: [SupplyKind]
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 2), spacing: 8) {
            ForEach(categories) { kind in
                Toggle(isOn: SupplySettings.includes(kind, in: $selection)) {
                    HStack(spacing: 5) {
                        Image(systemName: kind.systemImage)
                            .symbolRenderingMode(.monochrome)
                            .foregroundStyle(.primary)
                            .imageScale(.small)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text(kind.title)
                    }
                }
                .toggleStyle(.checkbox)
            }
        }
    }
}

/// The panel behind the toolbar's button: which places are suggested, and what was found.
struct SupplyPanel: View {
    @EnvironmentObject private var model: ViewerModel
    @AppStorage(SupplySettings.showKey) private var show = false
    @AppStorage(SupplySettings.kindsKey) private var kinds = SupplySettings.defaultKinds
    @AppStorage(SupplySettings.reachKey) private var reach = SupplyLoader.defaultReach
    @AppStorage(SupplySettings.pinsKey) private var pins = SupplySettings.defaultPins

    var body: some View {
        let categories = SupplySettings.Categories(pins: pins, selection: kinds, expanded: model.showMoreSupply)
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $show) {
                Text("Suggest supply points").fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            if show {
                Divider()
                if !categories.pinned.isEmpty { SupplyCategoryGrid(categories: categories.pinned, selection: $kinds) }
                if !categories.others.isEmpty {
                    if !categories.pinned.isEmpty { Divider() }
                    SupplyCategoryGrid(categories: categories.others, selection: $kinds)
                }
                HStack {
                    if categories.hidden > 0 || model.showMoreSupply {
                        Button {
                            model.showMoreSupply.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: model.showMoreSupply ? "chevron.down" : "chevron.right")
                                    .imageScale(.small)
                                Text(
                                    model.showMoreSupply
                                        ? L("Show Less") : String(format: L("More Categories (%d)"), categories.hidden))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Button {
                        model.showSupplyPanel = false
                        SettingsView.open(.supply)
                    } label: {
                        Label("Settings…", systemImage: "slider.horizontal.3")
                    }
                    .buttonStyle(.link)
                }
                Divider()
                Picker(
                    "Distance from the track",
                    selection: Binding(
                        get: { SupplySettings.selectedReach(reach) }, set: { reach = $0 }
                    )
                ) {
                    ForEach(SupplyLoader.reachChoices, id: \.self) { metres in
                        Text(
                            metres < 1000
                                ? Format.metres(metres) : Format.km(metres, digits: Units.current == .metric ? 0 : 1)
                        ).tag(metres)
                    }
                }
                Divider()
                status
            }
        }
        .padding(14)
        .frame(width: 336, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var status: some View {
        switch model.supplyState {
        case .idle:
            let found = model.shownSupply
            VStack(alignment: .leading, spacing: 3) {
                Text(String(format: L("%d suggestions"), found.count)).fontWeight(.medium)
                if let (gap, distances) = model.supplyGap, let track = model.track {
                    gapBar(gap, length: track.totalDistance, distances: distances)
                    HStack {
                        Text("Longest gap")
                        Spacer()
                        Text(Format.km(gap.upperBound - gap.lowerBound))
                    }
                    .fontWeight(.medium)
                    Text(gapPlace(gap))
                }
            }
            .monospacedDigit()
        default:
            // The same view as in the side panel, where the surface asks for the same map data.
            MapDataStatus()
        }
    }

    private func gapBar(_ gap: ClosedRange<Double>, length: Double, distances: [Double]) -> some View {
        Canvas { context, size in
            guard length > 0 else { return }
            func x(_ metres: Double) -> CGFloat { 4 + (size.width - 8) * metres / length }
            func line(_ range: ClosedRange<Double>, width: CGFloat, color: Color) {
                var path = Path()
                path.move(to: CGPoint(x: x(range.lowerBound), y: size.height / 2))
                path.addLine(to: CGPoint(x: x(range.upperBound), y: size.height / 2))
                context.stroke(path, with: .color(color), lineWidth: width)
            }
            line(0...length, width: 1, color: .primary)
            for distance in distances {
                let dot = CGRect(x: x(distance) - 2, y: size.height / 2 - 2, width: 4, height: 4)
                context.fill(Path(ellipseIn: dot), with: .color(.primary))
            }
            line(gap, width: 4, color: .accentColor)
            for end in [gap.lowerBound, gap.upperBound] {
                let dot = CGRect(x: x(end) - 4, y: size.height / 2 - 4, width: 8, height: 8)
                context.fill(Path(ellipseIn: dot), with: .color(.accentColor))
            }
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }

    /// Where the gap is, and with a start time when the athlete is in it.
    private func gapPlace(_ gap: ClosedRange<Double>) -> String {
        let units = Units.current
        func number(_ metres: Double) -> String {
            (metres / units.distance).formatted(.number.precision(.fractionLength(0)))
        }
        var text = units.distanceName + " " + number(gap.lowerBound) + "–" + number(gap.upperBound)
        if let from = model.clockTime(at: gap.lowerBound), let to = model.clockTime(at: gap.upperBound) {
            text += " · " + model.clock(from) + " – " + model.clock(to)
        }
        return text
    }
}
