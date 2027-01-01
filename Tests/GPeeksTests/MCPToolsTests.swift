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
            let checkpoint = try #require(model.waypoints.first { $0.name == "CP1 Mountain Pass" }).id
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

        /// The line by its places: every kilometre and the finish, about 7 m after the tenth.
        @Test func theTrack() throws {
            let model = try opened()
            let whole = try call("get_track", model)
            #expect(try number(whole, "step_km") == 1)
            // 200 rows every 100 m are 20 km.
            #expect(try number(whole, "finest_step_km") == 0.1)
            #expect(try number(whole, "finest_part_km") == 20)
            let profile = try rows(whole, "points")
            #expect(profile.count == 12)
            // Due north along 13.2° E from 53.6° N, with a point every 0.0009°. The points are 100.07 m
            // apart, so kilometre 5 is 3.5 m before the fiftieth at 53.645° N: 0.00003° south of it.
            #expect(try number(profile[0], "lat") == 53.6)
            #expect(try profile.map { try number($0, "lon") } == Array(repeating: 13.2, count: 12))
            #expect(abs(try number(profile[5], "lat") - 53.64497) < 0.00001)
            #expect(try number(profile[11], "lat") == 53.69)
            #expect(try profile.prefix(11).map { try number($0, "km") } == Array(0...10).map(Double.init))
            // 100 m at the start, 30 points up at 8 m each by kilometre 5, 350 m at the finish.
            #expect(try number(profile[0], "ele_m") == 100)
            #expect(try number(profile[5], "ele_m") == 340)
            #expect(try number(profile[11], "ele_m") == 350)
            let moving = try profile.map { try number($0, "moving_s") }
            #expect(moving.first == 0)
            #expect(moving == moving.sorted())

            // A part, every 500 m: 2, 2.5, 3, 3.5 and 4 km, up 40 m with each.
            let part = try rows(try call("get_track", model, ["from_km": 2, "to_km": 4, "step_km": 0.5]), "points")
            #expect(try part.map { try number($0, "km") } == [2, 2.5, 3, 3.5, 4])
            #expect(try part.map { try number($0, "ele_m") } == [100, 140, 180, 220, 260])
            // The moving time counts from the start of the route, not of the part.
            #expect(try number(part[0], "moving_s") > 0)
            #expect(problem("get_track", model, ["step_km": 0.01])?.contains("0.1") == true)
        }

        /// 3,262 km by the kilometre would be 3,262 rows: every 17 km gives 192.
        @Test func aLongTrackGetsAWiderStep() {
            #expect(MCPTools.rowLimit == 200)
            #expect(MCPTools.step(for: 3_262_000, asked: 1000) == 17_000)
            #expect(MCPTools.step(for: 200_000, asked: 1000) == 1000)
            #expect(MCPTools.step(for: 201_000, asked: 1000) == 2000)
            #expect(MCPTools.step(for: 10_000, asked: 100) == 100)
        }

        @Test func theWaypoints() throws {
            let model = try opened()
            let all = try rows(try call("get_waypoints", model), "waypoints")
            #expect(all.map { $0["name"] as? String } == ["Well", "CP1 Mountain Pass"])
            #expect(all.map { $0["kind"] as? String } == ["water", "checkpoint"])
            #expect(abs(try number(all[0], "km") - 2.0) < 0.05)
            #expect(abs(try number(all[1], "km") - 7.0) < 0.05)
            #expect(all.map { $0["ends_stage"] as? Bool } == [false, true])
            // The note is the file's <desc>.
            #expect(all[0]["note"] as? String == "Behind the church")
            #expect(all[1]["note"] == nil)
            // The id: the number the waypoint has in the window, after the mark of this reading.
            #expect(all.map { $0["id"] as? String } == ["\(model.waypointMark)-1", "\(model.waypointMark)-2"])
            #expect(model.waypointMark.count == 3)

            // Of a kind, and in a part.
            let checkpoints = try rows(
                try call("get_waypoints", model, ["kinds": ["checkpoint", "food"]]), "waypoints")
            #expect(checkpoints.map { $0["name"] as? String } == ["CP1 Mountain Pass"])
            let early = try rows(try call("get_waypoints", model, ["to_km": 5]), "waypoints")
            #expect(early.map { $0["name"] as? String } == ["Well"])
            #expect(problem("get_waypoints", model, ["kinds": ["castle"]])?.contains("checkpoint") == true)
            #expect(problem("get_waypoints", model, ["kinds": "water"])?.contains("list") == true)

            // A hidden one is listed as such, or left out when asked.
            model.setHidden(true) { $0.name == "Well" }
            let shown = try rows(try call("get_waypoints", model), "waypoints")
            #expect(shown.map { $0["hidden"] as? Bool } == [true, nil])
            let visible = try rows(try call("get_waypoints", model, ["include_hidden": false]), "waypoints")
            #expect(visible.map { $0["name"] as? String } == ["CP1 Mountain Pass"])
            #expect(problem("get_waypoints", model, ["include_hidden": 1])?.contains("true or false") == true)
        }

        /// With a start and a cut-off the checkpoint says when the athlete is there and what is left.
        @Test func aWaypointWithItsTimes() throws {
            let model = try opened()
            let start = try berlin("2027-07-23T06:00:00+02:00")
            model.fileSettings.start = start
            let id = try #require(model.waypoints.first { $0.name == "CP1 Mountain Pass" }).id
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
            let far = Fixture.waypoints + "  <wpt lat=\"53.65\" lon=\"14.0\"><name>Ferry</name></wpt>\n"
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line(waypoints: far)))
            _ = try #require(model.track)
            let all = try rows(try call("get_waypoints", model), "waypoints")
            let ferry = try #require(all.first { $0["name"] as? String == "Ferry" })
            #expect(all.count == 3)
            #expect(ferry["off_track"] as? Bool == true)
            #expect(ferry["km"] == nil)
            let part = try rows(try call("get_waypoints", model, ["from_km": 0, "to_km": 10.1]), "waypoints")
            #expect(part.map { $0["name"] as? String } == ["Well", "CP1 Mountain Pass"])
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
            #expect(stages.map { $0["end"] as? String } == ["CP1 Mountain Pass", "finish"])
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

        /// The line with its first 4 km asphalt and the other 6 gravel, in 100 stretches of 100 m.
        private func openedWithSurface() async throws -> ViewerModel {
            let model = ViewerModel()
            model.surfaceOnDisk = { track in
                (0..<track.stretchCount).map { $0 < track.stretchCount * 4 / 10 ? .asphalt : .gravel }
            }
            model.open(url: try Fixture.file(Fixture.line()))
            await model.surfaceDiskTask?.value
            return model
        }

        /// Kilometre 2 to 3 becomes cobbles: the asphalt before and after it stays, and so does the gravel.
        @Test func aPartOfTheSurfaceIsSetOverWhatWasMatched() async throws {
            let model = try await openedWithSurface()
            let moving = try number(
                try #require(try call("get_overview", model)["totals"] as? [String: Any]), "moving_s")
            let answer = try call("set_surface", model, ["parts": [["from_km": 2, "to_km": 3, "kind": "cobbles"]]])
            // Before, the part was inside the 4 km of asphalt.
            #expect(try rows(answer, "before").map { $0["kind"] as? String } == ["asphalt"])
            let now = try rows(answer, "surface")
            #expect(now.map { $0["kind"] as? String } == ["cobbles"])
            #expect(abs(try number(now[0], "from_km") - 2) < 0.05)
            #expect(abs(try number(now[0], "to_km") - 3) < 0.05)
            #expect(answer["unsaved"] as? Bool == true)
            // Cobbles roll harder than asphalt: the route takes longer.
            #expect(try number(try #require(answer["totals"] as? [String: Any]), "moving_s") > moving)
            let whole = try rows(try call("get_surface", model), "surface")
            #expect(whole.map { $0["kind"] as? String } == ["asphalt", "cobbles", "asphalt", "gravel"])
            let shares = try #require(try call("get_surface", model)["shares_pct"] as? [String: Any])
            #expect(try number(shares, "asphalt") == 30)
            #expect(try number(shares, "cobbles") == 10)
            #expect(try number(shares, "gravel") == 60)
        }

        @Test func aSetSurfaceIsOneStepOfUndoAndIsSaved() async throws {
            let model = try await openedWithSurface()
            _ = try call("set_surface", model, ["parts": [["from_km": 2, "to_km": 3, "kind": "cobbles"]]])
            #expect(model.undoName == L("Change Surface"))
            model.saveNow()
            // In the file: stretches 20 to 29 of 100, and their neighbours as they were.
            let saved = try GPXLoader.load(url: try #require(model.fileURL)).savedSurface
            #expect(saved.count == 100)
            #expect(saved[19] == .asphalt)
            #expect(saved[20..<30].allSatisfy { $0 == .cobbles })
            #expect(saved[30] == .asphalt)
            #expect(saved[40] == .gravel)
            model.undo()
            let back = try rows(try call("get_surface", model), "surface")
            #expect(back.map { $0["kind"] as? String } == ["asphalt", "gravel"])
            model.redo()
            #expect(try rows(try call("get_surface", model), "surface").count == 4)
        }

        /// Where nothing is matched, the parts are all there is and the rest is unknown.
        @Test func aSurfaceIsSetWhereNoneIsKnown() throws {
            let model = try opened()
            let answer = try call("set_surface", model, ["parts": [["from_km": 0, "to_km": 4, "kind": "gravel"]]])
            #expect(answer["before"] == nil)
            #expect(answer["surface_known"] as? Bool == true)
            #expect(try rows(answer, "surface").map { $0["kind"] as? String } == ["gravel"])
            let whole = try rows(try call("get_surface", model), "surface")
            #expect(whole.map { $0["kind"] as? String } == ["gravel", "unknown"])
            #expect(abs(try number(whole[0], "to_km") - 4) < 0.05)
            // Unknown alone is no surface.
            let none = try call("set_surface", model, ["parts": [["from_km": 0, "to_km": 99, "kind": "unknown"]]])
            #expect(none["surface_known"] as? Bool == false)
            #expect(none["surface"] == nil)
            #expect(model.surfaceSpans.isEmpty)
        }

        /// The later of two parts counts where they overlap, and a part of 10 m sets the one
        /// stretch of 100 m it lies in.
        @Test func partsOfTheSurfaceOverlapAndSnapToStretches() async throws {
            let model = try await openedWithSurface()
            _ = try call(
                "set_surface", model,
                [
                    "parts": [
                        ["from_km": 5, "to_km": 7, "kind": "dirt"], ["from_km": 6, "to_km": 8, "kind": "compacted"],
                        ["from_km": 1.01, "to_km": 1.02, "kind": "cobbles"],
                    ]
                ])
            let spans = try rows(try call("get_surface", model), "surface")
            #expect(
                spans.map { $0["kind"] as? String } == [
                    "asphalt", "cobbles", "asphalt", "gravel", "dirt", "compacted", "gravel",
                ])
            #expect(abs(try number(spans[1], "from_km") - 1.0) < 0.01)
            #expect(abs(try number(spans[1], "to_km") - 1.1) < 0.01)
            #expect(abs(try number(spans[4], "to_km") - 6) < 0.01)
            #expect(abs(try number(spans[5], "to_km") - 8) < 0.01)
        }

        @Test func aSurfaceThatCannotBeSetChangesNothing() async throws {
            let model = try await openedWithSurface()
            let good: [String: Any] = ["from_km": 2, "to_km": 3, "kind": "cobbles"]
            #expect(problem("set_surface", model, [:])?.contains("parts") == true)
            #expect(
                problem("set_surface", model, ["parts": [good, ["from_km": 4, "to_km": 5, "kind": "mud"]]])?
                    .contains("asphalt") == true)
            #expect(problem("set_surface", model, ["parts": [good, ["from_km": 4, "kind": "gravel"]]]) != nil)
            #expect(
                problem("set_surface", model, ["parts": [good, ["from_km": 11, "to_km": 12, "kind": "gravel"]]]) != nil)
            #expect(
                problem("set_surface", model, ["parts": [["from_km": 2, "to_km": 3, "kind": "gravel", "width": 3]]])?
                    .contains("width") == true)
            #expect(model.surfaceSpans.map(\.kind) == [.asphalt, .gravel])
            #expect(!model.hasUnsavedChanges)
            #expect(model.undoName == nil)
        }

        // MARK: The name and the direction

        @Test func theNameOfARouteIsSet() throws {
            let model = try opened()
            let answer = try call("set_name", model, ["name": "  Round the lakes "])
            #expect(answer["before"] as? String == "Line")
            #expect(answer["name"] as? String == "Round the lakes")
            #expect(answer["unsaved"] as? Bool == true)
            #expect(try call("get_overview", model)["name"] as? String == "Round the lakes")
            model.undo()
            #expect(model.trackName == "Line")
            #expect(problem("set_name", model, ["name": "   "]) != nil)
            #expect(problem("set_name", model, [:]) != nil)
            #expect(problem("set_name", model, ["name": 7]) != nil)
            #expect(model.trackName == "Line")
        }

        /// The line the other way round: 3 km up at 5 %, 5 km down at 8 %, 2 km flat. The waypoint
        /// of kilometre 2 is at 8, the checkpoint of kilometre 7 at 3, each with the id it had.
        @Test func theTrackIsReversedAndTurnedBack() throws {
            let model = try opened()
            let before = try rows(try call("get_waypoints", model), "waypoints")
            #expect(try before.map { try number($0, "km") }.map { ($0 * 10).rounded() / 10 } == [2, 7])
            let answer = try call("reverse_track", model)
            let totals = try #require(answer["totals"] as? [String: Any])
            #expect(try number(totals, "ascent_m") == 150)
            #expect(try number(totals, "descent_m") == 400)
            #expect(answer["unsaved"] as? Bool == true)
            let turned = try rows(try call("get_waypoints", model), "waypoints")
            #expect(try turned.map { try number($0, "km") }.map { ($0 * 10).rounded() / 10 } == [3, 8])
            #expect(turned.map { $0["id"] as? String } == before.reversed().map { $0["id"] as? String })
            let back = try #require(try call("reverse_track", model)["totals"] as? [String: Any])
            #expect(try number(back, "ascent_m") == 400)
            let again = try rows(try call("get_waypoints", model), "waypoints")
            #expect(again.map { $0["id"] as? String } == before.map { $0["id"] as? String })
            #expect(problem("reverse_track", model, ["again": true])?.contains("again") == true)
        }

        /// The surface turns with the track: the 4 km of asphalt at the start are the last 4 km.
        @Test func aReversedTrackHasItsSurfaceTheOtherWayRound() async throws {
            let model = try await openedWithSurface()
            _ = try call("reverse_track", model)
            let spans = try rows(try call("get_surface", model), "surface")
            #expect(spans.map { $0["kind"] as? String } == ["gravel", "asphalt"])
            #expect(abs(try number(spans[0], "to_km") - 6) < 0.05)
        }

        // MARK: Places of supply

        /// Places as the map data gives them, beside the line: a point of the line every 0.0009°
        /// of latitude, about 100 m; 0.001° of longitude at 53.6° N are about 66 m.
        private func place(
            _ id: Int64, km: Double, east: Double, kind: SupplyKind, name: String = "", rank: Int = 1,
            hours: String? = nil
        ) -> SupplyPlace {
            SupplyPlace(
                id: id, kind: kind, name: name, hours: hours, rank: rank, latitude: 53.6 + km * 0.009,
                longitude: 13.2 + east, distance: km * 1000, offset: east * 66_000)
        }

        private var places: [SupplyPlace] {
            [
                place(1, km: 1, east: 0.001, kind: .water),
                place(2, km: 3, east: 0.002, kind: .shop, name: "Village shop", rank: 2, hours: "Mo-Sa 08:00-12:00"),
                place(3, km: 4, east: 0.006, kind: .shop, name: "Supermarket", rank: 3, hours: "Mo-Sa 07:00-20:00"),
                place(-4, km: 6, east: 0.003, kind: .fuel, name: "Petrol station", rank: 2, hours: "24/7"),
                place(5, km: 8, east: 0.001, kind: .lodging, name: "Pension"),
            ]
        }

        private func supply(_ model: ViewerModel, _ more: [String: Any] = [:], places: [SupplyPlace]?) throws
            -> [String: Any]
        {
            let cache = places.map { SupplyLoader.Cache(places: $0, reach: 25_000) }
            return try object(try MCPTools.supply(of: model, try #require(model.track), cache: cache, more))
        }

        @Test func placesOfSupplyByKindDistanceAndRank() throws {
            let model = try opened()
            // As GPeeks suggests them when nothing else is said: water, shops and fuel within 500 m.
            let usual = try supply(model, places: places)
            #expect(usual["supply_known"] as? Bool == true)
            #expect(usual["kinds"] as? [String] == ["water", "shop", "fuel"])
            #expect(try number(usual, "reach_m") == 500)
            let found = try rows(usual, "places")
            // The supermarket is 396 m off, the pension is lodging.
            #expect(found.map { $0["osm"] as? String } == ["node/1", "node/2", "node/3", "way/4"])
            #expect(found.map { $0["name"] as? String } == [nil, "Village shop", "Supermarket", "Petrol station"])
            #expect(try found.map { try number($0, "km") } == [1, 3, 4, 6])
            #expect(try number(found[1], "offset_m") == 132)
            #expect(found[1]["hours"] as? String == "Mo-Sa 08:00-12:00")
            // No start: no arrival, and nothing said about being open.
            #expect(found[1]["arrival"] == nil)
            #expect(found[1]["open"] == nil)

            #expect(try rows(try supply(model, ["reach_m": 300], places: places), "places").count == 3)
            #expect(
                try rows(try supply(model, ["kinds": ["lodging"]], places: places), "places").map {
                    $0["name"] as? String
                }
                    == ["Pension"])
            #expect(
                try rows(try supply(model, ["min_rank": 2], places: places), "places").map { $0["osm"] as? String }
                    == ["node/2", "node/3", "way/4"])
            #expect(
                try rows(try supply(model, ["from_km": 2, "to_km": 5], places: places), "places").map {
                    $0["osm"] as? String
                } == ["node/2", "node/3"])
            // Further than GPeeks has looked cannot be asked for.
            #expect(throws: MCPTools.Problem.self) { try supply(model, ["reach_m": 25_001], places: places) }
            #expect(throws: MCPTools.Problem.self) { try supply(model, ["kinds": ["summit"]], places: places) }
        }

        /// Started on Friday 23 July 2027 at 13:00, the athlete is at the village shop after it has
        /// closed at noon; the petrol station is always open, the tap has no hours.
        @Test func hoursNeverExcludeSuggestions() throws {
            let model = try opened()

            let start = try berlin("2027-07-23T13:00:00+02:00")
            model.fileSettings.start = start
            let all = try rows(try supply(model, places: places), "places")
            #expect(all.map { $0["open"] as? Bool } == [nil, false, true, true])
            let arrival = try berlin(try #require(all[1]["arrival"] as? String))
            #expect(arrival > start)
            #expect(arrival < start.addingTimeInterval(3600))
            let tool = try #require(MCPTools.definitions.first { $0.name == "find_supply" })
            #expect(!tool.arguments.contains { $0.name == "open_at_arrival" })
            let legacy = try rows(try supply(model, ["open_at_arrival": true], places: places), "places")
            #expect(legacy.map { $0["osm"] as? String } == ["node/1", "node/2", "node/3", "way/4"])
            #expect(all.map { $0["osm"] as? String } == ["node/1", "node/2", "node/3", "way/4"])
        }

        @Test func supplyCategoriesUseTheirSavedWaypointTypes() throws {
            let model = try opened()
            let stops = [
                place(6, km: 1, east: 0.001, kind: .camping),
                place(7, km: 3, east: 0.001, kind: .caravan),
                place(8, km: 5, east: 0.001, kind: .hut),
                place(9, km: 9, east: 0.001, kind: .shelter),
            ]
            let args = ["kinds": ["camping", "caravan", "hut", "shelter"]]
            let found = try rows(try supply(model, args, places: stops), "places")
            #expect(found.map { $0["kind"] as? String } == ["camping", "caravan", "hut", "shelter"])
            #expect(found.map { $0["waypoint_kind"] as? String } == ["camping", "camping", "lodging", "shelter"])
            for stop in stops { model.adoptSupply(stop) }
            #expect(model.waypoints.filter { $0.kind == .camping }.count == 2)
            #expect(model.waypoints.filter { $0.kind == .lodging }.count == 1)
            #expect(model.waypoints.filter { $0.kind == .shelter }.count == 1)
            #expect(try rows(try supply(model, args, places: stops), "places").isEmpty)
        }

        /// The tap at kilometre 2 of the fixture is a waypoint already: a place 20 m from it is no suggestion.
        @Test func aPlaceThatIsAWaypointAlreadyIsLeftOut() throws {
            let model = try opened()
            let well = try #require(model.waypoints.first { $0.name == "Well" })
            let same = SupplyPlace(
                id: 9, kind: .water, name: "Well", hours: nil, rank: 1,
                latitude: well.coordinate.latitude + 0.0001,
                longitude: well.coordinate.longitude, distance: 2011, offset: 0)
            let found = try rows(try supply(model, places: places + [same]), "places")
            #expect(found.map { $0["osm"] as? String } == ["node/1", "node/2", "node/3", "way/4"])
        }

        @Test func supplySearchNeedsCoverageForTheRequestedDistance() throws {
            let model = try opened()
            let args = ["reach_m": 25_000]
            let cache = SupplyLoader.Cache(places: places, reach: 10_000)
            let short = try object(try MCPTools.supply(of: model, try #require(model.track), cache: cache, args))
            #expect(short["supply_known"] as? Bool == false)
            #expect(short["places"] == nil)
            let far = place(11, km: 3, east: 0.3, kind: .shop)
            let full = try supply(model, args, places: [far])
            #expect(try rows(full, "places").first?["osm"] as? String == "node/11")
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
            #expect(text.contains("CP1 Mountain Pass"))
        }

        // MARK: Changing a route

        private func pairs(_ answer: [String: Any]) throws -> [(before: [String: Any], after: [String: Any])] {
            try rows(answer, "changed").map {
                (try #require($0["before"] as? [String: Any]), try #require($0["after"] as? [String: Any]))
            }
        }

        /// Three at once: one onto the track at 5 km; one beside it where the thing is, 33 m east
        /// of the point at 3 km; and one that lies at 4 km but counts at 9 km, as given.
        @Test func waypointsAreAddedInOneStep() throws {
            let model = try opened()
            let mark = model.waypointMark
            let answer = try call(
                "add_waypoints", model,
                [
                    "waypoints": [
                        ["km": 5, "kind": "food", "name": "Hut", "stop_s": 1800, "note": "Cake"],
                        ["lat": 53.627, "lon": 13.2005, "kind": "shop"],
                        [
                            "km": 9, "lat": 53.636, "lon": 13.2, "kind": "water", "ends_stage": true,
                            "cutoff": "2027-07-23T12:00:00+02:00",
                        ],
                    ]
                ])
            // In the order given, numbered on from the two of the file.
            let new = try rows(answer, "added")
            #expect(new.map { $0["id"] as? String } == ["\(mark)-3", "\(mark)-4", "\(mark)-5"])
            // One without a name has that of its kind.
            #expect(new.map { $0["name"] as? String } == ["Hut", "Shop", "Water"])
            #expect(new.map { $0["kind"] as? String } == ["food", "shop", "water"])
            #expect(try number(new[0], "km") == 5)
            // On the track: 5 km north of 53.6° N are 0.045° of latitude.
            #expect(abs(try number(new[0], "lat") - 53.645) < 0.0005)
            #expect(try number(new[0], "lon") == 13.2)
            #expect(try number(new[0], "stop_s") == 1800)
            #expect(new[0]["note"] as? String == "Cake")
            #expect(abs(try number(new[1], "km") - 3) < 0.05)
            #expect(try number(new[1], "lat") == 53.627)
            #expect(try number(new[1], "lon") == 13.2005)
            #expect(try number(new[2], "km") == 9)
            #expect(try number(new[2], "lat") == 53.636)
            #expect(new[2]["cutoff"] as? String == "2027-07-23T12:00:00+02:00")
            // A stage ends where food is, and at the water because that was said.
            #expect(new.map { $0["ends_stage"] as? Bool } == [true, false, true])
            // Not saved, and the tests' GPeeks does not save by itself.
            #expect(answer["unsaved"] as? Bool == true)
            #expect(answer["autosave"] as? Bool == false)

            // The window has them in the order of the route, and no editor opens for them.
            #expect(model.waypoints.map(\.name) == ["Well", "Shop", "Hut", "CP1 Mountain Pass", "Water"])
            #expect(model.waypoints[2].elevation == 340)
            #expect(model.editingWaypoint == nil)
            #expect(model.hasUnsavedChanges)
            // All three are one step.
            #expect(model.undoName == "Add Waypoints")
            model.undo()
            #expect(model.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(model.undoName == nil)

            // One alone is named as one, and never gets the id of one that was taken back.
            let one = try rows(try call("add_waypoints", model, ["waypoints": [["km": 1]]]), "added")
            #expect(one.map { $0["id"] as? String } == ["\(mark)-6"])
            #expect(one.map { $0["kind"] as? String } == ["other"])
            #expect(model.undoName == "Add Waypoint")
        }

        /// What cannot be is said, and nothing is added then, the ones before it neither.
        @Test func aWaypointThatCannotBeAddedLeavesTheRouteAsItIs() throws {
            let model = try opened()
            func refused(_ waypoints: [[String: Any]]) -> String? {
                problem("add_waypoints", model, ["waypoints": waypoints])
            }
            let good: [String: Any] = ["km": 5, "kind": "food"]
            #expect(refused([good, ["name": "Nowhere"]])?.contains("needs a place") == true)
            // The line is 10.01 km long.
            #expect(refused([good, ["km": 11]])?.contains("10.01 km long") == true)
            #expect(refused([good, ["km": -1]])?.contains("between 0") == true)
            #expect(refused([good, ["lat": 53.6]])?.contains("go together") == true)
            #expect(refused([good, ["lat": 153.6, "lon": 13.2]])?.contains("-90 and 90") == true)
            #expect(refused([good, ["km": 5, "colour": "red"]])?.contains("no `colour`") == true)
            // A new waypoint has no id to give.
            #expect(refused([good, ["km": 5, "id": "abc-9"]])?.contains("no `id`") == true)
            #expect(refused([good, ["km": 5, "kind": "castle"]])?.contains("checkpoint") == true)
            #expect(refused([good, ["km": 5, "name": "  "]])?.contains("cannot be empty") == true)
            #expect(refused([good, ["km": 5, "stop_s": -60]])?.contains("0 or more") == true)
            // A time without the offset of its zone is no time: nobody knows when it is.
            #expect(refused([good, ["km": 5, "cutoff": "2027-07-23T12:00:00"]])?.contains("offset") == true)
            #expect(refused([])?.contains("at least one") == true)
            #expect(problem("add_waypoints", model, [:])?.contains("at least one") == true)
            #expect(model.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(model.undoName == nil)
            #expect(!model.hasUnsavedChanges)
        }

        /// Two waypoints changed in one call: the answer has each as it was and as it is.
        @Test func waypointsAreChangedInOneStep() throws {
            let model = try opened()
            let start = try berlin("2027-07-23T06:00:00+02:00")
            model.fileSettings.start = start
            let mark = model.waypointMark
            let changed = try pairs(
                try call(
                    "update_waypoints", model,
                    [
                        "waypoints": [
                            ["id": "\(mark)-1", "name": "Village well", "note": NSNull()],
                            ["id": "\(mark)-2", "kind": "food", "stop_s": 1200, "cutoff": "2027-07-23T10:00:00+02:00"],
                        ]
                    ]))
            #expect(changed.count == 2)
            #expect(changed[0].before["name"] as? String == "Well")
            #expect(changed[0].before["note"] as? String == "Behind the church")
            #expect(changed[0].after["name"] as? String == "Village well")
            #expect(changed[0].after["note"] == nil)
            // What was not given stays.
            #expect(changed[0].after["kind"] as? String == "water")
            #expect(changed[0].after["id"] as? String == "\(mark)-1")
            #expect(changed[1].before["kind"] as? String == "checkpoint")
            #expect(changed[1].before["stop_s"] == nil)
            #expect(changed[1].before["cutoff"] == nil)
            #expect(changed[1].after["kind"] as? String == "food")
            #expect(changed[1].after["name"] as? String == "CP1 Mountain Pass")
            #expect(try number(changed[1].after, "stop_s") == 1200)
            #expect(changed[1].after["cutoff"] as? String == "2027-07-23T10:00:00+02:00")
            // Four hours for 7 km: hours to spare; and the stop is between arriving and leaving.
            #expect(changed[1].after["reserve"] as? String == "ok")
            let arrival = try berlin(try #require(changed[1].after["arrival"] as? String))
            #expect(
                try berlin(try #require(changed[1].after["departure"] as? String)).timeIntervalSince(arrival) == 1200)

            // Both are one step, and it takes back both.
            #expect(model.undoName == "Change Waypoints")
            model.undo()
            #expect(model.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(model.waypoints.map(\.kind) == [.water, .checkpoint])
            #expect(model.waypoints[0].note == "Behind the church")
            #expect(model.waypoints[1].stop == nil)
        }

        @Test func aWaypointIsMovedHiddenAndFreedOfItsTimes() throws {
            let model = try opened()
            let well = "\(model.waypointMark)-1"
            let pass = "\(model.waypointMark)-2"
            func change(_ id: String, _ values: [String: Any]) throws -> (before: [String: Any], after: [String: Any]) {
                var waypoint = values
                waypoint["id"] = id
                return try #require(try pairs(try call("update_waypoints", model, ["waypoints": [waypoint]])).first)
            }
            // Onto the track at 8 km: beyond the checkpoint at 7 km, at 500 m less 1 km at 5 %.
            let moved = try change(well, ["km": 8])
            #expect(abs(try number(moved.before, "km") - 2) < 0.05)
            #expect(try number(moved.after, "km") == 8)
            #expect(abs(try number(moved.after, "lat") - 53.672) < 0.0005)
            #expect(model.waypoints.map(\.name) == ["CP1 Mountain Pass", "Well"])
            #expect(model.waypoints[1].elevation == 450)
            #expect(model.undoName == "Change Waypoint")

            // A checkpoint ends a stage until it is said not to; said to again, it follows its kind.
            #expect(try change(pass, ["ends_stage": false]).after["ends_stage"] as? Bool == false)
            #expect(model.waypoints[0].stageEnd == false)
            #expect(try change(pass, ["ends_stage": true]).after["ends_stage"] as? Bool == true)
            #expect(model.waypoints[0].stageEnd == nil)

            // A stop and a cut-off, and both away again: with null, the stop also with 0.
            let timed = try change(pass, ["stop_s": 600, "cutoff": "2027-07-23T10:00:00+02:00"])
            #expect(try number(timed.after, "stop_s") == 600)
            let freed = try change(pass, ["stop_s": 0, "cutoff": NSNull()])
            #expect(freed.before["cutoff"] as? String == "2027-07-23T10:00:00+02:00")
            #expect(freed.after["stop_s"] == nil)
            #expect(freed.after["cutoff"] == nil)
            #expect(model.waypoints[0].stop == nil)
            #expect(model.waypoints[0].cutoff == nil)
            #expect(try change(pass, ["stop_s": 600]).after["stop_s"] != nil)
            #expect(try change(pass, ["stop_s": NSNull()]).after["stop_s"] == nil)

            let hidden = try change(well, ["hidden": true])
            #expect(hidden.before["hidden"] == nil)
            #expect(hidden.after["hidden"] as? Bool == true)
            #expect(model.waypoints[1].hidden)
        }

        /// The same values again are no change: no step to undo, and nothing to save.
        @Test func aChangeThatChangesNothingIsNoStep() throws {
            let model = try opened()
            let answer = try call(
                "update_waypoints", model,
                ["waypoints": [["id": "\(model.waypointMark)-1", "name": "Well", "kind": "water", "stop_s": 0]]])
            let same = try #require(try pairs(answer).first)
            #expect(same.before["name"] as? String == same.after["name"] as? String)
            #expect(answer["unsaved"] as? Bool == false)
            #expect(model.undoName == nil)
            #expect(!model.hasUnsavedChanges)
        }

        @Test func aWaypointThatIsNotThereIsNotChanged() throws {
            let model = try opened()
            let mark = model.waypointMark
            let other = mark == "aaa" ? "bbb" : "aaa"
            func refused(_ tool: String, _ arguments: [String: Any]) -> String? { problem(tool, model, arguments) }
            let good: [String: Any] = ["id": "\(mark)-1", "name": "Village well"]
            // An id from before the file was read anew, with the mark of then.
            #expect(
                refused("update_waypoints", ["waypoints": [good, ["id": "\(other)-2", "name": "x"]]])?
                    .contains("read the file anew") == true)
            #expect(
                refused("update_waypoints", ["waypoints": [good, ["id": "\(mark)-9", "name": "x"]]])?
                    .contains("No waypoint has the id \(mark)-9") == true)
            #expect(
                refused("update_waypoints", ["waypoints": [good, ["id": "2"]]])?.contains("No waypoint has the id 2")
                    == true)
            #expect(refused("update_waypoints", ["waypoints": [good, ["name": "x"]]])?.contains("is missing") == true)
            #expect(
                refused("update_waypoints", ["waypoints": [good, ["id": "\(mark)-2", "km": 30]]])?.contains("10.01 km")
                    == true)
            #expect(
                refused("delete_waypoints", ["ids": ["\(mark)-1", "\(other)-2"]])?.contains("read the file anew")
                    == true)
            #expect(
                refused("delete_waypoints", ["ids": ["\(mark)-1", "\(mark)-9"]])?.contains("No waypoint has the id")
                    == true)
            #expect(refused("delete_waypoints", ["ids": [String]()])?.contains("at least one") == true)
            // Nothing of any of these calls was carried out.
            #expect(model.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(model.undoName == nil)
        }

        /// Deleted waypoints come back in the answer in full, and with one Undo in the window.
        @Test func waypointsAreDeletedInOneStep() throws {
            let model = try opened()
            let mark = model.waypointMark
            let answer = try call("delete_waypoints", model, ["ids": ["\(mark)-2", "\(mark)-1", "\(mark)-2"]])
            let deleted = try rows(answer, "deleted")
            // Each once, in the order asked for.
            #expect(deleted.map { $0["name"] as? String } == ["CP1 Mountain Pass", "Well"])
            #expect(deleted[1]["note"] as? String == "Behind the church")
            #expect(deleted[1]["kind"] as? String == "water")
            #expect(try number(deleted[1], "lat") == 53.618)
            #expect(answer["unsaved"] as? Bool == true)
            #expect(model.waypoints.isEmpty)
            #expect(model.undoName == "Delete Waypoints")
            model.undo()
            // The same waypoints under the same ids.
            #expect(
                try rows(try call("get_waypoints", model), "waypoints").map { $0["id"] as? String }
                    == ["\(mark)-1", "\(mark)-2"])
            _ = try call("delete_waypoints", model, ["ids": ["\(mark)-1"]])
            #expect(model.waypoints.map(\.name) == ["CP1 Mountain Pass"])
            #expect(model.undoName == "Delete Waypoint")
        }

        /// A start, and a rider of 100 W: the answer has the settings before and after and the
        /// new totals. Twice the power is faster, and each call is a step of its own.
        @Test func theSettingsOfARouteAreSet() throws {
            // What a rider is set to is remembered for the next file: the tests after this one find it as it was.
            let remembered = RideSettings.lastUsed
            defer { remembered.store() }
            let model = try opened()
            let first = try call(
                "set_settings", model,
                ["start": "2027-07-23T06:00:00+02:00", "daynight": true, "power": 100, "mass": 80, "bike": "road"])
            let before = try #require(first["before"] as? [String: Any])
            #expect(before["start"] == nil)
            #expect(before["daynight"] as? Bool == false)
            // As GPeeks has a rider at first.
            #expect(try number(before, "power") == 150)
            #expect(before["bike"] as? String == "gravel")
            let settings = try #require(first["settings"] as? [String: Any])
            #expect(settings["start"] as? String == "2027-07-23T06:00:00+02:00")
            #expect(settings["daynight"] as? Bool == true)
            #expect(try number(settings, "power") == 100)
            #expect(try number(settings, "mass") == 80)
            #expect(settings["bike"] as? String == "road")
            // What was not given stays.
            #expect(try number(settings, "maxspeed") == 45)
            #expect(settings["sport"] as? String == "cycling")
            let slow = try #require(first["totals"] as? [String: Any])
            let finish = try berlin(try #require(slow["finish"] as? String))
            #expect(
                abs(finish.timeIntervalSince(try berlin("2027-07-23T06:00:00+02:00")) - (try number(slow, "elapsed_s")))
                    <= 1)
            #expect(first["unsaved"] as? Bool == true)
            #expect(first["autosave"] as? Bool == false)
            #expect(model.fileSettings.ride.power == 100)
            #expect(model.undoName == "Change Settings")

            let second = try call("set_settings", model, ["power": 200, "cutoff": "2027-07-23T19:30:00+02:00"])
            #expect(try number(try #require(second["before"] as? [String: Any]), "power") == 100)
            let fast = try #require(second["totals"] as? [String: Any])
            #expect(try number(fast, "moving_s") < (try number(slow, "moving_s")))
            #expect(fast["cutoff"] as? String == "2027-07-23T19:30:00+02:00")
            // Thirteen and a half hours for 10 km.
            #expect(fast["reserve"] as? String == "ok")

            // The second call is taken back by itself, then the first.
            model.undo()
            #expect(model.fileSettings.ride.power == 100)
            #expect(model.fileSettings.cutoff == nil)
            #expect(model.fileSettings.start != nil)
            model.undo()
            #expect(model.fileSettings.start == nil)
            #expect(model.fileSettings.ride.power == 150)
            #expect(model.undoName == nil)
        }

        /// The notes on the route: the overview has them once there are any, set_notes puts a
        /// text in the place of what was there, and null takes them away. One step each.
        @Test func theNotesOfARoute() throws {
            let model = try opened()
            #expect(try call("get_overview", model)["notes"] == nil)
            let first = try call("set_notes", model, ["notes": "Ferry at 14:00\nbook ahead"])
            #expect(first["before"] == nil)
            #expect(first["notes"] as? String == "Ferry at 14:00\nbook ahead")
            #expect(first["unsaved"] as? Bool == true)
            #expect(first["autosave"] as? Bool == false)
            #expect(model.notes == "Ferry at 14:00\nbook ahead")
            #expect(model.undoName == "Edit Notes")
            #expect(try call("get_overview", model)["notes"] as? String == "Ferry at 14:00\nbook ahead")
            // The route plan has them below its first line of figures.
            let id = try #require(MCPTools.routeID(of: model))
            let plan = try MCPTools.call("get_route_plan", arguments: ["route": id], models: [model])
            #expect(plan.contains("\n\nFerry at 14:00  \nbook ahead\n\n- **"))

            let second = try call("set_notes", model, ["notes": NSNull()])
            #expect(second["before"] as? String == "Ferry at 14:00\nbook ahead")
            #expect(second["notes"] == nil)
            #expect(!model.hasNotes)
            #expect(try call("get_overview", model)["notes"] == nil)
            // Nothing but spaces is none either.
            _ = try call("set_notes", model, ["notes": "  \n"])
            #expect(model.notes == "")

            #expect(problem("set_notes", model, [:])?.contains("`notes` is missing") == true)
            #expect(problem("set_notes", model, ["notes": 5])?.contains("has to be a text") == true)
        }

        /// Without its start a route has no night to shade either.
        @Test func theStartIsTakenAwayWithNull() throws {
            let model = try opened()
            _ = try call("set_settings", model, ["start": "2027-07-23T06:00:00+02:00", "daynight": true])
            #expect(model.fileSettings.dayNight)
            let answer = try call("set_settings", model, ["start": NSNull()])
            let settings = try #require(answer["settings"] as? [String: Any])
            #expect(settings["start"] == nil)
            #expect(settings["daynight"] as? Bool == false)
            #expect(model.fileSettings.start == nil)
            #expect(try #require(answer["totals"] as? [String: Any])["finish"] == nil)
        }

        /// On foot the estimate runs on other numbers: 10 km at 5 km/h on the flat are two hours
        /// at the least, and the 400 m up make it more.
        @Test func aRouteBecomesOneOnFoot() throws {
            let remembered = FootSettings.lastUsed(.hiking)
            defer { remembered.store(for: .hiking) }
            let model = try opened()
            let cycling = try number(
                try #require(try call("get_overview", model)["totals"] as? [String: Any]), "moving_s")
            let answer = try call(
                "set_settings", model, ["sport": "hiking", "flatspeed": 5, "climbrate": 400, "pause": 5])
            let settings = try #require(answer["settings"] as? [String: Any])
            #expect(settings["sport"] as? String == "hiking")
            #expect(try number(settings, "flatspeed") == 5)
            #expect(try number(settings, "climbrate") == 400)
            #expect(try number(settings, "pause") == 5)
            // Those of the bike are not of this route any more.
            #expect(settings["power"] == nil)
            let totals = try #require(answer["totals"] as? [String: Any])
            #expect(try number(totals, "moving_s") > 7200)
            #expect(try number(totals, "moving_s") > cycling)
            // Five minutes of breaks in every hour.
            #expect(abs(try number(totals, "breaks_s") - (try number(totals, "moving_s")) / 12) <= 2)
            #expect(model.fileSettings.sport == .hiking)
        }

        @Test func settingsThatCannotBeAreSaidAndNothingIsSet() throws {
            let model = try opened()
            func refused(_ arguments: [String: Any]) -> String? { problem("set_settings", model, arguments) }
            #expect(refused([:])?.contains("Nothing to set") == true)
            #expect(refused(["speed": 30])?.contains("no `speed`") == true)
            #expect(refused(["daynight": true])?.contains("with a start") == true)
            #expect(refused(["start": "tomorrow at six"])?.contains("offset") == true)
            #expect(refused(["power": 0])?.contains("1 or more") == true)
            #expect(refused(["pause": -5])?.contains("0 or more") == true)
            #expect(refused(["bike": "tandem"])?.contains("gravel") == true)
            #expect(refused(["sport": "kayaking"])?.contains("hiking") == true)
            // The numbers of the other sport would change nothing, so they are not taken in silence.
            #expect(refused(["power": 200, "flatspeed": 5])?.contains("of a route on foot") == true)
            #expect(refused(["sport": "running", "power": 200])?.contains("of a route by bike") == true)
            // A good value beside a bad one is not set either.
            #expect(refused(["power": 222, "mass": 0])?.contains("1 or more") == true)
            #expect(model.fileSettings.ride.power == 150)
            #expect(model.fileSettings.sport == .cycling)
            #expect(model.undoName == nil)
            #expect(!model.hasUnsavedChanges)
        }

        // MARK: Trying other settings

        /// What a rider of 300 W would take, worked out beside the route: nothing of the route
        /// changes, and nothing is remembered for the next file.
        @Test func otherSettingsAreTriedWithoutSettingThem() throws {
            let model = try opened()
            let remembered = RideSettings.lastUsed
            let answer = try call("estimate_with", model, ["power": 300, "start": "2027-07-23T06:00:00+02:00"])
            let settings = try #require(answer["settings"] as? [String: Any])
            #expect(try number(settings, "power") == 300)
            #expect(settings["start"] as? String == "2027-07-23T06:00:00+02:00")
            // What was not given is as the route has it.
            #expect(
                try number(settings, "mass")
                    == (try number(try #require(try call("get_overview", model)["settings"] as? [String: Any]), "mass"))
            )
            let tried = try #require(answer["totals"] as? [String: Any])
            let current = try #require(answer["current_totals"] as? [String: Any])
            // Twice the power is faster; the route itself has no start and so no finish.
            #expect(try number(tried, "moving_s") < (try number(current, "moving_s")))
            #expect(try number(tried, "km") == (try number(current, "km")))
            #expect(tried["finish"] != nil)
            #expect(current["finish"] == nil)

            #expect(model.fileSettings.ride.power == remembered.power)
            #expect(model.fileSettings.start == nil)
            #expect(!model.hasUnsavedChanges)
            #expect(model.undoName == nil)
            #expect(RideSettings.lastUsed == remembered)
            // With nothing to try it is the route as it is.
            let same = try call("estimate_with", model)
            #expect(
                (same["totals"] as? NSDictionary) == (same["current_totals"] as? NSDictionary))
        }

        /// What was tried is what comes of setting it: the totals, the checkpoint with its
        /// cut-off, and the dark on the way are the same from estimate_with as from the tools
        /// that read the route once set_settings has set the same.
        @Test func whatIsTriedIsWhatSettingItGives() throws {
            let remembered = RideSettings.lastUsed
            defer { remembered.store() }
            let model = try opened()
            let mark = model.waypointMark
            // A stop of a quarter of an hour at the well, and the checkpoint at 7 km closes at six in the evening.
            _ = try call(
                "update_waypoints", model,
                [
                    "waypoints": [
                        ["id": "\(mark)-1", "stop_s": 900],
                        ["id": "\(mark)-2", "cutoff": "2026-12-10T18:00:00+01:00"],
                    ]
                ])
            // Started at half past three in December, the sun sets on the way.
            let values: [String: Any] = [
                "start": "2026-12-10T15:30:00+01:00", "cutoff": "2026-12-10T19:00:00+01:00", "power": 120, "pause": 10,
            ]
            let tried = try call("estimate_with", model, values)
            #expect(try rows(tried, "sun").map { $0["event"] as? String } == ["sunset"])
            #expect(try rows(tried, "dark").isEmpty == false)
            let cutoffs = try rows(tried, "cutoffs")
            // Only the checkpoint has a cut-off. Lifting 90 kg by 400 m is 353 kJ, at 120 W 49 minutes
            // for that alone; with the flat, the breaks and the stop about an hour and a half of the
            // two and a half there are, which leaves more than the quarter of an hour that is tight.
            #expect(cutoffs.map { $0["id"] as? String } == ["\(mark)-2"])
            #expect(cutoffs[0]["reserve"] as? String == "ok")

            let set = try call("set_settings", model, values)
            #expect((tried["totals"] as? NSDictionary) == (set["totals"] as? NSDictionary))
            #expect((tried["settings"] as? NSDictionary) == (set["settings"] as? NSDictionary))
            let checkpoint = try #require(try rows(try call("get_waypoints", model), "waypoints").last)
            #expect((cutoffs[0] as NSDictionary) == (checkpoint as NSDictionary))
            let daylight = try call("get_daylight", model)
            #expect((tried["dark"] as? NSArray) == (daylight["dark"] as? NSArray))
            #expect((tried["sun"] as? NSArray) == (daylight["sun"] as? NSArray))
        }

        /// The checkpoint at 7 km closes ten minutes after the start: no rider is there by then.
        /// It closes six hours after it: every rider is.
        @Test func aCutOffThatIsMissedWithTheSettingsTried() throws {
            let model = try opened()
            _ = try call(
                "update_waypoints", model,
                ["waypoints": [["id": "\(model.waypointMark)-2", "cutoff": "2027-07-23T06:10:00+02:00"]]])
            let late = try #require(
                try rows(try call("estimate_with", model, ["start": "2027-07-23T06:00:00+02:00"]), "cutoffs").first)
            #expect(late["reserve"] as? String == "late")
            #expect(try number(late, "reserve_s") < 0)
            // The reserve is the cut-off less the arrival.
            let arrival = try berlin(try #require(late["arrival"] as? String))
            #expect(
                abs(
                    (try berlin("2027-07-23T06:10:00+02:00")).timeIntervalSince(arrival)
                        - (try number(late, "reserve_s"))) <= 1)
            let early = try #require(
                try rows(try call("estimate_with", model, ["start": "2027-07-23T00:10:00+02:00"]), "cutoffs").first)
            #expect(early["reserve"] as? String == "ok")
            // Without a start nothing can be said of a cut-off.
            #expect(try #require(try rows(try call("estimate_with", model), "cutoffs").first)["reserve"] == nil)
            // What cannot be set cannot be tried either.
            #expect(problem("estimate_with", model, ["power": 0])?.contains("1 or more") == true)
            #expect(problem("estimate_with", model, ["speed": 30])?.contains("no `speed`") == true)
        }

        // MARK: Showing

        /// What the window shows follows the tool; the route stays as it is.
        @Test func theWindowShowsWhatIsAskedFor() throws {
            let model = try opened()
            let part = try call("show", model, ["from_km": 2, "to_km": 7])
            #expect(part["shown"] as? String == "part")
            #expect(model.zoom == 2000...7000)
            let view = try #require(part["view"] as? [String: Any])
            #expect(try number(view, "from_km") == 2)
            #expect(try number(view, "to_km") == 7)

            // Nothing but the route: all of it again, and the map fits it in.
            let fits = model.fitCount
            let whole = try call("show", model)
            #expect(whole["shown"] as? String == "route")
            #expect(whole["view"] == nil)
            #expect(model.zoom == nil)
            #expect(model.fitCount == fits + 1)
            // From the start to beyond the finish is the whole route too.
            _ = try call("show", model, ["from_km": 5])
            #expect(model.zoom?.lowerBound == 5000)
            #expect(try call("show", model, ["from_km": 0, "to_km": 50])["shown"] as? String == "route")
            #expect(model.zoom == nil)

            // The checkpoint at 7 km: set off, with 2.5 km to either side.
            let checkpoint = try call("show", model, ["waypoint": "\(model.waypointMark)-2"])
            #expect(checkpoint["shown"] as? String == "waypoint")
            #expect(model.markedWaypoint == 2)
            let around = try #require(model.zoom)
            #expect(abs(around.lowerBound - 4500) < 50)
            #expect(abs(around.upperBound - 9500) < 50)

            // The climb from 2 to 7 km with 35 % of its 5 km before and after it; the descent
            // from 7 km to the finish with 1 km before it, and the finish after it.
            let climb = try call("show", model, ["climb": 1])
            #expect(climb["shown"] as? String == "climb")
            #expect(model.selectedSection == "c1")
            let up = try #require(climb["view"] as? [String: Any])
            #expect(abs(try number(up, "from_km") - 0.25) < 0.15)
            #expect(abs(try number(up, "to_km") - 8.75) < 0.15)
            #expect(try call("show", model, ["descent": 1])["shown"] as? String == "descent")
            #expect(model.selectedSection == "d1")
            #expect(abs(try #require(model.zoom).lowerBound - 6000) < 150)

            #expect(!model.hasUnsavedChanges)
            #expect(model.undoName == nil)
        }

        @Test func whatCannotBeShownIsSaid() throws {
            let model = try opened()
            _ = try call("show", model, ["from_km": 2, "to_km": 7])
            #expect(problem("show", model, ["climb": 5])?.contains("it has 1") == true)
            #expect(problem("show", model, ["descent": 2])?.contains("with `descents`") == true)
            #expect(
                problem("show", model, ["climb": 1, "from_km": 2, "to_km": 4])?.contains("One thing at a time") == true)
            #expect(
                problem("show", model, ["climb": 1, "waypoint": "\(model.waypointMark)-1"])?.contains("One thing")
                    == true)
            #expect(problem("show", model, ["from_km": 2, "to_km": 2.02])?.contains("at least 50 m") == true)
            #expect(problem("show", model, ["waypoint": "\(model.waypointMark)-9"])?.contains("No waypoint") == true)
            // The window still shows what it showed.
            #expect(model.zoom == 2000...7000)
        }

        /// The app's end of the socket: a line with the tool and its arguments in, a line with
        /// the text or the reason out.
        @Test func theSocketsLinesCarryTheToolsAnswerOrItsReason() async throws {
            let listed = try object(
                String(decoding: await MCPTools.answer(to: #"{"tool":"list_routes","arguments":{}}"#), as: UTF8.self))
            #expect(listed["error"] == nil)
            let text = try #require(listed["text"] as? String)
            #expect(try object(text)["routes"] is [Any])
            let failed = try object(
                String(decoding: await MCPTools.answer(to: #"{"tool":"get_overview","arguments":{}}"#), as: UTF8.self))
            #expect(failed["text"] == nil)
            #expect((failed["error"] as? String)?.contains("route") == true)
            for line in ["nonsense", #"{"tool":"mow_the_lawn"}"#] {
                let answer = await MCPTools.answer(to: line)
                #expect(!answer.contains(10))
                #expect(try object(String(decoding: answer, as: UTF8.self))["error"] is String)
            }
        }

        // MARK: What the window draws

        /// Settings of a test's own, which no view reads and no run before has written.
        private func ownDefaults() throws -> (defaults: UserDefaults, name: String) {
            let name = "GPeeksTests-" + UUID().uuidString
            return (try #require(UserDefaults(suiteName: name)), name)
        }

        /// Until the user sets them: Apple's map, the climbs coloured, and the markers of the
        /// kilometres, the waypoints and the climbs.
        @Test func theDisplayIsSaidAsItIs() throws {
            let own = try ownDefaults()
            defer { own.defaults.removePersistentDomain(forName: own.name) }
            let display = try object(MCPTools.display(in: own.defaults))
            #expect(display["map"] as? String == "dark")
            let on = ["climb_colours", "km_markers", "waypoints", "climbs"]
            let off = ["surface", "descent_colours", "average_gradient", "descents"]
            for name in on { #expect(display[name] as? Bool == true, "\(name)") }
            for name in off { #expect(display[name] as? Bool == false, "\(name)") }
            #expect(display.count == 9)

            // The overview and what `show` answers have it too.
            let model = try opened()
            #expect(try call("get_overview", model)["display"] is [String: Any])
            #expect(try call("show", model, ["climb": 1])["display"] is [String: Any])
        }

        @Test func thePreviousAppleMapNameAlwaysMeansDark() throws {
            let own = try ownDefaults()
            defer { own.defaults.removePersistentDomain(forName: own.name) }
            own.defaults.set("standard", forKey: "mapKind")
            #expect(MapKind(rawValue: "standard")?.rawValue == "dark")
            #expect(try object(MCPTools.display(in: own.defaults))["map"] as? String == "dark")
            for name in ["light", "dark", "standard"] {
                let expected = name == "light" ? "light" : "dark"
                let answer = try object(try MCPTools.setDisplay(["map": name], in: own.defaults))
                #expect((answer["display"] as? [String: Any])?["map"] as? String == expected)
                #expect(own.defaults.string(forKey: "mapKind") == expected)
            }
        }

        /// Only what is given changes, in the settings the views read: the key of each switch
        /// is the one its view has.
        @Test func theDisplayIsSetAsTheUserSetsIt() throws {
            let own = try ownDefaults()
            defer { own.defaults.removePersistentDomain(forName: own.name) }
            // What was written, not what is read: the tests pin some of these settings, and a
            // pinned one is read as pinned whatever is written.
            func written(_ key: String) -> Any? { own.defaults.persistentDomain(forName: own.name)?[key] }
            let answer = try object(
                try MCPTools.setDisplay(["map": "cyclosm", "climbs": false, "descents": true], in: own.defaults))
            let before = try #require(answer["before"] as? [String: Any])
            let now = try #require(answer["display"] as? [String: Any])
            #expect(before["map"] as? String == "dark")
            #expect(before["climbs"] as? Bool == true)
            #expect(before["descents"] as? Bool == false)
            #expect(now["map"] as? String == "cyclosm")
            #expect(now["climbs"] as? Bool == false)
            #expect(now["descents"] as? Bool == true)
            // What was not given is as before.
            for name in ["surface", "climb_colours", "descent_colours", "average_gradient", "km_markers", "waypoints"] {
                #expect(now[name] as? Bool == before[name] as? Bool, "\(name)")
            }
            #expect(written("mapKind") as? String == "cyclosm")
            #expect(written("showClimbPins") as? Bool == false)
            #expect(written("showDescentPins") as? Bool == true)
            #expect(written("showWaypoints") == nil)

            // Every switch, by its key.
            let keys = [
                "surface": "showSurface", "climb_colours": "showClimbColors", "descent_colours": "colorDescents",
                "average_gradient": "averageColor", "km_markers": "showKmMarkers", "waypoints": "showWaypoints",
                "climbs": "showClimbPins", "descents": "showDescentPins",
            ]
            for (name, key) in keys {
                _ = try MCPTools.setDisplay([name: true], in: own.defaults)
                #expect(written(key) as? Bool == true, "\(name)")
                let back = try object(try MCPTools.setDisplay([name: false], in: own.defaults))
                #expect(written(key) as? Bool == false, "\(name)")
                #expect((back["display"] as? [String: Any])?[name] as? Bool == false, "\(name)")
            }
        }

        /// A call with a mistake in it sets nothing, the part that was right neither.
        @Test func aDisplayThatCannotBeSetChangesNothing() throws {
            let own = try ownDefaults()
            defer { own.defaults.removePersistentDomain(forName: own.name) }
            func problem(_ arguments: [String: Any]) -> String? {
                do {
                    _ = try MCPTools.setDisplay(arguments, in: own.defaults)
                    return nil
                } catch {
                    return (error as? MCPTools.Problem)?.text
                }
            }
            #expect(problem([:])?.contains("Nothing to set") == true)
            #expect(
                problem(["climbs": false, "map": "google"])?.contains(
                    "one of: dark, light, satellite, hybrid, osm, cyclosm") == true)
            #expect(
                problem(["climbs": false, "waypoints": "off"])?.contains("`waypoints` has to be true or false") == true)
            #expect(problem(["climbs": false, "units": "imperial"])?.contains("The display has no `units`") == true)
            // It is of the app: it takes no route.
            #expect(problem(["climbs": false, "route": "a3f9c21e"])?.contains("The display has no `route`") == true)
            #expect(own.defaults.object(forKey: "showClimbPins") == nil)
            #expect(own.defaults.object(forKey: "mapKind") == nil)
        }

        // MARK: A picture

        private func pictureProblem(_ model: ViewerModel, _ more: [String: Any]) async -> String? {
            var arguments = more
            arguments["route"] = MCPTools.routeID(of: model)
            do {
                _ = try await MCPTools.picture(arguments, models: [model], into: try Fixture.folder())
                return nil
            } catch {
                return (error as? MCPTools.Problem)?.text
            }
        }

        /// The profile needs no window: the picture is written, and the window stays where it
        /// was, at another part, with the route as it was.
        @Test func aPictureOfTheProfileIsWrittenToAFile() async throws {
            let model = try opened()
            model.setZoom(1_000...3_000)
            let folder = try Fixture.folder()
            let arguments: [String: Any] = [
                "route": try #require(MCPTools.routeID(of: model)), "of": "profile", "from_km": 2, "to_km": 7,
            ]
            let taken = try await MCPTools.picture(arguments, models: [model], into: folder)
            let answer = try object(taken.text)
            #expect(answer["shown"] as? String == "part")
            #expect(answer["of"] as? String == "profile")
            #expect(model.zoom == 1_000...3_000)
            let view = try #require(answer["view"] as? [String: Any])
            #expect(try number(view, "from_km") == 2)
            #expect(try number(view, "to_km") == 7)
            // The file of the route is in.gpx.
            let file = folder.appendingPathComponent("in-profile-km-2.0-7.0.png")
            #expect(answer["file"] as? String == file.path)
            let written = try #require(NSBitmapImageRep(data: try Data(contentsOf: file)))
            #expect(try number(answer, "width_px") == 2000)
            #expect(try number(answer, "height_px") == 600)
            #expect(written.pixelsWide == 2000)
            #expect(written.pixelsHigh == 600)
            // The picture that goes back is the file itself, byte for byte.
            #expect(taken.data == (try Data(contentsOf: file)))
            #expect(taken.type == "image/png")
            #expect(!model.hasUnsavedChanges)

            // A climb, as `show` takes it, with 35 % of its 5 km to either side: 0.25 to 8.75 km.
            let climb = try object(
                try await MCPTools.picture(
                    ["route": arguments["route"] ?? "", "of": "profile", "climb": 1], models: [model], into: folder
                ).text)
            #expect(climb["shown"] as? String == "climb")
            let around = try #require(climb["view"] as? [String: Any])
            #expect(abs(try number(around, "from_km") - 0.25) < 0.1)
            #expect(abs(try number(around, "to_km") - 8.75) < 0.1)
            // A waypoint with 2.5 km to either side, as far as the track goes: the one at 2 km.
            let id = try #require(model.waypoints.first.map { MCPTools.waypointID(of: $0, in: model) })
            let waypoint = try object(
                try await MCPTools.picture(
                    ["route": arguments["route"] ?? "", "of": "profile", "waypoint": id], models: [model], into: folder
                ).text)
            #expect(waypoint["shown"] as? String == "waypoint")
            let beside = try #require(waypoint["view"] as? [String: Any])
            #expect(try number(beside, "from_km") == 0)
            #expect(abs(try number(beside, "to_km") - 4.5) < 0.1)
            // Nothing but the route is the whole of it.
            let whole = try await MCPTools.picture(
                ["route": arguments["route"] ?? "", "of": "profile"], models: [model], into: folder)
            #expect(
                try object(whole.text)["file"] as? String == folder.appendingPathComponent("in-profile-whole.png").path)
            #expect(try object(whole.text)["view"] == nil)
            #expect(model.zoom == 1_000...3_000)
            #expect(model.markedWaypoint == nil)
        }

        /// What cannot be taken says why, and leaves the window as it was.
        @Test func aPictureThatCannotBeTakenChangesNothing() async throws {
            let model = try opened()
            // Of the map too, before any map is made for it.
            #expect(await pictureProblem(model, ["of": "map", "climb": 5])?.contains("it has 1") == true)
            #expect(await pictureProblem(model, ["from_km": 2, "to_km": 2.01])?.contains("at least 50 m") == true)
            #expect(await pictureProblem(model, ["of": "window"])?.contains("one of: map, profile") == true)
            #expect(
                await pictureProblem(model, ["of": "profile", "size": 2])?.contains("A picture has no `size`") == true)
            #expect(
                await pictureProblem(model, ["of": "profile", "climb": 1, "from_km": 2, "to_km": 4])?
                    .contains("One thing at a time") == true)
            #expect(await pictureProblem(model, ["of": "profile", "climb": 5])?.contains("it has 1") == true)
            #expect(model.zoom == nil)
            // The tools that answer at once do not take it.
            #expect(problem("take_picture", model, ["of": "profile"]) != nil)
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
                    // A picture goes along as base64, with its kind; here three bytes stand for one.
                    return Data(
                        MCPServer.text(["text": text ?? "", "image": "QUJD", "imageType": "image/jpeg"]).utf8)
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
            #expect(result.image == "QUJD")
            #expect(result.imageType == "image/jpeg")
            // For this user alone.
            let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
            #expect(mode.map { $0 & 0o077 } == 0)
        }
    }
}
