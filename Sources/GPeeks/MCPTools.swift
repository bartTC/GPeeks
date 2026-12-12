import Foundation

/// The tools GPeeks offers an assistant over MCP: what each is called and takes, and what it
/// answers from the routes open in the windows. A tool is one more caller of ViewerModel, as a
/// view is: it reads the model and calls it, and does no work of its own.
///
/// An answer is JSON as text, with the keys and units of RouteInfo: kilometres along the track,
/// metres, seconds, times of day with the offset of the route's time zone.
enum MCPTools {
    /// Something a tool takes.
    struct Argument {
        let name: String
        /// Its type, as JSON Schema names it.
        let type: String
        let description: String
        var required = true
    }

    /// A tool as the assistant is told of it.
    struct Definition {
        let name: String
        let title: String
        let description: String
        var arguments: [Argument] = []
        /// Whether it leaves the route as it is.
        var readOnly = true

        /// The tool as an entry of the protocol's list of tools.
        var json: [String: Any] {
            var schema: [String: Any] = ["type": "object", "additionalProperties": false]
            if !arguments.isEmpty {
                schema["properties"] = Dictionary(
                    uniqueKeysWithValues: arguments.map {
                        ($0.name, ["type": $0.type, "description": $0.description])
                    })
                schema["required"] = arguments.filter(\.required).map(\.name)
            }
            return [
                "name": name, "title": title, "description": description, "inputSchema": schema,
                // Nothing here reaches beyond GPeeks.
                "annotations": ["readOnlyHint": readOnly, "openWorldHint": false],
            ]
        }
    }

    private static let route = Argument(
        name: "route", type: "string", description: "The id of an open route, as list_routes gives it.")

    /// The tools, in the order the assistant is told of them.
    static let definitions = [
        Definition(
            name: "list_routes", title: "List open routes",
            description: """
                Lists the GPX routes that are open in GPeeks' windows: each with its name, its file, its \
                length, whether it has changes that are not saved, whether its window is the one in front, \
                and the id that every other tool takes as `route`. Call this first. The id belongs to the \
                path of the file: it stays the same for as long as the file stays where it is.
                """),
        Definition(
            name: "get_overview", title: "Overview of a route",
            description: """
                One route in a few numbers: length, ascent and descent; the time estimate with its breaks \
                and planned stops and the finish as a time of day; the settings the estimate runs on (start, \
                sport, power and weight or the speed on foot); the time zone; how many waypoints, stages, \
                climbs and descents it has; what GPeeks is still loading; and `view`, the part of the route \
                the user has zoomed to, which is left out while the whole route is shown. Start here before \
                asking for details.
                """,
            arguments: [route]),
    ]

    /// Why a tool could not be carried out, said to the assistant.
    struct Problem: Error, Equatable {
        let text: String
    }

    /// The id of the route in a file: the first eight hex digits of the SHA-256 of its path.
    static func routeID(forPath path: String) -> String {
        String(RouteInfo.sha256(of: Data(path.utf8)).prefix(8))
    }

    @MainActor static func routeID(of model: ViewerModel) -> String? {
        model.fileURL.map { routeID(forPath: $0.standardizedFileURL.path) }
    }

    // MARK: From the socket

    /// Answers a line from `GPeeks --mcp`, {"tool": …, "arguments": {…}}, with {"text": …} or
    /// {"error": …}.
    @MainActor static func answer(to line: String) -> Data {
        var reply: [String: Any]
        do {
            guard let request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
                let tool = request["tool"] as? String
            else { throw Problem(text: "GPeeks could not read what was asked of it.") }
            reply = ["text": try call(tool, arguments: request["arguments"] as? [String: Any] ?? [:])]
        } catch let problem as Problem {
            reply = ["error": problem.text]
        } catch {
            reply = ["error": error.localizedDescription]
        }
        return Data(MCPServer.text(reply).utf8)
    }

    // MARK: The tools

    /// Carries out a tool on the routes of the windows and gives its answer.
    @MainActor static func call(_ name: String, arguments: [String: Any]) throws -> String {
        try call(name, arguments: arguments, models: ViewerModel.all, front: ViewerModel.front)
    }

    /// The same on the routes given: `front` is the one whose window is in front.
    @MainActor static func call(
        _ name: String, arguments: [String: Any], models: [ViewerModel], front: ViewerModel? = nil
    ) throws -> String {
        let routes = models.filter { $0.track != nil && $0.fileURL != nil }
        switch name {
        case "list_routes": return listRoutes(routes, front: front)
        case "get_overview": return overview(of: try chosen(arguments, among: routes))
        default:
            throw Problem(text: "GPeeks does not know the tool \(name). It may be older than what asked for it.")
        }
    }

    /// The route the arguments name.
    @MainActor private static func chosen(_ arguments: [String: Any], among routes: [ViewerModel]) throws -> ViewerModel
    {
        guard let id = arguments["route"] as? String else {
            throw Problem(text: "The argument `route` is missing: the id of an open route, as list_routes gives it.")
        }
        if let model = routes.first(where: { routeID(of: $0) == id }) { return model }
        guard !routes.isEmpty else {
            throw Problem(text: "No route is open in GPeeks. The user has to open a GPX file there first.")
        }
        let open = routes.map { "\(routeID(of: $0) ?? "") (\($0.fileURL?.lastPathComponent ?? ""))" }
        throw Problem(
            text: "No open route has the id \(id). Open are: \(open.joined(separator: ", ")). "
                + "The id of a route changes when its file is moved or renamed.")
    }

    @MainActor private static func listRoutes(_ routes: [ViewerModel], front: ViewerModel?) -> String {
        let rows = routes.map { model -> RouteInfo.Line in
            var row = RouteInfo.Line(model.timeZone)
            row.text("route", routeID(of: model))
            row.text("name", model.trackName)
            row.text("file", model.fileURL?.path)
            row.km("km", model.track?.totalDistance)
            row.flag("front", model === front)
            row.flag("unsaved", model.hasUnsavedChanges)
            return row
        }
        return "{\"routes\": " + RouteInfo.list(rows) + "}"
    }

    @MainActor private static func overview(of model: ViewerModel) -> String {
        guard let track = model.track else { return "{}" }
        func line() -> RouteInfo.Line { RouteInfo.Line(model.timeZone) }
        var counts = line()
        counts.int("waypoints", model.waypoints.count)
        counts.int("hidden_waypoints", model.waypoints.filter(\.hidden).count)
        counts.int("stages", model.stages.count)
        counts.int("climbs", model.climbs.count)
        counts.int("descents", model.descents.count)
        var loading: [String] = []
        if case .loading = model.surfaceState { loading.append("surface") }
        if case .loading = model.supplyState { loading.append("supply") }
        if case .loading = model.elevationState { loading.append("elevation") }

        var parts = [
            "\"route\": " + RouteInfo.quoted(routeID(of: model) ?? ""),
            "\"name\": " + RouteInfo.quoted(model.trackName),
            "\"file\": " + RouteInfo.quoted(model.fileURL?.path ?? ""),
            "\"unsaved\": " + (model.hasUnsavedChanges ? "true" : "false"),
            "\"time_zone\": " + RouteInfo.quoted(model.timeZone.identifier),
            "\"settings\": " + model.infoSettings.json,
            "\"totals\": " + model.infoTotals(of: track).json,
            "\"surface_known\": " + (model.surfaceSpans.isEmpty ? "false" : "true"),
        ]
        if model.surfaceSpans.isEmpty { parts.append("\"surface_hint\": " + RouteInfo.quoted(RouteInfo.surfaceHint)) }
        parts.append("\"counts\": " + counts.json)
        parts.append("\"loading\": [" + loading.map(RouteInfo.quoted).joined(separator: ", ") + "]")
        if let zoom = model.zoom {
            var view = line()
            view.km("from_km", zoom.lowerBound)
            view.km("to_km", zoom.upperBound)
            parts.append("\"view\": " + view.json)
        }
        return "{\n" + parts.joined(separator: ",\n") + "\n}"
    }
}

/// Whether assistants may reach the open routes, and the socket by which they do.
@MainActor
enum AgentAccess {
    /// The setting: take what `GPeeks --mcp` asks for.
    nonisolated static let key = "agentAccess"

    /// Where `GPeeks --mcp` finds the running app. The test app has a socket of its own.
    nonisolated static var socketPath: String {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GPeeks", isDirectory: true)
            .appendingPathComponent((Bundle.main.bundleIdentifier ?? "local.gpeeks.viewer") + ".sock").path
    }

    private static var socket: LineSocket?
    private static var observer: NSObjectProtocol?

    /// Listens for as long as the setting is on, from now until the app quits.
    static func follow() {
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { sync() } }
        sync()
    }

    private static func sync() {
        let wanted = UserDefaults.standard.bool(forKey: key)
        if wanted, socket == nil {
            let path = socketPath
            try? FileManager.default.createDirectory(
                atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            socket = LineSocket(path: path) { MCPTools.answer(to: $0) }
        } else if !wanted, let open = socket {
            open.stop()
            socket = nil
        }
    }
}
