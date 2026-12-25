import AppKit

/// Every address outside the Mac that GPeeks fetches from or links to, in one place: a server
/// that moves is changed here and nowhere else. `Documentation/external-services.md` says what each
/// service is and under which terms it may be used. Apple's map and geocoder have no address
/// here: the system reaches them.
enum Services {
    /// How GPeeks names itself to the servers it fetches from, as the tile usage policy of
    /// OpenStreetMap asks: with the version of the app and its website as the contact.
    static var userAgent: String {
        userAgent(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0")
    }

    static func userAgent(version: String) -> String {
        "GPeeks/\(version) (+https://gpeeks.app)"
    }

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

    static let website = URL(string: "https://gpeeks.app/")!

    /// Website/public/_redirects keeps these links usable when the pages move.
    static let documentation = URL(string: "https://gpeeks.app/go/docs")!
    static let skillPage = "https://gpeeks.app/go/skill"

    static let updates = URL(string: "https://gpeeks.app/go/updates")!
    static let releaseNotes = URL(string: "https://gpeeks.app/go/changelog")!

    /// The download page opens in the browser only on request.
    static let releases = URL(string: "https://gpeeks.app/go/download")!

    /// The text of the licence GPeeks is under.
    static let licenceText = "https://www.gnu.org/licenses/gpl-3.0.html"

    /// The legal notice of the project, with the person responsible.
    static let legalNotice = "https://gpeeks.app/legal-notice/"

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

/// The credit each source of data asks for, shown in About GPeeks: who uses the data and hands
/// the result on has to name where it is from. The statements are in the words the sources give.
enum Credits {
    struct Source {
        let title: String
        let lines: [String]
        /// Where the source says under which terms its data may be used.
        let link: String
    }

    static var sources: [Source] {
        [
            Source(
                title: L("Maps"),
                lines: [
                    "© OpenStreetMap contributors. The data is available under the Open Database License.",
                    "Map style CyclOSM; its tiles are hosted by OpenStreetMap France.",
                ],
                link: "https://www.openstreetmap.org/copyright"),
            Source(
                title: L("Surface and supply"),
                lines: [
                    "© OpenStreetMap contributors. The data is available under the Open Database License.",
                    "Extracts by Geofabrik GmbH.",
                ],
                link: "https://download.geofabrik.de"),
            Source(
                title: L("Elevation data"),
                lines: [
                    "Terrain Tiles by Mapzen, hosted by Amazon Web Services.",
                    "ArcticDEM terrain data DEM(s) were created from DigitalGlobe, Inc., imagery and funded under National Science Foundation awards 1043681, 1559691, and 1542736;",
                    "Australia terrain data © Commonwealth of Australia (Geoscience Australia) 2017;",
                    "Austria terrain data © offene Daten Österreichs – Digitales Geländemodell (DGM) Österreich;",
                    "Canada terrain data contains information licensed under the Open Government Licence – Canada;",
                    "Europe terrain data produced using Copernicus data and information funded by the European Union - EU-DEM layers;",
                    "Global ETOPO1 terrain data U.S. National Oceanic and Atmospheric Administration",
                    "Mexico terrain data source: INEGI, Continental relief, 2016;",
                    "New Zealand terrain data Copyright 2011 Crown copyright (c) Land Information New Zealand and the New Zealand Government (All rights reserved);",
                    "Norway terrain data © Kartverket;",
                    "United Kingdom terrain data © Environment Agency copyright and/or database right 2015. All rights reserved;",
                    "United States 3DEP (formerly NED) and global GMTED2010 and SRTM terrain data courtesy of the U.S. Geological Survey.",
                ],
                link: "https://github.com/tilezen/joerd/blob/master/docs/attribution.md"),
        ]
    }

    /// The sources as the text of the About window: a heading, the statements, the link.
    static var text: NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = 3
        let plain: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        var bold = plain
        bold[.font] = NSFont.boldSystemFont(ofSize: NSFont.smallSystemFontSize)
        func linked(to address: String) -> [NSAttributedString.Key: Any] {
            var attributes = plain
            attributes[.link] = URL(string: address)
            return attributes
        }
        let text = NSMutableAttributedString(
            string: L(
                "GPeeks is free software under the GNU General Public License, version 3 or later. It comes with no warranty."
            ) + "\n",
            attributes: plain)
        text.append(
            NSAttributedString(string: Services.licenceText + "\n\n", attributes: linked(to: Services.licenceText)))
        text.append(
            NSAttributedString(
                string: L(
                    "GPeeks is a planning aid. Times are estimates. Surface, places of supply and opening hours come from OpenStreetMap and may be wrong or out of date. You decide, and you are responsible for your route and your safety."
                ) + "\n\n",
                attributes: plain))
        text.append(NSAttributedString(string: L("Legal notice (Impressum)") + "\n", attributes: bold))
        text.append(
            NSAttributedString(string: Services.legalNotice + "\n\n", attributes: linked(to: Services.legalNotice)))
        text.append(NSAttributedString(string: L("Data Sources") + "\n", attributes: bold))
        for source in sources {
            text.append(NSAttributedString(string: "\n" + source.title + "\n", attributes: bold))
            for line in source.lines { text.append(NSAttributedString(string: line + "\n", attributes: plain)) }
            var link = plain
            link[.link] = URL(string: source.link)
            text.append(NSAttributedString(string: source.link + "\n", attributes: link))
        }
        return text
    }

    /// The system's About window, with the sources below the name and the version.
    @MainActor static func showAbout() {
        NSApp.orderFrontStandardAboutPanel(options: [.credits: text])
    }
}
