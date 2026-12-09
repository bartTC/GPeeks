import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct TimeEstimateTests {
        /// Fixed, so that what was last set in the app does not change a result.
        static let rider = RideSettings(power: 150, mass: 90, bike: .gravel, maxSpeed: 45, pauseMinutes: 0, fatigue: 0)

        /// 5 km/h on the flat and nothing else: no breaks, no fatigue, and no limit to the
        /// height gained in an hour that could be reached.
        static let hiker = FootSettings(pace: 5, climbRate: 100_000, pauseMinutes: 0, fatigue: 0)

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

        /// Tobler's function as a share of the speed on the flat: e^(−3.5 · |slope + 0.05|) / e^(−0.175).
        @Test func speedOnFootByGradient() {
            func kmh(_ grade: Double, _ settings: FootSettings = Self.hiker, surface: SurfaceKind = .unknown) -> Double
            {
                TimeEstimate.speed(grade: grade, settings: settings, surface: surface) * 3.6
            }
            // On the flat it is the speed of the settings.
            #expect(abs(kmh(0) - 5) < 1e-9)
            // Fastest at 5 % downhill: 5 · e^0.175 = 5.956 km/h.
            #expect(abs(kmh(-5) - 5.956) < 0.001)
            #expect(kmh(-4) < kmh(-5))
            #expect(kmh(-6) < kmh(-5))
            // 10 % up and 20 % down are equally far from the easiest gradient: 5 · e^(−0.35) = 3.523 km/h.
            #expect(abs(kmh(10) - 3.523) < 0.001)
            #expect(abs(kmh(-20) - 3.523) < 0.001)
            // Twice as fast on the flat is twice as fast everywhere.
            var runner = Self.hiker
            runner.pace = 10
            #expect(abs(kmh(10, runner) - 2 * kmh(10)) < 1e-9)
            // Dirt takes a tenth, gravel a twentieth, firm ground nothing.
            #expect(abs(kmh(0, surface: .natural) - 4.5) < 1e-9)
            #expect(abs(kmh(0, surface: .gravel) - 4.75) < 1e-9)
            #expect(kmh(0, surface: .compacted) == kmh(0, surface: .asphalt))
            // The walker's own correction is added last.
            var corrected = Self.hiker
            corrected.offset = -0.5
            #expect(abs(kmh(10, corrected) - 3.023) < 0.001)
            // A wall: 5 · e^(−3.5) = 0.15 km/h, but nobody is slower than 0.9 km/h.
            #expect(abs(kmh(100) - 0.9) < 1e-9)
        }

        /// The line on foot at 5 km/h: 2 km flat take 1440 s, 5 km at 8 % (3.779 km/h) 4763 s,
        /// 3 km at −5 % (5.956 km/h) 1813 s.
        @Test func timeOnFootAlongTheTrack() throws {
            let track = try track()
            let estimate = try #require(TimeEstimate(track: track, settings: .onFoot(Self.hiker)))
            #expect(abs(estimate.ridingTime - 8016.5) / 8016.5 < 0.03)
            #expect(abs(estimate.ridingTime(in: 0...1_000) - 720) < 1)

            // Ten minutes of breaks an hour add a sixth to the time since the start.
            var resting = Self.hiker
            resting.pauseMinutes = 10
            let rested = try #require(TimeEstimate(track: track, settings: .onFoot(resting)))
            #expect(rested.ridingTime == estimate.ridingTime)
            #expect(abs(rested.elapsedTime(at: track.totalDistance) - estimate.ridingTime * 7 / 6) < 1e-6)

            // The speed fades with the hours: the first kilometre is as before, the whole takes longer.
            var tiring = Self.hiker
            tiring.fatigue = 10
            let tired = try #require(TimeEstimate(track: track, settings: .onFoot(tiring)))
            #expect(tired.ridingTime > estimate.ridingTime)
            // It does not fade below 60 %: however fast one tires, the whole takes at most 1/0.6 as long.
            tiring.fatigue = 1_000
            let spent = try #require(TimeEstimate(track: track, settings: .onFoot(tiring)))
            #expect(spent.ridingTime < estimate.ridingTime / 0.6)
            #expect(spent.ridingTime > estimate.ridingTime / 0.6 * 0.95)
        }

        /// Uphill nobody gains more height in an hour than the settings say: at 300 m an hour a
        /// stretch at 20 % is walked at 1.5 km/h, whatever the curve gives.
        @Test func theHeightGainedInAnHourHasALimit() throws {
            var hiker = Self.hiker
            hiker.climbRate = 300
            func kmh(_ grade: Double, share: Double = 1) -> Double {
                TimeEstimate.speed(grade: grade, settings: hiker, share: share) * 3.6
            }
            // The curve gives 2.48 km/h at 20 %, which would be 497 m an hour, and 3.52 km/h
            // at 10 %, 352 m an hour: both are held back.
            #expect(abs(kmh(20) - 1.5) < 1e-9)
            #expect(abs(kmh(10) - 3.0) < 1e-9)
            // At 5 % the curve's 4.20 km/h are 210 m an hour: no limit.
            #expect(abs(kmh(5) - 4.197) < 0.001)
            // Down and on the flat there is none either.
            #expect(abs(kmh(-20) - 3.523) < 0.001)
            #expect(abs(kmh(0) - 5) < 1e-9)
            // Tired to four fifths, the limit is four fifths too: 240 m an hour.
            #expect(abs(kmh(20, share: 0.8) - 1.2) < 1e-9)

            // The line: its 5 km at 8 % would be 302 m an hour and are held to 300, 3.75 km/h
            // and 4800 s; with the 1440 s of the flat and the 1813 s down that is 8053 s.
            let estimate = try #require(TimeEstimate(track: try track(), settings: .onFoot(hiker)))
            #expect(abs(estimate.ridingTime - 8053) / 8053 < 0.03)
            let free = try #require(TimeEstimate(track: try track(), settings: .onFoot(Self.hiker)))
            #expect(estimate.ridingTime > free.ridingTime)
        }

        /// A runner's speed on the flat is typed and shown as a pace.
        @Test func paceAsText() {
            #expect(Format.paceText(360) == "6:00")
            #expect(Format.paceText(330) == "5:30")
            #expect(Format.paceText(604.6) == "10:05")
            #expect(Format.paceSeconds("5:30") == 330)
            #expect(Format.paceSeconds(" 6 ") == 360)
            #expect(Format.paceSeconds("5,5") == 330)
            #expect(Format.paceSeconds("4.25") == 255)
            #expect(Format.paceSeconds("0:45") == 45)
            for nothing in ["", "fast", "5:75", "0", "0:00", "-5", "1:2:3"] {
                #expect(Format.paceSeconds(nothing) == nil)
            }
            // 10 km/h are 6:00 min/km.
            #expect(Format.pace(10 / 3.6) == "6:00 min/km")
            #expect(
                PaceSettings.onFoot(FootSettings(pace: 10, climbRate: 600, pauseMinutes: 0, fatigue: 0, offset: -1))
                    .flatSpeed == 10
                    / 3.6)
        }

        @Test func checkedSettingsOnFoot() {
            let broken = FootSettings(pace: 0, climbRate: -100, pauseMinutes: -5, fatigue: -1, offset: -1)
            #expect(
                broken.checked(for: .hiking)
                    == FootSettings(pace: 4.5, climbRate: 300, pauseMinutes: 0, fatigue: 0, offset: -1))
            #expect(broken.checked(for: .running).pace == 10)
            #expect(broken.checked(for: .running).climbRate == 600)
        }

        /// The estimate runs on the settings of the route's sport, and each sport keeps its own.
        @Test func settingsOfTheSport() {
            var settings = FileSettings(
                start: nil, dayNight: false, ride: Self.rider, hiking: Self.hiker,
                running: FootSettings(pace: 9, climbRate: 600, pauseMinutes: 0, fatigue: 0))
            #expect(settings.pace == .cycling(Self.rider))
            settings.sport = .hiking
            #expect(settings.pace == .onFoot(Self.hiker))
            settings.foot.pace = 4
            #expect(settings.hiking.pace == 4)
            settings.sport = .running
            #expect(settings.foot.pace == 9)
            settings.foot.pace = 11
            #expect(settings.running.pace == 11)
            #expect(settings.hiking.pace == 4)
            settings.sport = .cycling
            #expect(settings.pace == .cycling(Self.rider))
            #expect(Sport.cycling.movingTime != Sport.hiking.movingTime)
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
