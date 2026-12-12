import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The tools an assistant has over MCP, called as the socket calls them, on a model without
    /// a window. The route is Fixture.line: 10 km north, 2 km flat at 100 m, 5 km up at 8 % to
    /// 500 m, 3 km down at 5 % to 350 m, with a waypoint at 2 km and a checkpoint at 7 km.
    @MainActor @Suite struct MCPToolsTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        private func opened(name: String = "in.gpx") throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line(), name: name))
            _ = try #require(model.track)
            return model
        }

        private func object(_ text: String) throws -> [String: Any] {
            let parsed = try JSONSerialization.jsonObject(with: Data(text.utf8))
            return try #require(parsed as? [String: Any])
        }

        private func number(_ object: [String: Any], _ key: String) throws -> Double {
            try #require((object[key] as? NSNumber)?.doubleValue)
        }

        /// The id is the first eight hex digits of the SHA-256 of the path, here as `shasum -a 256` gives it.
        @Test func theIdOfARouteComesFromThePathOfItsFile() throws {
            #expect(MCPTools.routeID(forPath: "/Users/rider/Routes/alps.gpx") == "8bdb03d8")
            let model = try opened()
            let id = try #require(MCPTools.routeID(of: model))
            let file = try #require(model.fileURL)
            #expect(id == MCPTools.routeID(forPath: file.standardizedFileURL.path))
            #expect(id.count == 8)
        }

        @Test func theOpenRoutesAreListed() throws {
            let first = try opened()
            let second = try opened(name: "other.gpx")
            // A window without a file is no route.
            let empty = ViewerModel()
            let text = try MCPTools.call("list_routes", arguments: [:], models: [first, empty, second], front: second)
            let routes = try #require(try object(text)["routes"] as? [[String: Any]])
            #expect(routes.count == 2)
            #expect(
                routes.map { $0["route"] as? String } == [MCPTools.routeID(of: first), MCPTools.routeID(of: second)])
            #expect(routes[0]["route"] as? String != routes[1]["route"] as? String)
            #expect(routes.map { $0["name"] as? String } == ["Line", "Line"])
            #expect(routes[0]["file"] as? String == first.fileURL?.path)
            #expect(routes[1]["file"] as? String == second.fileURL?.path)
            #expect(abs(try number(routes[0], "km") - 10.0) < 0.05)
            #expect(routes.map { $0["front"] as? Bool } == [false, true])
            #expect(routes.map { $0["unsaved"] as? Bool } == [false, false])
        }

        @Test func withoutAnOpenRouteTheListIsEmpty() throws {
            let text = try MCPTools.call("list_routes", arguments: [:], models: [ViewerModel()], front: nil)
            #expect((try object(text)["routes"] as? [Any])?.isEmpty == true)
        }

        @Test func theOverviewOfARoute() throws {
            let model = try opened()
            let id = try #require(MCPTools.routeID(of: model))
            let overview = try object(try MCPTools.call("get_overview", arguments: ["route": id], models: [model]))
            #expect(overview["route"] as? String == id)
            #expect(overview["name"] as? String == "Line")
            #expect(overview["file"] as? String == model.fileURL?.path)
            #expect(overview["unsaved"] as? Bool == false)
            #expect(overview["time_zone"] as? String == "Europe/Berlin")
            let totals = try #require(overview["totals"] as? [String: Any])
            #expect(abs(try number(totals, "km") - 10.0) < 0.05)
            #expect(try number(totals, "ascent_m") == 400)
            #expect(try number(totals, "descent_m") == 150)
            #expect(try number(totals, "min_ele_m") == 100)
            #expect(try number(totals, "max_ele_m") == 500)
            #expect(try number(totals, "moving_s") > 0)
            // Without a start there is no time of day.
            #expect(totals["finish"] == nil)
            let settings = try #require(overview["settings"] as? [String: Any])
            #expect(settings["sport"] as? String == "cycling")
            #expect(settings["start"] == nil)
            // Both waypoints, none hidden; the checkpoint ends one stage and the finish another;
            // the 5 km up are the one climb, the 3 km down the one descent.
            let counts = try #require(overview["counts"] as? [String: Any])
            #expect(try number(counts, "waypoints") == 2)
            #expect(try number(counts, "hidden_waypoints") == 0)
            #expect(try number(counts, "stages") == 2)
            #expect(try number(counts, "climbs") == 1)
            #expect(try number(counts, "descents") == 1)
            // No map data is looked for in the tests: the surface is not known, and the user is told how to have it.
            #expect(overview["surface_known"] as? Bool == false)
            #expect((overview["surface_hint"] as? String)?.contains("OpenStreetMap") == true)
            #expect((overview["loading"] as? [Any])?.isEmpty == true)
            // The whole route is shown.
            #expect(overview["view"] == nil)
        }

        /// What the window has, saved or not: the start gives a finish, a change is unsaved, the
        /// part zoomed to is the view.
        @Test func theOverviewFollowsTheWindow() throws {
            let model = try opened()
            let id = try #require(MCPTools.routeID(of: model))
            let start = try #require(ISO8601DateFormatter().date(from: "2027-07-23T06:00:00+02:00"))
            model.fileSettings.start = start
            model.setZoom(2000...7000)
            let overview = try object(try MCPTools.call("get_overview", arguments: ["route": id], models: [model]))
            #expect(overview["unsaved"] as? Bool == true)
            let settings = try #require(overview["settings"] as? [String: Any])
            #expect(settings["start"] as? String == "2027-07-23T06:00:00+02:00")
            // The finish is the start and the time on the road after it, in the zone of the route.
            let totals = try #require(overview["totals"] as? [String: Any])
            let said = try #require(totals["finish"] as? String)
            let finish = try #require(ISO8601DateFormatter().date(from: said))
            // To the second: the time of day is cut to it, the duration rounded to it.
            #expect(abs(finish.timeIntervalSince(start) - (try number(totals, "elapsed_s"))) <= 1)
            #expect(said.hasSuffix("+02:00"))
            let view = try #require(overview["view"] as? [String: Any])
            #expect(try number(view, "from_km") == 2)
            #expect(try number(view, "to_km") == 7)
        }

        @Test func aRouteThatIsNotOpenIsSaidWithThoseThatAre() throws {
            let model = try opened()
            let id = try #require(MCPTools.routeID(of: model))
            #expect {
                try MCPTools.call("get_overview", arguments: ["route": "00000000"], models: [model])
            } throws: { error in
                guard let text = (error as? MCPTools.Problem)?.text else { return false }
                return text.contains("00000000") && text.contains("\(id) (in.gpx)")
            }
            #expect {
                try MCPTools.call("get_overview", arguments: [:], models: [model])
            } throws: { ($0 as? MCPTools.Problem)?.text.contains("list_routes") == true }
            #expect {
                try MCPTools.call("get_overview", arguments: ["route": id], models: [])
            } throws: { ($0 as? MCPTools.Problem)?.text.hasPrefix("No route is open in GPeeks.") == true }
        }

        // MARK: The parts of a route

        private func call(_ tool: String, _ model: ViewerModel, _ more: [String: Any] = [:]) throws -> [String: Any] {
            var arguments = more
            arguments["route"] = MCPTools.routeID(of: model)
            return try object(try MCPTools.call(tool, arguments: arguments, models: [model]))
        }

        private func rows(_ answer: [String: Any], _ key: String) throws -> [[String: Any]] {
            try #require(answer[key] as? [[String: Any]])
        }

        private func problem(_ tool: String, _ model: ViewerModel, _ more: [String: Any]) -> String? {
            var arguments = more
            arguments["route"] = MCPTools.routeID(of: model)
            do {
                _ = try MCPTools.call(tool, arguments: arguments, models: [model])
                return nil
            } catch {
                return (error as? MCPTools.Problem)?.text
            }
        }

        private func berlin(_ text: String) throws -> Date {
            try #require(ISO8601DateFormatter().date(from: text))
        }

        /// The climb of the line by itself: 5 km from kilometre 2 to 7, 400 m up and none down.
        @Test func aPartOfTheRouteInNumbers() throws {
            let model = try opened()
            let climb = try call("get_section", model, ["from_km": 2, "to_km": 7])
            #expect(try number(climb, "from_km") == 2)
            #expect(try number(climb, "to_km") == 7)
            #expect(try number(climb, "km") == 5)
            #expect(try number(climb, "ascent_m") == 400)
            #expect(try number(climb, "descent_m") == 0)
            #expect(try number(climb, "min_ele_m") == 100)
            #expect(try number(climb, "max_ele_m") == 500)
            // No start, so no time of day; no surface, so no shares.
            #expect(climb["at_start"] == nil)
            #expect(climb["night_moving_s"] == nil)
            #expect(climb["surface_pct"] == nil)
            // The three parts of the line take as long as the whole of it.
            let flat = try call("get_section", model, ["from_km": 0, "to_km": 2])
            let down = try call("get_section", model, ["from_km": 7, "to_km": 99])
            let totals = try #require(try call("get_overview", model)["totals"] as? [String: Any])
            // Beyond the finish the part ends there.
            #expect(try number(down, "to_km") == (try number(totals, "km")))
            #expect(try number(down, "descent_m") == 150)
            let parts = try [flat, climb, down].map { try number($0, "moving_s") }
            #expect(abs(parts.reduce(0, +) - (try number(totals, "moving_s"))) <= 2)
            // Up at 8 % takes longer for each kilometre than the flat.
            #expect(parts[1] / 5 > parts[0] / 2)
        }

        /// A stop of 20 minutes at the checkpoint at 7 km is in the part that begins there, not in
        /// the one that ends there: arriving, it is still to come.
        @Test func aPartWithItsTimesOfDayAndStops() throws {
            let model = try opened()
            let start = try berlin("2027-07-23T06:00:00+02:00")
            model.fileSettings.start = start
            let checkpoint = try #require(model.waypoints.first { $0.name == "CP1 Passhöhe" }).id
            model.stop(checkpoint).wrappedValue = 1200
            let before = try call("get_section", model, ["from_km": 2, "to_km": 7])
            let after = try call("get_section", model, ["from_km": 7, "to_km": 10])
            #expect(try number(before, "stops_s") == 0)
            #expect(try number(after, "stops_s") == 1200)
            // The time in a part is its moving time, breaks and stops; the times of day are that far apart.
            for part in [before, after] {
                let sum = try number(part, "moving_s") + number(part, "breaks_s") + number(part, "stops_s")
                #expect(abs(sum - (try number(part, "elapsed_s"))) <= 2)
                let from = try berlin(try #require(part["at_start"] as? String))
                let to = try berlin(try #require(part["at_end"] as? String))
                #expect(abs(to.timeIntervalSince(from) - (try number(part, "elapsed_s"))) <= 1)
            }
            // The second part begins when the first ends, and the first begins after the start.
            #expect(before["at_end"] as? String == after["at_start"] as? String)
            #expect(try berlin(try #require(before["at_start"] as? String)) > start)
            // A morning in July: nothing of it at night.
            #expect(try number(before, "night_moving_s") == 0)
        }

        @Test func aPartThatCannotBe() throws {
            let model = try opened()
            #expect(problem("get_section", model, ["from_km": 2])?.contains("both needed") == true)
            #expect(problem("get_section", model, ["from_km": 7, "to_km": 2])?.contains("less than") == true)
            #expect(problem("get_section", model, ["from_km": -1, "to_km": 2])?.contains("0 or more") == true)
            #expect(problem("get_section", model, ["from_km": 12, "to_km": 14])?.contains("beyond its finish") == true)
            #expect(problem("get_section", model, ["from_km": "two", "to_km": 4])?.contains("number") == true)
            // True is no number, though JSON's reader takes it for one.
            #expect(problem("get_section", model, ["from_km": true, "to_km": 4])?.contains("number") == true)
        }

        /// As the profile of the line: every kilometre and the finish, about 7 m after the tenth.
        @Test func theProfile() throws {
            let model = try opened()
            let whole = try call("get_profile", model)
            #expect(try number(whole, "step_km") == 1)
            let profile = try rows(whole, "profile")
            #expect(profile.count == 12)
            #expect(try profile.prefix(11).map { try number($0, "km") } == Array(0...10).map(Double.init))
            // 100 m at the start, 30 points up at 8 m each by kilometre 5, 350 m at the finish.
            #expect(try number(profile[0], "ele_m") == 100)
            #expect(try number(profile[5], "ele_m") == 340)
            #expect(try number(profile[11], "ele_m") == 350)
            let moving = try profile.map { try number($0, "moving_s") }
            #expect(moving.first == 0)
            #expect(moving == moving.sorted())

            // A part, every 500 m: 2, 2.5, 3, 3.5 and 4 km, up 40 m with each.
            let part = try rows(try call("get_profile", model, ["from_km": 2, "to_km": 4, "step_km": 0.5]), "profile")
            #expect(try part.map { try number($0, "km") } == [2, 2.5, 3, 3.5, 4])
            #expect(try part.map { try number($0, "ele_m") } == [100, 140, 180, 220, 260])
            // The moving time counts from the start of the route, not of the part.
            #expect(try number(part[0], "moving_s") > 0)
            #expect(problem("get_profile", model, ["step_km": 0.01])?.contains("0.1") == true)
        }

        /// 3,262 km by the kilometre would be 3,262 rows: every 17 km gives 192.
        @Test func aLongProfileGetsAWiderStep() {
            #expect(MCPTools.rowLimit == 200)
            #expect(MCPTools.step(for: 3_262_000, asked: 1000) == 17_000)
            #expect(MCPTools.step(for: 200_000, asked: 1000) == 1000)
            #expect(MCPTools.step(for: 201_000, asked: 1000) == 2000)
            #expect(MCPTools.step(for: 10_000, asked: 100) == 100)
        }

        @Test func theWaypoints() throws {
            let model = try opened()
            let all = try rows(try call("get_waypoints", model), "waypoints")
            #expect(all.map { $0["name"] as? String } == ["Brunnen", "CP1 Passhöhe"])
            #expect(all.map { $0["kind"] as? String } == ["water", "checkpoint"])
            #expect(abs(try number(all[0], "km") - 2.0) < 0.05)
            #expect(abs(try number(all[1], "km") - 7.0) < 0.05)
            #expect(all.map { $0["ends_stage"] as? Bool } == [false, true])
            // The note is the file's <desc>.
            #expect(all[0]["note"] as? String == "Hinter der Kirche")
            #expect(all[1]["note"] == nil)
            // The id: the number the waypoint has in the window, after the mark of this reading.
            #expect(all.map { $0["id"] as? String } == ["\(model.waypointMark)-1", "\(model.waypointMark)-2"])
            #expect(model.waypointMark.count == 3)

            // Of a kind, and in a part.
            let checkpoints = try rows(
                try call("get_waypoints", model, ["kinds": ["checkpoint", "food"]]), "waypoints")
            #expect(checkpoints.map { $0["name"] as? String } == ["CP1 Passhöhe"])
            let early = try rows(try call("get_waypoints", model, ["to_km": 5]), "waypoints")
            #expect(early.map { $0["name"] as? String } == ["Brunnen"])
            #expect(problem("get_waypoints", model, ["kinds": ["castle"]])?.contains("checkpoint") == true)
            #expect(problem("get_waypoints", model, ["kinds": "water"])?.contains("list") == true)

            // A hidden one is listed as such, or left out when asked.
            model.setHidden(true) { $0.name == "Brunnen" }
            let shown = try rows(try call("get_waypoints", model), "waypoints")
            #expect(shown.map { $0["hidden"] as? Bool } == [true, nil])
            let visible = try rows(try call("get_waypoints", model, ["include_hidden": false]), "waypoints")
            #expect(visible.map { $0["name"] as? String } == ["CP1 Passhöhe"])
            #expect(problem("get_waypoints", model, ["include_hidden": 1])?.contains("true or false") == true)
        }

        /// With a start and a cut-off the checkpoint says when the athlete is there and what is left.
        @Test func aWaypointWithItsTimes() throws {
            let model = try opened()
            let start = try berlin("2027-07-23T06:00:00+02:00")
            model.fileSettings.start = start
            let id = try #require(model.waypoints.first { $0.name == "CP1 Passhöhe" }).id
            model.binding(id, \.cutoff, default: nil).wrappedValue = start.addingTimeInterval(4 * 3600)
            model.stop(id).wrappedValue = 600
            let checkpoint = try #require(try rows(try call("get_waypoints", model), "waypoints").last)
            let arrival = try berlin(try #require(checkpoint["arrival"] as? String))
            #expect(abs(arrival.timeIntervalSince(start) - (try number(checkpoint, "elapsed_s"))) <= 1)
            #expect(try number(checkpoint, "stop_s") == 600)
            let departure = try berlin(try #require(checkpoint["departure"] as? String))
            #expect(departure.timeIntervalSince(arrival) == 600)
            #expect(checkpoint["cutoff"] as? String == "2027-07-23T10:00:00+02:00")
            // Four hours for 7 km leave hours to spare.
            #expect(abs(try number(checkpoint, "reserve_s") - (4 * 3600 - (try number(checkpoint, "elapsed_s")))) <= 1)
            #expect(checkpoint["reserve"] as? String == "ok")
        }

        /// A waypoint 50 km east of the line has no kilometre: it is listed with the others, but in no part.
        @Test func aWaypointOffTheTrackIsInNoPart() throws {
            let far = Fixture.waypoints + "  <wpt lat=\"53.65\" lon=\"14.0\"><name>Fähre</name></wpt>\n"
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line(waypoints: far)))
            _ = try #require(model.track)
            let all = try rows(try call("get_waypoints", model), "waypoints")
            let ferry = try #require(all.first { $0["name"] as? String == "Fähre" })
            #expect(all.count == 3)
            #expect(ferry["off_track"] as? Bool == true)
            #expect(ferry["km"] == nil)
            let part = try rows(try call("get_waypoints", model, ["from_km": 0, "to_km": 10.1]), "waypoints")
            #expect(part.map { $0["name"] as? String } == ["Brunnen", "CP1 Passhöhe"])
        }

        /// The ids are counted anew when the file is read: one from before must name nothing then,
        /// so the mark before it is another. A change in the window leaves the mark.
        @Test func theMarkOfTheIdsChangesWhenTheFileIsReadAnew() throws {
            let model = try opened()
            let first = model.waypointMark
            let coordinate = try #require(model.track).coordinate(at: 5000)
            model.addWaypoint(at: coordinate, kind: .food)
            model.undo()
            model.redo()
            #expect(model.waypointMark == first)
            #expect(
                try rows(try call("get_waypoints", model), "waypoints").map { $0["id"] as? String }
                    == ["\(first)-1", "\(first)-3", "\(first)-2"])
            // A window without changes reads another file: the numbers begin again, under another mark.
            let other = try opened()
            let before = other.waypointMark
            other.open(url: try Fixture.file(Fixture.line(), name: "again.gpx"))
            #expect(other.fileURL?.lastPathComponent == "again.gpx")
            #expect(other.waypointMark != before)
            #expect(
                try rows(try call("get_waypoints", other), "waypoints").map { $0["id"] as? String }
                    == ["\(other.waypointMark)-1", "\(other.waypointMark)-2"])
        }

        /// The checkpoint at 7 km ends the first stage, the finish the second.
        @Test func theStages() throws {
            let model = try opened()
            let stages = try rows(try call("get_stages", model), "stages")
            #expect(stages.map { $0["end"] as? String } == ["CP1 Passhöhe", "finish"])
            #expect(try number(stages[0], "from_km") == 0)
            #expect(abs(try number(stages[0], "to_km") - 7.0) < 0.05)
            #expect(try number(stages[0], "to_km") == (try number(stages[1], "from_km")))
            #expect(try number(stages[0], "ascent_m") == 400)
            #expect(try number(stages[1], "descent_m") == 150)
            // No waypoint ends a stage: no table.
            model.deleteAllWaypoints()
            #expect(try rows(try call("get_stages", model), "stages").isEmpty)
        }

        /// The 5 km up at 8 % are the one climb: 5000 m times 8 % is 40 000, category 2.
        @Test func theClimbsAndDescents() throws {
            let model = try opened()
            let climbs = try rows(try call("get_climbs", model), "climbs")
            #expect(climbs.count == 1)
            #expect(try number(climbs[0], "number") == 1)
            #expect(abs(try number(climbs[0], "from_km") - 2) < 0.15)
            #expect(abs(try number(climbs[0], "to_km") - 7) < 0.15)
            #expect(try number(climbs[0], "gain_m") == 400)
            #expect(abs(try number(climbs[0], "grade") - 8) < 0.2)
            #expect(try number(climbs[0], "category") == 2)
            // The 3 km down at 5 %.
            let descents = try rows(try call("get_climbs", model, ["descents": true]), "descents")
            #expect(descents.count == 1)
            #expect(try number(descents[0], "gain_m") == -150)
            // In the part after the top there is no climb; one that reaches into a part is in it.
            #expect(try rows(try call("get_climbs", model, ["from_km": 8]), "climbs").isEmpty)
            #expect(try rows(try call("get_climbs", model, ["from_km": 6, "to_km": 6.5]), "climbs").count == 1)
            // Category 2 or harder has it, category 1 or harder has not.
            #expect(try rows(try call("get_climbs", model, ["min_category": 2]), "climbs").count == 1)
            #expect(try rows(try call("get_climbs", model, ["min_category": 3]), "climbs").count == 1)
            #expect(try rows(try call("get_climbs", model, ["min_category": 1]), "climbs").isEmpty)
        }

        @Test func withoutAStartThereIsNoNight() throws {
            let model = try opened()
            let daylight = try call("get_daylight", model)
            #expect(try rows(daylight, "dark").isEmpty)
            #expect(try rows(daylight, "sun").isEmpty)
            #expect((daylight["hint"] as? String)?.contains("no start time") == true)
        }

        /// Started at two in the morning in December, the whole route is in the night: at 53.6° N
        /// the sun rises after eight. Started at half past three in the afternoon, it sets on the
        /// way, about ten to four.
        @Test func nightAndTheSunOnTheWay() throws {
            let model = try opened()
            model.fileSettings.start = try berlin("2026-12-10T02:00:00+01:00")
            let night = try call("get_daylight", model)
            #expect(night["hint"] == nil)
            let dark = try rows(night, "dark")
            #expect(dark.map { $0["kind"] as? String } == ["night"])
            #expect(try number(dark[0], "from_km") == 0)
            #expect(dark[0]["at_start"] as? String == "2026-12-10T02:00:00+01:00")
            #expect(try rows(night, "sun").isEmpty)
            // The night reaches into every part.
            #expect(try rows(try call("get_daylight", model, ["from_km": 4, "to_km": 5]), "dark").count == 1)

            model.fileSettings.start = try berlin("2026-12-10T15:30:00+01:00")
            let dusk = try call("get_daylight", model)
            let sun = try rows(dusk, "sun")
            #expect(sun.map { $0["event"] as? String } == ["sunset"])
            let time = try berlin(try #require(sun[0]["time"] as? String))
            #expect(time > (try berlin("2026-12-10T15:40:00+01:00")))
            #expect(time < (try berlin("2026-12-10T16:00:00+01:00")))
            #expect(try rows(dusk, "dark").first?["kind"] as? String == "twilight")
            // The sunset is in the part it happens in, and in no other.
            let at = try number(sun[0], "km")
            #expect(try rows(try call("get_daylight", model, ["from_km": 0, "to_km": at + 0.1]), "sun").count == 1)
            #expect(try rows(try call("get_daylight", model, ["from_km": at + 0.1]), "sun").isEmpty)
        }

        @Test func theSurfaceWhereItIsNotKnown() throws {
            let surface = try call("get_surface", try opened())
            #expect(surface["surface_known"] as? Bool == false)
            #expect((surface["surface_hint"] as? String)?.contains("OpenStreetMap") == true)
            #expect(surface["surface"] == nil)
            #expect(surface["shares_pct"] == nil)
        }

        /// The first 4 km of the line are asphalt, the other 6 gravel: 100 stretches of 100 m.
        @Test func theSurfaceInStretchesAndShares() async throws {
            var pinned = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            pinned[ViewerModel.surfaceOnDiskKey] = true
            UserDefaults.standard.setVolatileDomain(pinned, forName: UserDefaults.argumentDomain)
            let model = ViewerModel()
            model.surfaceOnDisk = { track in
                (0..<track.stretchCount).map { $0 < track.stretchCount * 4 / 10 ? .asphalt : .gravel }
            }
            model.open(url: try Fixture.file(Fixture.line()))
            await model.surfaceDiskTask?.value
            let whole = try call("get_surface", model)
            #expect(whole["surface_known"] as? Bool == true)
            let spans = try rows(whole, "surface")
            #expect(spans.map { $0["kind"] as? String } == ["asphalt", "gravel"])
            #expect(try number(spans[0], "from_km") == 0)
            #expect(abs(try number(spans[0], "to_km") - 4) < 0.05)
            let shares = try #require(whole["shares_pct"] as? [String: Any])
            #expect(try number(shares, "asphalt") == 40)
            #expect(try number(shares, "gravel") == 60)
            // From 3 to 5 km: half of each, and both stretches reach into it.
            let part = try call("get_surface", model, ["from_km": 3, "to_km": 5])
            let half = try #require(part["shares_pct"] as? [String: Any])
            #expect(abs(try number(half, "asphalt") - 50) <= 1)
            #expect(abs(try number(half, "gravel") - 50) <= 1)
            #expect(try rows(part, "surface").count == 2)
            // And of a part alone, in its figures.
            let section = try call("get_section", model, ["from_km": 5, "to_km": 9])
            #expect(try number(try #require(section["surface_pct"] as? [String: Any]), "gravel") == 100)
        }

        // MARK: Places of supply

        /// Places as the map data gives them, beside the line: a point of the line every 0.0009°
        /// of latitude, about 100 m; 0.001° of longitude at 53.6° N are about 66 m.
        private func place(
            _ id: Int64, km: Double, east: Double, kind: WaypointKind, name: String = "", rank: Int = 1,
            hours: String? = nil
        ) -> SupplyPlace {
            SupplyPlace(
                id: id, kind: kind, name: name, hours: hours, rank: rank, latitude: 53.6 + km * 0.009,
                longitude: 13.2 + east, distance: km * 1000, offset: east * 66_000)
        }

        private var places: [SupplyPlace] {
            [
                place(1, km: 1, east: 0.001, kind: .water),
                place(2, km: 3, east: 0.002, kind: .shop, name: "Dorfladen", rank: 2, hours: "Mo-Sa 08:00-12:00"),
                place(3, km: 4, east: 0.006, kind: .shop, name: "Supermarkt", rank: 3, hours: "Mo-Sa 07:00-20:00"),
                place(-4, km: 6, east: 0.003, kind: .fuel, name: "Tankstelle", rank: 2, hours: "24/7"),
                place(5, km: 8, east: 0.001, kind: .lodging, name: "Pension"),
            ]
        }

        private func supply(_ model: ViewerModel, _ more: [String: Any] = [:], places: [SupplyPlace]?) throws
            -> [String: Any]
        {
            try object(try MCPTools.supply(of: model, try #require(model.track), places: places, more))
        }

        @Test func placesOfSupplyByKindDistanceAndRank() throws {
            let model = try opened()
            // As GPeeks suggests them when nothing else is said: water, shops and fuel within 300 m.
            let usual = try supply(model, places: places)
            #expect(usual["supply_known"] as? Bool == true)
            #expect(usual["kinds"] as? [String] == ["water", "shop", "fuel"])
            #expect(try number(usual, "reach_m") == 300)
            let found = try rows(usual, "places")
            // The supermarket is 396 m off, the pension is lodging.
            #expect(found.map { $0["osm"] as? String } == ["node/1", "node/2", "way/4"])
            #expect(found.map { $0["name"] as? String } == [nil, "Dorfladen", "Tankstelle"])
            #expect(try found.map { try number($0, "km") } == [1, 3, 6])
            #expect(try number(found[1], "offset_m") == 132)
            #expect(found[1]["hours"] as? String == "Mo-Sa 08:00-12:00")
            // No start: no arrival, and nothing said about being open.
            #expect(found[1]["arrival"] == nil)
            #expect(found[1]["open"] == nil)

            #expect(try rows(try supply(model, ["reach_m": 500], places: places), "places").count == 4)
            #expect(
                try rows(try supply(model, ["kinds": ["lodging"]], places: places), "places").map {
                    $0["name"] as? String
                }
                    == ["Pension"])
            #expect(
                try rows(try supply(model, ["min_rank": 2], places: places), "places").map { $0["osm"] as? String }
                    == ["node/2", "way/4"])
            #expect(
                try rows(try supply(model, ["from_km": 2, "to_km": 5], places: places), "places").map {
                    $0["osm"] as? String
                } == ["node/2"])
            // Further than GPeeks has looked cannot be asked for.
            #expect(throws: MCPTools.Problem.self) { try supply(model, ["reach_m": 5000], places: places) }
            #expect(throws: MCPTools.Problem.self) { try supply(model, ["kinds": ["summit"]], places: places) }
        }

        /// Started on Friday 23 July 2027 at 13:00, the athlete is at the village shop after it has
        /// closed at noon; the petrol station is always open, the tap has no hours.
        @Test func placesThatAreOpenOnArrival() throws {
            let model = try opened()
            #expect(throws: MCPTools.Problem.self) { try supply(model, ["open_at_arrival": true], places: places) }
            let start = try berlin("2027-07-23T13:00:00+02:00")
            model.fileSettings.start = start
            let all = try rows(try supply(model, places: places), "places")
            #expect(all.map { $0["open"] as? Bool } == [nil, false, true])
            let arrival = try berlin(try #require(all[1]["arrival"] as? String))
            #expect(arrival > start)
            #expect(arrival < start.addingTimeInterval(3600))
            let open = try rows(try supply(model, ["open_at_arrival": true], places: places), "places")
            #expect(open.map { $0["osm"] as? String } == ["node/1", "way/4"])
        }

        /// The tap at kilometre 2 of the fixture is a waypoint already: a place 20 m from it is no suggestion.
        @Test func aPlaceThatIsAWaypointAlreadyIsLeftOut() throws {
            let model = try opened()
            let brunnen = try #require(model.waypoints.first { $0.name == "Brunnen" })
            let same = SupplyPlace(
                id: 9, kind: .water, name: "Brunnen", hours: nil, rank: 1,
                latitude: brunnen.coordinate.latitude + 0.0001,
                longitude: brunnen.coordinate.longitude, distance: 2011, offset: 0)
            let found = try rows(try supply(model, places: places + [same]), "places")
            #expect(found.map { $0["osm"] as? String } == ["node/1", "node/2", "way/4"])
        }

        @Test func placesThatWereNeverLookedFor() throws {
            let answer = try supply(try opened(), places: nil)
            #expect(answer["supply_known"] as? Bool == false)
            #expect((answer["supply_hint"] as? String)?.contains("Suggest Supply Points") == true)
            #expect(answer["places"] == nil)
        }

        /// 250 taps along the line: the first 200 are listed, and the answer says that 50 are not.
        @Test func moreAreNotListedThanAnAssistantCanTakeIn() throws {
            let many = (0..<250).map { place(Int64(100 + $0), km: 0.5 + Double($0) * 0.035, east: 0.001, kind: .water) }
            let answer = try supply(try opened(), places: many)
            #expect(try rows(answer, "places").count == 200)
            #expect(try number(answer, "left_out") == 50)
            #expect((answer["hint"] as? String)?.contains("shorter part") == true)
        }

        /// The text GPeeks makes for the phone, as it is.
        @Test func theRoutePlanIsTheTextOfTheApp() throws {
            let model = try opened()
            let id = try #require(MCPTools.routeID(of: model))
            let text = try MCPTools.call("get_route_plan", arguments: ["route": id], models: [model])
            #expect(text == model.routePlan?.markdown)
            #expect(text.hasPrefix("# Line\n"))
            #expect(text.contains("CP1 Passhöhe"))
        }

        /// The app's end of the socket: a line with the tool and its arguments in, a line with
        /// the text or the reason out.
        @Test func theSocketsLinesCarryTheToolsAnswerOrItsReason() throws {
            let listed = try object(
                String(decoding: MCPTools.answer(to: #"{"tool":"list_routes","arguments":{}}"#), as: UTF8.self))
            #expect(listed["error"] == nil)
            let text = try #require(listed["text"] as? String)
            #expect(try object(text)["routes"] is [Any])
            let failed = try object(
                String(decoding: MCPTools.answer(to: #"{"tool":"get_overview","arguments":{}}"#), as: UTF8.self))
            #expect(failed["text"] == nil)
            #expect((failed["error"] as? String)?.contains("route") == true)
            for line in ["nonsense", #"{"tool":"mow_the_lawn"}"#] {
                let answer = MCPTools.answer(to: line)
                #expect(!answer.contains(10))
                #expect(try object(String(decoding: answer, as: UTF8.self))["error"] is String)
            }
        }

        /// The whole way from `GPeeks --mcp` to the app: over a socket in the file system.
        @Test func aCallReachesTheAppOverTheSocket() async throws {
            let model = try opened()
            let id = try #require(MCPTools.routeID(of: model))
            let path = try Fixture.folder().appendingPathComponent("s").path
            let socket = try #require(
                LineSocket(path: path) { line in
                    // What came over the socket, answered from this test's route.
                    let request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
                    let text = try? MCPTools.call(
                        request?["tool"] as? String ?? "", arguments: request?["arguments"] as? [String: Any] ?? [:],
                        models: [model])
                    return Data(MCPServer.text(["text": text ?? ""]).utf8)
                })
            defer { socket.stop() }
            // Off the main actor, which answers: the caller waits, as the other process does.
            let result = await Task.detached { () -> MCPServer.ToolResult in
                // The socket is there a moment after it was asked for.
                for _ in 0..<100 {
                    let result = MCPServer.viaApp("get_overview", ["route": id], socket: path)
                    if !result.isError { return result }
                    try? await Task.sleep(nanoseconds: 20_000_000)
                }
                return MCPServer.viaApp("get_overview", ["route": id], socket: path)
            }.value
            #expect(!result.isError)
            let overview = try object(result.text)
            #expect(overview["route"] as? String == id)
            #expect(overview["name"] as? String == "Line")
            // For this user alone.
            let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
            #expect(mode.map { $0 & 0o077 } == 0)
        }
    }
}
