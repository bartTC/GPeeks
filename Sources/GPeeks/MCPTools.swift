import AppKit
import CoreLocation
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
        /// What an object has, where it is one.
        var fields: [Argument] = []
        /// Whether null may be given, which takes the value away.
        var nullable = false

        var json: [String: Any] {
            var entry: [String: Any] = ["type": nullable ? [type, "null"] : type]
            if !values.isEmpty { entry["enum"] = values }
            if !fields.isEmpty {
                entry["properties"] = Dictionary(uniqueKeysWithValues: fields.map { ($0.name, $0.json) })
                entry["required"] = fields.filter(\.required).map(\.name)
                entry["additionalProperties"] = false
            }
            if list { return ["type": "array", "items": entry, "minItems": 1, "description": description] }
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
        /// Of one that changes the route: whether it takes something away or puts another value
        /// in its place, and does not only add.
        var destructive = false

        /// The tool as an entry of the protocol's list of tools.
        var json: [String: Any] {
            var schema: [String: Any] = ["type": "object", "additionalProperties": false]
            if !arguments.isEmpty {
                schema["properties"] = Dictionary(uniqueKeysWithValues: arguments.map { ($0.name, $0.json) })
                schema["required"] = arguments.filter(\.required).map(\.name)
            }
            // Nothing here reaches beyond GPeeks.
            var hints: [String: Any] = ["readOnlyHint": readOnly, "openWorldHint": false]
            if !readOnly { hints["destructiveHint"] = destructive }
            return [
                "name": name, "title": title, "description": description, "inputSchema": schema, "annotations": hints,
            ]
        }
    }

    /// No list is longer than this: a long route has thousands of stretches and places, more
    /// than an assistant can take in. A tool that has more says so and asks for a shorter part.
    static let rowLimit = 200

    /// The closest the rows of get_track lie, in metres.
    static let finestStep = 100.0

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
                sport, power and weight or the speed on foot); the time zone; `notes`, what the user has \
                written down about the route as a whole, left out where there is nothing; how many waypoints, \
                stages, climbs and descents it has; what GPeeks is still loading; and `view`, the part of the route \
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
            name: "get_track", title: "Track",
            description: """
                Where a route runs, with height and moving time: the track or a part of it as `points`, a row \
                at every step with `km`, `lat` and `lon`, `ele_m` and `moving_s`, the moving time since the \
                start of the route without breaks and stops. The rows are places along the track a step \
                apart, not the points of the file. At most \(rowLimit) rows: where the step asked for gives \
                more, a wider one of whole kilometres is taken, and `step_km` in the answer says which. For \
                more detail ask for a shorter part with a smaller step: `finest_step_km` is the smallest \
                step, and `finest_part_km` the longest part that can be read with it.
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
                stretches of one surface each in route order. GPeeks uses matches saved in the GPX or calculated \
                from local OpenStreetMap data. Without matches, `surface_known` is false and a hint says how to load them. \
                A part with more than \(rowLimit) stretches gets the shares only. Ask for a shorter part.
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
        Definition(
            name: "add_waypoints", title: "Add waypoints",
            description: """
                Adds waypoints to a route, all of them in one step that the user can undo in GPeeks. Each \
                needs a place: `km` puts it onto the track there; `lat` and `lon` put it where the thing \
                itself is, such as a shop beside the road, and GPeeks finds its kilometre; with all three \
                `km` says where along the track it counts, which matters where the track passes a place \
                twice. Start and finish need no waypoint of their own: GPeeks shows both itself, the last \
                stage ends at the finish, and the time the finish closes is `cutoff` in set_settings. A \
                place that lies there, such as a hotel or a station at the end, is a waypoint like any \
                other. They show on the map at once. \(changes) The answer has each new waypoint with its \
                `id` and its times.
                """,
            arguments: [
                route,
                Argument(
                    name: "waypoints", type: "object", description: "The waypoints to add.", required: true, list: true,
                    fields: waypointFields),
            ], readOnly: false),
        Definition(
            name: "update_waypoints", title: "Change waypoints",
            description: """
                Changes waypoints of a route, all of them in one step that the user can undo in GPeeks. Each \
                is named by its `id` from get_waypoints; of the rest only what is given changes. `cutoff`, \
                `stop_s` and `note` are taken away with null. \(changes) The answer has each waypoint as it \
                was before and as it is after, so that a change can be taken back by setting the values of \
                before again.
                """,
            arguments: [
                route,
                Argument(
                    name: "waypoints", type: "object", description: "The waypoints to change, each with its id.",
                    required: true, list: true,
                    fields: [
                        Argument(
                            name: "id", type: "string",
                            description: "The id of the waypoint, as get_waypoints gives it.",
                            required: true)
                    ] + waypointFields),
            ], readOnly: false, destructive: true),
        Definition(
            name: "delete_waypoints", title: "Delete waypoints",
            description: """
                Deletes waypoints of a route, all of them in one step that the user can undo in GPeeks. \
                \(changes) The answer has each deleted waypoint in full, so that it can be added again. To \
                keep a waypoint for the time estimate but off the map and the GPS device, hide it with \
                update_waypoints instead.
                """,
            arguments: [
                route,
                Argument(
                    name: "ids", type: "string", description: "The ids of the waypoints, as get_waypoints gives them.",
                    required: true, list: true),
            ], readOnly: false, destructive: true),
        Definition(
            name: "set_settings", title: "Set the settings of a route",
            description: """
                Sets what belongs to a route and is kept in its file: the start, the cut-off of the finish, \
                the sport, and what the time estimate assumes for it. Only what is given changes, in one \
                step that the user can undo in GPeeks; the names are those of `settings` in get_overview. \
                By bike the estimate runs on `power`, `mass`, `bike` and `maxspeed`; on foot on \
                `flatspeed` and `climbrate`. Every time of the route follows at once. \(changes) The answer \
                has the settings as they were before and as they are now, and the new totals.
                """,
            arguments: [route] + settingsArguments, readOnly: false, destructive: true),
        Definition(
            name: "set_notes", title: "Set the notes of a route",
            description: """
                Sets the notes on a route as a whole: free text of the user's about the tour, which GPeeks \
                shows in the side panel and puts into the route plan, and which no GPS device shows. \
                `notes` in get_overview has the text there is. The text given takes the place of all of \
                it: to add a line, give the old text with the line added. Plain text, with line breaks as \
                they are; null or an empty text takes the notes away. One step that the user can undo in \
                GPeeks. \(changes) The answer has the notes as they were before and as they are now, each \
                left out where there are none.
                """,
            arguments: [
                route,
                Argument(
                    name: "notes", type: "string", description: "The whole text of the notes. Null: none.",
                    required: true, nullable: true),
            ], readOnly: false, destructive: true),
        Definition(
            name: "set_name", title: "Set the name of a route",
            description: """
                Gives a route another name, as Rename in GPeeks does: the name the window and the route \
                plan show, `name` in list_routes and get_overview. The file keeps its own name and its \
                place. One step that the user can undo in GPeeks. \(changes) The answer has the name as it \
                was before and as it is now.
                """,
            arguments: [
                route,
                Argument(name: "name", type: "string", description: "The new name; not empty.", required: true),
            ], readOnly: false, destructive: true),
        Definition(
            name: "reverse_track", title: "Reverse the track",
            description: """
                Turns a route round, as Reverse Track in GPeeks does: start and finish change places, \
                every climb becomes a descent, and every kilometre is counted from the other end. The \
                waypoints keep their ids and their places; their kilometres, the stages, the climbs, the \
                surface and every time are worked out anew, so read them again before going on. The \
                start, the cut-offs and the planned stops stay as they are set, and may no longer fit \
                the other direction. Only when the user asks for the other direction. It is no step of \
                Undo in GPeeks: calling it again turns the route back. \(changes) The answer has the new \
                totals.
                """,
            arguments: [route], readOnly: false, destructive: true),
        Definition(
            name: "set_surface", title: "Set the surface of parts of a route",
            description: """
                Sets the surface of parts of a route, over what GPeeks has matched from OpenStreetMap or \
                where nothing is known: for ground the user, an organiser or a road book knows better. \
                Each part is `from_km` to `to_km` with its `kind`; of two parts that overlap the later \
                counts, and the rest of the route keeps what it has. Set what a source says, not a \
                guess. GPeeks keeps the surface in stretches of 100 m or a little more, so the ends of a \
                part move to the nearest of them; the answer has the stretches as they are. The time \
                estimate follows at once: rougher ground is slower. One step that the user can undo in \
                GPeeks. When the user removes the surface data in GPeeks and loads it again, the route \
                has what OpenStreetMap says once more. \(changes) The answer has the stretches of the \
                parts as they were before and as they are now, and the new totals.
                """,
            arguments: [
                route,
                Argument(
                    name: "parts", type: "object", description: "The parts to set.", required: true, list: true,
                    fields: surfaceFields),
            ], readOnly: false, destructive: true),
        Definition(
            name: "show", title: "Show something in the window",
            description: """
                Shows the user something in GPeeks' window, which they have beside this conversation: a part \
                of the route from one kilometre to another, zoomed to on the map and in the profile; a \
                waypoint by its `id`, set off on the map, in the profile and in the list, with a few \
                kilometres around it; a climb or a descent by its number, with some road before and after \
                it; or, with nothing but the route, the whole route again. One of these at a time. It \
                changes what the window shows and nothing of the route. `view` in the answer is the part \
                shown, left out for the whole route; `display` is what the window draws of a route, which \
                set_display sets: a flag or a marker that is switched off there is not seen.
                """,
            arguments: [
                route, from, to,
                Argument(
                    name: "waypoint", type: "string", description: "The id of a waypoint, as get_waypoints gives it."),
                Argument(name: "climb", type: "integer", description: "The number of a climb, as get_climbs gives it."),
                Argument(
                    name: "descent", type: "integer",
                    description: "The number of a descent, as get_climbs gives it with `descents`."),
            ], readOnly: false),
        Definition(
            name: "estimate_with", title: "Try other settings",
            description: """
                Works out the times a route would have with other settings, and changes nothing: no \
                setting, no step to undo, nothing in the window. It takes what set_settings takes; what is \
                not given is as the route has it. For "what if I ride at 180 W", "what if I start at five", \
                or to find the power or the speed that reaches a cut-off, by trying values and comparing. \
                The answer has the settings tried; `totals` with them and `current_totals` as the route is; \
                `cutoffs`, every waypoint that has a cut-off with its arrival and the reserve left; and the \
                parts in the dark and the sunsets and sunrises on the way, as get_daylight gives them. \
                Planned stops and the surface are those of the route.
                """,
            arguments: [route] + settingsArguments),
        Definition(
            name: "take_picture", title: "Picture of the map or the profile",
            description: """
                Takes a picture of a route as GPeeks draws it and writes it to a file, for a report or \
                for the user to look at: the map with the track, the flags of the climbs and the waypoints, \
                or with `of` the elevation profile. It takes what `show` takes, a part of the route from one \
                kilometre to another, a waypoint by its `id`, a climb or a descent by its number, or nothing \
                but the route for the whole of it. The picture is drawn by itself and always at the same \
                size, \(RoutePicture.pixels(RoutePicture.mapSize).wide) by \(RoutePicture.pixels(RoutePicture.mapSize).high) \
                pixels for the map and \(RoutePicture.pixels(RoutePicture.profileSize).wide) by \
                \(RoutePicture.pixels(RoutePicture.profileSize).high) for the profile: GPeeks' window is not \
                zoomed and need not be seen. It is drawn as `display` in the answer says, which set_display \
                sets. The answer has `file`, the path of the picture on the user's Mac, its size in pixels, \
                `view`, the part shown, and the picture itself, the same as the file: the map as JPEG, the \
                profile as PNG. The picture says nothing that the \
                other tools do not say more exactly: take the figures from them. The answer takes as long as \
                the map does to load.
                """,
            arguments: [
                route,
                Argument(
                    name: "of", type: "string", description: "What the picture is of. Left out: the map.",
                    values: RoutePicture.Subject.allCases.map(\.rawValue)),
                from, to,
                Argument(
                    name: "waypoint", type: "string", description: "The id of a waypoint, as get_waypoints gives it."),
                Argument(name: "climb", type: "integer", description: "The number of a climb, as get_climbs gives it."),
                Argument(
                    name: "descent", type: "integer",
                    description: "The number of a descent, as get_climbs gives it with `descents`."),
            ], readOnly: false),
        Definition(
            name: "set_display", title: "Set what the window draws",
            description: """
                Sets how GPeeks draws a route on the map and in the profile, as the user does with the \
                switches of the display panel and the choice of map: which map lies below the track, what \
                the colours of the track show, and which marks stand on it. Only what is given changes. \
                `show`, `take_picture` and `get_overview` answer `display`, how it is now: where what the \
                user asks to see is switched off there, such as the flags of the climbs for a climb, turn \
                it on before showing it or taking its picture. These are settings of the app and not of a \
                route: they hold for every window and stay after this conversation. So what you change \
                only for a picture you set back afterwards, to `before` in the answer; what the user asked \
                to see stays. The answer has `before` and `display`, both in full.
                """,
            arguments: [
                Argument(
                    name: "map", type: "string",
                    description: """
                        Use dark for Apple Maps Dark or light for Apple Maps Light. Satellite and hybrid are Apple's \
                        pictures from above without and with roads, osm is OpenStreetMap, cyclosm is \
                        CyclOSM, a map for cycling.
                        """,
                    values: MapKind.allCases.map(\.rawValue)),
                Argument(
                    name: "surface", type: "boolean",
                    description: """
                        The track in the colours of its surface, with their legend. Where the surface is \
                        not known yet GPeeks works it out, and asks the user in its window before it \
                        downloads map data.
                        """),
                Argument(
                    name: "climb_colours", type: "boolean",
                    description: "The climbs in the colours of their gradient, on the map and in the profile."),
                Argument(
                    name: "descent_colours", type: "boolean",
                    description: "The descents in the colours of their gradient."),
                Argument(
                    name: "average_gradient", type: "boolean",
                    description: """
                        Every climb and descent in one colour, that of its average gradient, instead of \
                        colours that change with how steep it is at each place. Seen only with \
                        climb_colours or descent_colours.
                        """),
                Argument(
                    name: "km_markers", type: "boolean",
                    description: "The kilometre markers along the track; mile markers where GPeeks shows miles."),
                Argument(
                    name: "waypoints", type: "boolean",
                    description: "The markers of the waypoints, on the map and above the profile."),
                Argument(
                    name: "climbs", type: "boolean",
                    description:
                        "The flags of the climbs on the map, with gain and gradient, and their numbers above the profile."
                ),
                Argument(name: "descents", type: "boolean", description: "The same for the descents."),
            ], readOnly: false),
    ]

    /// What can be set of a route: the arguments of set_settings and estimate_with.
    private static let settingsArguments = [
        Argument(
            name: "start", type: "string",
            description:
                "The planned start, as 2027-07-23T06:00:00+02:00, with the offset of its zone. Null: none.",
            nullable: true),
        Argument(
            name: "cutoff", type: "string",
            description: "When the finish closes, in the same form. Null: none.", nullable: true),
        Argument(
            name: "daynight", type: "boolean",
            description: "Whether night and twilight are shaded on the map and in the profile. Needs a start."),
        Argument(
            name: "sport", type: "string", description: "Which model gives the speed.",
            values: Sport.allCases.map(\.rawValue)),
        Argument(name: "power", type: "number", description: "By bike: average power while riding, in watts."),
        Argument(name: "mass", type: "number", description: "By bike: rider, bike and luggage, in kg."),
        Argument(
            name: "bike", type: "string",
            description: "By bike: the kind of bike; loaded is touring or bikepacking.",
            values: BikeKind.allCases.map(\.rawValue)),
        Argument(
            name: "maxspeed", type: "number",
            description: "By bike: the fastest the rider lets the bike run downhill, in km/h."),
        Argument(
            name: "flatspeed", type: "number", description: "On foot: the speed on flat, firm ground, in km/h."),
        Argument(
            name: "climbrate", type: "number",
            description: "On foot: the most height gained in an hour, in metres."),
        Argument(
            name: "pause", type: "number",
            description: "Minutes of breaks in every hour on the way; 0 for none."),
        Argument(
            name: "fatigue", type: "number",
            description: "Per cent of the power or speed at the start that is lost with every hour; 0 for none."
        ),
        Argument(
            name: "offset", type: "number",
            description: "Added to the speed the model gives, in km/h, on every stretch; negative is slower."),
    ]

    /// Said of every tool that changes a route.
    private static let changes =
        "Nothing is saved by the tool: with `autosave` true in the answer GPeeks writes the file by itself "
        + "within seconds, else it stays `unsaved` until the user saves."

    /// What can be set of a waypoint.
    private static let waypointFields = [
        Argument(
            name: "name", type: "string", description: "Its name. A new waypoint without one has that of its kind."),
        Argument(
            name: "kind", type: "string",
            description: """
                What it is; other where nothing fits. A stage ends at a checkpoint, food, lodging, camping, \
                ferry or transport, unless `ends_stage` says otherwise.
                """,
            values: WaypointKind.allCases.map(\.rawValue)),
        Argument(name: "km", type: "number", description: "Its place along the track, in kilometres from the start."),
        Argument(name: "lat", type: "number", description: "Its latitude in degrees; with `lon`."),
        Argument(name: "lon", type: "number", description: "Its longitude in degrees; with `lat`."),
        Argument(
            name: "cutoff", type: "string",
            description: """
                When the athlete has to be through at the latest, as 2027-07-23T19:30:00+02:00, with the \
                offset of its zone. Null: none.
                """,
            nullable: true),
        Argument(
            name: "stop_s", type: "number",
            description:
                "A planned stop there in seconds: a meal, a sleep. It moves every time after it. Null or 0: none.",
            nullable: true),
        Argument(name: "note", type: "string", description: "A note, the file's <desc>. Null: none.", nullable: true),
        Argument(
            name: "hidden", type: "boolean",
            description: "True keeps it off the map and off the GPS device; its stop and cut-off still count."),
        Argument(name: "ends_stage", type: "boolean", description: "Whether a stage ends there, whatever its kind."),
    ]

    /// What a part of set_surface has.
    private static let surfaceFields = [
        Argument(
            name: "from_km", type: "number", description: "Where the part begins, in kilometres from the start.",
            required: true),
        Argument(
            name: "to_km", type: "number", description: "Where it ends. Beyond the finish: at the finish.",
            required: true),
        Argument(
            name: "kind", type: "string",
            description: "The ground there; unknown takes away what was matched and leaves it open.", required: true,
            values: SurfaceKind.allCases.map(RouteInfo.name)),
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
    /// {"error": …}; a picture goes along as {"image": …}, its file in base64, with its kind as {"imageType": …}.
    @MainActor static func answer(to line: String) async -> Data {
        var reply: [String: Any]
        do {
            guard let request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
                let tool = request["tool"] as? String
            else { throw Problem(text: "GPeeks could not read what was asked of it.") }
            let arguments = request["arguments"] as? [String: Any] ?? [:]
            if tool == "take_picture" {
                let picture = try await picture(arguments, models: ViewerModel.all)
                reply = ["text": picture.text]
                reply["image"] = picture.data.base64EncodedString()
                reply["imageType"] = picture.type
            } else {
                reply = ["text": try call(tool, arguments: arguments)]
            }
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
        // Of the app, not of a route.
        if name == "set_display" { return try setDisplay(arguments) }
        guard definitions.contains(where: { $0.name == name }) else {
            throw Problem(text: "GPeeks does not know the tool \(name). It may be older than what asked for it.")
        }
        let model = try chosen(arguments, among: routes)
        guard let track = model.track else { return "{}" }
        if model.readOnly
            && [
                "add_waypoints", "update_waypoints", "delete_waypoints", "set_settings", "set_notes", "set_name",
                "reverse_track", "set_surface",
            ].contains(name)
        {
            throw Problem(text: "This route is read-only. Update GPeeks to edit it.")
        }
        switch name {
        case "get_overview": return overview(of: model, track)
        case "get_section": return section(of: model, track, in: try range(arguments, of: track, needed: true))
        case "get_track": return try points(of: model, track, arguments)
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
        case "add_waypoints": return try addWaypoints(to: model, track, arguments)
        case "update_waypoints": return try updateWaypoints(of: model, track, arguments)
        case "delete_waypoints": return try deleteWaypoints(of: model, arguments)
        case "set_settings": return try setSettings(of: model, track, arguments)
        case "set_notes": return try setNotes(of: model, arguments)
        case "set_name": return try setName(of: model, arguments)
        case "reverse_track": return try reverseTrack(of: model, arguments)
        case "set_surface": return try setSurface(of: model, track, arguments)
        case "show": return try show(in: model, track, arguments)
        case "estimate_with": return try estimateWith(of: model, track, arguments)
        // The one tool that does not answer at once: the map has to draw first.
        case "take_picture": throw Problem(text: "A picture takes a moment: MCPTools.picture answers take_picture.")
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

    private static func text(_ arguments: [String: Any], _ key: String) throws -> String? {
        guard let value = arguments[key], !(value is NSNull) else { return nil }
        guard let text = value as? String else { throw Problem(text: "The argument `\(key)` has to be a text.") }
        return text
    }

    /// One of a few words among the arguments, as the thing it names.
    private static func choice<Value: RawRepresentable & CaseIterable>(_ arguments: [String: Any], _ key: String) throws
        -> Value? where Value.RawValue == String
    {
        guard let text = try text(arguments, key) else { return nil }
        guard let value = Value(rawValue: text) else {
            let allowed = Value.allCases.map(\.rawValue).joined(separator: ", ")
            throw Problem(text: "The argument `\(key)` has to be one of: \(allowed).")
        }
        return value
    }

    /// A time among the arguments; nil where it is left out or null.
    private static func time(_ arguments: [String: Any], _ key: String) throws -> Date? {
        guard let text = try text(arguments, key) else { return nil }
        guard let date = GPXWriter.date(from: text) else {
            throw Problem(
                text: "The argument `\(key)` has to be a time with the offset of its zone, as "
                    + "2027-07-23T19:30:00+02:00, or null for none.")
        }
        return date
    }

    /// A number that is at least so much.
    private static func number(_ arguments: [String: Any], _ key: String, atLeast least: Double) throws -> Double? {
        guard let value = try number(arguments, key) else { return nil }
        guard value >= least else {
            throw Problem(text: String(format: "The argument `\(key)` has to be %g or more.", least))
        }
        return value
    }

    /// Whether the arguments say something of a key, null included, which takes a value away.
    private static func given(_ arguments: [String: Any], _ key: String) -> Bool { arguments[key] != nil }

    /// Throws for a key that is not among those a thing takes.
    private static func check(_ arguments: [String: Any], takes allowed: [String], of what: String) throws {
        if let unknown = arguments.keys.sorted().first(where: { !allowed.contains($0) }) {
            throw Problem(text: "\(what) has no `\(unknown)`. It takes: \(allowed.joined(separator: ", ")).")
        }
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

    /// The step of get_track in metres: the one asked for, or where that gives more rows than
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
        ]
        if model.hasNotes { parts.append(part("notes", RouteInfo.quoted(model.notes))) }
        parts += [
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
        parts.append(part("display", display()))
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

    @MainActor private static func points(of model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any]) throws
        -> String
    {
        let range = try range(arguments, of: track)
        let asked = (try number(arguments, "step_km") ?? 1) * 1000
        guard asked >= finestStep else { throw Problem(text: "`step_km` has to be 0.1 or more.") }
        let step = step(for: range.upperBound - range.lowerBound, asked: asked)
        return object([
            part("step_km", String(format: "%g", step / 1000)),
            part("finest_step_km", String(format: "%g", finestStep / 1000)),
            part("finest_part_km", String(format: "%g", finestStep * Double(rowLimit) / 1000)),
            part("points", RouteInfo.list(model.infoTrack(of: track, in: range, step: step))),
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
        }.map { row(of: $0, in: model) }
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

    // MARK: Changing a route

    /// A waypoint as a tool answers it: the row of RouteInfo, with its id and its note.
    @MainActor private static func row(of waypoint: Waypoint, in model: ViewerModel) -> RouteInfo.Line {
        var row = model.infoWaypoint(waypoint, id: waypointID(of: waypoint, in: model))
        row.text("note", waypoint.note)
        return row
    }

    /// Whether the route has changes that are not in its file, and whether GPeeks writes them by itself.
    @MainActor private static func saving(_ model: ViewerModel) -> [String] {
        [
            part("unsaved", model.hasUnsavedChanges ? "true" : "false"),
            part("autosave", model.autosaveOn ? "true" : "false"),
        ]
    }

    /// The waypoint an id names.
    @MainActor private static func waypoint(_ id: Any?, in model: ViewerModel) throws -> Waypoint {
        guard let id = id as? String else {
            throw Problem(text: "The `id` of a waypoint is missing: get_waypoints gives it.")
        }
        let parts = id.split(separator: "-", omittingEmptySubsequences: false)
        if parts.count == 2, parts[0] != model.waypointMark, Int(parts[1]) != nil {
            throw Problem(
                text: "The id \(id) is from before GPeeks read the file anew, and the waypoints are numbered "
                    + "afresh since: get_waypoints gives the ids they have now.")
        }
        guard parts.count == 2, let number = Int(parts[1]),
            let waypoint = model.waypoints.first(where: { $0.id == number })
        else {
            throw Problem(text: "No waypoint has the id \(id). get_waypoints lists the waypoints there are.")
        }
        return waypoint
    }

    /// The objects of a list among the arguments, at least one.
    private static func objects(_ arguments: [String: Any], _ key: String) throws -> [[String: Any]] {
        guard let list = arguments[key] as? [[String: Any]], !list.isEmpty else {
            throw Problem(text: "The argument `\(key)` has to be a list of at least one object.")
        }
        return list
    }

    /// What an object among the arguments sets of a waypoint.
    private static func edit(_ object: [String: Any], on track: GPXTrack, new: Bool) throws -> ViewerModel.WaypointEdit
    {
        try check(object, takes: (new ? [] : ["id"]) + waypointFields.map(\.name), of: "A waypoint")
        var edit = ViewerModel.WaypointEdit()
        if let name = try text(object, "name") {
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw Problem(text: "The name of a waypoint cannot be empty.")
            }
            edit.name = name
        }
        edit.kind = try choice(object, "kind")
        let latitude = try number(object, "lat")
        let longitude = try number(object, "lon")
        guard (latitude == nil) == (longitude == nil) else { throw Problem(text: "`lat` and `lon` go together.") }
        if let latitude, let longitude {
            guard (-90...90).contains(latitude), (-180...180).contains(longitude) else {
                throw Problem(text: "`lat` is between -90 and 90 degrees, `lon` between -180 and 180.")
            }
            edit.coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }
        if let km = try number(object, "km") {
            // The finish is rounded to 10 m where a tool says it.
            guard km >= 0, km * 1000 <= track.totalDistance + 10 else {
                throw Problem(
                    text: String(
                        format: "The route is %.2f km long: `km` has to be between 0 and that.",
                        track.totalDistance / 1000))
            }
            edit.distance = km * 1000
        }
        if new, edit.coordinate == nil, edit.distance == nil {
            throw Problem(text: "A new waypoint needs a place: `km` along the track, or `lat` and `lon`.")
        }
        if given(object, "cutoff") { edit.cutoff = .some(try time(object, "cutoff")) }
        if given(object, "stop_s") { edit.stop = .some(try number(object, "stop_s", atLeast: 0)) }
        if given(object, "note") { edit.note = .some(try text(object, "note")) }
        edit.hidden = try flag(object, "hidden")
        edit.endsStage = try flag(object, "ends_stage")
        return edit
    }

    @MainActor private static func addWaypoints(to model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any])
        throws
        -> String
    {
        // All of them are read before any is added: one that cannot be leaves the route as it is.
        let edits = try objects(arguments, "waypoints").map { try edit($0, on: track, new: true) }
        let ids = model.addWaypoints(edits)
        let added = ids.compactMap { id in model.waypoints.first { $0.id == id } }
        return object([part("added", RouteInfo.list(added.map { row(of: $0, in: model) }))] + saving(model))
    }

    @MainActor private static func updateWaypoints(of model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any])
        throws
        -> String
    {
        let edits = try objects(arguments, "waypoints").map { object in
            (id: try waypoint(object["id"], in: model).id, edit: try edit(object, on: track, new: false))
        }
        var ids: [Int] = []
        for id in edits.map(\.id) where !ids.contains(id) { ids.append(id) }
        func rows() -> [String] {
            ids.compactMap { id in model.waypoints.first { $0.id == id } }.map { row(of: $0, in: model).json }
        }
        let before = rows()
        model.changeWaypoints(edits)
        let changed = zip(before, rows()).map { "{\"before\": \($0),\n \"after\": \($1)}" }
        return object([part("changed", "[\n" + changed.joined(separator: ",\n") + "\n]")] + saving(model))
    }

    @MainActor private static func deleteWaypoints(of model: ViewerModel, _ arguments: [String: Any]) throws -> String {
        guard let ids = arguments["ids"] as? [Any], !ids.isEmpty else {
            throw Problem(text: "The argument `ids` has to be a list of at least one id of a waypoint.")
        }
        var gone: [Waypoint] = []
        for id in ids {
            let waypoint = try waypoint(id, in: model)
            if !gone.contains(where: { $0.id == waypoint.id }) { gone.append(waypoint) }
        }
        let deleted = gone.map { row(of: $0, in: model) }
        model.deleteWaypoints(Set(gone.map(\.id)))
        return object([part("deleted", RouteInfo.list(deleted))] + saving(model))
    }

    /// The settings of a route with what the arguments say of them in place.
    private static func settings(_ arguments: [String: Any], in current: FileSettings) throws -> FileSettings {
        let byBike = ["power", "mass", "bike", "maxspeed"]
        let onFoot = ["flatspeed", "climbrate"]
        try check(arguments, takes: ["route"] + settingsArguments.map(\.name), of: "A route")
        var next = current
        if let sport: Sport = try choice(arguments, "sport") { next.sport = sport }
        if given(arguments, "start") {
            next.start = try time(arguments, "start")
            // Day and night need the start.
            if next.start == nil { next.dayNight = false }
        }
        if given(arguments, "cutoff") { next.cutoff = try time(arguments, "cutoff") }
        if let shaded = try flag(arguments, "daynight") {
            guard !shaded || next.start != nil else {
                throw Problem(text: "Night can only be shaded for a route with a start: give `start` too.")
            }
            next.dayNight = shaded
        }
        // What is of the other sport is said, not passed over: the estimate would not change with it.
        let foreign = (next.sport.onFoot ? byBike : onFoot).first { given(arguments, $0) && !(arguments[$0] is NSNull) }
        if let foreign {
            throw Problem(
                text: next.sport.onFoot
                    ? "`\(foreign)` is of a route by bike, and this one is \(next.sport.rawValue): on foot the "
                        + "estimate runs on `flatspeed` and `climbrate`. To change the sport, give `sport` too."
                    : "`\(foreign)` is of a route on foot, and this one is cycling: by bike the estimate runs "
                        + "on `power`, `mass`, `bike` and `maxspeed`. To change the sport, give `sport` too.")
        }
        // The least of each number is the least the file is read with.
        let pause = try number(arguments, "pause", atLeast: 0)
        let fatigue = try number(arguments, "fatigue", atLeast: 0)
        let offset = try number(arguments, "offset")
        if next.sport.onFoot {
            var foot = next.foot
            if let speed = try number(arguments, "flatspeed", atLeast: 0.1) { foot.pace = speed }
            if let rate = try number(arguments, "climbrate", atLeast: 1) { foot.climbRate = rate }
            if let pause { foot.pauseMinutes = pause }
            if let fatigue { foot.fatigue = fatigue }
            if let offset { foot.offset = offset }
            next.foot = foot
        } else {
            if let power = try number(arguments, "power", atLeast: 1) { next.ride.power = power }
            if let mass = try number(arguments, "mass", atLeast: 1) { next.ride.mass = mass }
            if let bike: BikeKind = try choice(arguments, "bike") { next.ride.bike = bike }
            if let speed = try number(arguments, "maxspeed", atLeast: 1) { next.ride.maxSpeed = speed }
            if let pause { next.ride.pauseMinutes = pause }
            if let fatigue { next.ride.fatigue = fatigue }
            if let offset { next.ride.offset = offset }
        }
        return next
    }

    @MainActor private static func setSettings(of model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any])
        throws -> String
    {
        // What cannot be is said first: a name the route has not is not the same as none at all.
        let next = try settings(arguments, in: model.fileSettings)
        let names = settingsArguments.map(\.name)
        guard names.contains(where: { given(arguments, $0) }) else {
            throw Problem(text: "Nothing to set. A route takes: \(names.joined(separator: ", ")).")
        }
        let before = model.infoSettings.json
        // One value for all of it: one step to undo.
        model.setFileSettings(next)
        return object(
            [
                part("before", before), part("settings", model.infoSettings.json),
                part("totals", model.infoTotals(of: track).json),
            ] + saving(model))
    }

    @MainActor private static func setNotes(of model: ViewerModel, _ arguments: [String: Any]) throws -> String {
        guard given(arguments, "notes") else {
            throw Problem(text: "The argument `notes` is missing: the whole text of the notes, or null for none.")
        }
        let text = try text(arguments, "notes") ?? ""
        var answer: [String] = []
        if model.hasNotes { answer.append(part("before", RouteInfo.quoted(model.notes))) }
        // A text of nothing but spaces is no note.
        model.setNotes(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : text)
        if model.hasNotes { answer.append(part("notes", RouteInfo.quoted(model.notes))) }
        return object(answer + saving(model))
    }

    @MainActor private static func setName(of model: ViewerModel, _ arguments: [String: Any]) throws -> String {
        try check(arguments, takes: ["route", "name"], of: "set_name")
        guard let name = try text(arguments, "name")?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty
        else { throw Problem(text: "The argument `name` is missing: the new name of the route, not empty.") }
        let before = model.trackName
        model.rename(to: name)
        return object(
            [part("before", RouteInfo.quoted(before)), part("name", RouteInfo.quoted(model.trackName))] + saving(model))
    }

    @MainActor private static func reverseTrack(of model: ViewerModel, _ arguments: [String: Any]) throws -> String {
        try check(arguments, takes: ["route"], of: "reverse_track")
        // The heights on their way are for the points in the order they have now.
        if case .loading = model.elevationState {
            throw Problem(text: "GPeeks is loading the heights of this route. Try again when it has them.")
        }
        model.reverseTrack()
        guard let track = model.track else { return "{}" }
        return object([part("reversed", "true"), part("totals", model.infoTotals(of: track).json)] + saving(model))
    }

    @MainActor private static func setSurface(of model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any])
        throws -> String
    {
        try check(arguments, takes: ["route", "parts"], of: "set_surface")
        let names = SurfaceKind.allCases.map(RouteInfo.name)
        var parts: [(range: ClosedRange<Double>, kind: SurfaceKind)] = []
        for entry in try objects(arguments, "parts") {
            try check(entry, takes: surfaceFields.map(\.name), of: "A part")
            let range = try range(entry, of: track, needed: true)
            guard let name = try text(entry, "kind"),
                let kind = SurfaceKind.allCases.first(where: { RouteInfo.name($0) == name })
            else { throw Problem(text: "The `kind` of a part has to be one of: \(names.joined(separator: ", ")).") }
            parts.append((range, kind))
        }
        // Where the parts lie once they are on whole stretches: a neighbour that ends just inside
        // a part as it was asked for is not of it.
        let set = parts.compactMap { model.surfaceRange(for: $0.range) }
        let lower = (set.map(\.lowerBound).min() ?? 0) + 0.001
        let upper = (set.map(\.upperBound).max() ?? 0) - 0.001
        func stretches() -> String? {
            let spans = model.surfaceSpans.filter { $0.range.upperBound > lower && $0.range.lowerBound < upper }
            return spans.isEmpty || spans.count > rowLimit ? nil : RouteInfo.list(spans.map(model.infoSurface))
        }
        var answer: [String] = []
        if let before = stretches() { answer.append(part("before", before)) }
        model.changeSurface(parts)
        answer.append(part("surface_known", model.surfaceSpans.isEmpty ? "false" : "true"))
        if let after = stretches() { answer.append(part("surface", after)) }
        answer.append(part("totals", model.infoTotals(of: track).json))
        return object(answer + saving(model))
    }

    /// What the route's times would be with other settings; nothing of the route or the window changes.
    @MainActor private static func estimateWith(of model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any])
        throws -> String
    {
        let tried = try settings(arguments, in: model.fileSettings)
        let times = model.times(with: tried)
        let timed = model.waypoints.filter { $0.cutoff != nil && $0.distance != nil }
        return object([
            part("settings", model.infoSettings(of: tried).json),
            part("totals", model.infoTotals(of: track, times: times, cutoff: tried.cutoff).json),
            part("current_totals", model.infoTotals(of: track).json),
            part(
                "cutoffs",
                RouteInfo.list(timed.map { model.infoWaypoint($0, id: waypointID(of: $0, in: model), times: times) })),
            part("dark", RouteInfo.list((times?.darkSpans ?? []).map { model.infoDark($0, times: times) })),
            part("sun", RouteInfo.list((times?.sunEvents ?? []).map(model.infoSun))),
        ])
    }

    // MARK: Showing

    @MainActor private static func show(in model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any]) throws
        -> String
    {
        let shown = try zoom(model, track, to: arguments)
        return object(view(shown, part: model.zoom, in: model))
    }

    /// What `show` and `take_picture` are asked for.
    private enum Target {
        case route
        case part(ClosedRange<Double>)
        case waypoint(Waypoint)
        /// With the name of its argument: `climb` or `descent`.
        case climb(Climb, String)
    }

    /// What the arguments name: a part, a waypoint, a climb or a descent, and with none of these
    /// the whole route. Nothing is changed by asking.
    @MainActor private static func target(_ model: ViewerModel, _ track: GPXTrack, _ arguments: [String: Any]) throws
        -> Target
    {
        func said(_ key: String) -> Bool { given(arguments, key) && !(arguments[key] is NSNull) }
        let stretch = said("from_km") || said("to_km")
        let things = ["waypoint", "climb", "descent"].filter(said)
        guard things.count + (stretch ? 1 : 0) <= 1 else {
            throw Problem(
                text: "One thing at a time: a part with `from_km` and `to_km`, a `waypoint`, a `climb` or a `descent`.")
        }
        if stretch {
            let range = try range(arguments, of: track)
            guard range.upperBound - range.lowerBound >= 50 else {
                throw Problem(text: "A part to show is at least 50 m long.")
            }
            return range == track.fullRange ? .route : .part(range)
        } else if things == ["waypoint"] {
            return .waypoint(try waypoint(arguments["waypoint"], in: model))
        } else if let thing = things.first, let number = try number(arguments, thing) {
            let descent = thing == "descent"
            let all = descent ? model.descents : model.climbs
            guard let climb = all.first(where: { Double($0.id) == number }) else {
                throw Problem(
                    text: "The route has no \(thing) with the number \(String(format: "%g", number)): it has "
                        + "\(all.count), which get_climbs lists\(descent ? " with `descents`" : "").")
            }
            return .climb(climb, thing)
        }
        return .route
    }

    /// Zooms the window to what the arguments name, as `show` does. Gives what that is.
    @MainActor private static func zoom(_ model: ViewerModel, _ track: GPXTrack, to arguments: [String: Any]) throws
        -> String
    {
        switch try target(model, track, arguments) {
        case .route:
            model.showWholeTrack()
            return "route"
        case .part(let range):
            model.setZoom(range)
            return "part"
        case .waypoint(let waypoint):
            model.show(waypoint: waypoint)
            return "waypoint"
        case .climb(let climb, let thing):
            model.zoom(to: climb)
            return thing
        }
    }

    /// What is shown, as the parts of an answer: `shown`, `view` for a part, and `display`.
    @MainActor private static func view(_ shown: String, part zoom: ClosedRange<Double>?, in model: ViewerModel)
        -> [String]
    {
        var parts = [part("shown", RouteInfo.quoted(shown))]
        if let zoom {
            var view = RouteInfo.Line(model.timeZone)
            view.km("from_km", zoom.lowerBound)
            view.km("to_km", zoom.upperBound)
            parts.append(part("view", view.json))
        }
        parts.append(part("display", display()))
        return parts
    }

    // MARK: What the window draws

    /// The kind of map and the switches of the display panel as they are: `display` in an answer.
    static func display(in defaults: UserDefaults = .standard) -> String {
        let kind = MapKind.selected(in: defaults)
        let switches = DisplaySetting.allCases.map { part($0.rawValue, $0.isOn(in: defaults) ? "true" : "false") }
        return "{" + ([part("map", RouteInfo.quoted(kind.rawValue))] + switches).joined(separator: ", ") + "}"
    }

    /// Sets what is given of them, as the user does in the window: the views follow the settings.
    /// Everything is read before anything is set, so that a call with a mistake changes nothing.
    static func setDisplay(_ arguments: [String: Any], in defaults: UserDefaults = .standard) throws -> String {
        let names = ["map"] + DisplaySetting.allCases.map(\.rawValue)
        try check(arguments, takes: names, of: "The display")
        let kind: MapKind? = try choice(arguments, "map")
        var switches: [(setting: DisplaySetting, on: Bool)] = []
        for setting in DisplaySetting.allCases {
            if let on = try flag(arguments, setting.rawValue) { switches.append((setting, on)) }
        }
        guard kind != nil || !switches.isEmpty else {
            throw Problem(text: "Nothing to set. The display takes: \(names.joined(separator: ", ")).")
        }
        let before = display(in: defaults)
        if let kind { defaults.set(kind.rawValue, forKey: MapKind.key) }
        for change in switches { defaults.set(change.on, forKey: change.setting.key) }
        return object([part("before", before), part("display", display(in: defaults))])
    }

    // MARK: A picture

    /// What `take_picture` answers: its text, and the picture that goes back with it.
    struct Picture {
        let text: String
        /// The picture as it is in its file, and what the protocol calls its kind.
        let data: Data
        let type: String
    }

    /// Zooms as `show` does, takes the picture of the map or the profile and writes it to a file.
    /// The one tool that takes time: the map has to load and draw what it was zoomed to.
    @MainActor static func picture(
        _ arguments: [String: Any], models: [ViewerModel], into folder: URL = RoutePicture.folder
    ) async throws -> Picture {
        let model = try chosen(arguments, among: models.filter { $0.track != nil && $0.fileURL != nil })
        guard let track = model.track else { throw Problem(text: "The route has no track.") }
        try check(
            arguments, takes: ["route", "of", "from_km", "to_km", "waypoint", "climb", "descent"], of: "A picture")
        let subject: RoutePicture.Subject = try choice(arguments, "of") ?? .map
        guard subject == .map || track.hasElevation else {
            throw Problem(text: "The route has no heights, so there is no profile to take a picture of.")
        }
        // The part the window would zoom to, without zooming it: the picture is drawn by itself.
        var shown = "route"
        var range: ClosedRange<Double>?
        var active: Int?
        switch try target(model, track, arguments) {
        case .route: break
        case .part(let part):
            (shown, range) = ("part", part)
        case .waypoint(let waypoint):
            (shown, range, active) = ("waypoint", model.range(around: waypoint), waypoint.id)
        case .climb(let climb, let thing):
            (shown, range) = (thing, model.range(around: climb))
        }
        let part = model.part(range)
        let picture: NSBitmapImageRep
        switch subject {
        case .map: picture = try await RoutePicture.map(of: model, track: track, part: part, active: active)
        case .profile: picture = try RoutePicture.profile(of: model, track: track, part: part)
        }
        let data = try RoutePicture.data(of: picture, subject: subject)
        let file = try RoutePicture.write(
            data, named: RoutePicture.name(of: model.fileURL, subject: subject, part: part), to: folder)
        var parts = view(shown, part: part, in: model)
        parts.append(self.part("of", RouteInfo.quoted(subject.rawValue)))
        parts.append(self.part("file", RouteInfo.quoted(file.path)))
        parts.append(self.part("width_px", String(picture.pixelsWide)))
        parts.append(self.part("height_px", String(picture.pixelsHigh)))
        return Picture(text: object(parts), data: data, type: subject.mimeType)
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
            .appendingPathComponent((Bundle.main.bundleIdentifier ?? "app.gpeeks.GPeeks") + ".sock").path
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
            socket = LineSocket(path: path) { await MCPTools.answer(to: $0) }
        } else if !wanted, let open = socket {
            open.stop()
            socket = nil
        }
    }
}
