import Foundation

/// The prompts GPeeks offers an assistant over MCP. A prompt is a text the user picks in the
/// assistant, which then stands in the conversation as a message of theirs; the assistant is
/// not told of the prompts and asks for none.
///
/// A prompt holds nothing of a route: it names the tools of MCPTools to read and says what to
/// make of their answers. So `GPeeks --mcp` answers it by itself, without the running app, and
/// no figure is in two places.
enum MCPPrompts {
    /// A prompt as the assistant is told of it. None takes an argument.
    struct Definition {
        let name: String
        let title: String
        let description: String

        /// The prompt as an entry of the protocol's list of prompts.
        var json: [String: Any] { ["name": name, "title": title, "description": description] }
    }

    static let report = Definition(
        name: "route_report", title: "Route report",
        description: """
            A report on the route open in GPeeks, to keep and take along: its figures, what matters on it, \
            the stages, the way with every waypoint, the climbs, the night, the surface and the supply.
            """)

    /// The prompts, in the order the assistant is told of them.
    static let definitions = [report]

    /// The language GPeeks is shown in, as its code: that of a report where the user has written nothing.
    static var appLanguage: String { Bundle.main.preferredLocalizations.first ?? "en" }

    /// The text of a prompt, nil for a name that no prompt has. The language and the units are
    /// those of the app unless given.
    static func text(of name: String, language: String = appLanguage, units: Units = .current) -> String? {
        name == report.name ? reportText(language: language, units: units) : nil
    }

    /// What the assistant is asked for a report. It names only tools that read, each by the name
    /// MCPTools.definitions has: MCPPromptsTests holds both.
    private static func reportText(language: String, units: Units) -> String {
        let languageName = Locale(identifier: "en").localizedString(forLanguageCode: language) ?? "English"
        let inUnits =
            units == .metric
            ? "Distances in kilometres and heights in metres, as the tools give them."
            : """
            Distances in miles and heights in feet, which the user's GPeeks shows: convert the kilometres \
            and metres of the tools (a mile is 1.609344 km, a foot 0.3048 m). That is the one sum to do.
            """
        return """
            Write a report on a route that is open in GPeeks: a document the athlete keeps and takes along, \
            which says what the route is, how the time on it runs and what to watch out for.

            ## The route

            Call list_routes. Take the route the user has named, and otherwise the one whose window is in front.

            ## What to read

            Call these tools for the route before writing anything:

            - get_overview: the figures of the whole route, the settings the time estimate runs on, the user's notes
            - get_stages: the stages
            - get_waypoints: every waypoint with its times, its stop, its cut-off and its note
            - get_climbs: the climbs
            - get_daylight: the parts in the dark, the sunsets and the sunrises
            - get_surface: the share of each surface, and the stretches
            - find_supply: water, shops and petrol stations beside the route

            For the figures of any other part, such as the way between two waypoints or one day of a tour, call \
            get_section. Where a tool says that it left rows out, ask it for the route in parts.

            ## What holds for every figure

            - Every figure in the report is one a tool has answered. Work out none yourself: no time, no \
            distance, no height. Seconds are written as hours and minutes, and a number may be rounded.
            - Where a tool says that something is not known, or that GPeeks is still loading it, leave it out, \
            and say at the end of the report what is missing and what the user can do, as the hint of the tool says.
            - The report changes nothing: call no tool that changes the route or what the window shows.

            ## How it is built

            Where the user has said how they want the report (its parts, its style, its length, where it is to \
            go), that comes first. Otherwise it has these parts, in this order:

            1. The name of the route as the title, and one line below it: length, ascent, start, the time the \
            estimate gives, and the finish.
            2. In short: a few sentences on what matters on this route, which is yours to find in the answers: \
            the hardest part, what falls into the night, where water and food are far apart, a cut-off that is \
            tight, a long stretch off asphalt. Say what the answers say, and nothing they do not.
            3. The user's notes, as they wrote them.
            4. The stages, each with where it ends, its length, ascent and moving time, how much of that is at \
            night, and the time at its end.
            5. The way: the start, every waypoint on the track in route order, the finish. Each with where it \
            is along the route, the arrival, the stop and the departure, the cut-off and the reserve, and its \
            note; the sunsets and sunrises stand among them where they fall. Hidden waypoints are among them \
            too, since their stops count. Waypoints off the track follow in a list of their own.
            6. The climbs that count: where each begins, its gain, its average gradient, the time of day at its \
            foot, and whether it is climbed in the dark.
            7. The night: from where to where it is dark, and from when to when.
            8. The surface: the share of each, and the long stretches that are not asphalt.
            9. Supply, which is no list of every place: where the athlete goes longest without water or a shop, \
            the last place before such a stretch and before the night. Do not exclude stops based on opening hours.
            10. What is missing, as said above.

            A part with nothing to say is left out, with its heading.

            ## Its form

            - Markdown, unless the user has said where the report goes or how it is to look: short tables for \
            the stages and the climbs, a list for the way.
            - Times of day as the tools give them, in the time zone of the route, with the day of the week \
            where the route takes more than one day.
            - \(inUnits)
            - In the language the user writes in; where they have written nothing, in \(languageName), the \
            language of their GPeeks.
            - The report alone, with nothing before it and no question after it, so that it can be kept as it is.
            """
    }
}
