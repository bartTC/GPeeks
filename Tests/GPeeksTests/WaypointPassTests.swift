import AppKit
import Testing

@testable import GPeeks

extension AllTests {
    @MainActor @Suite struct WaypointPassTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        // One hundredth of a degree at the equator is 1111.949 m.
        private let route = """
            <gpx><trk><trkseg>
            <trkpt lat="0" lon="0"/><trkpt lat="0" lon="0.01"/><trkpt lat="0" lon="0.02"/>
            <trkpt lat="0" lon="0.01"/><trkpt lat="0" lon="0"/>
            </trkseg></trk></gpx>
            """

        @Test func profileSelectionSurvivesSavingAndReopening() throws {
            let url = try Fixture.file(route)
            let model = ViewerModel()
            model.open(url: url)
            model.profileMenuIndex = 3
            model.addWaypointFromProfile(kind: .food)
            #expect(abs(try #require(model.waypoints.first?.distance) - 3335.848) < 0.001)
            model.saveNow()
            let reopened = try GPXLoader.load(url: url)
            #expect(abs(try #require(reopened.waypoints.first?.distance) - 3335.848) < 0.001)
            #expect(reopened.requirements == GPXRequirements(reader: 2, writer: 2))
        }

        @Test func choosingAVisitForAMapWaypointAndMovingItAgain() throws {
            let url = try Fixture.file(route)
            let model = ViewerModel()
            model.open(url: url)
            let track = try #require(model.track)
            let place = track.points[1].coordinate
            model.addWaypoint(at: place, kind: .food)
            let visits = GPXLoader.visits(to: place, along: track.points)
            #expect(visits.map { Int($0.distance.rounded()) } == [1112, 3336])
            let second = try #require(visits.last)
            model.choosePass(second, for: 1)
            model.saveNow()
            #expect(try GPXLoader.load(url: url).waypoints.first?.distance == second.distance)
            model.moveWaypoint(1, to: track.points[2].coordinate)
            model.saveNow()
            let moved = try GPXLoader.load(url: url)
            #expect(moved.requirements == GPXRequirements(reader: 1, writer: 1))
            #expect(moved.waypoints.first?.distance == track.points[2].distance)
        }

        @Test(arguments: ["", "NaN", "inf", "-1", "99999", "2223.90", "3336.1", "0x1.a0fb333333333p+11"])
        func invalidOrStalePositionFallsBackToFirstVisit(_ field: String) throws {
            let point = """
                <wpt lat="0" lon="0.01"><extensions>
                <g:waypoint xmlns:g="urn:gpeeks:gpx:1" distance="\(field)"/>
                </extensions></wpt>
                """
            let url = try Fixture.file(route.replacingOccurrences(of: "<trk>", with: point + "<trk>"))
            let loaded = try GPXLoader.load(url: url)
            #expect(loaded.waypoints.first?.distance == loaded.points[1].distance)
            #expect(loaded.waypoints.first?.hasSelectedDistance == false)
        }

        @Test func startOfNextSegmentSharesDistanceButNotCoordinates() throws {
            let gap = """
                </trkseg><trkseg><trkpt lat="0" lon="1"/><trkpt lat="0" lon="1.01"/>
                """
            let url = try Fixture.file(route.replacingOccurrences(of: "</trkseg>", with: gap + "</trkseg>"))
            let model = ViewerModel()
            model.open(url: url)
            model.profileMenuIndex = 5
            model.addWaypointFromProfile(kind: .water)
            model.saveNow()
            let reopened = try GPXLoader.load(url: url)
            #expect(reopened.waypoints.first?.selectedDistance == reopened.points[5].distance)
            #expect(reopened.waypoints.first?.coordinate.longitude == 1)
        }

        @Test func hiddenStopBetweenPointsKeepsItsPassWhenReversed() throws {
            let url = try Fixture.file(route)
            let model = ViewerModel()
            model.open(url: url)
            model.addWaypoints([.init(kind: .food, distance: 3000, stop: 600, hidden: true)])
            model.saveNow()
            let hidden = try GPXLoader.load(url: url)
            #expect(hidden.waypoints.first?.distance == 3000)
            model.reverseTrack()
            model.saveNow()
            let reversed = try GPXLoader.load(url: url)
            #expect(reversed.waypoints.first?.distance == 1447.80)
        }
    }
}
