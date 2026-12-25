import AppKit
import Testing

@testable import GPeeks

extension AllTests {
    @MainActor @Suite struct KnownIssuesTests {
        /// Compare the same ride with and without eight hours of sleep at the foot of the climb.
        /// In this example the rider regains some power overnight, so the climb should take less
        /// riding time. The full eight hours still count towards elapsed time.
        ///
        /// GPeeks calculates fatigue from cumulative riding time and adds stops afterwards.
        /// Both plans therefore start the climb at the same reduced power. On a multi-day ride
        /// this can make later stages look too slow. The known failure keeps that limitation
        /// visible and flags when the estimate starts giving different results for these plans.
        ///
        /// A waypoint could let the rider specify how much accumulated fatigue to clear.
        /// For now the plan records only the stop's duration. That tells us neither whether the
        /// rider slept nor how much power they regained. Automatically granting recovery after
        /// eight hours would also give that benefit to a rider who spent the night waiting for repairs.
        @Test func aRiderWhoRecoversOvernightNeedsLessRidingTime() throws {
            TestDefaults.pin()
            _ = NSApplication.shared
            let remembered = RideSettings.lastUsed
            defer { remembered.store() }
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let finish = try #require(model.track).totalDistance
            model.fileSettings.ride = RideSettings(
                power: 200, mass: 90, bike: .gravel, maxSpeed: 45, pauseMinutes: 0, fatigue: 1)
            let continuous = try #require(model.estimate).movingTime

            let sleep = 8.0 * 3600
            model.binding(1, \.stop, default: nil).wrappedValue = sleep
            let riding = try #require(model.estimate).movingTime
            let elapsed = try #require(model.elapsed(at: finish))
            #expect(abs(elapsed - riding - sleep) < 1e-6)
            #expect(riding <= continuous)
            withKnownIssue("The estimate carries all fatigue into the climb after sleep") {
                #expect(riding < continuous)
            }
        }
    }
}
