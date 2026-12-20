import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// What GPeeks works out for a route, for an assistant to plan with: the rows of RouteInfo as
    /// the tools of MCPTools give them, all of a route together.
    /// The numbers are those of Fixture.line: 10 km north, 2 km flat at 100 m, 5 km up at 8 %
    /// to 500 m, 3 km down at 5 % to 350 m; a point every 0.0009°, about 100 m.
    @MainActor @Suite struct RouteInfoTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        private func opened(_ text: String = Fixture.line()) throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(text))
            _ = try #require(model.track)
            return model
        }

        /// What each of the tools that read a route says of it, as its text.
        private func said(_ model: ViewerModel) throws -> [String] {
            let route = try #require(MCPTools.routeID(of: model))
            let tools: [(String, [String: Any])] = [
                ("get_overview", [:]), ("get_profile", [:]), ("get_waypoints", [:]), ("get_stages", [:]),
                ("get_climbs", [:]), ("get_climbs", ["descents": true]), ("get_daylight", [:]), ("get_surface", [:]),
            ]
            return try tools.map { tool, more in
                try MCPTools.call(
                    tool, arguments: more.merging(["route": route]) { first, _ in first }, models: [model])
            }
        }

        /// All of it as one object: the keys of every answer together.
        private func info(_ model: ViewerModel) throws -> [String: Any] {
            var all: [String: Any] = [:]
            for text in try said(model) {
                let object = try JSONSerialization.jsonObject(with: Data(text.utf8))
                all.merge(try #require(object as? [String: Any])) { _, later in later }
            }
            return all
        }

        private func list(_ info: [String: Any], _ key: String) throws -> [[String: Any]] {
            try #require(info[key] as? [[String: Any]])
        }

        private func number(_ object: [String: Any], _ key: String) throws -> Double {
            try #require((object[key] as? NSNumber)?.doubleValue)
        }

        private func date(_ object: [String: Any], _ key: String) throws -> Date {
            let text = try #require(object[key] as? String)
            return try #require(ISO8601DateFormatter().date(from: text))
        }

        private func berlin(_ text: String) throws -> Date {
            try #require(ISO8601DateFormatter().date(from: text))
        }

        @Test func theRouteAsItIs() throws {
            let model = try opened()
            let info = try info(model)
            let totals = try #require(info["totals"] as? [String: Any])
            #expect(abs(try number(totals, "km") - 10.0) < 0.05)
            #expect(try number(totals, "ascent_m") == 400)
            #expect(try number(totals, "descent_m") == 150)
            #expect(try number(totals, "min_ele_m") == 100)
            #expect(try number(totals, "max_ele_m") == 500)
            #expect(info["time_zone"] as? String == "Europe/Berlin")
            #expect(info["surface_known"] as? Bool == false)

            // Every kilometre and the finish, about 7 m after the tenth.
            let profile = try list(info, "profile")
            #expect(profile.count == 12)
            #expect(try number(profile[0], "ele_m") == 100)
            #expect(try number(profile[5], "km") == 5)
            #expect(try number(profile[5], "ele_m") == 340)  // 30 points up at 8 m each
            #expect(try number(profile[11], "ele_m") == 350)
            #expect(try number(profile[0], "moving_s") == 0)
            // Moving time only grows.
            let moving = try profile.map { try number($0, "moving_s") }
            #expect(moving == moving.sorted())
            #expect(moving.last == (try number(totals, "moving_s")))

            let points = try list(info, "waypoints")
            #expect(points.map { $0["name"] as? String } == ["Well", "CP1 Mountain Pass"])
            #expect(points.map { $0["kind"] as? String } == ["water", "checkpoint"])
            #expect(abs(try number(points[0], "km") - 2.0) < 0.05)
            #expect(abs(try number(points[1], "km") - 7.0) < 0.05)
            #expect(points.map { $0["ends_stage"] as? Bool } == [false, true])

            // The checkpoint ends the first stage; the finish the second.
            let stages = try list(info, "stages")
            #expect(stages.map { $0["end"] as? String } == ["CP1 Mountain Pass", "finish"])
            #expect(try number(stages[0], "ascent_m") == 400)
            #expect(try number(stages[1], "descent_m") == 150)

            let climbs = try list(info, "climbs")
            #expect(climbs.count == 1)
            #expect(try number(climbs[0], "gain_m") == 400)
            #expect(abs(try number(climbs[0], "grade") - 8) < 0.2)
            #expect(try list(info, "descents").count == 1)

            // Without a start there is no time of day anywhere, and no night.
            let text = try said(model).joined(separator: "\n")
            for key in ["arrival", "departure", "finish", "at_start", "at_end", "start", "night_moving_s"] {
                #expect(!text.contains("\"\(key)\":"))
            }
            #expect(try list(info, "dark").isEmpty)
            #expect(try list(info, "sun").isEmpty)
            // The settings the estimate ran on, by the names of the GPX file's element.
            let settings = try #require(info["settings"] as? [String: Any])
            #expect(settings["sport"] as? String == "cycling")
            #expect(settings["power"] is NSNumber)
            #expect(settings["daynight"] as? Bool == false)
        }

        /// What an assistant relies on to plan stops without GPeeks: the time since the start is
        /// the moving time times one plus the breaks per hour over 60, and the stops before.
        @Test func timesFollowFromMovingTimeBreaksAndStops() throws {
            let model = try opened()
            let start = try berlin("2027-07-23T06:00:00+02:00")
            model.fileSettings.start = start
            // The model keeps the athlete's settings as those used last: what this sets goes back
            // after, or the tests that follow would run with it.
            let before = model.fileSettings.ride
            defer { model.fileSettings.ride = before }
            model.fileSettings.ride.pauseMinutes = 6
            let well = try #require(model.waypoints.first { $0.name == "Well" }).id
            let checkpoint = try #require(model.waypoints.first { $0.name == "CP1 Mountain Pass" }).id
            model.binding(well, \.stop, default: nil).wrappedValue = 1800
            model.binding(checkpoint, \.cutoff, default: nil).wrappedValue = start.addingTimeInterval(3 * 3600)
            let info = try info(model)

            let totals = try #require(info["totals"] as? [String: Any])
            let moving = try number(totals, "moving_s")
            #expect(abs(try number(totals, "breaks_s") - moving * 0.1) <= 1)
            #expect(try number(totals, "stops_s") == 1800)
            #expect(abs(try number(totals, "elapsed_s") - (moving * 1.1 + 1800)) <= 1)
            #expect(abs(try date(totals, "finish").timeIntervalSince(start) - (moving * 1.1 + 1800)) <= 1)

            let points = try list(info, "waypoints")
            // At the fountain the stop is still to come; it is in the time at the checkpoint.
            let atFountain = try number(points[0], "elapsed_s")
            #expect(abs(try date(points[0], "arrival").timeIntervalSince(start) - atFountain) <= 1)
            #expect(try number(points[0], "stop_s") == 1800)
            #expect(try date(points[0], "departure").timeIntervalSince(try date(points[0], "arrival")) == 1800)
            let atCheckpoint = try number(points[1], "elapsed_s")
            #expect(atCheckpoint > atFountain + 1800)
            // Three hours to the cut-off, less the time on the road.
            #expect(abs(try number(points[1], "reserve_s") - (3 * 3600 - atCheckpoint)) <= 1)
            #expect(points[1]["reserve"] as? String == "ok")
            #expect(try date(points[1], "cutoff") == start.addingTimeInterval(3 * 3600))

            let settings = try #require(info["settings"] as? [String: Any])
            #expect(settings["start"] as? String == "2027-07-23T06:00:00+02:00")
            #expect(try number(settings, "pause") == 6)
            #expect(totals["cutoff"] == nil)
            #expect(totals["reserve_s"] == nil)
        }

        /// The finish's cut-off: among the settings as in the GPX file, and in the totals with what
        /// the estimate leaves before it.
        @Test func theFinishCutOff() throws {
            let model = try opened()
            let start = try berlin("2027-07-23T06:00:00+02:00")
            model.fileSettings.start = start
            model.fileSettings.cutoff = start.addingTimeInterval(13.5 * 3600)
            let info = try info(model)
            #expect(
                try #require(info["settings"] as? [String: Any])["cutoff"] as? String == "2027-07-23T19:30:00+02:00")
            let totals = try #require(info["totals"] as? [String: Any])
            #expect(try date(totals, "cutoff") == start.addingTimeInterval(13.5 * 3600))
            #expect(abs(try number(totals, "reserve_s") - (13.5 * 3600 - (try number(totals, "elapsed_s")))) <= 1)
            #expect(totals["reserve"] as? String == "ok")
        }

        /// Started at two in the morning in December, the whole route is in the night: at 53.6° N
        /// the sun rises after eight.
        @Test func aRideInTheNight() throws {
            let model = try opened()
            model.fileSettings.start = try berlin("2026-12-10T02:00:00+01:00")
            let info = try info(model)
            let dark = try list(info, "dark")
            #expect(dark.count == 1)
            #expect(dark.first?["kind"] as? String == "night")
            #expect(try number(dark[0], "from_km") == 0)
            let totals = try #require(info["totals"] as? [String: Any])
            #expect(abs(try number(dark[0], "to_km") - (try number(totals, "km"))) < 0.01)
            #expect(abs(try number(totals, "night_moving_s") - (try number(totals, "moving_s"))) <= 1)
            #expect(try list(info, "sun").isEmpty)
        }

        /// Started at half past three in December, the sun sets on the way: at 53.6° N 13.2° E
        /// about ten to four, and the route takes longer than that.
        @Test func theSunSetsOnTheWay() throws {
            let model = try opened()
            model.fileSettings.start = try berlin("2026-12-10T15:30:00+01:00")
            let info = try info(model)
            let sun = try list(info, "sun")
            #expect(sun.count == 1)
            #expect(sun.first?["event"] as? String == "sunset")
            let time = try date(sun[0], "time")
            #expect(time > (try berlin("2026-12-10T15:40:00+01:00")))
            #expect(time < (try berlin("2026-12-10T16:00:00+01:00")))
            #expect(try list(info, "dark").first?["kind"] as? String == "twilight")
        }

        /// The surface used to come only once it was shown: until then the estimate took asphalt
        /// everywhere and an assistant was told nothing of the surface. Now it is worked out from
        /// what is on the Mac whether shown or not; here that is gravel all along.
        @Test func theSurfaceComesFromTheMacWithoutBeingShown() async throws {
            var pinned = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            pinned[ViewerModel.surfaceOnDiskKey] = true
            UserDefaults.standard.setVolatileDomain(pinned, forName: UserDefaults.argumentDomain)
            let asphalt = try opened()
            let model = ViewerModel()
            model.surfaceOnDisk = { track in Array(repeating: .gravel, count: track.stretchCount) }
            model.open(url: try Fixture.file(Fixture.line()))
            await model.surfaceDiskTask?.value
            #expect(model.surfaceSpans.map(\.kind) == [.gravel])
            // Gravel rolls harder than asphalt.
            let slower = try #require(model.estimate?.movingTime)
            #expect(slower > (try #require(asphalt.estimate?.movingTime)))
            let info = try info(model)
            #expect(info["surface_known"] as? Bool == true)
            #expect(info["surface_hint"] == nil)
            #expect(try list(info, "surface").map { $0["kind"] as? String } == ["gravel"])
        }

        /// Without map data on the Mac nothing is downloaded and nothing asked: the surface stays
        /// unknown, and the assistant is told what the user can do about it.
        @Test func withoutMapDataTheAssistantIsToldHowToGetTheSurface() async throws {
            var pinned = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            pinned[ViewerModel.surfaceOnDiskKey] = true
            UserDefaults.standard.setVolatileDomain(pinned, forName: UserDefaults.argumentDomain)
            let model = ViewerModel()
            let tries = Tries()
            model.surfaceOnDisk = { _ in
                await tries.count()
                return nil
            }
            model.open(url: try Fixture.file(Fixture.line()))
            await model.surfaceDiskTask?.value
            #expect(model.surfaceSpans.isEmpty)
            #expect(model.surfaceState == .idle)
            // Once for the file, not at every change of a setting.
            model.updateSurface()
            await model.surfaceDiskTask?.value
            #expect(await tries.value == 1)
            let info = try info(model)
            #expect(info["surface_known"] as? Bool == false)
            let hint = try #require(info["surface_hint"] as? String)
            #expect(hint.contains("Surface"))
        }

        private actor Tries {
            private(set) var value = 0
            func count() { value += 1 }
        }
    }
}
