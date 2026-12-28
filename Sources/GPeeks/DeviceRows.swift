import CoreLocation
import Foundation

/// What GPeeks writes of a waypoint for the device of the file, and what the device was seen
/// to make of it. The first is worked out by the code that writes the file
/// (DeviceProfile, GPXWriter.timingText), so that the window and the file cannot disagree. The
/// second is the profile's list of notices, each checked against the waypoint.
struct DeviceRow: Equatable {
    /// A finding about the device that holds for this waypoint.
    enum Notice: Equatable {
        /// The device shows one marker for this waypoint and the named one at the same place.
        case oneMarker(with: String)
        /// The device shows this much of the name.
        case nameCut(String)
        case nameMayBeCut(characters: Int)
        case nameLineBreak
        case descriptionMayBeCut(lines: Int, charactersPerLine: Int)
        case noCoursePointNote
        /// The device puts the waypoint at the first pass of its place, so many metres along
        /// the track.
        case movedToFirstVisit(Double)
        /// The waypoint is so far beside the track that the device was seen to leave it out.
        case notShown
    }

    /// The course point that the FIT course has for a waypoint.
    struct Course: Equatable {
        let type: FITCourse.PointType
        /// Whether the type stands in for a kind that the course has no type for.
        let standIn: Bool
        let cutoff: FITCourse.Cutoff?
        /// The seconds of the rest timer.
        let rest: Double?
    }

    /// False for a hidden waypoint in a file that keeps its hidden waypoints from the device.
    let exported: Bool
    /// What fits on the device. The GPX writer keeps the full name and description.
    let name: String
    let description: String?
    let timingText: String?
    /// The text of <sym> and <type>.
    let type: String
    /// Whether the type is another than the plain name of the kind: the device's own word for
    /// it, or the nearest type the device has.
    let typeChanged: Bool
    /// Metres from the track: to its line at the waypoint's place along it, and to the nearest
    /// track point for a waypoint without a place along the track.
    let beside: Double?
    /// For a waypoint without a place along the track, the metres along it to the track point
    /// nearest to the waypoint, which is where the FIT course has it. nil for any other.
    let nearest: Double?
    /// nil for a device without a FIT course, and for a waypoint that is not exported.
    let course: Course?
    let notices: [Notice]

    /// A place as the file has it: coordinates are written with six decimals.
    private struct Place: Hashable {
        let latitude: Int
        let longitude: Int

        init(_ coordinate: CLLocationCoordinate2D) {
            latitude = Int((coordinate.latitude * 1_000_000).rounded())
            longitude = Int((coordinate.longitude * 1_000_000).rounded())
        }
    }

    static func rows(
        for waypoints: [Waypoint], on points: [TrackPoint], profile: DeviceProfile, export: WaypointExport,
        zone: TimeZone, start: Date? = nil
    ) -> [Int: DeviceRow] {
        var visitors: [Place: [Waypoint]] = [:]
        for waypoint in waypoints where export.includes(waypoint) {
            visitors[Place(waypoint.coordinate), default: []].append(waypoint)
        }
        var rows: [Int: DeviceRow] = [:]
        for waypoint in waypoints {
            let exported = export.includes(waypoint)
            var beside = offset(of: waypoint, from: points)
            var nearest: Double?
            if waypoint.distance == nil, let hit = GPXLoader.nearest(to: waypoint.coordinate, in: points) {
                beside = hit.metres
                nearest = points[hit.index].distance
            }
            let times = exported ? GPXWriter.timingText(for: waypoint, in: zone, profile: profile) : nil
            var name = waypoint.name
            var description = GPXWriter.description(note: waypoint.note, times: times)
            var notices: [Notice] = []
            for notice in profile.notices where exported {
                switch notice {
                case .oneMarkerForOnePlace:
                    let others = visitors[Place(waypoint.coordinate), default: []].filter { $0.id != waypoint.id }
                    if let other = others.first { notices.append(.oneMarker(with: other.name)) }
                case .pinText(let nameLimit, let lines, let width):
                    if waypoint.name.contains(where: \.isNewline) { notices.append(.nameLineBreak) }
                    if name.count > nameLimit {
                        name = String(name.prefix(nameLimit)) + "…"
                        notices.append(.nameMayBeCut(characters: nameLimit))
                    }
                    if let text = description, let cut = shortened(text, lines: lines, charactersPerLine: width) {
                        description = cut
                        notices.append(.descriptionMayBeCut(lines: lines, charactersPerLine: width))
                    }
                case .besideTrack(let missing):
                    if let beside, beside >= missing { notices.append(.notShown) }
                case .nameCut(let length):
                    if name.count > length {
                        name = String(name.prefix(length))
                        notices.append(.nameCut(name))
                    }
                case .noCoursePointNote:
                    if description?.contains(where: { !$0.isWhitespace }) == true {
                        notices.append(.noCoursePointNote)
                    }
                    description = nil
                case .laterVisitMoved:
                    if let first = firstVisit(of: waypoint, on: points) { notices.append(.movedToFirstVisit(first)) }
                case .notesNotShown: break
                }
            }
            var course: Course?
            if exported, let types = profile.fitTypes {
                course = Course(
                    type: types[waypoint.kind] ?? .generic, standIn: profile.fitStandIns.contains(waypoint.kind),
                    cutoff: FITCourse.cutoff(waypoint.cutoff, from: start), rest: FITCourse.rest(waypoint.stop))
            }
            let type = profile.gpxType(for: waypoint.kind)
            let typeChanged =
                course.map { $0.standIn || $0.type.title.lowercased() != waypoint.kind.rawValue }
                ?? (type != DeviceProfile.generic.gpxType(for: waypoint.kind))
            rows[waypoint.id] = DeviceRow(
                exported: exported, name: name, description: description, timingText: times,
                type: type, typeChanged: typeChanged, beside: beside,
                nearest: nearest, course: course, notices: notices)
        }
        return rows
    }

    /// A break after a full line starts the next line just once. A blank line also uses a line.
    private static func shortened(_ text: String, lines: Int, charactersPerLine: Int) -> String? {
        var line = 1
        var column = 0
        for index in text.indices {
            let newline = text[index].isNewline
            if newline || column == charactersPerLine {
                if line == lines { return String(text[..<index]) + "…" }
                line += 1
                column = 0
            }
            if !newline { column += 1 }
        }
        return nil
    }

    /// The track as seen from a waypoint, in metres east and north of it. Flat geometry is
    /// exact enough over the few hundred metres that count here.
    private struct Around {
        let points: [TrackPoint]
        private let centre: CLLocationCoordinate2D
        private let scale: Double
        private static let metresPerDegree = 111_195.0

        init(_ waypoint: Waypoint, _ points: [TrackPoint]) {
            self.points = points
            centre = waypoint.coordinate
            scale = cos(waypoint.coordinate.latitude * .pi / 180)
        }

        private func local(_ index: Int) -> (x: Double, y: Double) {
            let place = points[index].coordinate
            return (
                (place.longitude - centre.longitude) * scale * Self.metresPerDegree,
                (place.latitude - centre.latitude) * Self.metresPerDegree
            )
        }

        /// Metres from the waypoint to the line between two track points, and how far along
        /// that line, from 0 to 1, the nearest place on it is.
        func toLine(_ from: Int, _ to: Int) -> (metres: Double, along: Double) {
            let a = local(from)
            let b = local(to)
            let dx = b.x - a.x
            let dy = b.y - a.y
            let length = dx * dx + dy * dy
            let along = length > 0 ? max(0, min(1, -(a.x * dx + a.y * dy) / length)) : 0
            return (hypot(a.x + along * dx, a.y + along * dy), along)
        }
    }

    /// Metres from the waypoint to the track at its place along it: to the line between the
    /// track points on either side, since a waypoint between two points far apart is on the
    /// track all the same.
    static func offset(of waypoint: Waypoint, from points: [TrackPoint]) -> Double? {
        guard let distance = waypoint.distance, !points.isEmpty else { return nil }
        let at = min(points.count - 1, GPXTrack.lowerBound(distance, in: points))
        let around = Around(waypoint, points)
        return min(
            around.toLine(max(0, at - 1), at).metres, around.toLine(at, min(points.count - 1, at + 1)).metres)
    }

    /// Metres along the track to the first pass of the waypoint's place, where the track comes
    /// by that place before the pass the waypoint stands at, and as near to it; nil where the
    /// waypoint stands at the first pass.
    static func firstVisit(of waypoint: Waypoint, on points: [TrackPoint]) -> Double? {
        guard let distance = waypoint.distance, let beside = offset(of: waypoint, from: points) else { return nil }
        // Five metres further off than its own pass are still the same place.
        let near = beside + 5
        // The track right before the waypoint is the pass it stands at.
        let end = GPXTrack.lowerBound(distance - max(50, 2 * near), in: points)
        let around = Around(waypoint, points)
        for index in stride(from: 1, to: end, by: 1) {
            let line = around.toLine(index - 1, index)
            if line.metres <= near {
                return points[index - 1].distance + line.along * (points[index].distance - points[index - 1].distance)
            }
        }
        return nil
    }
}

/// The two export panes list the same stops in opposite order. The finish can itself be
/// a waypoint, so the two panes match on the waypoint's id, never on a row number.
enum ExportRow: Hashable {
    case notes
    case waypoint(Int)
}

/// One row of the route as Companion's timeline shows it: the start, each waypoint that is
/// shown and has a place along the track, and the finish. A hidden waypoint and one off the
/// track are not on Companion's timeline either. A waypoint at the very end of the track is
/// the finish, with its name and details, as in Companion (routeRows in route-rows.ts).
struct TimelineRow: Identifiable {
    enum Place { case start, waypoint, finish }

    let id: String
    let place: Place
    /// The waypoint here; at the finish the one at the very end of the track, where there is one.
    let waypoint: Waypoint?
    /// At the finish the cut-off of the route, before that of a waypoint there.
    let cutoff: Date?
    /// When the plan has the athlete here: the planned start at the start and the estimated
    /// arrival at the finish. nil at a waypoint, and without a start time.
    var planned: Date?
    /// Metres from the row below to this one; 0 at the start.
    let leg: Double

    /// From the finish down to the start.
    static func rows(
        of waypoints: [Waypoint], length: Double, finishCutoff: Date?, start: Date? = nil, arrival: Date? = nil
    ) -> [TimelineRow] {
        var onRoute = waypoints.enumerated()
            .compactMap { index, waypoint -> (order: Int, metres: Double, waypoint: Waypoint)? in
                guard !waypoint.hidden, let metres = waypoint.distance else { return nil }
                return (index, metres, waypoint)
            }
            .sorted { ($0.metres, $0.order) < ($1.metres, $1.order) }
        var destination: Waypoint?
        if let last = onRoute.last, abs(last.metres - length) < 0.005 { destination = onRoute.removeLast().waypoint }
        var rows = [TimelineRow(id: "start", place: .start, waypoint: nil, cutoff: nil, planned: start, leg: 0)]
        var below = 0.0
        for entry in onRoute {
            rows.append(
                TimelineRow(
                    id: "waypoint \(entry.waypoint.id)", place: .waypoint, waypoint: entry.waypoint,
                    cutoff: entry.waypoint.cutoff, leg: entry.metres - below))
            below = entry.metres
        }
        rows.append(
            TimelineRow(
                id: "finish", place: .finish, waypoint: destination, cutoff: finishCutoff ?? destination?.cutoff,
                planned: arrival, leg: length - below))
        return rows.reversed()
    }
}
