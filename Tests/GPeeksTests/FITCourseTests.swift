import CoreLocation
import Foundation
import Testing

@testable import GPeeks

/// A FIT file taken apart as the protocol describes it, by a reader that shares nothing with
/// the writer: the messages in their order, each with the bytes of its fields by field number.
struct FITFile {
    struct Message {
        let global: UInt16
        let fields: [UInt8: [UInt8]]

        /// An unsigned number, little-endian.
        func number(_ field: UInt8) -> UInt64? {
            fields[field].map { $0.reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) } }
        }

        func signed(_ field: UInt8) -> Int32? { number(field).map { Int32(truncatingIfNeeded: $0) } }

        /// A text up to its closing zero.
        func text(_ field: UInt8) -> String? {
            fields[field].map { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
    }

    struct Malformed: Error {}

    let messages: [Message]

    func all(_ global: UInt16) -> [Message] { messages.filter { $0.global == global } }

    /// The checksum as Garmin's FIT SDK works it out, half a byte at a time.
    static func checksum(_ bytes: some Sequence<UInt8>) -> UInt16 {
        let table: [UInt16] = [
            0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
            0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400,
        ]
        var value: UInt16 = 0
        for byte in bytes {
            for half in [byte & 0xF, byte >> 4] {
                let previous = table[Int(value & 0xF)]
                value = (value >> 4) & 0x0FFF
                value = value ^ previous ^ table[Int(half)]
            }
        }
        return value
    }

    init(_ data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count > 16, bytes[0] == 14, Array(bytes[8..<12]) == Array(".FIT".utf8) else { throw Malformed() }
        func word(_ at: Int) -> UInt16 { UInt16(bytes[at]) | UInt16(bytes[at + 1]) << 8 }
        let size = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
        // The header has its own checksum, and the file one over all that is before it.
        guard size == bytes.count - 16, Self.checksum(bytes[0..<12]) == word(12),
            Self.checksum(bytes.dropLast(2)) == word(bytes.count - 2)
        else { throw Malformed() }
        var definitions: [UInt8: (global: UInt16, fields: [(number: UInt8, size: Int)])] = [:]
        var messages: [Message] = []
        var at = 14
        let end = bytes.count - 2
        while at < end {
            let header = bytes[at]
            at += 1
            if header & 0x40 != 0 {
                // Reserved, little-endian, the global number, the count of fields.
                guard at + 5 <= end, bytes[at + 1] == 0 else { throw Malformed() }
                let count = Int(bytes[at + 4])
                let global = word(at + 2)
                at += 5
                guard at + count * 3 <= end else { throw Malformed() }
                definitions[header & 0x0F] = (
                    global, (0..<count).map { (bytes[at + $0 * 3], Int(bytes[at + $0 * 3 + 1])) }
                )
                at += count * 3
            } else {
                guard let definition = definitions[header & 0x0F] else { throw Malformed() }
                var fields: [UInt8: [UInt8]] = [:]
                for field in definition.fields {
                    guard at + field.size <= end else { throw Malformed() }
                    fields[field.number] = Array(bytes[at..<at + field.size])
                    at += field.size
                }
                messages.append(Message(global: definition.global, fields: fields))
            }
        }
        self.messages = messages
    }
}

extension AllTests {
    /// The FIT course for a Garmin Edge. The numbers of messages and fields are those of
    /// Garmin's FIT profile: File ID 0, Lap 19, Record 20, Event 21, Course 31, Course Point 32.
    @Suite struct FITCourseTests {
        /// Fri 23 July 2027, 06:00 in Berlin: 1 816 315 200 seconds after 1970, and
        /// 1 185 249 600 after the last day of 1989, from which FIT counts.
        private let start = Date(timeIntervalSince1970: 1_816_315_200)
        private let stamp: UInt64 = 1_185_249_600

        /// Out along a road and back by the same place: the second and the last point are one.
        private let track = [
            TrackPoint(coordinate: CLLocationCoordinate2D(latitude: 45, longitude: 9), elevation: 100, distance: 0),
            TrackPoint(
                coordinate: CLLocationCoordinate2D(latitude: 45, longitude: 9.001), elevation: 110.2, distance: 100),
            TrackPoint(
                coordinate: CLLocationCoordinate2D(latitude: 45.001, longitude: 9.001), elevation: nil, distance: 250),
            TrackPoint(
                coordinate: CLLocationCoordinate2D(latitude: 45, longitude: 9.001), elevation: 90, distance: 400),
        ]

        /// 5 m/s: the four points are reached after 0, 20, 50 and 80 seconds.
        private func course(
            name: String = "Coast Loop", sport: Sport = .cycling, track: [TrackPoint]? = nil, start: Date?,
            now: Date = Date(timeIntervalSince1970: 1_800_000_000), finishCutoff: Date? = nil,
            points: [FITCourse.Point] = []
        ) throws -> FITFile {
            let data = try #require(
                FITCourse.file(
                    name: name, sport: sport, track: track ?? self.track, elapsed: { $0 / 5 }, start: start, now: now,
                    finishCutoff: finishCutoff, points: points))
            return try FITFile(data)
        }

        private func point(
            _ name: String, _ type: FITCourse.PointType, at distance: Double, cutoff: Date? = nil, stop: Double? = nil
        ) -> FITCourse.Point {
            FITCourse.Point(
                name: name, type: type, coordinate: CLLocationCoordinate2D(latitude: 45, longitude: 9.001),
                distance: distance, cutoff: cutoff, stop: stop)
        }

        /// Degrees are written as 2³¹ / 180 of one: 45° is 536 870 912, 9° is 107 374 182 and
        /// 9.001° is 107 386 113. A height is written in fifths of a metre above −500 m: 100 m
        /// is 3000, 110.2 m is 3051, 90 m is 2950. A distance is written in centimetres.
        @Test func theCourseHasTheTrackAsItsRecords() throws {
            let file = try course(start: start)
            let id = try #require(file.all(0).first)
            // A course is file type 6.
            #expect(id.number(0) == 6)
            #expect(id.number(4) == stamp)
            let description = try #require(file.all(31).first)
            #expect(description.text(5) == "Coast Loop")
            // Cycling is sport 2.
            #expect(description.number(4) == 2)
            #expect(description.fields[9] == nil)

            let records = file.all(20)
            #expect(records.map { $0.signed(0) } == [536_870_912, 536_870_912, 536_882_842, 536_870_912])
            #expect(records.map { $0.signed(1) } == [107_374_182, 107_386_113, 107_386_113, 107_386_113])
            #expect(records.map { $0.number(253) } == [stamp, stamp + 20, stamp + 50, stamp + 80])
            #expect(records.map { $0.number(2) } == [3000, 3051, 0xFFFF, 2950])
            #expect(records.map { $0.number(5) } == [0, 10_000, 25_000, 40_000])

            let lap = try #require(file.all(19).first)
            #expect(lap.number(2) == stamp)
            #expect(lap.number(253) == stamp + 80)
            #expect(lap.signed(4) == 107_374_182)
            #expect(lap.signed(6) == 107_386_113)
            // 80 seconds in milliseconds, 400 m in centimetres.
            #expect(lap.number(7) == 80_000)
            #expect(lap.number(9) == 40_000)

            // The timer event starts (0) with the first record and stops for good (9) with the last.
            let events = file.all(21)
            #expect(events.map { $0.number(253) } == [stamp, stamp + 80])
            #expect(events.map { $0.number(1) } == [0, 9])
            #expect(file.messages.first?.global == 0)
            #expect(file.messages.last?.global == 21)
        }

        /// South and west are negative: −33.5° is −399 670 568.
        @Test func southAndWestAreNegative() throws {
            let south = [
                TrackPoint(
                    coordinate: CLLocationCoordinate2D(latitude: -33.5, longitude: -33.5), elevation: nil, distance: 0),
                TrackPoint(
                    coordinate: CLLocationCoordinate2D(latitude: -33.5, longitude: 9), elevation: nil, distance: 50),
            ]
            let records = try course(track: south, start: start).all(20)
            #expect(records.map { $0.signed(0) } == [-399_670_568, -399_670_568])
            #expect(records.map { $0.signed(1) } == [-399_670_568, 107_374_182])
        }

        /// A course point belongs to the record of its time. The shop is passed twice, 100 m
        /// and 400 m from the start: the second waypoint is at the record of the second pass,
        /// 80 seconds in. A store is type 48 and a generic point type 0. The cut-off five and a
        /// half hours after the start is 19 800 000 ms in field 13, the stop of a quarter of an
        /// hour 900 000 ms in field 15.
        @Test func aWaypointIsACoursePointAtItsPassOfThePlace() throws {
            let file = try course(
                start: start,
                points: [
                    point("Shop again", .generic, at: 400),
                    point("Shop", .store, at: 100, cutoff: start.addingTimeInterval(19_800), stop: 900),
                ])
            let points = file.all(32)
            #expect(points.map { $0.text(6) } == ["Shop", "Shop again"])
            #expect(points.map { $0.number(254) } == [0, 1])
            #expect(points.map { $0.number(5) } == [48, 0])
            #expect(points.map { $0.number(1) } == [stamp + 20, stamp + 80])
            #expect(points.map { $0.number(4) } == [10_000, 40_000])
            #expect(points.map { $0.signed(2) } == [536_870_912, 536_870_912])
            #expect(points.map { $0.signed(3) } == [107_386_113, 107_386_113])
            #expect(points[0].number(13) == 19_800_000)
            #expect(points[0].number(15) == 900_000)
            #expect(points[1].fields[13] == nil)
            #expect(points[1].fields[15] == nil)

            // Each stands right before its record.
            let order = file.messages.filter { $0.global == 32 || $0.global == 20 }.map(\.global)
            #expect(order == [20, 32, 20, 20, 32, 20])
        }

        /// A waypoint between two points of the track is at the nearer one.
        @Test func aWaypointBetweenTwoRecordsIsAtTheNearerOne() throws {
            let points = try course(
                start: start, points: [point("Early", .water, at: 160), point("Late", .water, at: 190)]
            )
            .all(32)
            #expect(points.map { $0.number(4) } == [10_000, 25_000])
        }

        /// The course has no times of day. A cut-off is the time from the planned start to it,
        /// so without a start there is none, and none for a cut-off that is not after the
        /// start. The finish closing six hours after the start is 21 600 000 ms in field 9 of
        /// the course. A stop needs no start.
        @Test func aCutoffIsACountdownFromThePlannedStart() throws {
            let gate = [point("Gate", .checkpoint, at: 100, cutoff: start.addingTimeInterval(19_800), stop: 900)]
            let finish = start.addingTimeInterval(21_600)
            let planned = try course(start: start, finishCutoff: finish, points: gate)
            #expect(planned.all(31).first?.number(9) == 21_600_000)
            #expect(planned.all(32).first?.number(13) == 19_800_000)

            // 1 800 000 000 seconds after 1970 are 1 168 934 400 in FIT.
            let open = try course(start: nil, finishCutoff: finish, points: gate)
            #expect(open.all(31).first?.fields[9] == nil)
            #expect(open.all(32).first?.fields[13] == nil)
            #expect(open.all(32).first?.number(15) == 900_000)
            #expect(open.all(20).first?.number(253) == 1_168_934_400)

            let late = try course(start: finish.addingTimeInterval(60), finishCutoff: finish, points: gate)
            #expect(late.all(31).first?.fields[9] == nil)
            #expect(late.all(32).first?.fields[13] == nil)
        }

        @Test func whatBecomesOfACutoff() {
            #expect(FITCourse.cutoff(nil, from: start) == nil)
            #expect(FITCourse.cutoff(start.addingTimeInterval(19_800), from: start) == .countdown(19_800))
            #expect(FITCourse.cutoff(start, from: nil) == .noStart)
            #expect(FITCourse.cutoff(start, from: start) == .beforeStart)
            #expect(FITCourse.cutoff(start.addingTimeInterval(-60), from: start) == .beforeStart)
            // 2³² ms are 49.7 days.
            #expect(FITCourse.cutoff(start.addingTimeInterval(49 * 86_400), from: start) == .countdown(4_233_600))
            #expect(FITCourse.cutoff(start.addingTimeInterval(50 * 86_400), from: start) == .tooLate)
        }

        /// A stop is saved in whole minutes, and the rest timer is those.
        @Test func theRestTimerIsTheStopInWholeMinutes() {
            #expect(FITCourse.rest(nil) == nil)
            #expect(FITCourse.rest(0) == nil)
            #expect(FITCourse.rest(20) == nil)
            #expect(FITCourse.rest(100) == 120)
            #expect(FITCourse.rest(900) == 900)
        }

        /// Points a metre apart are a fifth of a second apart at 5 m/s. Each record is a second
        /// after the one before it all the same, and the point 100 m on is at its 20 seconds.
        @Test func recordsAreAtLeastASecondApart() throws {
            let dense = [0.0, 1, 2, 3, 100].map {
                TrackPoint(
                    coordinate: CLLocationCoordinate2D(latitude: 45 + $0 / 100_000, longitude: 9), elevation: nil,
                    distance: $0)
            }
            let records = try course(track: dense, start: start).all(20)
            #expect(records.map { $0.number(253) } == [stamp, stamp + 1, stamp + 2, stamp + 3, stamp + 20])
        }

        /// Hiking is sport 17 and running sport 1.
        @Test func theCourseHasTheSportOfTheRoute() throws {
            #expect(try course(sport: .hiking, start: start).all(31).first?.number(4) == 17)
            #expect(try course(sport: .running, start: start).all(31).first?.number(4) == 1)
        }

        /// The size of a field is one byte. A name of 200 times "ä", two bytes each, keeps 127
        /// of them: 254 bytes and the closing zero.
        @Test func aLongNameIsCutBetweenTwoCharacters() throws {
            let long = String(repeating: "ä", count: 200)
            let file = try course(name: long, start: start, points: [point(long, .water, at: 100)])
            #expect(file.all(31).first?.text(5) == String(repeating: "ä", count: 127))
            #expect(file.all(32).first?.fields[6]?.count == 255)
            #expect(file.all(32).first?.text(6) == String(repeating: "ä", count: 127))
        }

        @Test func aTrackOfOnePointHasNoCourse() {
            let file = FITCourse.file(
                name: "One", sport: .cycling, track: [track[0]], elapsed: { $0 }, start: start, now: start,
                finishCutoff: nil, points: [])
            #expect(file == nil)
        }

        /// The types a course exported by Garmin Connect had for the waypoints of each kind
        /// (Documentation/garmin-edge.md): Store 48, Toilet 39, Campsite 27, Checkpoint 35 and
        /// Lodging 93 beside the five that a GPX import knows, Transport 51 for a ferry too, and
        /// Generic 0 where the course has no type.
        @Test func everyKindHasACoursePointTypeForTheEdge() throws {
            let types = try #require(DeviceProfile.garminEdge1050.fitTypes)
            let numbers: [WaypointKind: UInt8] = [
                .food: 4, .water: 3, .shop: 48, .toilet: 39, .lodging: 93, .camping: 27, .checkpoint: 35, .summit: 1,
                .danger: 5, .parking: 0, .ferry: 51, .transport: 51, .fuel: 0, .other: 0,
            ]
            for kind in WaypointKind.allCases {
                #expect(types[kind]?.rawValue == numbers[kind], "\(kind)")
            }
            #expect(DeviceProfile.garminEdge1050.fitStandIns == [.ferry, .parking, .fuel])
            #expect(DeviceProfile.generic.fitTypes == nil)
            #expect(DeviceProfile.hammerheadKaroo.fitTypes == nil)
        }

        /// A hidden waypoint is in the course only where the file sends its hidden waypoints to
        /// the device. One without a place along the track is in it too, at the track point
        /// nearest to it: 3.3 km east of the point at 53.627° N, which is 30 points of 100 m
        /// from the start.
        @Test func theCourseHasEveryWaypointThatIsExported() throws {
            let loaded = try GPXLoader.load(url: try Fixture.file(Fixture.line()))
            var waypoints = loaded.waypoints
            waypoints[0].kind = .shop
            var hidden = waypoints[0]
            hidden.id = 98
            hidden.name = "Hidden"
            hidden.hidden = true
            var away = waypoints[0]
            away.id = 99
            away.name = "Off the track"
            away.coordinate = CLLocationCoordinate2D(latitude: 53.627, longitude: 13.25)
            away.distance = nil
            waypoints += [hidden, away]
            let types = try #require(DeviceProfile.garminEdge1050.fitTypes)
            let shown = FITCourse.points(of: waypoints, on: loaded.points, types: types, export: .shown)
            #expect(shown.map(\.name) == ["Well", "CP1 Mountain Pass", "Off the track"])
            #expect(shown.first?.type == .store)
            let off = try #require(shown.last)
            #expect(abs(off.distance - 3002) < 2)
            #expect(off.coordinate.longitude == 13.25)
            #expect(
                FITCourse.points(of: waypoints, on: loaded.points, types: types, export: .all).map(\.name) == [
                    "Well", "CP1 Mountain Pass", "Hidden", "Off the track",
                ])
        }
    }
}
