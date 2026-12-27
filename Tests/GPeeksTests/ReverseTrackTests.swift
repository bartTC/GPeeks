import AppKit
import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// Reverse Track: the route the other way round, written into the file. The model's track
    /// is turned by GPXLoader.reversed, the file's by GPXWriter; reading the saved file must
    /// give what the window showed before, to the last digit.
    @MainActor @Suite struct ReverseTrackTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        private func opened(_ text: String = Fixture.line()) throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(text))
            #expect(model.errorMessage == nil)
            _ = try #require(model.track)
            return model
        }

        private func onDisk(_ model: ViewerModel) throws -> GPXTrack {
            try GPXLoader.load(url: try #require(model.fileURL))
        }

        private func same(_ a: GPXTrack, _ b: GPXTrack) {
            #expect(a.points.count == b.points.count)
            for (p, q) in zip(a.points, b.points) {
                #expect(p.coordinate.latitude == q.coordinate.latitude)
                #expect(p.coordinate.longitude == q.coordinate.longitude)
                #expect(p.elevation == q.elevation)
                #expect(p.distance == q.distance)
            }
            #expect(a.segments.map(\.count) == b.segments.map(\.count))
        }

        /// A point of a made-up file: its number is its latitude, in thousandths of a degree north of 47°.
        private static func point(_ number: Int, tag: String = "trkpt", inner: String = "") -> String {
            String(format: "<%@ lat=\"%.3f\" lon=\"8.0\">%@</%@>", tag, 47 + Double(number) / 1000, inner, tag)
        }

        private static func numbers(_ track: GPXTrack) -> [[Int]] {
            track.segments.map { $0.map { Int((($0.latitude - 47) * 1000).rounded()) } }
        }

        private func reversedText(_ text: String, elevations: [Double]? = nil) throws -> String {
            let source = try Fixture.file(text)
            let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
            try GPXWriter.write([], elevations: elevations, reversed: true, source: source, to: target)
            return try String(contentsOf: target, encoding: .utf8)
        }

        /// Each point goes with everything in it: its height, its time, its extensions.
        @Test func aPointKeepsWhatIsInIt() throws {
            let text = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                  <trk>
                    <name>Three</name>
                    <trkseg>
                      \(Self.point(1, inner: "<ele>10</ele><time>2026-06-01T08:00:00Z</time>"))
                      \(Self.point(2, inner: "<ele>20</ele><time>2026-06-01T08:10:00Z</time>"))
                      \(Self.point(3, inner: "<ele>30</ele><extensions><x:hr xmlns:x=\"urn:x\">140</x:hr></extensions>"))
                    </trkseg>
                  </trk>
                </gpx>

                """
            let written = try reversedText(text)
            let expected = text.replacingOccurrences(
                of: Self.point(1, inner: "<ele>10</ele><time>2026-06-01T08:00:00Z</time>"), with: "#1"
            ).replacingOccurrences(
                of: Self.point(3, inner: "<ele>30</ele><extensions><x:hr xmlns:x=\"urn:x\">140</x:hr></extensions>"),
                with: Self.point(1, inner: "<ele>10</ele><time>2026-06-01T08:00:00Z</time>")
            ).replacingOccurrences(
                of: "#1",
                with: Self.point(3, inner: "<ele>30</ele><extensions><x:hr xmlns:x=\"urn:x\">140</x:hr></extensions>"))
            #expect(written == Fixture.withRequirements(expected, title: "Three"))
        }

        /// Two segments of 2 and 3 points: the first takes the 3 of the second, backwards, the
        /// second the 2 of the first. The gap stays between the same two points. The names stay.
        @Test func segmentsTakeTheirCounterpartsPoints() throws {
            let text = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                  <trk>
                    <name>Two days</name>
                    <trkseg>
                      \(Self.point(1))
                      \(Self.point(2))
                    </trkseg>
                    <trkseg>
                      \(Self.point(5))
                      \(Self.point(6))
                      \(Self.point(7))
                    </trkseg>
                  </trk>
                </gpx>

                """
            let source = try Fixture.file(text)
            let original = try GPXLoader.load(url: source)
            let written = try Fixture.file(try reversedText(text))
            let read = try GPXLoader.load(url: written)
            #expect(Self.numbers(read) == [[7, 6, 5], [2, 1]])
            #expect(read.name == "Two days")
            same(read, GPXLoader.reversed(original))
            // Turned twice, it is the file it was.
            let back = written.deletingLastPathComponent().appendingPathComponent("back.gpx")
            try GPXWriter.write([], reversed: true, source: written, to: back)
            #expect(try String(contentsOf: back, encoding: .utf8) == Fixture.withRequirements(text, title: "Two days"))
        }

        /// A route beside a track is the plan the track was made from (TomTom writes both): only
        /// the track turns round, the route stays as it is.
        @Test func aRouteAndATrack() throws {
            let text = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                  <rte>
                    \(Self.point(1, tag: "rtept"))
                  </rte>
                  <trk>
                    <trkseg>
                      \(Self.point(5))
                      \(Self.point(6))
                    </trkseg>
                  </trk>
                </gpx>

                """
            let written = try reversedText(text)
            let read = try GPXLoader.load(url: try Fixture.file(written))
            #expect(Self.numbers(read) == [[6, 5]])
            let expected = text.replacingOccurrences(of: Self.point(5), with: "#5")
                .replacingOccurrences(of: Self.point(6), with: Self.point(5))
                .replacingOccurrences(of: "#5", with: Self.point(6))
            #expect(written == Fixture.withRequirements(expected))
        }

        /// Heights that were fetched are for the points in their new order.
        @Test func heightsGoToThePointsInTheirNewOrder() throws {
            let text = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                  <trk><trkseg>
                    \(Self.point(1))
                    \(Self.point(2))
                    \(Self.point(3))
                  </trkseg></trk>
                </gpx>

                """
            let read = try GPXLoader.load(url: try Fixture.file(try reversedText(text, elevations: [300, 200, 100])))
            #expect(Self.numbers(read) == [[3, 2, 1]])
            #expect(read.points.map(\.elevation) == [300, 200, 100])
        }

        /// Fixture.line: flat for 2 km at 100 m, up at 8 % to 500 m at km 7, down at 5 % to
        /// 350 m at km 10; "Well" at km 2, "CP1 Mountain Pass" at km 7. The other way round: up
        /// at 5 % for 3 km, down at 8 % for 5 km, flat for 2; CP1 at km 3, Well at km 8.
        @Test func theRouteTheOtherWayRound() throws {
            let model = try opened()
            let before = try #require(model.track)
            #expect(before.ascent == 400)
            #expect(before.descent == 150)
            model.reverseTrack()
            let track = try #require(model.track)
            #expect(track.ascent == 150)
            #expect(track.descent == 400)
            #expect(abs(track.totalDistance - before.totalDistance) < 0.01)
            #expect(track.points.first?.elevation == 350)
            #expect(track.points.last?.elevation == 100)
            #expect(model.waypoints.map(\.name) == ["CP1 Mountain Pass", "Well"])
            // Both lie on a point of the track: as far from the finish as they were from the start.
            // The points are 100.07 m apart, so 30 and 80 of them.
            let distances = model.waypoints.compactMap(\.distance)
            #expect(distances.count == 2)
            #expect(abs(distances[0] - track.points[30].distance) < 0.01)
            #expect(abs(distances[1] - track.points[80].distance) < 0.01)
            #expect(abs(track.points[80].distance - 8_006) < 1)
            // The one climb now starts at the start and is 3 km of 150 m.
            let climb = try #require(model.climbs.first)
            #expect(model.climbs.count == 1)
            #expect(climb.startDistance < 100)
            #expect(abs(climb.length - 3_000) < 150)
            #expect(model.hasUnsavedChanges)
            // Undo has nothing to take back: doing it again does.
            #expect(model.undoName == nil)
            model.reverseTrack()
            same(try #require(model.track), before)
            #expect(model.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
        }

        /// The device gets what the window showed: the saved file, read again, is the same track
        /// with the same waypoints at the same places and the same climbs.
        @Test func savedTheWayTheWindowShowsIt() throws {
            let model = try opened()
            model.reverseTrack()
            model.saveNow()
            #expect(!model.hasUnsavedChanges)
            let read = try onDisk(model)
            same(read, try #require(model.track))
            #expect(read.waypoints.map(\.name) == model.waypoints.map(\.name))
            #expect(read.waypoints.map(\.distance) == model.waypoints.map(\.distance))
            let text = try String(contentsOf: try #require(model.fileURL), encoding: .utf8)
            #expect(text.contains("https://example.org/well"))
            let reopened = try opened(text)
            #expect(reopened.climbs.map(\.range) == model.climbs.map(\.range))
            #expect(reopened.descents.map(\.range) == model.descents.map(\.range))

            // Saved once, the file is the starting point: turning again and saving turns it back.
            model.reverseTrack()
            model.saveNow()
            same(try onDisk(model), try GPXLoader.load(url: try Fixture.file(Fixture.line())))
        }

        /// Saving in the background, as with autosave, writes the track turned too, once.
        @Test func savedInTheBackground() throws {
            let model = try opened()
            model.reverseTrack()
            model.saveInBackground()
            model.saveNow()  // waits for the one under way
            #expect(!model.hasUnsavedChanges)
            same(try onDisk(model), try #require(model.track))
            #expect(!model.reversedSinceSave)
        }

        /// What undoing brings back after the track was turned has its places along the track
        /// as it runs now.
        @Test func undoingAWaypointAfterTurning() throws {
            let model = try opened()
            model.deleteWaypoint(1)
            model.reverseTrack()
            model.undo()
            #expect(model.waypoints.map(\.name) == ["CP1 Mountain Pass", "Well"])
            let track = try #require(model.track)
            #expect(model.waypoints.compactMap(\.distance) == [track.points[30].distance, track.points[80].distance])
        }

        /// The share button hands on the file as saving would write it: turned.
        @Test func theSharedFileIsTurned() async throws {
            let model = try opened()
            model.reverseTrack()
            let url = try await SharedGPX.file(for: try #require(model.shared))
            same(try GPXLoader.load(url: url), try #require(model.track))
        }
    }
}
