import CoreLocation
import SwiftUI

/// A place from OpenStreetMap near the track where a rider gets water, food or a bed: a
/// suggestion, not part of the file until it is taken over as a waypoint.
struct SupplyPlace: Identifiable, Codable, Equatable {
    /// The node's id in OpenStreetMap; for a way its id, negative.
    let id: Int64
    let kind: WaypointKind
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
    /// When the rider is there, and whether it is open then: both are worked out from the
    /// plan and not kept. Nil without a start time, or where the opening hours do not say.
    var arrival: Date? = nil
    var open: Bool? = nil

    private enum CodingKeys: String, CodingKey {
        case id, kind, name, hours, rank, latitude, longitude, distance, offset
    }

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    var title: String { name.isEmpty ? kind.title : name }
}

extension WaypointKind: Codable {}

/// Finds the places for supply along a track in the OpenStreetMap extracts on this Mac, the
/// ones the surface is read from. The track is never sent anywhere.
enum SupplyLoader {
    /// The kinds that are looked for, in the order of the panel.
    static let kinds: [WaypointKind] = [.water, .shop, .fuel, .food, .lodging, .toilet]
    static let defaultKinds: [WaypointKind] = [.water, .shop, .fuel]
    /// How far from the track a place may be, in metres: what the panel offers, and the most
    /// that is read at all.
    static let reachChoices = [100.0, 300, 500, 1000]
    static let defaultReach = 300.0
    static let reach = 1000.0

    /// What a node's or way's OpenStreetMap tags say it is, if it is something to look for.
    static func kind(tags: [String: String]) -> WaypointKind? {
        if let access = tags["access"], access == "private" || access == "no" { return nil }
        switch tags["amenity"] ?? "" {
        case "drinking_water", "water_point": return .water
        case "fountain" where tags["drinking_water"] == "yes": return .water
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
        case "hotel", "motel", "guest_house", "hostel", "alpine_hut", "wilderness_hut": return .lodging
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

    /// All places within reach of the track, in riding order. Reports progress from 0 to 1.
    static func load(points: [TrackPlace], files: [URL], progress: @escaping @Sendable (Double) -> Void) async throws
        -> [SupplyPlace]
    {
        let activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated, reason: "Reading the places along the track")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        guard !points.isEmpty else { return [] }

        // For the corridor a point every 200 m or so is enough.
        var sparse: [(latitude: Double, longitude: Double)] = []
        var last = -Double.infinity
        for point in points where point.distance - last >= 200 {
            sparse.append((point.latitude, point.longitude))
            last = point.distance
        }
        var raw: [OSMFile.Place] = []
        for (number, file) in files.enumerated() {
            try Task.checkCancellation()
            raw += try OSMFile.places(in: file, near: sparse, reach: reach + 250) { value in
                progress((Double(number) + value) / Double(files.count))
            }
        }

        // The track's points in a grid, to find the nearest one to each place.
        struct Cell: Hashable { let x: Int32, y: Int32 }
        let size = 0.01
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
            let nx = Int32((reach / (size * 111_195 * max(0.2, scale))).rounded(.up))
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
                    id: place.id, kind: place.kind, name: place.name, hours: place.hours, rank: place.rank,
                    latitude: place.latitude, longitude: place.longitude,
                    distance: points[nearest].distance, offset: offset))
        }
        return places.sorted { ($0.distance, $0.offset) < ($1.distance, $1.offset) }
    }

    /// Those of the kinds wanted and near enough: every one of them, for the user to pick from.
    static func chosen(from places: [SupplyPlace], kinds: Set<WaypointKind>, reach: Double) -> [SupplyPlace] {
        places.filter { kinds.contains($0.kind) && $0.offset <= reach }
    }

    // MARK: Results kept on disk

    static func cached(for track: GPXTrack) -> [SupplyPlace]? {
        guard let url = SurfaceLoader.cacheURL(for: track, folder: "supply"), let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode([SupplyPlace].self, from: data)
    }

    static func store(_ places: [SupplyPlace], for track: GPXTrack) {
        guard let url = SurfaceLoader.cacheURL(for: track, folder: "supply"),
            let data = try? JSONEncoder().encode(places)
        else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

/// What the supply's panel chooses, kept with the app and not with the file.
enum SupplySettings {
    static let showKey = "showSupply"
    static let kindsKey = "supplyKinds"
    static let reachKey = "supplyReach"
    static let openOnlyKey = "supplyOpenOnly"
    static var openOnly: Bool { UserDefaults.standard.bool(forKey: openOnlyKey) }
    static let defaultKinds = SupplyLoader.defaultKinds.map(\.rawValue).joined(separator: ",")

    static func kinds(_ text: String) -> Set<WaypointKind> {
        Set(text.split(separator: ",").compactMap { WaypointKind(rawValue: String($0)) })
    }

    static var kinds: Set<WaypointKind> { kinds(UserDefaults.standard.string(forKey: kindsKey) ?? defaultKinds) }
    static var reach: Double {
        let stored = UserDefaults.standard.double(forKey: reachKey)
        return stored > 0 ? stored : SupplyLoader.defaultReach
    }
    static var shown: Bool { UserDefaults.standard.bool(forKey: showKey) }
    /// The setting: keep the suggestions on show in a file next to the GPX file, see SupplyFile.
    static let fileKey = "supplyFile"
    static var file: Bool { UserDefaults.standard.bool(forKey: fileKey) }
}

/// The suggestions on show as a file of their own next to the GPX file, for a program that
/// plans the stops with them, such as an assistant with the skill in contrib/skills. They
/// are not in the GPX file: a long route has thousands of them, and a device needs none.
enum SupplyFile {
    /// route.gpx has route-supply.json.
    static func url(for gpx: URL) -> URL {
        gpx.deletingLastPathComponent().appendingPathComponent(
            gpx.deletingPathExtension().lastPathComponent + "-supply.json")
    }

    /// One place per line, in riding order. Times of day carry the offset of the track's time zone.
    static func data(
        places: [SupplyPlace], track: String, kinds: [WaypointKind], reach: Double, start: Date?, timeZone: TimeZone
    ) -> Data {
        let dates = ISO8601DateFormatter()
        dates.formatOptions = [.withInternetDateTime]
        dates.timeZone = timeZone
        func quoted(_ text: String) -> String {
            let data = try? JSONSerialization.data(
                withJSONObject: text, options: [.fragmentsAllowed, .withoutEscapingSlashes])
            return data.flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
        }
        var text = "{\n\"track\": " + quoted(track)
        text += ",\n\"kinds\": [" + kinds.map { quoted($0.rawValue) }.joined(separator: ", ") + "]"
        text += String(format: ",\n\"reach\": %.0f", reach)
        if let start { text += ",\n\"start\": " + quoted(dates.string(from: start)) }
        text += ",\n\"places\": ["
        let lines = places.map { place in
            var line =
                String(format: "{\"km\": %.2f, \"offset\": %.0f, \"kind\": ", place.distance / 1000, place.offset)
                + quoted(place.kind.rawValue)
            if !place.name.isEmpty { line += ", \"name\": " + quoted(place.name) }
            line += String(
                format: ", \"lat\": %.6f, \"lon\": %.6f, \"rank\": %d", place.latitude, place.longitude, place.rank)
            if let hours = place.hours { line += ", \"hours\": " + quoted(hours) }
            if let arrival = place.arrival { line += ", \"arrival\": " + quoted(dates.string(from: arrival)) }
            if let open = place.open { line += ", \"open\": " + (open ? "true" : "false") }
            line += ", \"osm\": " + quoted(place.id < 0 ? "way/\(-place.id)" : "node/\(place.id)")
            return line + "}"
        }
        text += lines.isEmpty ? "]\n}\n" : "\n" + lines.joined(separator: ",\n") + "\n]\n}\n"
        return Data(text.utf8)
    }
}

/// The panel behind the toolbar's button: which places are suggested, and what was found.
struct SupplyPanel: View {
    @EnvironmentObject private var model: ViewerModel
    @AppStorage(SupplySettings.showKey) private var show = false
    @AppStorage(SupplySettings.kindsKey) private var kinds = SupplySettings.defaultKinds
    @AppStorage(SupplySettings.reachKey) private var reach = SupplyLoader.defaultReach
    @AppStorage(SupplySettings.openOnlyKey) private var openOnly = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Suggest supply points", isOn: $show)
                .toggleStyle(.switch)
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                ForEach(0..<(SupplyLoader.kinds.count + 1) / 2, id: \.self) { row in
                    GridRow {
                        ForEach(SupplyLoader.kinds.dropFirst(row * 2).prefix(2)) { kind in
                            Toggle(
                                isOn: Binding(
                                    get: { SupplySettings.kinds(kinds).contains(kind) },
                                    set: { on in
                                        var chosen = SupplySettings.kinds(kinds)
                                        if on { chosen.insert(kind) } else { chosen.remove(kind) }
                                        kinds = SupplyLoader.kinds.filter(chosen.contains).map(\.rawValue).joined(
                                            separator: ",")
                                    })
                            ) {
                                Label {
                                    Text(kind.title)
                                } icon: {
                                    Image(systemName: kind.systemImage).foregroundStyle(kind.color)
                                }
                            }
                        }
                    }
                }
            }
            .disabled(!show)
            Picker("Distance from the track", selection: $reach) {
                ForEach(SupplyLoader.reachChoices, id: \.self) { metres in
                    Text(metres < 1000 ? Format.metres(metres) : Format.km(metres, digits: 0)).tag(metres)
                }
            }
            .disabled(!show)
            Toggle("Only open on arrival", isOn: $openOnly)
                .disabled(!show || model.startDate == nil)
            if show { status }
        }
        .padding(14)
        .frame(width: 300, alignment: .leading)
    }

    @ViewBuilder private var status: some View {
        switch model.supplyState {
        case .idle:
            let found = model.shownSupply
            VStack(alignment: .leading, spacing: 3) {
                Text(String(format: L("%d suggestions"), found.count)).fontWeight(.medium)
                if model.startDate != nil, !found.isEmpty {
                    Text(
                        String(
                            format: L("%d open on arrival, %d closed, %d unknown"),
                            found.filter { $0.open == true }.count, found.filter { $0.open == false }.count,
                            found.filter { $0.open == nil }.count))
                }
                if let gap = model.supplyGap {
                    Text(String(format: L("Longest gap %@"), Format.km(gap.upperBound - gap.lowerBound)))
                    Text(gapPlace(gap))
                }
            }
            .monospacedDigit()
        default:
            // The same view as in the side panel, where the surface asks for the same map data.
            MapDataStatus()
        }
    }

    /// Where the gap is, and with a start time when the rider is in it.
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
