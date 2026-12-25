import CoreLocation
import Foundation
import SwiftUI

/// What the road or path is made of, in the few classes that matter on a bike.
enum SurfaceKind: Int, CaseIterable, Identifiable, Codable {
    case asphalt, cobbles, compacted, gravel, natural, unknown

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .asphalt: return L("Asphalt")
        case .cobbles: return L("Cobbles & paving")
        case .compacted: return L("Compacted")
        case .gravel: return L("Gravel")
        case .natural: return L("Dirt")
        case .unknown: return L("Unknown")
        }
    }

    var color: Color {
        switch self {
        // Asphalt is the rule and a neutral grey; the others are sand and browns, pink and a
        // lighter grey.
        case .asphalt: return Color(white: 0.5)
        case .cobbles: return Color(red: 0.96, green: 0.50, blue: 0.76)
        case .compacted: return Color(red: 0.87, green: 0.78, blue: 0.60)
        case .gravel: return Color(red: 0.64, green: 0.42, blue: 0.22)
        case .natural: return Color(red: 0.33, green: 0.22, blue: 0.14)
        case .unknown: return Color(white: 0.72)
        }
    }

    /// Reads a way's OpenStreetMap tags: its surface if given, else what its track grade or
    /// its kind of road suggests.
    init(tags: [String: String]) {
        if let surface = tags["surface"]?.lowercased() {
            switch surface {
            case "asphalt", "concrete", "paved", "chipseal", "metal", "wood":
                self = .asphalt
            case "sett", "cobblestone", "unhewn_cobblestone", "paving_stones", "bricks", "brick",
                "concrete:plates", "concrete:lanes", "grass_paver":
                self = .cobbles
            case "compacted", "fine_gravel":
                self = .compacted
            case "gravel", "pebblestone", "unpaved", "rock", "shells":
                self = .gravel
            case "ground", "dirt", "earth", "grass", "sand", "mud", "woodchips", "snow", "ice":
                self = .natural
            default:
                self = .unknown
            }
            return
        }
        switch tags["tracktype"] {
        case "grade1":
            self = .asphalt
            return
        case "grade2":
            self = .compacted
            return
        case "grade3":
            self = .gravel
            return
        case "grade4", "grade5":
            self = .natural
            return
        default: break
        }
        switch tags["highway"] ?? "" {
        case "motorway", "motorway_link", "trunk", "trunk_link", "primary", "primary_link", "secondary",
            "secondary_link", "tertiary", "tertiary_link", "unclassified", "residential", "living_street",
            "service", "cycleway", "road":
            self = .asphalt
        case "track":
            self = .gravel
        case "path", "bridleway":
            self = .natural
        default:
            self = .unknown
        }
    }
}

/// A part of the track with one kind of surface. Distances in metres from the start.
struct SurfaceSpan: Identifiable {
    let id: Int
    let range: ClosedRange<Double>
    let kind: SurfaceKind
}

struct SurfaceError: LocalizedError {
    let errorDescription: String?
}

/// Finds the surface along a track from OpenStreetMap, on this Mac: the app downloads the
/// OpenStreetMap extract of the region from Geofabrik once and reads the ways near the track
/// from that file. Each stretch of the track then takes the surface of the way that lies
/// nearest and runs the same direction. The track itself is never sent anywhere.
enum SurfaceLoader {
    /// A place on the track and the direction of travel there (unit vector, east and north).
    struct Sample {
        let latitude: Double
        let longitude: Double
        let east: Double
        let north: Double
    }

    /// A piece of a way.
    struct Segment {
        let ax: Double, ay: Double, bx: Double, by: Double
        let kind: SurfaceKind
        /// Metres added to the distance when choosing: pavements run beside the road.
        let penalty: Double
    }

    static let samplesPerStretch = 3
    fileprivate static let metresPerDegree = 111_195.0

    /// Three places per stretch of the track, in route order.
    static func samples(for track: GPXTrack) -> [Sample] {
        let count = track.stretchCount * samplesPerStretch
        guard count > 0, track.totalDistance > 0 else { return [] }
        let step = track.totalDistance / Double(count)
        return (0..<count).map { index in
            let distance = (Double(index) + 0.5) * step
            let here = track.coordinate(at: distance)
            let before = track.coordinate(at: max(0, distance - 15))
            let after = track.coordinate(at: min(track.totalDistance, distance + 15))
            let east = (after.longitude - before.longitude) * cos(here.latitude * .pi / 180)
            let north = after.latitude - before.latitude
            let length = max(hypot(east, north), 1e-12)
            return Sample(
                latitude: here.latitude, longitude: here.longitude, east: east / length, north: north / length)
        }
    }

    /// The surface of every stretch, from the extracts' files. Reports progress from 0 to 1.
    static func load(
        samples: [Sample], stretchCount: Int, files: [URL],
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [SurfaceKind] {
        // Keeps macOS from slowing the app down while it is in the background.
        let activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated, reason: "Reading the surface along the track")
        defer { ProcessInfo.processInfo.endActivity(activity) }

        var segments: [Segment] = []
        for (number, file) in files.enumerated() {
            try Task.checkCancellation()
            segments += try OSMFile.segments(in: file, near: samples) { value in
                progress((Double(number) + value) / Double(files.count))
            }
        }
        let grid = Grid(segments: segments)
        return kinds(found: samples.map { grid.match($0) ?? .unknown }, stretchCount: stretchCount)
    }

    /// The surface of every stretch from what was found at each of its samples, in route order.
    static func kinds(found: [SurfaceKind], stretchCount: Int) -> [SurfaceKind] {
        // Each stretch takes what most of its samples say.
        var kinds = (0..<stretchCount).map { stretch -> SurfaceKind in
            var votes: [SurfaceKind: Int] = [:]
            for offset in 0..<samplesPerStretch {
                let index = stretch * samplesPerStretch + offset
                if index < found.count { votes[found[index], default: 0] += 1 }
            }
            let known = votes.filter { $0.key != .unknown }
            return (known.isEmpty ? votes : known).max { ($0.value, -$0.key.rawValue) < ($1.value, -$1.key.rawValue) }?
                .key ?? .unknown
        }
        // A single stretch that differs from the same surface before and after it is most
        // likely a crossing or a path alongside.
        if kinds.count > 2 {
            for index in 1..<(kinds.count - 1)
            where kinds[index - 1] == kinds[index + 1] && kinds[index] != kinds[index - 1] {
                kinds[index] = kinds[index - 1]
            }
        }
        return kinds
    }

    static let ignoredHighways: Set<String> = [
        "proposed", "construction", "platform", "steps", "corridor",
        "elevator", "bus_stop", "rest_area", "services", "raceway",
    ]

    /// Segments sorted into a grid, for finding the ones near a place.
    struct Grid {
        struct Cell: Hashable { let x: Int32, y: Int32 }

        static let size = 0.002
        let segments: [Segment]
        var cells: [Cell: [Int32]] = [:]

        init(segments: [Segment]) {
            self.segments = segments
            for (number, s) in segments.enumerated() {
                let x0 = Int32((min(s.ax, s.bx) / Self.size).rounded(.down))
                let x1 = Int32((max(s.ax, s.bx) / Self.size).rounded(.down))
                let y0 = Int32((min(s.ay, s.by) / Self.size).rounded(.down))
                let y1 = Int32((max(s.ay, s.by) / Self.size).rounded(.down))
                for x in x0...x1 { for y in y0...y1 { cells[Cell(x: x, y: y), default: []].append(Int32(number)) } }
            }
        }

        /// The surface of the way within 30 m that is nearest and runs most like the track.
        func match(_ sample: Sample) -> SurfaceKind? {
            let scale = cos(sample.latitude * .pi / 180) * SurfaceLoader.metresPerDegree
            let cx = Int32((sample.longitude / Self.size).rounded(.down))
            let cy = Int32((sample.latitude / Self.size).rounded(.down))
            var best = Double.infinity
            var kind: SurfaceKind?
            for x in (cx - 1)...(cx + 1) {
                for y in (cy - 1)...(cy + 1) {
                    for number in cells[Cell(x: x, y: y)] ?? [] {
                        let s = segments[Int(number)]
                        let ax = (s.ax - sample.longitude) * scale
                        let ay = (s.ay - sample.latitude) * SurfaceLoader.metresPerDegree
                        let bx = (s.bx - sample.longitude) * scale
                        let by = (s.by - sample.latitude) * SurfaceLoader.metresPerDegree
                        let dx = bx - ax
                        let dy = by - ay
                        let length2 = dx * dx + dy * dy
                        let t = length2 > 0 ? max(0, min(1, -(ax * dx + ay * dy) / length2)) : 0
                        let distance = hypot(ax + t * dx, ay + t * dy)
                        guard distance <= 30 else { continue }
                        // 0 for a way along the track, 1 for one crossing it.
                        let across = length2 > 0 ? abs(dx * sample.north - dy * sample.east) / length2.squareRoot() : 1
                        let cost = distance + 25 * across + s.penalty
                        if cost < best {
                            best = cost
                            kind = s.kind
                        }
                    }
                }
            }
            return kind
        }
    }

    /// The surface from what is on this Mac alone: what was found for the track before, or
    /// else the map data downloaded before. Nil where that is not enough: nothing is downloaded
    /// and nothing asked for over the network.
    static func onDisk(for track: GPXTrack) async throws -> [SurfaceKind]? {
        if let kinds = cached(for: track) { return kinds }
        let samples = samples(for: track)
        guard !samples.isEmpty else { return nil }
        // One place per kilometre or so is enough to tell the regions.
        let places = stride(from: 0, to: samples.count, by: 30).map {
            (latitude: samples[$0].latitude, longitude: samples[$0].longitude)
        }
        guard let extracts = try OSMExtracts.coveringOnDisk(places), !extracts.isEmpty,
            extracts.allSatisfy(\.isDownloaded)
        else { return nil }
        try Task.checkCancellation()
        let kinds = try await load(samples: samples, stretchCount: track.stretchCount, files: extracts.map(\.file)) {
            _ in
        }
        store(kinds, for: track)
        return kinds
    }

    // MARK: Results kept on disk

    /// folder: "surface", or that of another thing found along a track and kept the same way.
    static func cacheURL(for track: GPXTrack, folder: String = "surface") -> URL? {
        guard let first = track.points.first, let last = track.points.last,
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        else { return nil }
        var name = String(
            format: "%d-%.0f-%.5f-%.5f-%.5f-%.5f", track.points.count, track.totalDistance,
            first.coordinate.latitude, first.coordinate.longitude, last.coordinate.latitude, last.coordinate.longitude)
        // A reversed loop has the same endpoints and length. Its cached matches
        // must never be embedded in the forward plan.
        if folder == "surface" { name += "-" + GPXSurface.trackID(track.segments) }
        return caches.appendingPathComponent("GPeeks/" + folder, isDirectory: true).appendingPathComponent(
            name + ".json")
    }

    static func cached(for track: GPXTrack) -> [SurfaceKind]? {
        guard let url = cacheURL(for: track), let data = try? Data(contentsOf: url),
            let kinds = try? JSONDecoder().decode([SurfaceKind].self, from: data),
            kinds.count == track.stretchCount
        else { return nil }
        return kinds
    }

    static func store(_ kinds: [SurfaceKind], for track: GPXTrack) {
        guard let url = cacheURL(for: track), let data = try? JSONEncoder().encode(kinds) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
