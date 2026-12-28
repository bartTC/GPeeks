import CoreLocation
import Foundation

/// A FIT course for a Garmin Edge: the track as records, the waypoints as course points. Garmin
/// Connect takes more of a plan from it than from a GPX file (Documentation/garmin-edge.md): a
/// type for more kinds of waypoint, a rest timer and a cut-off at a waypoint, and a cut-off at
/// the finish.
enum FITCourse {
    /// What becomes of a cut-off in the course. The course has no times of day: a cut-off is a
    /// countdown, which the plan gives only as the time between its start and the cut-off.
    enum Cutoff: Equatable {
        /// Seconds from the planned start to the cut-off.
        case countdown(Double)
        /// Left out: the plan has no start to count from.
        case noStart
        /// Left out: the cut-off is not after the start.
        case beforeStart
        /// Left out: further from the start than the 32 bits of milliseconds of the field hold,
        /// about 49 days.
        case tooLate
    }

    /// A waypoint in the course.
    struct Point {
        let name: String
        let type: PointType
        let coordinate: CLLocationCoordinate2D
        /// Metres along the track: at which pass of its place the waypoint stands.
        let distance: Double
        let cutoff: Date?
        /// The planned stop in seconds.
        let stop: Double?
    }

    static func cutoff(_ cutoff: Date?, from start: Date?) -> Cutoff? {
        guard let cutoff else { return nil }
        guard let start else { return .noStart }
        let seconds = cutoff.timeIntervalSince(start).rounded()
        guard seconds > 0 else { return .beforeStart }
        return seconds * 1000 < Double(UInt32.max) ? .countdown(seconds) : .tooLate
    }

    /// The seconds of the rest timer for a planned stop: whole minutes, as the stop is saved
    /// in the GPX file.
    static func rest(_ stop: Double?) -> Double? {
        guard let stop else { return nil }
        let minutes = (stop / 60).rounded()
        return minutes > 0 ? minutes * 60 : nil
    }

    /// The waypoints that go into the course: all that are written for the device. A course point
    /// belongs to a record of the track, so a waypoint without a place along the track stands at
    /// the track point nearest to it.
    static func points(
        of waypoints: [Waypoint], on track: [TrackPoint], types: [WaypointKind: PointType], export: WaypointExport
    ) -> [Point] {
        waypoints.compactMap { waypoint in
            guard export.includes(waypoint) else { return nil }
            let nearest = { GPXLoader.nearest(to: waypoint.coordinate, in: track).map { track[$0.index].distance } }
            guard let distance = waypoint.distance ?? nearest() else { return nil }
            return Point(
                name: waypoint.name, type: types[waypoint.kind] ?? .generic, coordinate: waypoint.coordinate,
                distance: distance, cutoff: waypoint.cutoff, stop: waypoint.stop)
        }
    }

    // Base types of the FIT protocol.
    private static let enumeration: UInt8 = 0x00
    private static let string: UInt8 = 0x07
    private static let uint16: UInt8 = 0x84
    private static let sint32: UInt8 = 0x85
    private static let uint32: UInt8 = 0x86
    private static let uint32z: UInt8 = 0x8C

    /// FIT counts seconds from 1989-12-31T00:00:00Z.
    private static let epoch = 631_065_600.0

    private struct Bytes {
        var data = Data()

        mutating func add<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }

        mutating func add(_ bytes: [UInt8]) { data.append(contentsOf: bytes) }

        /// A definition message: the fields of the data messages that follow under the local
        /// number, each by its number in the global message, its size and its base type.
        mutating func define(_ local: UInt8, _ global: UInt16, _ fields: [(UInt8, UInt8, UInt8)]) {
            // Reserved byte, then 0 for little-endian values.
            add([0x40 | local, 0, 0])
            add(global)
            add(UInt8(fields.count))
            for field in fields { add([field.0, field.1, field.2]) }
        }
    }

    private static func checksum(_ data: Data) -> UInt16 {
        var value: UInt16 = 0
        for byte in data {
            value ^= UInt16(byte)
            for _ in 0..<8 { value = value & 1 == 1 ? value >> 1 ^ 0xA001 : value >> 1 }
        }
        return value
    }

    private static func semicircles(_ degrees: Double) -> Int32 {
        Int32(max(-2_147_483_648, min(2_147_483_647, (degrees * 2_147_483_648 / 180).rounded())))
    }

    /// A text with its closing zero. The size of a field is one byte, so the text is cut to
    /// 254 bytes, between two characters.
    private static func text(_ string: String) -> [UInt8] {
        var bytes: [UInt8] = []
        for character in string {
            let next = Array(String(character).utf8)
            if bytes.count + next.count > 254 { break }
            bytes += next
        }
        return bytes + [0]
    }

    /// The course file, or nil for a track of fewer than two points.
    ///
    /// - elapsed: seconds from the start to a distance along the track. FIT wants a time on
    ///   every record, and the device takes its pace from them.
    /// - start: the planned start, from which the cut-offs count; without one the times of the
    ///   records count from `now` and say only in what order the records come.
    static func file(
        name: String, sport: Sport, track: [TrackPoint], elapsed: (Double) -> Double, start: Date?, now: Date,
        finishCutoff: Date?, points: [Point]
    ) -> Data? {
        guard track.count > 1, let last = track.last, let first = track.first else { return nil }
        let origin = UInt32(max(0, ((start ?? now).timeIntervalSince1970 - epoch).rounded()))
        // A record has to be at least a second after the one before it: a course point names
        // its record by the time. Points closer together than a second of riding are spread
        // out, and the times are back on the estimate once it has caught up.
        var stamps = [origin]
        for point in track.dropFirst() {
            let seconds = max(0, min(elapsed(point.distance), Double(UInt32.max / 2)))
            stamps.append(max(origin + UInt32(seconds.rounded()), stamps[stamps.count - 1] + 1))
        }
        let end = stamps[stamps.count - 1]

        // Each waypoint at the record nearest to its place along the track, which says at which
        // pass of a place that the track comes by twice it stands.
        var visits: [Int: [Point]] = [:]
        for point in points {
            var index = GPXTrack.lowerBound(point.distance, in: track)
            if index > 0, abs(track[index - 1].distance - point.distance) < abs(track[index].distance - point.distance)
            {
                index -= 1
            }
            visits[index, default: []].append(point)
        }

        var body = Bytes()
        // File ID: a course (6), by no registered manufacturer (255, development).
        body.define(0, 0, [(0, 1, enumeration), (1, 2, uint16), (2, 2, uint16), (3, 4, uint32z), (4, 4, uint32)])
        body.add([0, 6])
        body.add(UInt16(255))
        body.add(UInt16(1))
        body.add(UInt32(1))
        body.add(origin)

        // Course: name, sport and sub-sport, and in field 9 the cut-off at the finish.
        let title = text(name.isEmpty ? "Course" : name)
        let finish: UInt32? = {
            guard case .countdown(let seconds) = cutoff(finishCutoff, from: start) else { return nil }
            return UInt32(seconds * 1000)
        }()
        body.define(
            1, 31,
            [(5, UInt8(title.count), string), (4, 1, enumeration), (7, 1, enumeration)]
                + (finish == nil ? [] : [(9, 4, uint32)]))
        body.add([1])
        body.add(title)
        switch sport {
        // Road cycling, the sub-sport of the courses that were tried in Garmin Connect.
        case .cycling: body.add([2, 7])
        case .hiking: body.add([17, 0])
        case .running: body.add([1, 0])
        }
        if let finish { body.add(finish) }

        // One lap over the whole course.
        let duration = UInt32(min(Double(end - origin) * 1000, Double(UInt32.max - 1)))
        body.define(
            2, 19,
            [
                (2, 4, uint32), (253, 4, uint32), (3, 4, sint32), (4, 4, sint32), (5, 4, sint32), (6, 4, sint32),
                (7, 4, uint32), (8, 4, uint32), (9, 4, uint32), (254, 2, uint16),
            ])
        body.add([2])
        body.add(origin)
        body.add(end)
        for place in [first, last] {
            body.add(semicircles(place.coordinate.latitude))
            body.add(semicircles(place.coordinate.longitude))
        }
        body.add(duration)
        body.add(duration)
        body.add(centimetres(last.distance))
        body.add(UInt16(0))

        // The timer starts with the first record and stops with the last.
        body.define(3, 21, [(253, 4, uint32), (0, 1, enumeration), (1, 1, enumeration)])
        body.add([3])
        body.add(origin)
        body.add([0, 0])

        body.define(4, 20, [(0, 4, sint32), (1, 4, sint32), (253, 4, uint32), (2, 2, uint16), (5, 4, uint32)])
        var number: UInt16 = 0
        for (index, record) in track.enumerated() {
            // A course point comes before the record of its time, as in a course exported by
            // Garmin Connect.
            for point in visits[index] ?? [] {
                let name = text(point.name)
                // Fields 13 and 15 are not in Garmin's published profile. Garmin Connect writes
                // and reads them as milliseconds: 13 the cut-off, 15 the rest timer.
                var timers: [(UInt8, UInt32)] = []
                if case .countdown(let seconds) = cutoff(point.cutoff, from: start) {
                    timers.append((13, UInt32(seconds * 1000)))
                }
                if let seconds = rest(point.stop) { timers.append((15, UInt32(min(seconds * 1000, 4e9)))) }
                body.define(
                    5, 32,
                    [
                        (254, 2, uint16), (1, 4, uint32), (5, 1, enumeration), (2, 4, sint32), (3, 4, sint32),
                        (4, 4, uint32), (6, UInt8(name.count), string),
                    ] + timers.map { ($0.0, 4, uint32) })
                body.add([5])
                body.add(number)
                body.add(stamps[index])
                body.add([point.type.rawValue])
                body.add(semicircles(point.coordinate.latitude))
                body.add(semicircles(point.coordinate.longitude))
                body.add(centimetres(record.distance))
                body.add(name)
                for timer in timers { body.add(timer.1) }
                number += 1
            }
            body.add([4])
            body.add(semicircles(record.coordinate.latitude))
            body.add(semicircles(record.coordinate.longitude))
            body.add(stamps[index])
            // A fifth of a metre above 500 m below sea level; 0xFFFF where the height is not known.
            body.add(record.elevation.map { UInt16(max(0, min(65_534, (($0 + 500) * 5).rounded()))) } ?? UInt16.max)
            body.add(centimetres(record.distance))
        }
        body.add([3])
        body.add(end)
        // Timer event, stop and disable all.
        body.add([0, 9])

        var file = Bytes()
        // Header of 14 bytes, protocol 2.0, profile 21.32.
        file.add([14, 0x20])
        file.add(UInt16(2132))
        file.add(UInt32(body.data.count))
        file.add(Array(".FIT".utf8))
        file.add(checksum(file.data))
        file.data.append(body.data)
        file.add(checksum(file.data))
        return file.data
    }

    private static func centimetres(_ metres: Double) -> UInt32 {
        UInt32(max(0, min(Double(UInt32.max - 1), (metres * 100).rounded())))
    }
}
