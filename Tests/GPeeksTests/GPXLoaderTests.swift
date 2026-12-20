import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct GPXLoaderTests {
        @Test func readFailuresKeepTheirActualReason() throws {
            let directory = try Fixture.folder()
            let reason: String
            do {
                _ = try Data(contentsOf: directory)
                Issue.record("Reading a directory should fail")
                return
            } catch { reason = error.localizedDescription }
            #expect(throws: GPXError.unreadable(reason)) { _ = try GPXLoader.load(url: directory) }
        }

        private func track() throws -> GPXTrack {
            try GPXLoader.load(url: Fixture.file(Fixture.line()))
        }

        @Test func distanceAndHeights() throws {
            let track = try track()
            #expect(track.name == "Line")
            #expect(track.points.count == 101)
            #expect(track.segments.count == 1)
            // 0.09 degrees of latitude are 10.008 km.
            #expect(abs(track.totalDistance - 10_008) < 10)
            #expect(track.minElevation == 100)
            #expect(track.maxElevation == 500)
            #expect(abs(track.ascent - 400) < 5)
            #expect(abs(track.descent - 150) < 5)
            #expect(track.stretches.count == 100)
        }

        @Test func gradients() throws {
            let track = try track()
            #expect(abs(try #require(track.grade(at: 1_000))) < 0.5)
            #expect(abs(try #require(track.grade(at: 4_500)) - 8) < 0.5)
            #expect(abs(try #require(track.grade(at: 8_500)) + 5) < 0.5)
        }

        @Test func oneClimbAndOneDescent() throws {
            let track = try track()
            let climbs = GPXLoader.detectClimbs(track.stretches, minGain: 100, minGrade: 3)
            #expect(climbs.count == 1)
            let climb = try #require(climbs.first)
            #expect(abs(climb.startDistance - 2_000) < 250)
            #expect(abs(climb.endDistance - 7_000) < 250)
            #expect(abs(climb.gain - 400) < 20)
            #expect(abs(climb.averageGrade - 8) < 0.5)
            // 5 km at 8 % are 40 000: second category.
            #expect(climb.category == 2)

            let descents = GPXLoader.detectClimbs(track.stretches, minGain: 100, minGrade: 3, descents: true)
            #expect(descents.count == 1)
            #expect(abs(try #require(descents.first).gain + 150) < 20)

            #expect(GPXLoader.detectClimbs(track.stretches, minGain: 500, minGrade: 3).isEmpty)
            #expect(GPXLoader.detectClimbs(track.stretches, minGain: 100, minGrade: 9).isEmpty)
        }

        @Test func waypointsOfAnotherProgram() throws {
            let waypoints = try track().waypoints
            #expect(waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(waypoints.map(\.kind) == [.water, .checkpoint])
            #expect(waypoints.map(\.source) == [0, 1])
            #expect(abs(try #require(waypoints[0].distance) - 2_000) < 60)
            #expect(abs(try #require(waypoints[1].distance) - 7_000) < 60)
            #expect(waypoints[0].note == "Behind the church")
            #expect(waypoints[0].elevation == 100)
            #expect(waypoints[0].fileTypes == ["Water"])
            #expect(!waypoints[0].endsStage)
            #expect(waypoints[1].endsStage)
        }

        /// Where the athlete stops for long or has to be by some time a stage ends by itself:
        /// checkpoint, food, lodging, camping, ferry and other transport. The others are on the way.
        @Test func kindsThatEndAStage() {
            let ends: [WaypointKind: Bool] = [
                .checkpoint: true, .food: true, .lodging: true, .camping: true, .ferry: true, .transport: true,
                .water: false, .shop: false, .toilet: false, .summit: false, .danger: false,
                .parking: false, .fuel: false, .other: false,
            ]
            #expect(Set(ends.keys) == Set(WaypointKind.allCases))
            for kind in WaypointKind.allCases {
                let waypoint = Waypoint(id: 0, name: "x", kind: kind, coordinate: .init(latitude: 0, longitude: 0))
                #expect(waypoint.endsStage == ends[kind], "\(kind)")
            }
        }

        /// In route order, whatever the order in the file; source still says which element it is.
        @Test func waypointsInRouteOrder() throws {
            let reversed = """
                  <wpt lat="53.663" lon="13.2"><name>Late</name></wpt>
                  <wpt lat="53.618" lon="13.2"><name>Early</name></wpt>

                """
            let waypoints = try GPXLoader.load(url: Fixture.file(Fixture.line(waypoints: reversed))).waypoints
            #expect(waypoints.map(\.name) == ["Early", "Late"])
            #expect(waypoints.map(\.source) == [1, 0])
        }

        @Test func aTrackWithoutHeights() throws {
            let text = Fixture.line().replacingOccurrences(
                of: "<ele>[0-9]+</ele>", with: "", options: .regularExpression)
            let track = try GPXLoader.load(url: Fixture.file(text))
            #expect(!track.hasElevation)
            #expect(abs(track.totalDistance - 10_008) < 10)
            #expect(track.ascent == 0)
            #expect(GPXLoader.detectClimbs(track.stretches, minGain: 100, minGrade: 3).isEmpty)
        }

        @Test func aFileWithoutPoints() throws {
            let url = try Fixture.file(#"<?xml version="1.0"?><gpx version="1.1"><metadata/></gpx>"#)
            #expect(throws: GPXError.self) { try GPXLoader.load(url: url) }
        }

        /// Fixture.line with something in the <extensions> of its <metadata>.
        private func line(metadata extensions: String) -> String {
            Fixture.line().replacingOccurrences(
                of: "<metadata><name>Line</name></metadata>",
                with: "<metadata><name>Line</name><extensions>" + extensions + "</extensions></metadata>")
        }

        /// The notes on the route are the text of GPeeks' own element in <metadata>: with its
        /// line breaks, and with the signs of XML as they were meant. The prefix may be any.
        @Test func notesOnTheRoute() throws {
            let own = #"xmlns:gpeeks="urn:gpeeks:gpx:1""#
            let text = line(
                metadata: "<gpeeks:notes \(own)>Ferry at 14:00\n\nTom &amp; Jerry &lt;fast&gt;</gpeeks:notes>")
            #expect(try GPXLoader.load(url: Fixture.file(text)).notes == "Ferry at 14:00\n\nTom & Jerry <fast>")
            let prefixed = line(metadata: #"<g:notes xmlns:g="urn:gpeeks:gpx:1">Book ahead</g:notes>"#)
            #expect(try GPXLoader.load(url: Fixture.file(prefixed)).notes == "Book ahead")
            // A file without the element has none.
            #expect(try track().notes == "")
        }

        /// What is no note on the route: an element of that name in another namespace or in
        /// none, and GPeeks' own inside another program's element.
        @Test(arguments: [
            #"<gpeeks:notes xmlns:gpeeks="urn:other">Not ours</gpeeks:notes>"#,
            "<notes>No namespace</notes>",
            #"<other:box xmlns:other="urn:other"><gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Nested</gpeeks:notes></other:box>"#,
        ])
        func whatIsNoNoteOnTheRoute(extensions: String) throws {
            #expect(try GPXLoader.load(url: Fixture.file(line(metadata: extensions))).notes == "")
        }

        @Test(arguments: [
            (["Water"], "x", WaypointKind.water),
            (["aid_station"], "x", .checkpoint),
            (["Gas-Station"], "x", .fuel),
            (["stop"], "CAUTION – ROAD CROSSING", .danger),
            (["Generic"], "Hotel Post", .other),
            (["Restroom", "Water"], "x", .toilet),
        ])
        func kindGuessed(hints: [String], name: String, kind: WaypointKind) {
            #expect(WaypointMapping.kind(hints: hints, name: name) == kind)
        }
    }
}
