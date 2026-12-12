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
        /// Its type, as JSON Schema names it; of each entry where it is a list.
        let type: String
        let description: String
        var required = false
        /// The values it may have, where they are few.
        var values: [String] = []
        /// A list of such values, not one.
        var list = false

        var json: [String: Any] {
            var entry: [String: Any] = ["type": type]
            if !values.isEmpty { entry["enum"] = values }
            if list { return ["type": "array", "items": entry, "description": description] }
            entry["description"] = description
            return entry
        }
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
                schema["properties"] = Dictionary(uniqueKeysWithValues: arguments.map { ($0.name, $0.json) })
                schema["required"] = arguments.filter(\.required).map(\.name)
            }
            return [
                "name": name, "title": title, "description": description, "inputSchema": schema,
                // Nothing here reaches beyond GPeeks.
                "annotations": ["readOnlyHint": readOnly, "openWorldHint": false],
            ]
        }
    }

    /// No list is longer than this: a long route has thousands of stretches and places, more
    /// than an assistant can take in. A tool that has more says so and asks for a shorter part.
    static let rowLimit = 200

    private static let route = Argument(
        name: "route", type: "string", description: "The id of an open route, as list_routes gives it.",
        required: true)
    private static let from = Argument(
        name: "from_km", type: "number",
        description: "Where the part begins, in kilometres from the start. Left out: at the start of the route.")
    private static let to = Argument(
        name: "to_km", type: "number",
        description: "Where the part ends, in kilometres from the start. Left out: at the finish.")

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
        Definition(
            name: "get_section", title: "Figures of a part of the route",
            description: """
                Any part of a route in numbers, from one kilometre to another: its length, ascent and \
                descent, lowest and highest point; the moving time, the breaks and the planned stops in it; \
                with a start time when the athlete enters and leaves it and how much of it is ridden at \
                night; and the surface in per cent, where it is known. For what lies between two places, \
                for a day of a tour, or for the part the user is looking at.
                """,
            arguments: [
                route,
                Argument(
                    name: "from_km", type: "number",
                    description: "Where the part begins, in kilometres from the start.",
                    required: true),
                Argument(
                    name: "to_km", type: "number",
                    description: "Where the part ends, in kilometres from the start. Beyond the finish it ends there.",
                    required: true),
            ]),
        Definition(
            name: "get_profile", title: "Elevation profile",
            description: """
                Height and moving time along a route or a part of it, a row at every step: `km`, `ele_m` and \
                `moving_s`, the moving time since the start of the route without breaks and stops. At most \
                \(rowLimit) rows: where the step asked for gives more, a wider one is taken, and `step_km` in \
                the answer says which.
                """,
            arguments: [
                route, from, to,
                Argument(
                    name: "step_km", type: "number",
                    description: "How far the rows are apart, in kilometres: 0.1 or more. Left out: 1."),
            ]),
        Definition(
            name: "get_waypoints", title: "Waypoints",
            description: """
                The waypoints of a route in route order, each with its `id`, name, kind, place and kilometre; \
                with a time estimate the time since the start, and with a start time the arrival; its \
                planned stop with the departure; its cut-off with the reserve the estimate leaves, as seconds \
                and as ok, tight or late; whether a stage ends at it; and its note. A hidden waypoint is not \
                drawn in GPeeks and not shown by a GPS device, but its stop still counts. One too far from \
                the track has `off_track` and no kilometre; it is listed only when no part is asked for. \
                An `id` holds until the file is read anew.
                """,
            arguments: [
                route, from, to,
                Argument(
                    name: "kinds", type: "string", description: "Only waypoints of these kinds. Left out: all.",
                    values: WaypointKind.allCases.map(\.rawValue), list: true),
                Argument(
                    name: "include_hidden", type: "boolean",
                    description: "False leaves out the hidden waypoints. Left out: they are listed, with `hidden`."),
            ]),
        Definition(
            name: "get_stages", title: "Stages",
            description: """
                GPeeks' table of stages: the route cut at the waypoints that end a stage (checkpoints, food, \
                lodging, camping, ferries and transport, unless set otherwise), the last ending at the \
                finish. Each with where it ends, its kilometres, ascent and descent, its moving time, how \
                much of that is at night, and the time since the start and the time of day at its end. \
                Empty where no waypoint ends a stage.
                """,
            arguments: [route]),
        Definition(
            name: "get_climbs", title: "Climbs and descents",
            description: """
                The climbs GPeeks finds on a route, or its descents: each with its number as GPeeks shows \
                it, where it begins and ends, its gain (negative on a descent), average and steepest \
                gradient in per cent, its category as in road racing where it has one, its moving time, \
                and with a start time when the athlete is at its foot and at its top. `same_as` is the \
                number of the first time up the same road. With a part, those that lie in it or reach into it.
                """,
            arguments: [
                route, from, to,
                Argument(
                    name: "descents", type: "boolean", description: "True gives the descents instead of the climbs."),
                Argument(
                    name: "min_category", type: "integer",
                    description: """
                        Only climbs of this category or harder: 4 is the easiest, then 3, 2, 1, and 0 is hors \
                        catégorie. With 2: the climbs of category 2, 1 and 0. Climbs without a category are \
                        left out then.
                        """),
            ]),
        Definition(
            name: "get_daylight", title: "Night and daylight",
            description: """
                Where on a route it is dark when the athlete gets there: `dark`, the parts covered at \
                twilight or at night with the times of day at both ends, and `sun`, every sunset and \
                sunrise on the way with its kilometre and time. Both follow the start time, the time \
                estimate and the planned stops; without a start time there are none, and a hint says so.
                """,
            arguments: [route, from, to]),
        Definition(
            name: "get_surface", title: "Surface",
            description: """
                What the athlete rides or walks on: `shares_pct`, how much of the route or of a part of it \
                is asphalt, cobbles, compacted, gravel, dirt or unknown, in per cent; and `surface`, the \
                stretches of one surface each in route order. The surface is from OpenStreetMap data on this \
                Mac; where that is missing, `surface_known` is false and a hint says what the user can do. \
                A part with more than \(rowLimit) stretches gets the shares only: ask for a shorter part.
                """,
            arguments: [route, from, to]),
        Definition(
            name: "find_supply", title: "Places of supply",
            description: """
                Places beside a route where the athlete can get water, food or a bed, from OpenStreetMap \
                data on this Mac: each with its kilometre along the track, how far off the track it is, \
                its kind, name and place, a rank from 1 to 4 (a supermarket ranks above a kiosk), its \
                opening hours as OpenStreetMap has them, and with a start time the arrival and whether it \
                is open then. Places that are waypoints of the route already are left out. GPeeks looks up \
                to 1000 m from the track. At most \(rowLimit) places: `left_out` says how many more there \
                are. Where the places have not been looked for yet, `supply_known` is false and a hint \
                says what the user can do.
                """,
            arguments: [
                route, from, to,
                Argument(
                    name: "kinds", type: "string",
                    description: "The kinds of place. Left out: water, shop and fuel (petrol stations).",
                    values: SupplyLoader.kinds.map(\.rawValue), list: true),
                Argument(
                    name: "reach_m", type: "number",
                    description: "How far from the track a place may be, in metres, up to 1000. Left out: 300."),
                Argument(
                    name: "open_at_arrival", type: "boolean",
                    description: """
                        True leaves out the places that are closed when the athlete gets there; those \
                        whose hours are not known stay. Needs a start time.
                        """),
                Argument(
                    name: "min_rank", type: "integer",
                    description: "Only places of this rank or above, from 1 to 4. Left out: all."),
            ]),
        Definition(
            name: "get_route_plan", title: "Route plan as text",
            description: """
                The route as the text GPeeks makes for the phone, in Markdown and in the language and \
                units of the app: the way from start to finish with the waypoints that are shown, the \
                stages, sunsets and sunrises among them, then every waypoint where some are hidden or off \
                the route. To show or hand to the user as it is; for numbers to work with, the other \
                tools are better.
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

    /// The id of a waypoint: its number in the window after the mark of the reading it is from,
    /// so that an id from before the file was read anew names nothing.
    @MainActor static func waypointID(of waypoint: Waypoint, in model: ViewerModel) -> String {
        model.waypointMark + "-" + String(waypoint.id)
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

    // MARK: Calling a tool

    /// Carries out a tool on the routes of the windows and gives its answer.
    @MainActor static func call(_ name: String, arguments: [String: Any]) throws -> String {
        try call(name, arguments: arguments, models: ViewerModel.all, front: ViewerModel.front)
    }

    /// The same on the routes given: `front` is the one whose window is in front.
    @MainActor static func call(
        _ name: String, arguments: [String: Any], models: [ViewerModel], front: ViewerModel? = nil
    ) throws -> String {
        let routes = models.filter { $0.track != nil && $0.fileURL != nil }
        if name == "list_routes" { return listRoutes(routes, front: front) }
        guard definitions.contains(where: { $0.name == name }) else {
            throw Problem(text: "GPeeks does not know the tool \(name). It may be older than what asked for it.")
        }
        let model = try chosen(arguments, among: routes)
        guard let track = model.track else { return "{}" }
        switch name {
        case "get_overview": return overview(of: model, track)
        case "get_section": return section(of: model, track, in: try range(arguments, of: track, needed: true))
        case "get_profile": return try profile(of: model, track, arguments)
        case "get_waypoints": return try waypoints(of: model, track, arguments)
        case "get_stages": return "{\"stages\": " + RouteInfo.list(model.infoStages(of: track)) + "}"
        case "get_climbs": return try climbs(of: model, track, arguments)
        case "get_daylight": return daylight(of: model, in: try range(arguments, of: track))
        case "get_surface": return surface(of: model, in: try range(arguments, of: track))
        case "find_supply":
            // What the window has; else what an earlier look has left on this Mac.
            let places = model.supplyLoaded ? model.supply : SupplyLoader.cached(for: track)
            return try supply(of: model, track, places: places, arguments)
        case "get_route_plan": return model.routePlan?.markdown ?? ""
        default: throw Problem(text: "GPeeks does not know the tool \(name).")
        }
    }

    /// The route the arguments name.
    @MainActor private static func chosen(_ arguments: [String: Any], among routes: [ViewerModel]) throws
        -> ViewerModel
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

    // MARK: What a tool takes

    /// A number among the arguments; nil where it is left out.
    private static func number(_ arguments: [String: Any], _ key: String) throws -> Double? {
        guard let value = arguments[key], !(value is NSNull) else { return nil }
        // To JSONSerialization true is a number too.
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite
        else { throw Problem(text: "The argument `\(key)` has to be a number.") }
        return number.doubleValue
    }

    private static func flag(_ arguments: [String: Any], _ key: String) throws -> Bool? {
        guard let value = arguments[key], !(value is NSNull) else { return nil }
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
            throw Problem(text: "The argument `\(key)` has to be true or false.")
        }
        return number.boolValue
    }

    /// A list of words among the arguments, each one of those allowed.
    private static func words(_ arguments: [String: Any], _ key: String, among allowed: [String]) throws -> [String]? {
        guard let value = arguments[key], !(value is NSNull) else { return nil }
        guard let list = value as? [String], list.allSatisfy(allowed.contains) else {
            throw Problem(text: "The argument `\(key)` has to be a list of: \(allowed.joined(separator: ", ")).")
        }
        return list
    }

    /// The part of the track the arguments name, in metres; the whole of it where they name none.
    static func range(_ arguments: [String: Any], of track: GPXTrack, needed: Bool = false) throws
        -> ClosedRange<Double>
    {
        let from = try number(arguments, "from_km")
        let to = try number(arguments, "to_km")
        if needed, from == nil || to == nil {
            throw Problem(text: "The arguments `from_km` and `to_km` are both needed.")
        }
        let total = track.totalDistance
        guard total > 0 else { return 0...0 }
        let lower = (from ?? 0) * 1000
        let upper = to.map { $0 * 1000 } ?? total
        guard lower >= 0, lower < upper else {
            throw Problem(text: "`from_km` has to be 0 or more, and less than `to_km`.")
        }
        guard lower < total else {
            throw Problem(
                text: String(format: "The route is %.2f km long: `from_km` lies beyond its finish.", total / 1000))
        }
        return lower...min(upper, total)
    }

    /// The step of a profile in metres: the one asked for, or where that gives more rows than
    /// rowLimit the next whole kilometre that does not.
    static func step(for length: Double, asked: Double) -> Double {
        length / asked <= Double(rowLimit) ? asked : (length / Double(rowLimit) / 1000).rounded(.up) * 1000
    }

    // MARK: The tools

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

    /// An object of several lines, a key on each.
    private static func object(_ parts: [String]) -> String { "{\n" + parts.joined(separator: ",\n") + "\n}" }

    private static func part(_ key: String, _ json: String) -> String { RouteInfo.quoted(key) + ": " + json }

    @MainActor private static func overview(of model: ViewerModel, _ track: GPXTrack) -> String {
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
            part("route", RouteInfo.quoted(routeID(of: model) ?? "")),
            part("name", RouteInfo.quoted(model.trackName)),
            part("file", RouteInfo.quoted(model.fileURL?.path ?? "")),
            part("unsaved", model.hasUnsavedChanges ? "true" : "false"),
            part("time_zone", RouteInfo.quoted(model.timeZone.identifier)),
            part("settings", model.infoSettings.json),
            part("totals", model.infoTotals(of: track).json),
            part("surface_known", model.surfaceSpans.isEmpty ? "false" : "true"),
        ]
        if model.surfaceSpans.isEmpty { parts.append(part("surface_hint", RouteInfo.quoted(RouteInfo.surfaceHint))) }
        parts.append(part("counts", counts.json))
        parts.append(part("loading", "[" + loading.map(RouteInfo.quoted).joined(separator: ", ") + "]"))
        if let zoom = model.zoom {
            var view = line()
            view.km("from_km", zoom.lowerBound)
            view.km("to_km", zoom.upperBound)
            parts.append(part("view", view.json))
        }
        return object(parts)
    }

    /// The surface of a part in whole per cent, the largest share first.
    @MainActor private static func shares(of model: ViewerModel, in range: ClosedRange<Double>) -> String {
        let shares = model.surfaceShares(in: range).map {
            RouteInfo.quoted(RouteInfo.name($0.kind)) + ": " + String(Int(($0.share * 100).rounded()))
        }
        return "{" + shares.joined(separator: ", ") + "}"
    }

    @MainActor private static func section(of model: ViewerModel, _ track: GPXTrack, in range: ClosedRange<Double>)
        -> String
    {
        var row = RouteInfo.Line(model.timeZone)
        row.km("from_km", range.lowerBound)
        row.km("to_km", range.upperBound)
        row.km("km", range.upperBound - range.lowerBound)
        let stats = track.stats(in: range)
        row.whole("ascent_m", stats.ascent)
        row.whole("descent_m", stats.descent)
        row.whole("min_ele_m", stats.minElevation)
        row.whole("max_ele_m", stats.maxElevation)
        if let estimate = model.estimate {
            let moving = estimate.movingTime(in: range)
            let onTheRoad = estimate.elapsedTime(at: range.upperBound) - estimate.elapsedTime(at: range.lowerBound)
            let stops = model.stopTime(from: range.lowerBound, before: range.upperBound)
            row.whole("moving_s", moving)
            row.whole("breaks_s", onTheRoad - moving)
            row.whole("stops_s", stops)
            row.whole("elapsed_s", onTheRoad + stops)
            row.date("at_start", model.clockTime(at: range.lowerBound))
            row.date("at_end", model.clockTime(at: range.upperBound))
            if model.startDate != nil { row.whole("night_moving_s", model.nightMovingTime(in: range)) }
        }
        if !model.surfaceSpans.isEmpty { row.raw("surface_pct", shares(of: model, in: range)) }
        return row.json
    }

    @MainActor private static func profile(of model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any]) throws
        -> String
    {
        let range = try range(arguments, of: track)
        let asked = (try number(arguments, "step_km") ?? 1) * 1000
        guard asked >= 100 else { throw Problem(text: "`step_km` has to be 0.1 or more.") }
        let step = step(for: range.upperBound - range.lowerBound, asked: asked)
        return object([
            part("step_km", String(format: "%g", step / 1000)),
            part("profile", RouteInfo.list(model.infoProfile(of: track, in: range, step: step))),
        ])
    }

    @MainActor private static func waypoints(of model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any])
        throws
        -> String
    {
        let part = try number(arguments, "from_km") != nil || number(arguments, "to_km") != nil
        let range = try range(arguments, of: track)
        let kinds = try words(arguments, "kinds", among: WaypointKind.allCases.map(\.rawValue))
        let hidden = try flag(arguments, "include_hidden") ?? true
        let rows = model.waypoints.filter { waypoint in
            if waypoint.hidden, !hidden { return false }
            if let kinds, !kinds.contains(waypoint.kind.rawValue) { return false }
            // One off the track is in no part of it.
            return waypoint.distance.map(range.contains) ?? !part
        }.map { waypoint -> RouteInfo.Line in
            var row = model.infoWaypoint(waypoint, id: waypointID(of: waypoint, in: model))
            row.text("note", waypoint.note)
            return row
        }
        return "{\"waypoints\": " + RouteInfo.list(rows) + "}"
    }

    @MainActor private static func climbs(of model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any]) throws
        -> String
    {
        let range = try range(arguments, of: track)
        let descents = try flag(arguments, "descents") ?? false
        let category = try number(arguments, "min_category").map { Int($0) }
        let rows = (descents ? model.descents : model.climbs).filter { climb in
            guard climb.range.overlaps(range) else { return false }
            guard let category else { return true }
            // 0 is the hardest: the smaller the number, the harder the climb.
            return climb.category.map { $0 <= category } ?? false
        }
        return "{\"\(descents ? "descents" : "climbs")\": " + RouteInfo.list(rows.map(model.infoClimb)) + "}"
    }

    @MainActor private static func daylight(of model: ViewerModel, in range: ClosedRange<Double>) -> String {
        var parts = [
            part("dark", RouteInfo.list(model.darkSpans.filter { $0.range.overlaps(range) }.map(model.infoDark))),
            part("sun", RouteInfo.list(model.sunEvents.filter { range.contains($0.distance) }.map(model.infoSun))),
        ]
        if model.startDate == nil {
            parts.append(
                part(
                    "hint",
                    RouteInfo.quoted(
                        "The route has no start time, so GPeeks has no times of day and no night for it.")))
        }
        return object(parts)
    }

    @MainActor private static func surface(of model: ViewerModel, in range: ClosedRange<Double>) -> String {
        guard !model.surfaceSpans.isEmpty else {
            return object([
                part("surface_known", "false"), part("surface_hint", RouteInfo.quoted(RouteInfo.surfaceHint)),
            ])
        }
        let spans = model.surfaceSpans.filter { $0.range.overlaps(range) }
        var parts = [part("surface_known", "true"), part("shares_pct", shares(of: model, in: range))]
        if spans.count > rowLimit {
            parts.append(
                part(
                    "hint",
                    RouteInfo.quoted(
                        "This part has \(spans.count) stretches, too many to list: ask for a shorter part "
                            + "with from_km and to_km. The shares are those of the whole part.")))
        } else {
            parts.append(part("surface", RouteInfo.list(spans.map(model.infoSurface))))
        }
        return object(parts)
    }

    /// The places of supply the arguments choose from those found along the track; `places` is
    /// nil where none have been looked for.
    @MainActor static func supply(
        of model: ViewerModel, _ track: GPXTrack, places: [SupplyPlace]?, _ arguments: [String: Any]
    ) throws -> String {
        let range = try range(arguments, of: track)
        let chosen = try words(arguments, "kinds", among: SupplyLoader.kinds.map(\.rawValue))
        let kinds = Set(chosen?.compactMap(WaypointKind.init(rawValue:)) ?? SupplyLoader.defaultKinds)
        let reach = try number(arguments, "reach_m") ?? SupplyLoader.defaultReach
        guard reach > 0, reach <= SupplyLoader.reach else {
            throw Problem(
                text: String(
                    format: "GPeeks looks for places up to %.0f m from the track: `reach_m` has to be within that.",
                    SupplyLoader.reach))
        }
        let rank = try number(arguments, "min_rank").map { Int($0) } ?? 0
        let openOnly = try flag(arguments, "open_at_arrival") ?? false
        if openOnly, model.startDate == nil {
            throw Problem(
                text: "The route has no start time, so GPeeks cannot tell whether a place is open on arrival.")
        }
        guard let places else {
            return object([
                part("supply_known", "false"),
                part(
                    "supply_hint",
                    RouteInfo.quoted(
                        "GPeeks has not looked for places along this route yet. To have them, the user chooses "
                            + "Suggest Supply Points in GPeeks' View menu and agrees to download the map data "
                            + "where it is missing.")),
            ])
        }
        var found = model.timed(
            SupplyLoader.notTaken(
                places.filter {
                    kinds.contains($0.kind) && $0.offset <= reach && $0.rank >= rank && range.contains($0.distance)
                }, waypoints: model.waypoints.map(\.coordinate)))
        if openOnly { found.removeAll { $0.open == false } }
        var parts = [
            part("supply_known", "true"),
            part(
                "kinds",
                "["
                    + SupplyLoader.kinds.filter(kinds.contains).map { RouteInfo.quoted($0.rawValue) }.joined(
                        separator: ", ")
                    + "]"),
            part("reach_m", String(format: "%.0f", reach)),
            part("places", RouteInfo.list(found.prefix(rowLimit).map(model.infoSupply))),
        ]
        if found.count > rowLimit {
            parts.append(part("left_out", String(found.count - rowLimit)))
            parts.append(
                part(
                    "hint",
                    RouteInfo.quoted(
                        "Only the first \(rowLimit) places are listed: ask for a shorter part with from_km and "
                            + "to_km, for fewer kinds, a smaller reach_m or a higher min_rank.")))
        }
        return object(parts)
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
