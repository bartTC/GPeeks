import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// What the Mac writes into a file is what the schemas in Documentation/schemas declare: each
    /// element, each attribute and each value. A kind of waypoint, a sport, a bike, a device or a
    /// class of ground that the app knows and the schemas do not fails here.
    /// Tests/test_schema.py holds the schemas against the fixtures, the skill and the article.
    @Suite struct GPXSchemaTests {
        init() { TestDefaults.pin() }

        static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()

        /// What Tools/validate-gpx.py finds wrong in each file. A file that passes is not in it.
        static func problems(in files: [URL]) throws -> [String: [String]] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments =
                ["uv", "run", "--quiet", "--script", repository.appendingPathComponent("Tools/validate-gpx.py").path]
                + files.map(\.path)
            let output = Pipe()
            let complaints = Pipe()
            process.standardOutput = output
            process.standardError = complaints
            try process.run()
            let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let complaint = String(decoding: complaints.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            var found: [String: [String]] = [:]
            var file = ""
            for line in text.split(separator: "\n") {
                if line.hasPrefix("FAIL ") {
                    file = String(line.dropFirst(5))
                    found[file] = []
                } else {
                    found[file, default: []].append(line.trimmingCharacters(in: .whitespaces))
                }
            }
            // The tool ends with 1 when a file fails and with 0 when none does. Any other
            // status, as without uv, means that nothing was checked.
            try #require(process.terminationStatus == (found.isEmpty ? 0 : 1), "\(complaint)")
            return found
        }

        /// A validator that takes everything would pass the other test too.
        @Test func aKindNoSchemaDeclaresIsFound() throws {
            let point = """
                  <wpt lat="53.62" lon="13.2"><extensions>
                    <gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" kind="spaceport"/>
                  </extensions></wpt>

                """
            let file = try Fixture.file(Fixture.line(waypoints: point))
            #expect(try Self.problems(in: [file])[file.path]?.count == 1)
        }

        @Test func everythingTheMacWritesIsDeclared() throws {
            let source = try Fixture.file(Fixture.line())
            let track = try GPXLoader.load(url: source)
            // The two waypoints of the file, the second hidden: it keeps its original text.
            var waypoints = track.waypoints
            waypoints[1].hidden = true
            // One new waypoint of each kind with all a waypoint can have, every third hidden.
            for (index, kind) in WaypointKind.allCases.enumerated() {
                let point = track.points[3 + index * 5]
                waypoints.append(
                    Waypoint(
                        id: 100 + index, name: "\(kind.rawValue) <\(index)> & \"more\"", kind: kind,
                        symbol: index % 2 == 0 ? "Flag, Blue" : nil, coordinate: point.coordinate,
                        distance: point.distance, hasSelectedDistance: true,
                        cutoff: Date(timeIntervalSince1970: 1_816_000_000 + Double(index) * 3600), stop: 1200,
                        elevation: point.elevation, note: "Behind the church\nRing twice", hidden: index % 3 == 0,
                        stageEnd: index % 2 == 0 ? nil : index % 4 == 1))
            }
            let grounds = (0..<track.stretchCount).map { SurfaceKind.allCases[$0 % SurfaceKind.allCases.count] }
            let surface = try #require(GPXSurface(track, kinds: grounds))
            let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))

            var written: [URL] = []
            for sport in Sport.allCases {
                for bike in sport == .cycling ? BikeKind.allCases : [.gravel] {
                    for profile in DeviceProfile.all {
                        for export in [WaypointExport.shown, .all] {
                            let settings = FileSettings(
                                start: Date(timeIntervalSince1970: 1_815_990_000), dayNight: true,
                                cutoff: Date(timeIntervalSince1970: 1_816_100_000), sport: sport,
                                ride: RideSettings(
                                    power: 150.5, mass: 90, bike: bike, maxSpeed: 45, pauseMinutes: 5, fatigue: 1.5,
                                    offset: -0.5),
                                hiking: FootSettings(
                                    pace: 4.5, climbRate: 350, pauseMinutes: 10, fatigue: 1.5, offset: -0.2),
                                running: FootSettings(
                                    pace: 12, climbRate: 500, pauseMinutes: 5, fatigue: 2, offset: 0.1),
                                profile: profile, export: export)
                            let target = source.deletingLastPathComponent().appendingPathComponent(
                                "\(sport.rawValue)-\(bike.rawValue)-\(profile.id)-\(export.rawValue).gpx")
                            // A time is written with an offset in one zone and with Z in the other.
                            try GPXWriter.write(
                                waypoints, settings: settings, notes: "Bring <cash> & a lamp\nNo shop after km 7",
                                source: source, to: target, in: export == .all ? berlin : .gmt, surface: surface)
                            let text = try String(contentsOf: target, encoding: .utf8)
                            // Each element is in the file, so that none passes for being left out.
                            var elements = ["compatibility", "settings", "title", "notes", "surface", "span"]
                            elements += export == .shown ? ["waypoint", "hidden"] : ["waypoint"]
                            for element in elements { #expect(text.contains("<gpeeks:\(element) "), "\(element)") }
                            #expect(text.contains(export == .all ? #" hidden="true""# : #" xml=""#))
                            written.append(target)
                        }
                    }
                }
            }
            let found = try Self.problems(in: written)
            #expect(found.isEmpty, "\(Set(found.values.joined()).sorted().joined(separator: "\n"))")
        }
    }
}
