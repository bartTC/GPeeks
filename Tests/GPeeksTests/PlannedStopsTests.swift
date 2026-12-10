import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct PlannedStopsTests {
        private func waypoint(_ id: Int, at distance: Double?, stop: Double?, hidden: Bool = false) -> Waypoint {
            Waypoint(
                id: id, name: "Stop", kind: .water, coordinate: CLLocationCoordinate2D(),
                distance: distance, stop: stop, hidden: hidden)
        }

        @Test func arrivalAtAStopIsBeforeItsPause() {
            let stops = PlannedStops([waypoint(1, at: 100, stop: 60), waypoint(2, at: 200, stop: 120)])
            #expect(stops.before(0) == 0)
            #expect(stops.before(100) == 0)
            #expect(stops.before(101) == 60)
            #expect(stops.before(200) == 60)
            #expect(stops.before(201) == 180)
        }

        @Test func colocatedHiddenAndOffTrackStopsKeepTheirMeaning() {
            let stops = PlannedStops([
                waypoint(1, at: 200, stop: 120), waypoint(2, at: 200, stop: 180),
                waypoint(3, at: 100, stop: 60, hidden: true), waypoint(4, at: nil, stop: 999),
                waypoint(5, at: 300, stop: nil),
            ])
            #expect(stops.before(100) == 0)
            #expect(stops.before(200) == 60)
            #expect(stops.before(201) == 360)
            #expect(stops.before(1_000) == 360)
        }

        @Test func theOrderOfTheWaypointListDoesNotChangeTheSum() {
            let waypoints = [
                waypoint(1, at: 300, stop: 120), waypoint(2, at: 100, stop: 60),
                waypoint(3, at: 200, stop: 30),
            ]
            let forward = PlannedStops(waypoints)
            let backward = PlannedStops(Array(waypoints.reversed()))
            #expect(forward.before(150) == 60)
            #expect(forward.before(201) == 90)
            #expect(forward.before(400) == 210)
            #expect(backward.before(201) == 90)
            #expect(backward.before(400) == 210)
        }

        @Test func aHiddenStopAtTheStartShiftsTheDaylightSpans() throws {
            let track = try GPXLoader.load(url: Fixture.file(Fixture.line()))
            let estimate = try #require(
                TimeEstimate(
                    track: track,
                    settings: .onFoot(
                        FootSettings(pace: 5, climbRate: 100_000, pauseMinutes: 0, fatigue: 0))))
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            let delayed = DaylightPlan(
                track: track, estimate: estimate, startDate: start,
                waypoints: [
                    waypoint(1, at: 0, stop: 12 * 3600, hidden: true), waypoint(2, at: nil, stop: 999 * 3600),
                ])
            let shifted = DaylightPlan(
                track: track, estimate: estimate, startDate: start.addingTimeInterval(12 * 3600), waypoints: [])
            #expect(!delayed.darkSpans.isEmpty)
            #expect(delayed.darkSpans.map(\.range) == shifted.darkSpans.map(\.range))
            #expect(delayed.darkSpans.map(\.isNight) == shifted.darkSpans.map(\.isNight))
        }

        @MainActor @Test func aStopAtTheFinishDoesNotChangeDaylightOrSunCrossings() throws {
            TestDefaults.pin()
            let track = try GPXLoader.load(url: FixtureFilesTests.url("waypoints/cutoffs-and-stops.gpx"))
            let estimate = try #require(
                TimeEstimate(
                    track: track,
                    settings: .onFoot(
                        FootSettings(pace: 5, climbRate: 100_000, pauseMinutes: 0, fatigue: 0))))
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            let baseline = DaylightPlan(track: track, estimate: estimate, startDate: start, waypoints: track.waypoints)
            let withStop = DaylightPlan(
                track: track, estimate: estimate, startDate: start,
                waypoints:
                    track.waypoints + [waypoint(999, at: track.totalDistance, stop: 48 * 3600)])
            #expect(!baseline.sunEvents.isEmpty)
            #expect(baseline.darkSpans.map(\.range) == withStop.darkSpans.map(\.range))
            #expect(baseline.darkSpans.map(\.isNight) == withStop.darkSpans.map(\.isNight))
            #expect(baseline.sunEvents.map(\.time) == withStop.sunEvents.map(\.time))
            #expect(baseline.sunEvents.map(\.rising) == withStop.sunEvents.map(\.rising))
        }

        @Test func aPlanWithoutStopsAddsNoTime() {
            let stops = PlannedStops([])
            #expect(stops.before(0) == 0)
            #expect(stops.before(1_000) == 0)
        }
    }
}
