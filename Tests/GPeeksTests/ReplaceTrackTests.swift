import AppKit
import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// Replace Track: the route of another file under the waypoints and settings of the open
    /// one. The open file is Fixture.line: 10 km due north along 13.2° E with "Brunnen" at km 2
    /// (waypoint 1, water, 100 m high) and "CP1 Passhöhe" at km 7 (waypoint 2, a checkpoint).
    @MainActor @Suite struct ReplaceTrackTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        private static let own = #"xmlns:gpeeks="urn:gpeeks:gpx:1""#

        /// The file with the new route: the line of Fixture.line, or what is changed about it.
        /// A point every 100 m; kilometres count from the southern end.
        private struct Route {
            /// The first and last point, in hundreds of metres from where the line starts.
            var from = 0
            var to = 100
            var lon = 13.2
            var heights = true
            /// From north to south.
            var reversed = false
            /// As <rte> and <rtept>, the way a route planner may write it.
            var asRoute = false
            var waypoints = ""
            /// What stands in <metadata> after the name.
            var metadata = ""

            var text: String {
                let tag = asRoute ? "rtept" : "trkpt"
                let indices = reversed ? Array((from...to).reversed()) : Array(from...to)
                let points = indices.map { index -> String in
                    let height = index <= 20 ? 100 : index <= 70 ? 100 + (index - 20) * 8 : 500 - (index - 70) * 5
                    let ele = heights ? "<ele>\(height)</ele>" : ""
                    return String(
                        format: "      <%@ lat=\"%.4f\" lon=\"%.4f\">%@</%@>\n", tag, 53.6 + Double(index) * 0.0009,
                        lon,
                        ele, tag)
                }.joined()
                let body =
                    asRoute
                    ? "  <rte>\n    <name>New</name>\n\(points)  </rte>\n"
                    : "  <trk>\n    <name>New</name>\n    <trkseg>\n\(points)    </trkseg>\n  </trk>\n"
                return """
                    <?xml version="1.0" encoding="UTF-8"?>
                    <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                      <metadata><name>New</name>\(metadata)</metadata>
                    \(waypoints)\(body)</gpx>

                    """
            }
        }

        /// A waypoint that many kilometres up the line and that many metres east of it.
        private static func wpt(
            km: Double, east: Double = 0, _ name: String, sym: String = "Water", inner: String = "", own: String? = nil
        ) -> String {
            var text = String(
                format: "  <wpt lat=\"%.6f\" lon=\"%.6f\">\n    <name>%@</name>\n", 53.6 + km * 0.009,
                13.2 + east / 65_900, name)
            text += inner + "    <sym>\(sym)</sym>\n"
            if let own { text += "    <extensions><gpeeks:waypoint \(Self.own) \(own)/></extensions>\n" }
            return text + "  </wpt>\n"
        }

        private func opened(_ text: String = Fixture.line()) throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(text))
            #expect(model.errorMessage == nil)
            _ = try #require(model.track)
            return model
        }

        /// Replaces the track of the model by that of a new file, and says where the file is.
        @discardableResult private func replace(_ model: ViewerModel, with route: Route) throws -> URL {
            let url = try Fixture.file(route.text, name: "new.gpx")
            model.replaceTrack(with: url)
            return url
        }

        private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

        /// Everything from the track or route on: what GPeeks must never touch.
        private func trackText(_ url: URL) throws -> Substring {
            let text = try text(url)
            return text[try #require(text.range(of: "<trk>") ?? text.range(of: "<rte>")).lowerBound...]
        }

        private func waypoint(_ model: ViewerModel, _ id: Int) throws -> Waypoint {
            try #require(model.waypoints.first { $0.id == id })
        }

        // MARK: The waypoints of the open file

        /// A1: the same road, drawn 26 m further east.
        @Test func theWaypointsAreKeptAndPutOntoTheNewRoute() throws {
            let model = try opened()
            let url = try replace(model, with: Route(lon: 13.2004))
            #expect(model.errorMessage == nil)
            #expect(model.notice == nil)
            #expect(model.fileURL == url)
            #expect(try #require(model.track).points[0].coordinate.longitude == 13.2004)
            #expect(model.waypoints.map(\.id) == [1, 2])
            #expect(model.waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            #expect(model.waypoints.map(\.kind) == [.water, .checkpoint])
            // They stay where they are; only how far along the route they are is worked out anew.
            #expect(model.waypoints.map(\.coordinate.longitude) == [13.2, 13.2])
            #expect(abs(try #require(model.waypoints[0].distance) - 2_000) < 60)
            #expect(abs(try #require(model.waypoints[1].distance) - 7_000) < 60)
            // The checkpoint had no height: it gets that of the route, the top of the climb.
            #expect(model.waypoints[1].elevation == 500)
            // They are not in the new file yet.
            #expect(model.hasUnsavedChanges)
        }

        /// A2
        @Test func whatWasSetForAWaypointIsKept() throws {
            let model = try opened()
            let cutoff = Date(timeIntervalSince1970: 1_800_000_000)
            model.binding(2, \.cutoff, default: nil).wrappedValue = cutoff
            model.binding(2, \.stop, default: nil).wrappedValue = 1_800
            model.binding(2, \.note, default: nil).wrappedValue = "Stempel an der Hütte"
            model.binding(1, \.stageEnd, default: nil).wrappedValue = true
            model.binding(1, \.kind, default: .other).wrappedValue = .shop
            try replace(model, with: Route(lon: 13.2004))
            let first = try waypoint(model, 1)
            let second = try waypoint(model, 2)
            #expect(second.cutoff == cutoff)
            #expect(second.stop == 1_800)
            #expect(second.note == "Stempel an der Hütte")
            #expect(first.stageEnd == true)
            #expect(first.kind == .shop)
            #expect(first.note == "Hinter der Kirche")
        }

        /// The notes on the route are the athlete's, as the waypoints are: they stay, whatever
        /// notes the file with the new route has, and are a change to save in it.
        @Test func theNotesAreKept() throws {
            let model = try opened(Fixture.line(waypoints: ""))
            model.setNotes("Ferry at 14:00")
            model.saveNow()
            let other = "<extensions><gpeeks:notes \(Self.own)>Those of the other file</gpeeks:notes></extensions>"
            let url = try replace(model, with: Route(lon: 13.2004, metadata: other))
            #expect(model.notes == "Ferry at 14:00")
            #expect(model.hasUnsavedChanges)
            model.saveNow()
            #expect(try GPXLoader.load(url: url).notes == "Ferry at 14:00")
        }

        /// A3
        @Test func aHiddenWaypointStaysHidden() throws {
            let model = try opened()
            model.setHidden(true) { $0.id == 1 }
            try replace(model, with: Route(lon: 13.2004))
            #expect(try waypoint(model, 1).hidden)
            #expect(try !waypoint(model, 2).hidden)
        }

        /// A4: the new route ends at km 5, two kilometres before the checkpoint.
        @Test func aWaypointTheNewRouteDoesNotReachIsKeptAndTold() throws {
            let model = try opened()
            try replace(model, with: Route(to: 50))
            #expect(model.waypoints.map(\.id) == [1, 2])
            #expect(abs(try #require(model.waypoints[0].distance) - 2_000) < 60)
            #expect(model.waypoints[1].distance == nil)
            #expect(model.waypoints[1].name == "CP1 Passhöhe")
            // One of the two is far from the route: the user is told to look at it.
            #expect(model.notice != nil)
        }

        /// A5: a hut 660 m east of the line, which the new route passes.
        @Test func aWaypointBesideTheOldRouteCanBeOnTheNewOne() throws {
            let model = try opened(Fixture.line(waypoints: Self.wpt(km: 4, east: 660, "Hütte", sym: "Lodging")))
            #expect(model.waypoints[0].distance == nil)
            try replace(model, with: Route(lon: 13.21))
            #expect(abs(try #require(model.waypoints[0].distance) - 4_000) < 60)
            #expect(model.notice == nil)
        }

        /// A6
        @Test func aWaypointKeepsItsHeightOnARouteWithoutHeights() throws {
            let model = try opened()
            #expect(model.waypoints[0].elevation == 100)
            try replace(model, with: Route(heights: false))
            #expect(try #require(model.track).hasElevation == false)
            #expect(model.waypoints[0].elevation == 100)
            #expect(model.waypoints[1].elevation == nil)
        }

        /// A7: taken from north to south, the checkpoint comes first.
        @Test func theWaypointsAreInTheOrderOfTheNewRoute() throws {
            let model = try opened()
            try replace(model, with: Route(reversed: true))
            #expect(model.waypoints.map(\.id) == [2, 1])
            #expect(abs(try #require(model.waypoints[0].distance) - 3_000) < 60)
            #expect(abs(try #require(model.waypoints[1].distance) - 8_000) < 60)
        }

        /// A8
        @Test func withoutWaypointsOnlyTheRouteChanges() throws {
            let model = try opened(Fixture.line(waypoints: ""))
            let url = try replace(model, with: Route(to: 50))
            #expect(model.fileURL == url)
            #expect(try #require(model.track).points.count == 51)
            #expect(model.waypoints.isEmpty)
            #expect(!model.hasUnsavedChanges)
        }

        // MARK: The waypoints of the new file

        /// B1
        @Test func theWaypointsOfTheNewFileAreAdded() throws {
            let model = try opened()
            try replace(
                model,
                with: Route(waypoints: Self.wpt(km: 4, "Laden", sym: "Shop") + Self.wpt(km: 9, "Hotel", sym: "Lodging"))
            )
            #expect(model.waypoints.map(\.name) == ["Brunnen", "Laden", "CP1 Passhöhe", "Hotel"])
            #expect(model.waypoints.map(\.id) == [1, 3, 2, 4])
            #expect(model.waypoints.map(\.kind) == [.water, .shop, .checkpoint, .lodging])
        }

        /// B2: the same name 22 m away is the same waypoint, and ours is the one that stays.
        @Test func aWaypointBothFilesHaveIsKeptOnce() throws {
            let model = try opened()
            let theirs = Self.wpt(
                km: 2.022, "Brunnen", own: #"kind="food" cutoff="2027-07-23T12:00:00+02:00""#)
            try replace(model, with: Route(waypoints: theirs))
            #expect(model.waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            #expect(model.waypoints.map(\.id) == [1, 2])
            #expect(model.waypoints[0].kind == .water)
            #expect(model.waypoints[0].cutoff == nil)
            #expect(model.waypoints[0].coordinate.latitude == 53.618)
        }

        /// B3
        @Test func theSameNameElsewhereIsAnotherWaypoint() throws {
            let model = try opened()
            try replace(model, with: Route(waypoints: Self.wpt(km: 5, "Brunnen")))
            #expect(model.waypoints.map(\.name) == ["Brunnen", "Brunnen", "CP1 Passhöhe"])
            #expect(model.waypoints.map(\.id) == [1, 3, 2])
        }

        /// B4
        @Test func anotherNameAtTheSamePlaceIsAnotherWaypoint() throws {
            let model = try opened()
            try replace(model, with: Route(waypoints: Self.wpt(km: 2, "Wasser")))
            #expect(Set(model.waypoints.map(\.name)) == ["Brunnen", "Wasser", "CP1 Passhöhe"])
            #expect(model.waypoints.count == 3)
        }

        /// B5: the new file was written by GPeeks too. Its waypoints come with all that
        /// GPeeks keeps of them, hidden ones included.
        @Test func aFileOfGPeeksBringsWhatWasSetForItsWaypoints() throws {
            let model = try opened()
            let waypoints =
                Self.wpt(km: 1, "CP0", sym: "Generic", own: #"kind="checkpoint" cutoff="2027-07-23T12:00:00+02:00""#)
                + Self.wpt(km: 4, "Mittag", sym: "Food", own: #"kind="food" stop="45""#)
                + Self.wpt(km: 9, "Quelle", own: #"kind="water" stage="true""#)
            let hidden =
                "<extensions><gpeeks:hidden \(Self.own) lat=\"53.654000\" lon=\"13.200000\" name=\"Versteckt\""
                + " desc=\"Nur für mich\" kind=\"lodging\"/></extensions>"
            try replace(model, with: Route(waypoints: waypoints, metadata: hidden))
            #expect(
                model.waypoints.map(\.name) == ["CP0", "Brunnen", "Mittag", "Versteckt", "CP1 Passhöhe", "Quelle"])
            #expect(Set(model.waypoints.map(\.id)).count == 6)
            let named = Dictionary(uniqueKeysWithValues: model.waypoints.map { ($0.name, $0) })
            #expect(named["CP0"]?.kind == .checkpoint)
            #expect(named["CP0"]?.cutoff == ISO8601DateFormatter().date(from: "2027-07-23T12:00:00+02:00"))
            #expect(named["Mittag"]?.stop == 2_700)
            #expect(named["Quelle"]?.stageEnd == true)
            #expect(named["Versteckt"]?.hidden == true)
            #expect(named["Versteckt"]?.kind == .lodging)
            #expect(named["Versteckt"]?.note == "Nur für mich")
            // Ours are as they were.
            #expect(named["Brunnen"]?.id == 1)
            #expect(named["CP1 Passhöhe"]?.id == 2)

            model.saveNow()
            #expect(model.errorMessage == nil)
            let read = try GPXLoader.load(url: try #require(model.fileURL))
            #expect(Fixture.told(read.waypoints) == Fixture.told(model.waypoints))
        }

        /// B7
        @Test func theNewFileCanBeARoute() throws {
            let model = try opened()
            try replace(model, with: Route(asRoute: true, waypoints: Self.wpt(km: 4, "Laden", sym: "Shop")))
            #expect(try #require(model.track).points.count == 101)
            #expect(model.waypoints.map(\.name) == ["Brunnen", "Laden", "CP1 Passhöhe"])
        }

        // MARK: Settings and the state of the file

        private static let theirSettings =
            "<extensions><gpeeks:settings \(own) start=\"2027-07-23T06:00:00+02:00\" daynight=\"true\""
            + " power=\"210\" mass=\"78.5\" bike=\"road\" maxspeed=\"60\" pause=\"10\" fatigue=\"2.5\"/></extensions>"

        private func withOurSettings(_ model: ViewerModel) -> FileSettings {
            var ours = model.fileSettings
            ours.start = Date(timeIntervalSince1970: 1_800_000_000)
            ours.dayNight = true
            ours.ride.power = 175
            model.fileSettings = ours
            return ours
        }

        /// C1
        @Test func ourSettingsGoIntoAFileWithoutAny() throws {
            let model = try opened(Fixture.line(waypoints: ""))
            let ours = withOurSettings(model)
            let url = try replace(model, with: Route())
            #expect(model.fileSettings == ours)
            // No waypoints were carried over, but the settings are not in the new file yet.
            #expect(model.hasUnsavedChanges)
            model.saveNow()
            #expect(try GPXLoader.load(url: url).settings == ours)
        }

        /// C2
        @Test func ourSettingsStayWhereTheNewFileHasItsOwn() throws {
            let model = try opened()
            let ours = withOurSettings(model)
            let route = Route(metadata: Self.theirSettings)
            #expect(try GPXLoader.load(url: Fixture.file(route.text)).settings?.ride.power == 210)
            let url = try replace(model, with: route)
            #expect(model.fileSettings == ours)
            #expect(model.hasUnsavedChanges)
            model.saveNow()
            #expect(try GPXLoader.load(url: url).settings == ours)
            #expect(try text(url).components(separatedBy: "<gpeeks:settings").count - 1 == 1)
        }

        /// C3
        @Test func theNewFileIsTheOpenOneAndNothingBeforeCanBeTakenBack() throws {
            let model = try opened()
            model.binding(1, \.name, default: "").wrappedValue = "Quelle"
            model.setZoom(2_000...6_000)
            #expect(model.undoName != nil)
            let url = try replace(model, with: Route(lon: 13.2004))
            #expect(model.fileURL == url)
            #expect(model.undoName == nil)
            #expect(model.redoName == nil)
            #expect(model.zoom == nil)
            // The change made before is not lost with the history.
            #expect(model.waypoints[0].name == "Quelle")
        }

        /// C4: heights fetched for the old route are not those of the new one.
        @Test func heightsFetchedForTheOldRouteAreNotWrittenIntoTheNewFile() async throws {
            let model = try opened(
                Fixture.line().replacingOccurrences(of: "<ele>[0-9]+</ele>", with: "", options: .regularExpression))
            model.heightSource = { places, _, _ in places.indices.map { 1000 + Double($0) } }
            model.loadElevation()
            await model.elevationTask?.value
            #expect(try #require(model.track).maxElevation == 1100)

            let url = try replace(model, with: Route())
            let before = try trackText(url)
            #expect(try #require(model.track).maxElevation == 500)
            model.saveNow()
            #expect(model.errorMessage == nil)
            #expect(try trackText(url) == before)
        }

        // MARK: After saving

        /// D1 and D3
        @Test func savingWritesTheWaypointsIntoTheNewFileOnly() throws {
            let model = try opened()
            let old = try #require(model.fileURL)
            let oldText = try text(old)
            let url = try replace(model, with: Route(lon: 13.2004))
            let before = try trackText(url)
            model.saveNow()
            #expect(model.errorMessage == nil)
            #expect(!model.hasUnsavedChanges)
            let read = try GPXLoader.load(url: url)
            #expect(read.waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            #expect(Fixture.told(read.waypoints) == Fixture.told(model.waypoints))
            #expect(try trackText(url) == before)
            #expect(try text(old) == oldText)
        }

        /// D2: the waypoints of the new file are its own <wpt> elements, which keep what
        /// another program wrote into them.
        @Test func savingKeepsWhatOthersWroteAboutTheWaypointsOfTheNewFile() throws {
            let model = try opened()
            let theirs = Self.wpt(
                km: 4, "Laden", sym: "Shop",
                inner: "    <time>2026-06-01T08:00:00Z</time>\n"
                    + "    <link href=\"https://example.org/laden\"><text>Foto</text></link>\n")
            let url = try replace(model, with: Route(waypoints: theirs))
            model.saveNow()
            let written = try text(url)
            #expect(written.components(separatedBy: "<wpt ").count - 1 == 3)
            #expect(written.contains("<time>2026-06-01T08:00:00Z</time>"))
            #expect(written.contains(#"<link href="https://example.org/laden"><text>Foto</text></link>"#))
            #expect(try GPXLoader.load(url: url).waypoints.map(\.name) == ["Brunnen", "Laden", "CP1 Passhöhe"])
            // And saving again changes nothing more.
            model.binding(1, \.name, default: "").wrappedValue = "Brunnen 2"
            model.binding(1, \.name, default: "").wrappedValue = "Brunnen"
            model.saveNow()
            #expect(try text(url) == written)
        }

        // MARK: The files in Fixtures/replace

        /// planned.gpx in a folder of the test's own, so that saving does not write into Fixtures.
        private func planned() throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(text(FixtureFilesTests.url("replace/planned.gpx"))))
            #expect(model.waypoints.map(\.name) == ["Water", "Lunch", "CP1", "Hotel"])
            return model
        }

        private func copy(_ name: String) throws -> URL {
            try Fixture.file(text(FixtureFilesTests.url("replace/" + name)), name: name)
        }

        @Test func theFixturesAreWhatTheirDescriptionsSay() throws {
            var model = try planned()
            let start = try #require(model.fileSettings.start)
            let cutoff = ISO8601DateFormatter().date(from: "2027-07-23T12:00:00+02:00")

            model.replaceTrack(with: try copy("moved-30m.gpx"))
            #expect(model.waypoints.map(\.name) == ["Water", "Lunch", "CP1", "Hotel"])
            #expect(model.waypoints.map(\.stop) == [nil, 2_700, nil, nil])
            #expect(model.waypoints[2].cutoff == cutoff)
            #expect(model.waypoints.map(\.hidden) == [false, false, false, true])
            #expect(model.fileSettings.start == start)
            #expect(model.notice == nil)

            model = try planned()
            model.replaceTrack(with: try copy("shortened-5km.gpx"))
            #expect(model.waypoints.map(\.name) == ["Water", "Lunch", "CP1", "Hotel"])
            #expect(model.waypoints.map { $0.distance == nil } == [false, false, true, true])
            #expect(model.notice != nil)

            model = try planned()
            model.replaceTrack(with: try copy("no-elevation.gpx"))
            #expect(model.waypoints[0].elevation == 100)

            model = try planned()
            model.replaceTrack(with: try copy("with-waypoints.gpx"))
            #expect(model.waypoints.filter { $0.name == "Water" }.count == 1)
            #expect(model.waypoints.first?.kind == .water)
            #expect(Set(model.waypoints.map(\.name)) == ["Water", "Lunch", "Shop", "CP1", "Top", "Hotel"])

            model = try planned()
            model.replaceTrack(with: try copy("other-gpeeks-file.gpx"))
            #expect(model.waypoints.map(\.name) == ["CP0", "Water", "Lunch", "CP1", "Night", "Hotel"])
            #expect(model.waypoints[0].cutoff == ISO8601DateFormatter().date(from: "2027-07-23T08:00:00+02:00"))
            #expect(model.waypoints[4].stop == 21_600)
            #expect(model.fileSettings.start == start)
            #expect(model.fileSettings.ride.power == 150)
        }

        // MARK: Files that cannot take the place

        /// E1
        @Test func aFileThatCannotBeReadChangesNothing() throws {
            let model = try opened()
            let old = try #require(model.fileURL)
            model.replaceTrack(with: try Fixture.file("<gpx><trk>", name: "new.gpx"))
            #expect(model.errorMessage != nil)
            #expect(model.fileURL == old)
            #expect(try #require(model.track).points.count == 101)
            #expect(model.waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            #expect(!model.hasUnsavedChanges)
        }

        /// E2
        @Test func aFileOpenInAnotherWindowChangesNothing() throws {
            let model = try opened()
            let old = try #require(model.fileURL)
            let other = try opened(Route(to: 50).text)
            model.replaceTrack(with: try #require(other.fileURL))
            #expect(model.errorMessage != nil)
            #expect(model.fileURL == old)
            #expect(try #require(model.track).points.count == 101)
            #expect(model.waypoints.count == 2)
        }
    }
}
