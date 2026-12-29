import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The protocol `GPeeks --mcp` speaks with an assistant: a line of JSON-RPC in, a line out.
    /// What a tool does is not looked at here: the calls go to a stand-in.
    @Suite struct MCPServerTests {
        private func reply(
            _ line: String, call: (String, [String: Any]) -> MCPServer.ToolResult = { _, _ in .init(text: "") }
        ) throws -> [String: Any] {
            let answered = MCPServer.reply(to: line, call: call)
            let text = try #require(answered)
            let object = try JSONSerialization.jsonObject(with: Data(text.utf8))
            return try #require(object as? [String: Any])
        }

        private func result(_ reply: [String: Any]) throws -> [String: Any] {
            #expect(reply["jsonrpc"] as? String == "2.0")
            #expect(reply["error"] == nil)
            return try #require(reply["result"] as? [String: Any])
        }

        private func errorCode(_ reply: [String: Any]) throws -> Int {
            #expect(reply["result"] == nil)
            let error = try #require(reply["error"] as? [String: Any])
            #expect(error["message"] is String)
            return try #require(error["code"] as? Int)
        }

        /// The first line Claude Desktop sends, as it was seen on 12 December 2026.
        @Test func theHandshakeIsAnsweredWithTheVersionAskedFor() throws {
            let asked =
                #"{"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{"extensions":{"io.modelcontextprotocol/ui":{"mimeTypes":["text/html;profile=mcp-app"]}}},"clientInfo":{"name":"claude-ai","version":"0.1.0"}},"jsonrpc":"2.0","id":0}"#
            let reply = try reply(asked)
            #expect(reply["id"] as? Int == 0)
            let result = try result(reply)
            #expect(result["protocolVersion"] as? String == "2025-11-25")
            // Tools and prompts, and nothing else that a server may offer; neither list changes while it runs.
            let capabilities = try #require(result["capabilities"] as? [String: Any])
            #expect(capabilities.keys.sorted() == ["prompts", "tools"])
            #expect((capabilities["prompts"] as? [String: Any])?.isEmpty == true)
            let server = try #require(result["serverInfo"] as? [String: Any])
            #expect(server["name"] as? String == "gpeeks")
            #expect(server["version"] is String)
            #expect((result["instructions"] as? String)?.contains("list_routes") == true)
        }

        @Test func anOlderVersionIsSpokenAsAsked() throws {
            let line = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05"}}"#
            #expect(try result(try reply(line))["protocolVersion"] as? String == "2024-11-05")
        }

        /// The protocol has the server name a version it speaks; the client then decides.
        @Test func aVersionThisDoesNotKnowIsAnsweredWithTheNewestItKnows() throws {
            let line = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2031-01-01"}}"#
            #expect(try result(try reply(line))["protocolVersion"] as? String == "2025-11-25")
        }

        @Test func aNotificationIsNotAnswered() {
            let called = { (_: String, _: [String: Any]) -> MCPServer.ToolResult in .init(text: "") }
            #expect(
                MCPServer.reply(to: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, call: called) == nil)
            #expect(
                MCPServer.reply(
                    to: #"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":3}}"#, call: called)
                    == nil)
            // Nor an answer to something this never asked.
            #expect(MCPServer.reply(to: #"{"jsonrpc":"2.0","id":9,"result":{}}"#, call: called) == nil)
        }

        @Test func pingIsAnsweredWithNothing() throws {
            #expect(try result(try reply(#"{"jsonrpc":"2.0","id":"p","method":"ping"}"#)).isEmpty)
        }

        @Test func theToolsAreListedWithWhatTheyTake() throws {
            let reply = try reply(#"{"method":"tools/list","params":{},"jsonrpc":"2.0","id":1}"#)
            let tools = try #require(try result(reply)["tools"] as? [[String: Any]])
            #expect(
                tools.map { $0["name"] as? String } == [
                    "list_routes", "get_overview", "get_section", "get_profile", "get_waypoints", "get_stages",
                    "get_climbs", "get_daylight", "get_surface", "find_supply", "get_route_plan", "add_waypoints",
                    "update_waypoints", "delete_waypoints", "set_settings", "set_notes", "set_name",
                    "reverse_track", "set_surface", "show", "estimate_with",
                    "take_picture", "set_display",
                ])
            // The first eleven only read; of the eight that change a route, adding alone takes
            // nothing away; show, take_picture and set_display change the window and no route. None
            // reaches beyond GPeeks.
            let changing = [
                "add_waypoints": false, "update_waypoints": true, "delete_waypoints": true, "set_settings": true,
                "set_notes": true, "set_name": true, "reverse_track": true, "set_surface": true, "show": false,
                "take_picture": false, "set_display": false,
            ]
            for tool in tools {
                #expect((tool["description"] as? String)?.isEmpty == false)
                let schema = try #require(tool["inputSchema"] as? [String: Any])
                #expect(schema["type"] as? String == "object")
                let hints = try #require(tool["annotations"] as? [String: Any])
                let destructive = changing[try #require(tool["name"] as? String)]
                #expect(hints["readOnlyHint"] as? Bool == (destructive == nil))
                #expect(hints["destructiveHint"] as? Bool == destructive)
                #expect(hints["openWorldHint"] as? Bool == false)
            }
            // A list of waypoints, each an object: to change one its id is needed, to add one nothing is,
            // and a cut-off may be null, which takes it away.
            for (index, needed) in [(11, [String]()), (12, ["id"])] {
                let schema = try #require(tools[index]["inputSchema"] as? [String: Any])
                #expect(schema["required"] as? [String] == ["route", "waypoints"])
                let list = try #require((schema["properties"] as? [String: Any])?["waypoints"] as? [String: Any])
                #expect(list["type"] as? String == "array")
                let item = try #require(list["items"] as? [String: Any])
                #expect(item["type"] as? String == "object")
                #expect(item["required"] as? [String] == needed)
                #expect(item["additionalProperties"] as? Bool == false)
                let fields = try #require(item["properties"] as? [String: Any])
                #expect(fields["km"] != nil)
                #expect((fields["id"] != nil) == (index == 12))
                #expect((fields["cutoff"] as? [String: Any])?["type"] as? [String] == ["string", "null"])
            }
            // list_routes takes nothing; get_overview needs the route.
            let none = try #require(tools[0]["inputSchema"] as? [String: Any])
            #expect(none["properties"] == nil)
            #expect(none["required"] == nil)
            let one = try #require(tools[1]["inputSchema"] as? [String: Any])
            #expect(one["required"] as? [String] == ["route"])
            let route = try #require((one["properties"] as? [String: Any])?["route"] as? [String: Any])
            #expect(route["type"] as? String == "string")
        }

        @Test func thePromptsAreListed() throws {
            let reply = try reply(#"{"method":"prompts/list","params":{},"jsonrpc":"2.0","id":1}"#)
            let prompts = try #require(try result(reply)["prompts"] as? [[String: Any]])
            #expect(prompts.map { $0["name"] as? String } == ["route_report"])
            #expect(prompts[0]["title"] as? String == "Route report")
            #expect((prompts[0]["description"] as? String)?.isEmpty == false)
            // It takes nothing: the user is asked for nothing before it is sent.
            #expect(prompts[0]["arguments"] == nil)
        }

        /// A prompt is answered by this process alone: it holds no route, so the app is not asked.
        @Test func aPromptComesAsOneMessageOfTheUserWithoutTheApp() throws {
            var calls = 0
            let line = #"{"jsonrpc":"2.0","id":5,"method":"prompts/get","params":{"name":"route_report"}}"#
            let counting = { (_: String, _: [String: Any]) -> MCPServer.ToolResult in
                calls += 1
                return .init(text: "")
            }
            let answered = MCPServer.reply(to: line, call: counting)
            // Its text has many lines; the answer is one.
            #expect(try #require(answered).contains("\n") == false)
            let result = try result(try reply(line, call: counting))
            #expect(calls == 0)
            #expect((result["description"] as? String)?.isEmpty == false)
            let messages = try #require(result["messages"] as? [[String: Any]])
            #expect(messages.count == 1)
            #expect(messages[0]["role"] as? String == "user")
            let content = try #require(messages[0]["content"] as? [String: Any])
            #expect(content["type"] as? String == "text")
            let text = try #require(content["text"] as? String)
            #expect(text.hasPrefix("Write a report on a route that is open in GPeeks"))
            #expect(text.contains("\n- get_overview: "))
        }

        @Test func aCallGoesToTheToolAndItsTextComesBack() throws {
            var seen: [(String, [String: Any])] = []
            let line =
                #"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"get_overview","arguments":{"route":"a3f9c21e"}}}"#
            let reply = try reply(line) { tool, arguments in
                seen.append((tool, arguments))
                return .init(text: "{\"km\": 10.00}")
            }
            #expect(seen.count == 1)
            #expect(seen.first?.0 == "get_overview")
            #expect(seen.first?.1["route"] as? String == "a3f9c21e")
            #expect(reply["id"] as? Int == 7)
            let result = try result(reply)
            #expect(result["isError"] as? Bool == false)
            let content = try #require(result["content"] as? [[String: Any]])
            #expect(content.count == 1)
            #expect(content[0]["type"] as? String == "text")
            #expect(content[0]["text"] as? String == "{\"km\": 10.00}")
        }

        /// A picture comes after the text, in base64 and of the kind the app handed over: a map
        /// is a JPEG, a profile a PNG.
        @Test func aPictureComesBackBesideTheText() throws {
            let line =
                #"{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"take_picture","arguments":{"route":"a3f9c21e"}}}"#
            let map = try self.result(
                try reply(line) { _, _ in
                    .init(text: "{\"file\": \"/tmp/a.jpg\"}", image: "QUJD", imageType: "image/jpeg")
                })
            #expect(map["isError"] as? Bool == false)
            let content = try #require(map["content"] as? [[String: Any]])
            #expect(content.count == 2)
            #expect(content[0]["type"] as? String == "text")
            #expect(content[0]["text"] as? String == "{\"file\": \"/tmp/a.jpg\"}")
            #expect(content[1]["type"] as? String == "image")
            #expect(content[1]["data"] as? String == "QUJD")
            #expect(content[1]["mimeType"] as? String == "image/jpeg")

            let profile = try self.result(
                try reply(line) { _, _ in
                    .init(text: "{\"file\": \"/tmp/a.png\"}", image: "QUJD", imageType: "image/png")
                })
            let second = try #require(profile["content"] as? [[String: Any]])
            #expect(second[1]["mimeType"] as? String == "image/png")
        }

        @Test func aToolThatTakesNothingIsCalledWithoutArguments() throws {
            var seen: [String: Any]?
            let line = #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_routes"}}"#
            _ = try result(
                try reply(line) { _, arguments in
                    seen = arguments
                    return .init(text: "{}")
                })
            #expect(seen?.isEmpty == true)
        }

        /// The assistant is to read why and try again: that is an answer, not an error of the protocol.
        @Test func aToolThatFailsAnswersWithItsReason() throws {
            let line =
                #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_overview","arguments":{}}}"#
            let result = try result(try reply(line) { _, _ in .init(text: "No route is open.", isError: true) })
            #expect(result["isError"] as? Bool == true)
            #expect((result["content"] as? [[String: Any]])?.first?["text"] as? String == "No route is open.")
        }

        @Test func whatCannotBeCarriedOutIsAnErrorOfTheProtocol() throws {
            var calls = 0
            let counting = { (_: String, _: [String: Any]) -> MCPServer.ToolResult in
                calls += 1
                return .init(text: "")
            }
            // A tool that is not in the list.
            let unknown = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"delete_everything"}}"#
            #expect(try errorCode(try reply(unknown, call: counting)) == -32602)
            // Arguments that are no object.
            let list =
                #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_routes","arguments":[1]}}"#
            #expect(try errorCode(try reply(list, call: counting)) == -32602)
            // A prompt that is not in the list, and none named.
            let noPrompt = #"{"jsonrpc":"2.0","id":1,"method":"prompts/get","params":{"name":"get_overview"}}"#
            #expect(try errorCode(try reply(noPrompt, call: counting)) == -32602)
            #expect(
                try errorCode(try reply(#"{"jsonrpc":"2.0","id":1,"method":"prompts/get"}"#, call: counting)) == -32602)
            #expect(calls == 0)
            // A method this does not have: also what a client of a later revision asks first.
            let later = #"{"jsonrpc":"2.0","id":"d","method":"server/discover","params":{}}"#
            #expect(try errorCode(try reply(later)) == -32601)
            #expect(try errorCode(try reply(#"{"jsonrpc":"2.0","id":1,"method":"resources/list"}"#)) == -32601)
            // What is no JSON, and JSON that is no request.
            let broken = try reply("not json")
            #expect(try errorCode(broken) == -32700)
            #expect(broken["id"] is NSNull)
            #expect(try errorCode(try reply("[1, 2]")) == -32600)
            #expect(try errorCode(try reply(#"{"jsonrpc":"2.0","id":4}"#)) == -32600)
        }

        @Test func anIdComesBackAsItCame() throws {
            let reply = try reply(#"{"jsonrpc":"2.0","id":"call-12","method":"ping"}"#)
            #expect(reply["id"] as? String == "call-12")
        }

        /// The transport ends a message at the line break: a text of several lines must not have one.
        @Test func anAnswerIsOneLineWhateverTheToolSays() throws {
            let line = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_routes"}}"#
            let said = "{\n\"routes\": [\n{\"name\": \"Tour d'Ötztal / South\"}\n]}"
            let answered = MCPServer.reply(to: line) { _, _ in .init(text: said) }
            let text = try #require(answered)
            #expect(!text.contains("\n"))
            let result = try result(try reply(line) { _, _ in .init(text: said) })
            #expect((result["content"] as? [[String: Any]])?.first?["text"] as? String == said)
        }

        /// No app listens at the path: the assistant is told what to do, as the answer of the tool.
        @Test func withoutTheAppTheToolSaysThatGPeeksDoesNotAnswer() throws {
            let path = try Fixture.folder().appendingPathComponent("nobody.sock").path
            let result = MCPServer.viaApp("list_routes", [:], socket: path)
            #expect(result.isError)
            #expect(result.text == MCPServer.notAnswering)
            #expect(result.text.contains("Enable MCP server"))
        }
    }
}
