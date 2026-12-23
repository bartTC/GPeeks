import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct DaylightPlanTests {
        /// The same flat course as the Companion timeline test. Staying within 0.01° of
        /// Tromsø keeps dawn near 08:31 UTC and nightfall near 12:53 UTC. At 10 km/h,
        /// two minutes allow for the change of latitude and rounding to 100 m stretches.
        @Test func polarTwilightWithoutSunrise() throws {
            let points = (0...100).map { index in
                #"<trkpt lat="\#(index.isMultiple(of: 2) ? 69.65 : 69.66)" lon="18.96"><ele>0</ele></trkpt>"#
            }.joined()
            let track = try GPXLoader.load(
                url: Fixture.file(#"<gpx version="1.1"><trk><trkseg>\#(points)</trkseg></trk></gpx>"#))
            let settings = FootSettings(pace: 10, climbRate: 600, pauseMinutes: 0, fatigue: 0)
            let estimate = try #require(TimeEstimate(track: track, settings: .onFoot(settings)))
            let start = try Date("2027-12-21T04:00:00Z", strategy: .iso8601)
            let plan = DaylightPlan(track: track, estimate: estimate, startDate: start, waypoints: [])
            #expect(plan.sunEvents.isEmpty)
            #expect(plan.darkSpans.map(\.isNight) == [true, false, true])
            let twilight = try #require(plan.darkSpans.first { !$0.isNight })
            let dawn = estimate.elapsedTime(at: twilight.range.lowerBound) / 60
            let nightfall = estimate.elapsedTime(at: twilight.range.upperBound) / 60
            #expect(abs(dawn - (4 * 60 + 31)) < 2)
            #expect(abs(nightfall - (8 * 60 + 53)) < 2)
        }
    }
}
