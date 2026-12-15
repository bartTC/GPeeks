import Foundation

/// GPeeks as a server of the Model Context Protocol (MCP), by which an assistant such as Claude
/// Desktop uses the tools of MCPTools on the routes open in GPeeks.
///
/// The assistant starts `GPeeks --mcp` and speaks with it over standard input and output, a
/// JSON-RPC message on each line. That process holds no route: it answers the handshake, the
/// list of tools and the prompts of MCPPrompts itself, so that it can be started while GPeeks is
/// not running, and hands every call of a tool to the running app over the socket of AgentAccess.
///
/// It speaks the protocol as it is opened with `initialize`. A client of a later revision,
/// which asks `server/discover` first, is told that this method is not known and falls back
/// to `initialize`, as its revision says it must.
enum MCPServer {
    /// The revisions of the protocol this answers, the newest first.
    static let versions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    /// What the assistant is told once, with the handshake.
    static let instructions = """
        GPeeks is a macOS app for planning long routes by bike or on foot from a GPX file. These tools read \
        the routes that are open in its windows, with what GPeeks works out for them, and change their \
        waypoints and settings; the user sees the app beside this conversation, and every change in it at \
        once. A change is one step the user can undo there. Call list_routes first: every other tool takes \
        the id of a route. \
        Distances are in kilometres along the track (km, from_km, to_km), heights in metres (_m), durations \
        in seconds (_s), whatever units the app shows. Times of day carry the UTC offset of the route's time \
        zone. A key whose value is not known is left out.
        """

    /// What the tool said, or why it could not be carried out.
    struct ToolResult {
        let text: String
        var isError = false
        /// A picture that goes with the text, in base64 as the protocol carries it, and its kind.
        var image: String?
        var imageType = "image/png"
    }

    /// Said in place of a tool's answer when the app cannot be reached.
    static let notAnswering =
        "GPeeks does not answer. It has to be open, and \"Enable MCP server\" has to be on in its settings, "
        + "under AI Integration."

    // MARK: The protocol

    /// The line to answer a line from the client with; nil where none is due, as after a
    /// notification. `call` carries out a tool that MCPTools lists.
    static func reply(to line: String, call: (_ tool: String, _ arguments: [String: Any]) -> ToolResult) -> String? {
        guard let parsed = try? JSONSerialization.jsonObject(with: Data(line.utf8)) else {
            return failure(NSNull(), -32700, "Parse error")
        }
        guard let message = parsed as? [String: Any] else { return failure(NSNull(), -32600, "Invalid Request") }
        guard let method = message["method"] as? String else {
            // An answer to something this never asked is let pass.
            return message["result"] != nil || message["error"] != nil
                ? nil : failure(message["id"] ?? NSNull(), -32600, "Invalid Request")
        }
        // Without an id it is a notification: nothing is answered, whatever it says.
        guard let id = message["id"] else { return nil }
        let params = message["params"] as? [String: Any] ?? [:]
        switch method {
        case "initialize":
            let asked = params["protocolVersion"] as? String
            return success(
                id,
                [
                    "protocolVersion": asked.flatMap { versions.contains($0) ? $0 : nil } ?? versions[0],
                    "capabilities": ["tools": [String: Any](), "prompts": [String: Any]()],
                    "serverInfo": ["name": "gpeeks", "title": "GPeeks", "version": appVersion],
                    "instructions": instructions,
                ])
        case "ping":
            return success(id, [:])
        case "tools/list":
            return success(id, ["tools": MCPTools.definitions.map(\.json)])
        case "tools/call":
            guard let name = params["name"] as? String, MCPTools.definitions.contains(where: { $0.name == name })
            else { return failure(id, -32602, "Unknown tool: \(params["name"] as? String ?? "")") }
            // A tool that takes nothing may be called without arguments.
            guard let arguments = (params["arguments"] ?? [String: Any]()) as? [String: Any] else {
                return failure(id, -32602, "The arguments of tools/call must be an object")
            }
            let result = call(name, arguments)
            var content: [[String: Any]] = [["type": "text", "text": result.text]]
            if let image = result.image {
                content.append(["type": "image", "data": image, "mimeType": result.imageType])
            }
            return success(id, ["content": content, "isError": result.isError])
        case "prompts/list":
            return success(id, ["prompts": MCPPrompts.definitions.map(\.json)])
        case "prompts/get":
            guard let name = params["name"] as? String,
                let prompt = MCPPrompts.definitions.first(where: { $0.name == name }),
                let text = MCPPrompts.text(of: name)
            else { return failure(id, -32602, "Unknown prompt: \(params["name"] as? String ?? "")") }
            // What the user would have typed: one message of theirs.
            let message: [String: Any] = ["role": "user", "content": ["type": "text", "text": text]]
            return success(id, ["description": prompt.description, "messages": [message]])
        default:
            return failure(id, -32601, "Method not found: \(method)")
        }
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    private static func success(_ id: Any, _ result: [String: Any]) -> String {
        text(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private static func failure(_ id: Any, _ code: Int, _ message: String) -> String {
        text(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]])
    }

    /// An object as JSON on one line: a line break in a text is written as \\n.
    static func text(_ object: [String: Any]) -> String {
        let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        return data.map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    // MARK: Standard input and output

    /// `GPeeks --mcp`: answers the client line by line until it closes the input.
    static func runStdio() {
        let path = AgentAccess.socketPath
        while let line = readLine() {
            if line.allSatisfy(\.isWhitespace) { continue }
            guard let reply = reply(to: line, call: { viaApp($0, $1, socket: path) }) else { continue }
            FileHandle.standardOutput.write(Data((reply + "\n").utf8))
        }
    }

    // MARK: To the app

    /// Has the running app carry out a tool, and gives what it says.
    static func viaApp(_ tool: String, _ arguments: [String: Any], socket path: String) -> ToolResult {
        guard let line = try? ask(socket: path, line: text(["tool": tool, "arguments": arguments])),
            let answer = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
        else { return ToolResult(text: notAnswering, isError: true) }
        if let text = answer["text"] as? String {
            return ToolResult(
                text: text, image: answer["image"] as? String,
                imageType: answer["imageType"] as? String ?? "image/png")
        }
        return ToolResult(text: answer["error"] as? String ?? notAnswering, isError: true)
    }

    /// Sends one line to a LineSocket and waits for the line it answers with.
    static func ask(socket path: String, line: String) throws -> String {
        func problem() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw problem() }
        defer { close(descriptor) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let name = Array(path.utf8)
        // One byte is left for the zero at the end.
        guard name.count < MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: name) }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { throw problem() }
        // An app that has gone is an error to report, not a signal that ends this process; and
        // one that does not answer is not waited for without end.
        var on: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var wait = timeval(tv_sec: 30, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))

        let out = Array((line + "\n").utf8)
        var sent = 0
        while sent < out.count {
            let count = out[sent...].withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
            guard count > 0 else { throw problem() }
            sent += count
        }
        var answer = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            guard count > 0 else { break }
            answer.append(buffer, count: count)
            if let end = answer.firstIndex(of: 10) { return String(decoding: answer[..<end], as: UTF8.self) }
        }
        guard !answer.isEmpty else { throw problem() }
        return String(decoding: answer, as: UTF8.self)
    }
}
