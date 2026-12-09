import Foundation

/// Every address outside the Mac that GPeeks fetches from or links to, in one place: a server
/// that moves is changed here and nowhere else. `docs/external-services.md` says what each
/// service is and under which terms it may be used. Apple's map and geocoder have no address
/// here: the system reaches them.
enum Services {
    /// How GPeeks names itself to the servers it fetches from, as the tile usage policy of
    /// OpenStreetMap asks.
    static let userAgent = "GPeeks/0.1 (macOS GPX viewer)"

    /// The standard map tiles of OpenStreetMap. Placeholders: {z}, {x}, {y}.
    static let osmTiles = "https://tile.openstreetmap.org/{z}/{x}/{y}.png"

    /// The CyclOSM map tiles, hosted by OpenStreetMap France. Placeholders: {s} subdomain
    /// (a/b/c), {z}, {x}, {y}.
    static let cyclosmTiles = "https://{s}.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png"

    /// Geofabrik's list of OpenStreetMap extracts; the address of each extract is in the list.
    static let osmExtractIndex = "https://download.geofabrik.de/index-v1.json"

    /// The terrain tiles that Mapzen made and Amazon hosts, in Terrarium format.
    /// Placeholders: {z}, {x}, {y}.
    static let terrainTiles = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"

    /// Google Maps' search, opened in the browser; what is searched for follows.
    static let googleMapsSearch = "https://www.google.com/maps/search/"

    /// The address of one tile: a template with its placeholders filled in.
    static func tile(_ template: String, z: Int, x: Int, y: Int) -> URL? {
        URL(
            string:
                template
                .replacingOccurrences(of: "{s}", with: ["a", "b", "c"][abs(x + y) % 3])
                .replacingOccurrences(of: "{z}", with: String(z))
                .replacingOccurrences(of: "{x}", with: String(x))
                .replacingOccurrences(of: "{y}", with: String(y)))
    }
}
