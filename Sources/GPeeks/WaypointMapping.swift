import Foundation

/// How GPeeks guesses the kind of a waypoint that it has not saved itself.
///
/// GPX has no standard for this: <sym> and <type> are free text, and every program writes its own
/// words there. The nearest thing to a standard are the course point types of Garmin's FIT format
/// (generic, summit, valley, water, food, danger, first_aid), which most platforms and bike
/// computers follow. All the words GPeeks knows are in this file.
///
/// A waypoint that GPeeks has saved carries its kind in the file and is not guessed again.
enum WaypointMapping {
    /// Words looked for in <sym> and <type>, in lower case, with "_" and "-" read as spaces.
    /// A word matches anywhere in the text. The first row with a match decides, so the order matters.
    static let types: [(kind: WaypointKind, words: [String])] = [
        (.toilet, ["restroom", "toilet", "wc"]),
        (.water, ["water", "wasser", "drinking"]),
        // An aid station is a checkpoint: where an event feeds and repairs.
        (.checkpoint, ["control", "checkpoint", "kontroll", "aid station", "first aid", "assistance"]),
        (.danger, ["danger", "caution", "alert", "warning", "hazard", "gefahr"]),
        (.camping, ["camp", "zelt"]),
        (.shelter, ["shelter", "unterstand", "schutzhütte"]),
        (.turnaround, ["turnaround", "turn around", "u turn", "uturn", "wendepunkt"]),
        (.lodging, ["lodging", "hotel", "unterkunft"]),
        (.parking, ["parking", "parkplatz"]),
        (.ferry, ["ferry", "fähre"]),
        // Any other means of transport the route takes: train, bus, cable car.
        (
            .transport,
            [
                "transport", "transit", "train", "railway", "bahnhof", "bus stop", "bus station", "haltestelle",
                "tram", "cable car", "gondola", "seilbahn", "shuttle",
            ]
        ),
        (.summit, ["summit", "peak", "gipfel"]),
        (.fuel, ["gas station", "petrol", "fuel", "tankstelle"]),
        (.shop, ["store", "shop", "supermarket", "laden"]),
        (.food, ["food", "restaurant", "verpflegung", "feed", "cafe", "coffee", "bar", "pub", "winery", "rest stop"]),
    ]

    /// Words looked for in the name, only when <sym> and <type> say nothing. Kept short on
    /// purpose: a name is free text, and a word like "camp" or "hotel" in it proves little.
    /// Ride with GPS, for one, marks road crossings with the type "stop" and says what is
    /// meant only in the name ("CAUTION – ROAD CROSSING").
    static let names: [(kind: WaypointKind, words: [String])] = [
        (
            .danger,
            [
                "caution", "danger", "warning", "hazard", "crossing",
                "achtung", "vorsicht", "gefahr", "kreuzung", "bahnübergang",
            ]
        )
    ]

    static func kind(hints: [String], name: String) -> WaypointKind {
        find(in: hints.joined(separator: " "), among: types) ?? find(in: name, among: names) ?? .other
    }

    private static func find(in text: String, among rows: [(kind: WaypointKind, words: [String])]) -> WaypointKind? {
        let text = text.lowercased().replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        return rows.first { row in row.words.contains { text.contains($0) } }?.kind
    }
}
