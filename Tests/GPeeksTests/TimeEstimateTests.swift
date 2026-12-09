import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct TimeEstimateTests {
        /// Fixed, so that what was last set in the app does not change a result.
        static let rider = RideSettings(power: 150, mass: 90, bike: .gravel, maxSpeed: 45, pauseMinutes: 0, fatigue: 0)

        private func track() throws -> GPXTrack {
            try GPXLoader.load(url: Fixture.file(Fixture.line()))
        }

        @Test func speedByGradient() {
            let flat = TimeEstimate.speed(grade: 0, settings: Self.rider) * 3.6
            let up = TimeEstimate.speed(grade: 8, settings: Self.rider) * 3.6
            let down = TimeEstimate.speed(grade: -4, settings: Self.rider) * 3.6
            // 150 W on a gravel bike are somewhat over 20 km/h on the flat; 8 % at 90 kg are walking pace.
            #expect((18...30).contains(flat))
            #expect((5...9).contains(up))
            #expect(down > flat)
            #expect(down <= 45.0001)
        }

        @Test func whatMakesTheRiderFaster() {
            var strong = Self.rider
            strong.power = 250
            var heavy = Self.rider
            heavy.mass = 110
            var road = Self.rider
            road.bike = .road
            var pushed = Self.rider
            pushed.offset = 2
            let base = TimeEstimate.speed(grade: 5, settings: Self.rider)
            #expect(TimeEstimate.speed(grade: 5, settings: strong) > base)
            #expect(TimeEstimate.speed(grade: 5, settings: heavy) < base)
            #expect(TimeEstimate.speed(grade: 0, settings: road) > TimeEstimate.speed(grade: 0, settings: Self.rider))
            #expect(abs(TimeEstimate.speed(grade: 5, settings: pushed) - base - 2 / 3.6) < 1e-9)
            #expect(
                TimeEstimate.speed(grade: 0, settings: Self.rider, surface: .gravel)
                    < TimeEstimate.speed(grade: 0, settings: Self.rider, surface: .asphalt))
        }

        @Test func timeAlongTheTrack() throws {
            let track = try track()
            let estimate = try #require(TimeEstimate(track: track, settings: Self.rider))
            let total = estimate.ridingTime
            #expect(estimate.ridingTime(at: 0) == 0)
            #expect(abs(estimate.ridingTime(at: track.totalDistance) - total) < 1e-6)
            #expect(
                abs(estimate.ridingTime(in: 0...4_000) + estimate.ridingTime(in: 4_000...track.totalDistance) - total)
                    < 1e-6)
            // The 5 km of the climb take longer than the 5 km around it.
            let climb = estimate.ridingTime(in: 2_000...7_000)
            #expect(climb > total - climb)
            // Each part by its own speed: flat, up, down.
            let expected =
                2_000 / TimeEstimate.speed(grade: 0, settings: Self.rider)
                + 5_000 / TimeEstimate.speed(grade: 8, settings: Self.rider)
                + 3_000 / TimeEstimate.speed(grade: -5, settings: Self.rider)
            #expect(abs(total - expected) / expected < 0.03)
        }

        @Test func pausesAndFatigue() throws {
            let track = try track()
            let fresh = try #require(TimeEstimate(track: track, settings: Self.rider))
            var resting = Self.rider
            resting.pauseMinutes = 10
            let rested = try #require(TimeEstimate(track: track, settings: resting))
            #expect(rested.ridingTime == fresh.ridingTime)
            #expect(abs(rested.elapsedTime(at: track.totalDistance) - fresh.ridingTime * 7 / 6) < 1e-6)
            var tiring = Self.rider
            tiring.fatigue = 5
            #expect(try #require(TimeEstimate(track: track, settings: tiring)).ridingTime > fresh.ridingTime)
        }

        @Test func checkedSettings() {
            let broken = RideSettings(power: 0, mass: -1, bike: .road, maxSpeed: 0, pauseMinutes: -5, fatigue: -1)
            let checked = broken.checked
            #expect(checked.power == RideSettings.defaultPower)
            #expect(checked.mass == RideSettings.defaultMass)
            #expect(checked.maxSpeed == RideSettings.defaultMaxSpeed)
            #expect(checked.pauseMinutes == 0)
            #expect(checked.fatigue == 0)
        }
    }
}
