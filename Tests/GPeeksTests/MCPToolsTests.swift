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
