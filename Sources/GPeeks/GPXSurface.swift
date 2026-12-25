import CoreLocation
import Foundation

extension SurfaceKind {
    /// Stable GPX names, independent of translations and local cache indices.
    var gpxName: String {
        switch self {
        case .asphalt: "asphalt"
        case .cobbles: "cobbles"
        case .compacted: "compacted"
        case .gravel: "gravel"
        case .natural: "dirt"
        case .unknown: "unknown"
        }
    }
}

/// A snapshot for saving and sharing. No map data is needed to read the plan.
enum GPXSurface {
    // A nil request leaves the original XML alone. Removal must be explicit.
    case remove
    case matches([SurfaceKind], [[CLLocationCoordinate2D]], Double)

    var kinds: [SurfaceKind] {
        if case .matches(let kinds, _, _) = self { return kinds }
        return []
    }

    init?(_ track: GPXTrack, kinds: [SurfaceKind]) {
        guard track.totalDistance > 0, kinds.count == track.stretchCount, kinds.contains(where: { $0 != .unknown })
        else { return nil }
        self = .matches(kinds, track.segments, track.totalDistance)
    }

    /// Detect edits by older writers, including reversing a loop. Mix one 32-bit
    /// word at a time, in the same order as Companion and set_settings.py.
    static func trackID(_ segments: [[CLLocationCoordinate2D]]) -> String {
        var value: UInt32 = 2_166_136_261
        func mix(_ word: Int) { value = (value ^ UInt32(truncatingIfNeeded: word)) &* 16_777_619 }
        for segment in segments {
            mix(segment.count)
            for point in segment {
                mix(Int(floor(point.latitude * 1e6 + 0.5)))
                mix(Int(floor(point.longitude * 1e6 + 0.5)))
            }
        }
        return String(format: "%08x", value)
    }

    var elements: [String] {
        guard case .matches(let kinds, let segments, let distance) = self else { return [] }
        let id = Self.trackID(segments)
        var xml = #"<gpeeks:surface xmlns:gpeeks="\#(GPXWriter.namespace)" unit="m" track="\#(id)">"#
        var from = 0
        for i in 1...kinds.count where i == kinds.count || kinds[i] != kinds[i - 1] {
            let to = max(1, Int((distance * Double(i) / Double(kinds.count)).rounded()))
            xml += "\n        " + #"<gpeeks:span from="\#(from)" to="\#(to)" kind="\#(kinds[i - 1].gpxName)"/>"#
            from = to
        }
        return [xml + "\n      </gpeeks:surface>"]
    }

    /// XMLParser collects a bounded list in one pass. A malformed optional
    /// extension discards the whole list and leaves the rest of the GPX usable.
    struct Reader {
        private var id: String?
        private var prefix = ""
        private var spans: [(end: Int, kind: SurfaceKind)] = []
        private var invalid = false

        mutating func begin(_ name: String, _ attributes: [String: String]) {
            guard id == nil, attributes["unit"] == "m", let key = attributes["track"] else {
                invalid = true
                return
            }
            id = key
            prefix = String(name.prefix { $0 != ":" })
        }

        mutating func child(_ name: String, depth: Int, attributes: [String: String]) {
            guard !invalid else { return }
            func metres(_ key: String) -> Int? {
                guard let text = attributes[key], text.utf8.count <= 15,
                    text.utf8.allSatisfy({ (48...57).contains($0) })
                else { return nil }
                return Int(text)
            }
            guard depth == 5, name == prefix + ":span",
                (attributes["xmlns:" + prefix] ?? GPXWriter.namespace) == GPXWriter.namespace,
                spans.count < 20_000, let from = metres("from"), from == (spans.last?.end ?? 0),
                let to = metres("to"), to > from,
                let kind = SurfaceKind.allCases.first(where: { $0.gpxName == attributes["kind"] })
            else {
                invalid = true
                return
            }
            spans.append((to, kind))
        }

        func matches(_ track: GPXTrack) -> [SurfaceKind] {
            guard !invalid, let id, track.totalDistance > 0,
                spans.last?.end == max(1, Int(track.totalDistance.rounded())),
                id == GPXSurface.trackID(track.segments)
            else { return [] }
            let step = track.totalDistance / Double(track.stretchCount)
            var index = 0
            let kinds = (0..<track.stretchCount).map { stretch in
                let middle = (Double(stretch) + 0.5) * step
                while index + 1 < spans.count, middle >= Double(spans[index].end) { index += 1 }
                return spans[index].kind
            }
            return kinds.contains(where: { $0 != .unknown }) ? kinds : []
        }
    }
}
