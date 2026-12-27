import CoreLocation
import Foundation

/// One point of the track as it is in the file, with how far along the track it lies.
struct TrackPoint {
    let coordinate: CLLocationCoordinate2D
    /// Metres above sea level; nil when the file has no <ele> for this point.
    let elevation: Double?
    /// Metres travelled from the start of the track up to this point.
    let distance: Double
}

/// A stretch of the track with its average gradient.
struct GradeSegment: Identifiable {
    let id: Int
    let startKm: Double
    let endKm: Double
    let startElevation: Double
    let endElevation: Double

    /// Rise over run in per cent; negative on descents.
    var grade: Double {
        let run = (endKm - startKm) * 1000
        return run > 0 ? (endElevation - startElevation) / run * 100 : 0
    }
}

/// Consecutive track points whose stretches fall into the same gradient band.
struct TrackRun {
    /// Index into GradePalette.all.
    let band: Int
    let coordinates: [CLLocationCoordinate2D]
}

/// A <wpt> of the file: a checkpoint, shop, shelter and the like.
struct Waypoint: Identifiable {
    var id: Int
    var name: String
    var kind: WaypointKind
    /// The file's <sym> or <type>, if any.
    var symbol: String?
    var coordinate: CLLocationCoordinate2D
    /// Metres along the track, or nil beyond the import limit. A position chosen along
    /// the route must survive a save even if another visit has identical coordinates.
    var distance: Double?
    var hasSelectedDistance = false

    /// When the athlete has to be through here at the latest.
    var cutoff: Date?
    /// Seconds the athlete plans to stay here: a meal, a sleep.
    var stop: Double?
    var elevation: Double?
    /// The file's <desc>.
    var note: String?
    /// Which of the file's <wpt> elements this is, counted from 0: on saving, that element is
    /// kept and brought up to date. Nil for a waypoint that was added here, which is written anew.
    var source: Int?
    /// Original waypoint XML, retained across hiding and replacing the route.
    var originalXML: String?
    /// Not drawn on the map nor in the elevation profile; it stays in the list, greyed, and still counts
    /// for the time estimate. In the file it is no <wpt>, which a device would show, but an
    /// element of GPeeks' own in <metadata> (GPXWriter.hiddenElement).
    var hidden = false
    /// Whether a stage ends here (see Stage), where that was set by hand; nil goes by the kind.
    var stageEnd: Bool?
    /// The texts of <sym> and <type> as the file on disk has them now, which is what a device
    /// gets: not what the next save would write. Empty for a waypoint that is no <wpt> there.
    var fileTypes: [String] = []
    /// The text of the file's cut-off where it could not be read, to be said; nil when there is
    /// none or it was read. Saving leaves it out.
    var unreadableCutoff: String?

    var selectedDistance: Double? { hasSelectedDistance ? distance : nil }

    mutating func locate(on points: [TrackPoint], selected: Double?) {
        let saved = GPXLoader.selectedDistance(selected, at: coordinate, along: points)
        hasSelectedDistance = saved != nil
        distance = saved ?? GPXLoader.distance(of: coordinate, along: points)
    }

    /// The kinds of waypoint a stage ends at unless the waypoint says otherwise: where the
    /// athlete has to be by some time, eats or stays for long, or waits for a ferry, a train or
    /// a bus. Water, shops and warnings are on the way.
    static let stageKinds: Set<WaypointKind> = [.checkpoint, .food, .lodging, .camping, .ferry, .transport]

    var endsStage: Bool { stageEnd ?? Self.stageKinds.contains(kind) }

    /// The spot in Google Maps. Not a search for the name, as for a suggested place: the name
    /// is the athlete's own and need not be what the place is called.
    var mapsURL: URL? { GoogleMaps.url(latitude: coordinate.latitude, longitude: coordinate.longitude) }
}

/// Links into Google Maps.
enum GoogleMaps {
    /// A place: a search for its name around it, or the spot itself where no name is given.
    static func url(latitude: Double, longitude: Double, name: String = "") -> URL? {
        let spot = String(format: "%.6f,%.6f", latitude, longitude)
        if !name.isEmpty, let name = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) {
            return URL(string: Services.googleMapsSearch + "\(name)/@\(spot),17z")
        }
        return URL(string: Services.googleMapsSearch + "?api=1&query=\(spot)")
    }
}

/// A climb or descent found by GPXLoader.detectClimbs. Distances in metres from the start of
/// the track. On a descent the gain and the gradients are negative.
struct Climb: Identifiable {
    /// Counts from 1 in route order.
    let id: Int
    let startDistance: Double
    let endDistance: Double
    let startElevation: Double
    let endElevation: Double
    /// Steepest 200 m of the climb, in per cent.
    let maxGrade: Double
    /// On a track that passes the same road more than once: the id of the first time this
    /// climb was taken, if this is not it.
    var sameAs: Int?
    /// On the first of several times up the same climb: all their numbers, as "1·3".
    var groupLabel: String?
    /// Of a route on foot: its colour is from the scale for that, and it has no category.
    var onFoot = false

    var length: Double { endDistance - startDistance }
    var gain: Double { endElevation - startElevation }
    var averageGrade: Double { length > 0 ? gain / length * 100 : 0 }
    var range: ClosedRange<Double> { startDistance...endDistance }
    var isDescent: Bool { gain < 0 }
    /// The category as in road racing, worked out the common way from length in metres times
    /// average gradient in per cent: 4 from 8000 up, then 3, 2, 1 at each doubling, and 0 for
    /// hors catégorie from 80 000. Nil for descents, for climbs under 3 % and for small ones,
    /// and on foot, where nobody counts climbs this way.
    var category: Int? {
        guard !onFoot, !isDescent, averageGrade >= 3 else { return nil }
        switch length * averageGrade {
        case 80_000...: return 0
        case 64_000...: return 1
        case 32_000...: return 2
        case 16_000...: return 3
        case 8_000...: return 4
        default: return nil
        }
    }
    /// Distinguishes climb 3 from descent 3.
    var key: String { (isDescent ? "d" : "c") + String(id) }
    /// The number as shown in badges and labels; a descent's has an arrow down.
    var label: String { Self.label(id, descent: isDescent) }
    static func label(_ id: Int, descent: Bool) -> String { (descent ? "↓" : "") + String(id) }
}

struct SectionStats {
    let distance: Double
    let ascent: Double
    let descent: Double
    let minElevation: Double?
    let maxElevation: Double?
}

struct GPXTrack {
    let name: String
    /// One entry per <trkseg> or <rte>; the map draws the gaps between them dashed (gaps).
    let segments: [[CLLocationCoordinate2D]]
    let points: [TrackPoint]
    let totalDistance: Double
    let ascent: Double
    let descent: Double
    let minElevation: Double?
    let maxElevation: Double?
    /// The whole track in stretches of about 100 m: the basis for the colours on the map,
    /// the climbs and the time estimate. Empty when the file has no elevation data.
    let stretches: [GradeSegment]
    /// The track cut up by gradient band, for colouring it on the map. Empty without elevation data.
    let runs: [TrackRun]
    /// In route order; waypoints off the track come last.
    let waypoints: [Waypoint]
    /// The settings the file carries for itself, if it has any (see FileSettings).
    let settings: FileSettings?
    /// The notes on the route as a whole, as the file carries them in an element of GPeeks' own
    /// (GPXWriter.notesElement); empty where it has none.
    var notes = ""
    var savedSurface: [SurfaceKind] = []
    var requirements = GPXRequirements(reader: 1, writer: 1)
    var readOnly: Bool { requirements.readOnly }

    var hasElevation: Bool { minElevation != nil }
    /// How many stretches of about 100 m the track has, whether or not it has heights: what
    /// needs no heights, as the surface, is worked out for these too.
    var stretchCount: Int { max(1, min(20_000, Int(totalDistance / 100))) }
    var fullRange: ClosedRange<Double> { 0...totalDistance }

    /// Index of the track point nearest to a distance along the track.
    func pointIndex(at distance: Double) -> Int {
        var lo = Self.lowerBound(distance, in: points)
        if lo > 0, abs(points[lo - 1].distance - distance) < abs(points[lo].distance - distance) { lo -= 1 }
        return lo
    }

    static func lowerBound(_ distance: Double, in points: [TrackPoint]) -> Int {
        var lo = 0
        var hi = points.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if points[mid].distance < distance { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    /// The position at a distance along the track, interpolated between track points.
    func coordinate(at distance: Double) -> CLLocationCoordinate2D {
        Self.coordinate(at: distance, in: points)
    }

    static func coordinate(at distance: Double, in points: [TrackPoint]) -> CLLocationCoordinate2D {
        guard let first = points.first else { return CLLocationCoordinate2D() }
        let lo = lowerBound(distance, in: points)
        guard lo > 0 else { return first.coordinate }
        let a = points[lo - 1]
        let b = points[lo]
        guard b.distance > a.distance else { return b.coordinate }
        let t = min(1, max(0, (distance - a.distance) / (b.distance - a.distance)))
        return CLLocationCoordinate2D(
            latitude: a.coordinate.latitude + (b.coordinate.latitude - a.coordinate.latitude) * t,
            longitude: a.coordinate.longitude + (b.coordinate.longitude - a.coordinate.longitude) * t)
    }

    /// The gaps between segments, each a curve from the last point of one segment to the first
    /// of the next: what the map draws dashed. Nothing else counts them, not even the distance.
    var gaps: [[CLLocationCoordinate2D]] {
        zip(segments, segments.dropFirst()).compactMap { before, after in
            guard let end = before.last, let start = after.first else { return nil }
            return Self.curve(from: end, leaving: Array(before.reversed()), to: start, arriving: after)
        }
    }

    /// A cubic Bézier curve from one end of a gap to the other, in 32 steps. It leaves in the
    /// direction the segment before ends in and arrives in the one the segment after starts in,
    /// each taken over its last or first 200 m, so that one noisy point does not turn it.
    /// The arms are a third of the gap long; a segment of one point gives no direction.
    private static func curve(
        from a: CLLocationCoordinate2D, leaving before: [CLLocationCoordinate2D], to b: CLLocationCoordinate2D,
        arriving after: [CLLocationCoordinate2D]
    ) -> [CLLocationCoordinate2D] {
        // Flat metres around the start of the gap: good enough for a line that is only drawn.
        let scale = cos(a.latitude * .pi / 180)
        func flat(_ c: CLLocationCoordinate2D) -> (x: Double, y: Double) {
            ((c.longitude - a.longitude) * 111_195 * scale, (c.latitude - a.latitude) * 111_195)
        }
        /// The direction from the point about 200 m along the points to the first of them.
        func heading(_ points: [CLLocationCoordinate2D]) -> (x: Double, y: Double)? {
            guard points.count > 1 else { return nil }
            let tip = flat(points[0])
            var far = flat(points[1])
            for point in points.dropFirst() {
                far = flat(point)
                if hypot(far.x - tip.x, far.y - tip.y) >= 200 { break }
            }
            let length = hypot(tip.x - far.x, tip.y - far.y)
            return length > 0 ? ((tip.x - far.x) / length, (tip.y - far.y) / length) : nil
        }
        let p0 = flat(a)
        let p3 = flat(b)
        let arm = hypot(p3.x - p0.x, p3.y - p0.y) / 3
        guard arm > 0 else { return [a, b] }
        let out = heading(before) ?? (0, 0)
        let into = heading(after) ?? (0, 0)
        // The segment after is walked from its start, so its heading points back into the gap.
        let p1 = (x: p0.x + out.x * arm, y: p0.y + out.y * arm)
        let p2 = (x: p3.x + into.x * arm, y: p3.y + into.y * arm)
        let steps = 32
        return (0...steps).map { step in
            if step == 0 { return a }
            if step == steps { return b }
            let t = Double(step) / Double(steps)
            let u = 1 - t
            let x = u * u * u * p0.x + 3 * u * u * t * p1.x + 3 * u * t * t * p2.x + t * t * t * p3.x
            let y = u * u * u * p0.y + 3 * u * u * t * p1.y + 3 * u * t * t * p2.y + t * t * t * p3.y
            return CLLocationCoordinate2D(
                latitude: a.latitude + y / 111_195, longitude: a.longitude + x / (111_195 * scale))
        }
    }

    /// A part of the track as lines that reach exactly to the part's ends, so that neighbouring
    /// parts join: one line for each segment the part runs through, so that nothing is drawn
    /// across the gap between two segments. A segment the part only touches gives no line.
    func lines(in range: ClosedRange<Double>) -> [[CLLocationCoordinate2D]] {
        var lines: [[CLLocationCoordinate2D]] = []
        var first = 0
        for segment in segments {
            let last = first + segment.count - 1
            defer { first = last + 1 }
            guard segment.count > 1, last < points.count else { continue }
            let from = max(range.lowerBound, points[first].distance)
            let to = min(range.upperBound, points[last].distance)
            guard to > from else { continue }
            // The first point of the segment for which a test holds, found by halving.
            let firstWhere = { (holds: (Double) -> Bool) -> Int in
                var lo = first
                var hi = last
                while lo < hi {
                    let mid = (lo + hi) / 2
                    if holds(self.points[mid].distance) { hi = mid } else { lo = mid + 1 }
                }
                return lo
            }
            // The points strictly between the two ends lie from start up to end.
            let start = firstWhere { $0 > from }
            let end = firstWhere { $0 >= to }
            let at = { (index: Int, distance: Double) -> CLLocationCoordinate2D in
                let a = self.points[index - 1]
                let b = self.points[index]
                guard b.distance > a.distance else { return b.coordinate }
                let t = min(1, max(0, (distance - a.distance) / (b.distance - a.distance)))
                return CLLocationCoordinate2D(
                    latitude: a.coordinate.latitude + (b.coordinate.latitude - a.coordinate.latitude) * t,
                    longitude: a.coordinate.longitude + (b.coordinate.longitude - a.coordinate.longitude) * t)
            }
            lines.append(
                [at(start, from)] + points[start..<end].map(\.coordinate) + [at(end, to)])
        }
        return lines
    }

    func coordinates(in range: ClosedRange<Double>) -> [CLLocationCoordinate2D] {
        let a = pointIndex(at: range.lowerBound)
        let b = pointIndex(at: range.upperBound)
        return points[a...max(a, b)].map(\.coordinate)
    }

    /// Gradient in per cent at a distance along the track; nil without elevation data.
    func grade(at distance: Double) -> Double? {
        guard !stretches.isEmpty, totalDistance > 0 else { return nil }
        let step = totalDistance / Double(stretches.count)
        return stretches[min(stretches.count - 1, max(0, Int(distance / step)))].grade
    }

    /// A part of the track cut into equally long stretches for the elevation profile: at least
    /// 50 m each, so GPS noise does not show up as ramps, and no more than the profile can show.
    func grades(in range: ClosedRange<Double>, maxCount: Int = 400) -> [GradeSegment] {
        let length = range.upperBound - range.lowerBound
        let count = max(1, min(maxCount, Int(length / 50)))
        return GPXLoader.gradeSegments(points, from: range.lowerBound, to: range.upperBound, count: count)
    }

    func stats(in range: ClosedRange<Double>) -> SectionStats {
        let a = pointIndex(at: range.lowerBound)
        let b = pointIndex(at: range.upperBound)
        let elevations = points[a...max(a, b)].compactMap(\.elevation)
        let (up, down) = GPXLoader.climb(elevations)
        return SectionStats(
            distance: range.upperBound - range.lowerBound, ascent: up, descent: down,
            minElevation: elevations.min(), maxElevation: elevations.max())
    }
}

enum GPXError: LocalizedError, Equatable {
    case unreadable(String)
    /// A file of no bytes.
    case empty
    /// Not XML, or XML that breaks off or contradicts itself, at that line of the file.
    case brokenXML(line: Int)
    case noPoints
    case newerReader(GPXRequirements)
    case newerWriter(GPXRequirements)
    case invalidCompatibility

    var updateRequirements: GPXRequirements? {
        switch self {
        case .newerReader(let required), .newerWriter(let required): return required
        default: return nil
        }
    }

    var errorDescription: String? {
        switch self {
        case .unreadable(let reason): return String(format: L("The file could not be read: %@"), reason)
        case .empty: return L("The file is empty.")
        case .brokenXML(let line):
            return String(format: L("This is not a GPX file: its XML is broken in line %d."), line)
        case .newerReader: return L("This file requires a newer version of GPeeks. Update GPeeks to open it.")
        case .newerWriter: return L("This file requires a newer version of GPeeks to save changes.")
        case .invalidCompatibility: return L("The file contains invalid GPeeks compatibility information.")
        case .noPoints: return L("The file has no track or route points.")
        }
    }
}

/// The names of waypoints and the title of the route stand in a file twice: where every program
/// reads them, and whole in GPeeks' own elements. A device or a service may cut the first.
enum OriginalName {
    /// The name to use for the one the file shows. label is what GPeeks wrote behind it for a
    /// device. A shown name that is missing, or only the beginning of what was written, was cut,
    /// and the stored one counts. Any other was given in another program and counts itself.
    static func restored(_ shown: String, stored: String?, label: String? = nil) -> String {
        let label = label ?? ""
        let shown = shown.trimmingCharacters(in: .whitespacesAndNewlines)
        if let stored, case let name = stored.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
            isBeginning(shown, of: stored + label)
        {
            return name
        }
        return !label.isEmpty && shown.hasSuffix(label) ? String(shown.dropLast(label.count)) : shown
    }

    /// Compares Unicode scalars, as Companion does: a cut can go through the middle of a
    /// character, such as an emoji joined from several.
    static func isBeginning(_ text: String, of whole: String) -> Bool {
        whole.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars
            .starts(with: text.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars)
    }
}

enum GPXLoader {
    /// The segments that make the track, without those that have no points. A <rte> beside a
    /// <trk> is the plan the track was made from, its points those a device is to route through
    /// (TomTom MyDrive writes both): it is left out. A file of routes alone is its routes.
    static func trackSegments<Point>(_ segments: [[Point]], isRoute: [Bool]) -> [[Point]] {
        let all = zip(segments, isRoute).filter { !$0.0.isEmpty }
        let tracks = all.filter { !$0.1 }
        return (tracks.isEmpty ? all : tracks).map(\.0)
    }

    static func load(url: URL) throws -> GPXTrack {
        let data: Data
        do { data = try Data(contentsOf: url) } catch { throw GPXError.unreadable(error.localizedDescription) }
        guard !data.isEmpty else { throw GPXError.empty }
        let parser = XMLParser(data: data)
        let delegate = ParserDelegate()
        parser.delegate = delegate
        // What the parser itself says of an error is a number and no help: the line is.
        guard parser.parse() else { throw GPXError.brokenXML(line: delegate.errorLine ?? parser.lineNumber) }
        let xml = try GPXWriter.documentText(data)
        let requirements = try GPXCompatibility.requirements(xml)
        let originals = GPXWriter.waypointTexts(in: xml)
        for index in delegate.waypoints.indices {
            if let source = delegate.waypoints[index].index, originals.indices.contains(source) {
                delegate.waypoints[index].originalXML = originals[source]
            }
        }
        let raw = trackSegments(delegate.segments, isRoute: delegate.isRoute)
        guard !raw.isEmpty else { throw GPXError.noPoints }

        var points: [TrackPoint] = []
        var distance = 0.0
        for segment in raw {
            var previous: CLLocationCoordinate2D?
            for p in segment {
                if let previous { distance += haversine(previous, p.coordinate) }
                points.append(TrackPoint(coordinate: p.coordinate, elevation: p.elevation, distance: distance))
                previous = p.coordinate
            }
        }

        let stretchCount = max(1, min(20_000, Int(distance / 100)))
        let stretches = gradeSegments(points, from: 0, to: distance, count: stretchCount)
        let elevations = points.compactMap(\.elevation)
        let (ascent, descent) = climb(elevations)
        let name = OriginalName.restored(delegate.name ?? "", stored: delegate.title)
        var track = GPXTrack(
            name: name.isEmpty ? url.deletingPathExtension().lastPathComponent : name,
            segments: raw.map { $0.map(\.coordinate) },
            points: points,
            totalDistance: distance,
            ascent: ascent,
            descent: descent,
            minElevation: elevations.min(),
            maxElevation: elevations.max(),
            stretches: stretches,
            runs: runs(points, segmentLengths: raw.map(\.count), grades: stretches, totalDistance: distance),
            waypoints: waypoints(delegate.waypoints, along: points),
            settings: delegate.settings.map(FileSettings.init(attributes:)),
            notes: delegate.notes ?? "", requirements: requirements
        )
        track.savedSurface = delegate.surface.matches(track)
        return track
    }

    /// The place that the texts of lat and lon give, if it is one on Earth. The writer asks
    /// too, to know which of the file's points are the track's.
    static func place(lat: String?, lon: String?) -> CLLocationCoordinate2D? {
        guard let lat = lat.flatMap(Double.init), let lon = lon.flatMap(Double.init), abs(lat) <= 90, abs(lon) <= 180
        else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    /// The same track the other way round: the last point first, the segments in reverse order
    /// and each of them backwards. Distances are summed up anew in the new order, as reading a
    /// file written that way does, so that the two agree to the last digit.
    static func reversed(_ track: GPXTrack) -> GPXTrack {
        let lengths = track.segments.map(\.count)
        var points: [TrackPoint] = []
        points.reserveCapacity(track.points.count)
        var distance = 0.0
        // The points of the track lie segment after segment: the segments are cut off its end.
        var end = track.points.count
        for length in lengths.reversed() {
            var previous: CLLocationCoordinate2D?
            for old in track.points[(end - length)..<end].reversed() {
                if let previous { distance += haversine(previous, old.coordinate) }
                points.append(TrackPoint(coordinate: old.coordinate, elevation: old.elevation, distance: distance))
                previous = old.coordinate
            }
            end -= length
        }
        let stretchCount = max(1, min(20_000, Int(distance / 100)))
        let stretches = gradeSegments(points, from: 0, to: distance, count: stretchCount)
        let elevations = points.compactMap(\.elevation)
        let (ascent, descent) = climb(elevations)
        let segments = track.segments.reversed().map { Array($0.reversed()) }
        return GPXTrack(
            name: track.name, segments: segments, points: points, totalDistance: distance,
            ascent: ascent, descent: descent, minElevation: elevations.min(), maxElevation: elevations.max(),
            stretches: stretches,
            runs: runs(points, segmentLengths: segments.map(\.count), grades: stretches, totalDistance: distance),
            waypoints: track.waypoints, settings: track.settings, notes: track.notes,
            savedSurface: Array(track.savedSurface.reversed()), requirements: track.requirements)
    }

    /// The same track with a height for every point, once the heights were found elsewhere
    /// (ElevationLoader): for a file that has none, or in place of those it has.
    static func track(_ track: GPXTrack, withElevations heights: [Double]) -> GPXTrack {
        guard heights.count == track.points.count else { return track }
        let points = zip(track.points, heights).map {
            TrackPoint(coordinate: $0.coordinate, elevation: $1, distance: $0.distance)
        }
        let stretches = gradeSegments(points, from: 0, to: track.totalDistance, count: track.stretchCount)
        let (ascent, descent) = climb(heights)
        return GPXTrack(
            name: track.name, segments: track.segments, points: points, totalDistance: track.totalDistance,
            ascent: ascent, descent: descent, minElevation: heights.min(), maxElevation: heights.max(),
            stretches: stretches,
            runs: runs(
                points, segmentLengths: track.segments.map(\.count), grades: stretches,
                totalDistance: track.totalDistance),
            waypoints: track.waypoints, settings: track.settings, notes: track.notes, savedSurface: track.savedSurface,
            requirements: track.requirements)
    }

    /// The track point nearest to a place, and how far away it is in metres.
    static func nearest(to place: CLLocationCoordinate2D, in points: [TrackPoint]) -> (index: Int, metres: Double)? {
        var best = Double.infinity
        var found: Int?
        // Equirectangular distance is close enough for picking the nearest point.
        let scale = cos(place.latitude * .pi / 180)
        for (index, p) in points.enumerated() {
            let dLat = p.coordinate.latitude - place.latitude
            let dLon = (p.coordinate.longitude - place.longitude) * scale
            let d = dLat * dLat + dLon * dLon
            if d < best {
                best = d
                found = index
            }
        }
        return found.map { ($0, best.squareRoot() * 111_195) }
    }

    /// Metres along the track to the track point nearest to a place, if that is within offTrack.
    /// Metres from the track beyond which a waypoint counts as off the track; set in the settings.
    static let offTrackKey = "offTrackLimit"
    static let defaultOffTrack = 1000.0
    static let offTrackChoices = [100.0, 250, 500, 1000]
    static var offTrack: Double {
        let stored = UserDefaults.standard.double(forKey: offTrackKey)
        return stored > 0 ? stored : defaultOffTrack
    }

    static func distance(of place: CLLocationCoordinate2D, along points: [TrackPoint]) -> Double? {
        guard let hit = nearest(to: place, in: points), hit.metres <= offTrack else { return nil }
        return points[hit.index].distance
    }

    /// Distances round to centimetres, coordinates to six decimals. Check the place
    /// before trusting a saved visit on a track another editor may have changed.
    static func selectedDistance(_ metres: Double?, at place: CLLocationCoordinate2D, along points: [TrackPoint])
        -> Double?
    {
        guard let metres, let last = points.last, metres >= 0, metres <= last.distance + 0.005 else { return nil }
        // At a segment boundary either endpoint can have the same route distance.
        var index = GPXTrack.lowerBound(metres - 0.005, in: points)
        while index < points.count, points[index].distance <= metres + 0.005 {
            let point = points[index]
            if abs(point.distance - metres) <= 0.005, haversine(place, point.coordinate) <= 0.1 {
                return point.distance
            }
            index += 1
        }
        guard metres <= last.distance, haversine(place, GPXTrack.coordinate(at: metres, in: points)) <= 0.1 else {
            return nil
        }
        return metres
    }

    /// Every recorded visit at the precision of a saved waypoint, in route order.
    static func visits(to place: CLLocationCoordinate2D, along points: [TrackPoint]) -> [TrackPoint] {
        var visits: [TrackPoint] = []
        for point in points where abs(point.coordinate.latitude - place.latitude) <= 0.000001 {
            if visits.last?.distance != point.distance, haversine(place, point.coordinate) <= 0.1 {
                visits.append(point)
            }
        }
        return visits
    }

    /// Finds each waypoint's place along the track.
    fileprivate static func waypoints(_ raw: [ParserDelegate.RawWaypoint], along points: [TrackPoint]) -> [Waypoint] {
        let located = raw.map { item in
            let field = item.own?["distance"]?.trimmingCharacters(in: .whitespacesAndNewlines)
            // Double also accepts hexadecimal floats, outside the GPX decimal syntax.
            let metres = field.flatMap { value in
                value.allSatisfy { "0123456789.+-eE".contains($0) } ? Double(value) : nil
            }
            let saved = selectedDistance(metres, at: item.coordinate, along: points)
            return (item, saved ?? distance(of: item.coordinate, along: points), saved != nil)
        }
        return
            located
            .sorted { ($0.1 ?? .infinity) < ($1.1 ?? .infinity) }
            .enumerated()
            .map { index, entry in
                let name = OriginalName.restored(
                    entry.0.name, stored: entry.0.own?["name"], label: entry.0.own?["label"])
                let note = entry.0.note?.trimmingCharacters(in: .whitespacesAndNewlines)
                let cutoff =
                    entry.0.own?["cutoff"].flatMap(GPXWriter.date(from:))
                    ?? entry.0.comment.flatMap(GPXWriter.cutoff(fromComment:))
                return Waypoint(
                    id: index + 1, name: name.isEmpty ? String(format: L("Waypoint %d"), index + 1) : name,
                    kind: entry.0.own?["kind"].flatMap(WaypointKind.init(rawValue:))
                        ?? WaypointMapping.kind(hints: entry.0.hints, name: name),
                    symbol: entry.0.own?["sym"] ?? entry.0.symbol,
                    coordinate: entry.0.coordinate, distance: entry.1, hasSelectedDistance: entry.2,
                    cutoff: cutoff,
                    stop: entry.0.own?["stop"].flatMap(Double.init).flatMap { $0 > 0 && $0.isFinite ? $0 * 60 : nil }
                        ?? entry.0.comment.flatMap(GPXWriter.stop(fromComment:)),
                    elevation: entry.0.elevation, note: note?.isEmpty == false ? note : nil,
                    source: entry.0.index, originalXML: entry.0.originalXML, hidden: entry.0.own?["hidden"] == "true",
                    stageEnd: entry.0.own?["stage"].flatMap { $0 == "true" ? true : $0 == "false" ? false : nil },
                    fileTypes: entry.0.hints,
                    unreadableCutoff: cutoff == nil ? FileSettings.unreadable(entry.0.own?["cutoff"]) : nil)
            }
    }

    private static func haversine(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let r = 6_371_000.0
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLat = lat2 - lat1
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, sqrt(h)))
    }

    /// Cuts the part of the track between two distances (metres) into count equally long
    /// stretches and reads the elevation at their ends. Empty without elevation data.
    static func gradeSegments(_ points: [TrackPoint], from: Double, to: Double, count: Int) -> [GradeSegment] {
        let profile = points.compactMap { p in p.elevation.map { (distance: p.distance, elevation: $0) } }
        guard profile.count >= 2, to > from, count > 0 else { return [] }
        let step = (to - from) / Double(count)

        var index = 0
        func elevation(at distance: Double) -> Double {
            while index < profile.count - 2, profile[index + 1].distance < distance { index += 1 }
            let a = profile[index]
            let b = profile[index + 1]
            guard b.distance > a.distance else { return a.elevation }
            let t = min(1, max(0, (distance - a.distance) / (b.distance - a.distance)))
            return a.elevation + (b.elevation - a.elevation) * t
        }

        var segments: [GradeSegment] = []
        segments.reserveCapacity(count)
        var previous = elevation(at: from)
        for i in 0..<count {
            let end = from + Double(i + 1) * step
            let next = elevation(at: end)
            segments.append(
                GradeSegment(
                    id: i, startKm: (from + Double(i) * step) / 1000, endKm: end / 1000,
                    startElevation: previous, endElevation: next))
            previous = next
        }
        return segments
    }

    /// Joins neighbouring points into runs of one gradient band. A run starts with the last
    /// point of the run before it, so the coloured line has no gaps.
    private static func runs(
        _ points: [TrackPoint], segmentLengths: [Int], grades: [GradeSegment],
        totalDistance: Double
    ) -> [TrackRun] {
        guard !grades.isEmpty, totalDistance > 0 else { return [] }
        let step = totalDistance / Double(grades.count)
        var result: [TrackRun] = []
        var offset = 0
        for length in segmentLengths {
            defer { offset += length }
            guard length >= 2 else { continue }
            var band: Int?  // nil: no run started yet
            var coordinates: [CLLocationCoordinate2D] = []
            for i in offset + 1..<offset + length {
                let a = points[i - 1]
                let b = points[i]
                let middle = (a.distance + b.distance) / 2
                let grade = grades[min(grades.count - 1, Int(middle / step))].grade
                let next = GradePalette.bandIndex(forGrade: grade)
                if band != next {
                    if let band, coordinates.count >= 2 {
                        result.append(TrackRun(band: band, coordinates: coordinates))
                    }
                    band = next
                    coordinates = [a.coordinate]
                }
                coordinates.append(b.coordinate)
            }
            if let band, coordinates.count >= 2 { result.append(TrackRun(band: band, coordinates: coordinates)) }
        }
        return result
    }

    /// Finds the climbs in a track given as equally long stretches.
    ///
    /// A climb runs from a low point to the highest point reached before the road drops again
    /// by more than a tolerance (a fifth of the height gained so far, between 10 and 50 m), so
    /// a short dip does not split a climb in two. A flat lead-in is cut off. It counts as a
    /// climb when it is at least 500 m long and reaches the given height gain (metres) and
    /// average gradient (per cent). With descents set, the same search runs on the profile
    /// turned upside down and returns the descents. onFoot is only noted in what is found.
    static func detectClimbs(
        _ stretches: [GradeSegment], minGain: Double, minGrade: Double,
        descents: Bool = false, onFoot: Bool = false
    ) -> [Climb] {
        guard let first = stretches.first, let last = stretches.last else { return [] }
        let step = (first.endKm - first.startKm) * 1000
        let origin = first.startKm * 1000
        let sign = descents ? -1.0 : 1.0
        let e = (stretches.map(\.startElevation) + [last.endElevation]).map { $0 * sign }
        var ranges: [(low: Int, peak: Int)] = []
        var start = 0
        while start < e.count - 1 {
            var peak = start
            var j = start + 1
            while j < e.count {
                if e[j] > e[peak] {
                    peak = j
                } else if peak == start {
                    if e[j] <= e[start] {
                        start = j
                        peak = j
                    }  // still going down: move the low point along
                } else if e[peak] - e[j] > max(10, min(50, (e[peak] - e[start]) * 0.2)) {
                    break
                }
                j += 1
            }
            guard peak > start else { break }

            // The climb ends on the peak. Where it begins: walking back from the peak, at
            // the place from which the road to the peak gains the most over what the minimum
            // grade alone would give. So a long, nearly flat approach is cut off, however
            // far below the low point lies, and a flat stretch within the climb stays in as
            // long as the road before it is steep enough to make up for it.
            let floor = minGrade / 100 * step
            var low = peak - 1
            var best = -Double.infinity
            for s in stride(from: peak - 1, through: start, by: -1) {
                let excess = e[peak] - e[s] - floor * Double(peak - s)
                if excess > best {
                    best = excess
                    low = s
                }
            }
            // What was cut off may hold climbs of its own.
            ranges.append(contentsOf: steepParts(e, from: start, to: low, floor: floor))
            ranges.append((low, peak))
            start = peak
        }

        var climbs: [Climb] = []
        for (low, peak) in ranges {
            let length = Double(peak - low) * step
            let gain = e[peak] - e[low]
            guard length >= 500, gain >= minGain, gain / length * 100 >= minGrade else { continue }
            var steepest = 0.0
            for k in low..<peak {
                let end = min(peak, k + 2)
                steepest = max(steepest, (e[end] - e[k]) / (Double(end - k) * step) * 100)
            }
            climbs.append(
                Climb(
                    id: climbs.count + 1,
                    startDistance: origin + Double(low) * step, endDistance: origin + Double(peak) * step,
                    startElevation: e[low] * sign, endElevation: e[peak] * sign,
                    maxGrade: steepest * sign, onFoot: onFoot))
        }
        return climbs
    }

    /// The parts of a stretch of road that rise more steeply than the floor (metres per
    /// step), in route order: the part that gains the most over the floor, then the same
    /// for what lies before and after it.
    private static func steepParts(_ e: [Double], from: Int, to: Int, floor: Double) -> [(low: Int, peak: Int)] {
        guard to - from >= 2 else { return [] }
        var best = 0.0
        var bestLow = from
        var bestPeak = from
        var sum = 0.0
        var low = from
        for k in from..<to {
            if sum <= 0 {
                sum = 0
                low = k
            }
            sum += e[k + 1] - e[k] - floor
            if sum > best {
                best = sum
                bestLow = low
                bestPeak = k + 1
            }
        }
        guard bestPeak > bestLow else { return [] }
        return steepParts(e, from: from, to: bestLow, floor: floor) + [(bestLow, bestPeak)]
            + steepParts(e, from: bestPeak, to: to, floor: floor)
    }

    /// Sums ascent and descent, ignoring changes below a threshold so that
    /// GPS noise on flat ground does not add up to hundreds of metres.
    static func climb(_ elevations: [Double], threshold: Double = 3) -> (Double, Double) {
        guard var reference = elevations.first else { return (0, 0) }
        var up = 0.0
        var down = 0.0
        for e in elevations {
            let delta = e - reference
            if delta >= threshold {
                up += delta
                reference = e
            } else if delta <= -threshold {
                down -= delta
                reference = e
            }
        }
        return (up, down)
    }
}

private final class ParserDelegate: NSObject, XMLParserDelegate {
    struct RawPoint {
        let coordinate: CLLocationCoordinate2D
        var elevation: Double?
    }

    struct RawWaypoint {
        let coordinate: CLLocationCoordinate2D
        /// Position among the file's <wpt> elements; nil for a hidden waypoint, which is none of them.
        let index: Int?
        var name = ""
        var symbol: String?
        /// The texts of <sym> and <type>.
        var hints: [String] = []
        var comment: String?
        var note: String?
        var elevation: Double?
        /// The attributes of GPeeks' own element in <extensions>, see GPXWriter.namespace.
        var own: [String: String]?
        var originalXML: String?
    }

    private var waypointCount = 0
    /// The line at which the XML was first found broken: later the parser is further on.
    var errorLine: Int?

    func parser(_ parser: XMLParser, parseErrorOccurred error: Error) {
        if errorLine == nil { errorLine = parser.lineNumber }
    }

    /// The place an element's lat and lon give, if it is one on Earth: a point without one,
    /// or with numbers that are none, is left out.
    private static func place(_ attributes: [String: String]) -> CLLocationCoordinate2D? {
        GPXLoader.place(lat: attributes["lat"], lon: attributes["lon"])
    }

    /// A height in metres, if the text is one that a road can have: from below the Dead Sea
    /// to above Mount Everest. NaN, infinity and a million metres are no height.
    private static func height(_ text: String?) -> Double? {
        guard let height = text.flatMap({ Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
            (-500...9000).contains(height)
        else { return nil }
        return height
    }

    var segments: [[RawPoint]] = []
    /// For each segment, whether it is a <rte>; see GPXLoader.trackSegments.
    var isRoute: [Bool] = []
    var waypoints: [RawWaypoint] = []
    /// The attributes of GPeeks' own element in the <extensions> of <metadata>.
    var settings: [String: String]?
    /// The text of GPeeks' own element for the notes on the route, in the same place.
    var notes: String?
    /// True between the start and the end of that element.
    private var inNotes = false
    /// The text of GPeeks' own element for the title of the route, in the same place.
    var title: String?
    private var inTitle = false
    var surface = GPXSurface.Reader()
    private var inSurface = false
    var name: String?
    private var waypoint: RawWaypoint?

    private var path: [String] = []
    /// How deep GPeeks' own elements for the whole route stand: gpx, metadata, extensions and
    /// the element itself. An end tag further down closes something nested inside one.
    private static let ownElementDepth = 4
    private var text = ""
    private var current: RawPoint?

    /// Only actual GPX points participate in geometry and height replacement. A foreign
    /// extension may contain its own example points without changing the enclosing point.
    private func isPointPath(child: String? = nil) -> Bool {
        let count = path.count - (child == nil ? 0 : 1)
        guard count >= 3, path.first == "gpx" else { return false }
        if let child, path.last != child { return false }
        return (count == 4 && path[1] == "trk" && path[2] == "trkseg" && path[3] == "trkpt")
            || (count == 3 && path[1] == "rte" && path[2] == "rtept")
    }

    private func isWaypointPath(child: String? = nil) -> Bool {
        let count = path.count - (child == nil ? 0 : 1)
        guard count == 2, path.first == "gpx", path[1] == "wpt" else { return false }
        return child == nil || path.last == child
    }

    func parser(
        _ parser: XMLParser, didStartElement element: String, namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String] = [:]
    ) {
        path.append(element)
        text = ""
        if inSurface {
            surface.child(element, depth: path.count, attributes: attributes)
            return
        }
        if path == ["gpx", "metadata", "extensions", element],
            GPXWriter.isOwn(element, attributes: attributes, named: "surface")
        {
            surface.begin(element, attributes)
            inSurface = true
            return
        }
        switch element {
        case "trkseg", "rte":
            if path == ["gpx", "trk", "trkseg"] || path == ["gpx", "rte"] {
                segments.append([])
                isRoute.append(element == "rte")
            }
        case "trkpt", "rtept":
            if isPointPath() { current = Self.place(attributes).map { RawPoint(coordinate: $0) } }
        case "wpt":
            if isWaypointPath() {
                waypoint = Self.place(attributes).map { RawWaypoint(coordinate: $0, index: waypointCount) }
                waypointCount += 1
            }
        default:
            if waypoint != nil, path == ["gpx", "wpt", "extensions", element],
                GPXWriter.isOwn(element, attributes: attributes, named: "waypoint")
            {
                waypoint?.own = attributes
            } else if path == ["gpx", "metadata", "extensions", element],
                GPXWriter.isOwn(element, attributes: attributes, named: "settings")
            {
                settings = attributes
            } else if path == ["gpx", "metadata", "extensions", element],
                GPXWriter.isOwn(element, attributes: attributes, named: "hidden"), let place = Self.place(attributes)
            {
                // A hidden waypoint, see GPXWriter.hiddenElement(for:).
                var hidden = RawWaypoint(coordinate: place, index: nil)
                hidden.originalXML = attributes["xml"].flatMap { Data(base64Encoded: $0) }
                    .flatMap { String(data: $0, encoding: .utf8) }
                hidden.name = attributes["name"] ?? ""
                hidden.note = attributes["desc"]
                hidden.elevation = Self.height(attributes["ele"])
                hidden.own = attributes.merging(["hidden": "true"]) { $1 }
                waypoints.append(hidden)
            } else if path == ["gpx", "metadata", "extensions", element],
                GPXWriter.isOwn(element, attributes: attributes, named: "notes")
            {
                inNotes = true
            } else if path == ["gpx", "metadata", "extensions", element],
                GPXWriter.isOwn(element, attributes: attributes, named: "title")
            {
                inTitle = true
            }
        }
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        text += String(decoding: CDATABlock, as: UTF8.self)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(
        _ parser: XMLParser, didEndElement element: String, namespaceURI: String?,
        qualifiedName: String?
    ) {
        defer { path.removeLast() }
        if inSurface {
            if path.count == Self.ownElementDepth { inSurface = false }
            return
        }
        switch element {
        case "ele":
            if isPointPath(child: "ele") {
                current?.elevation = Self.height(text)
            } else if isWaypointPath(child: "ele") {
                waypoint?.elevation = Self.height(text)
            }
        case "cmt" where isWaypointPath(child: "cmt"):
            waypoint?.comment = text
        case "desc" where isWaypointPath(child: "desc"):
            waypoint?.note = text
        case "name" where isWaypointPath(child: "name"):
            waypoint?.name = text
        case "sym", "type":
            if isWaypointPath(child: element) {
                let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty {
                    waypoint?.hints.append(value)
                    if waypoint?.symbol == nil { waypoint?.symbol = value }
                }
            }
        case "wpt":
            if isWaypointPath() {
                if let waypoint { waypoints.append(waypoint) }
                waypoint = nil
            }
        case "name":
            // Names in a foreign nested track or metadata example are not this route's name.
            if path == ["gpx", "trk", "name"] || path == ["gpx", "rte", "name"] {
                name = text
            } else if path == ["gpx", "metadata", "name"], name == nil {
                name = text
            }
        case "trkpt", "rtept":
            guard isPointPath() else { break }
            if let point = current {
                if segments.isEmpty {
                    segments.append([])
                    isRoute.append(false)
                }
                segments[segments.count - 1].append(point)
            }
            current = nil
        default:
            // The notes are the text of their element, the first where a file has several.
            if inNotes, path.count == Self.ownElementDepth {
                if notes == nil { notes = text }
                inNotes = false
            } else if inTitle, path.count == Self.ownElementDepth {
                if title == nil { title = text }
                inTitle = false
            }
        }
    }
}
