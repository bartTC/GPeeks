import CoreLocation
import Foundation
import Testing

@testable import GPeeks

/// Every suite is inside this one, which runs the tests one after the other: they share what
/// is global in the app (Format.timeZone, UserDefaults).
@Suite(.serialized) enum AllTests {}

/// The settings the tests run with, whatever an earlier run has left behind: they are put in
/// the place of command line arguments, which come before stored settings and are never stored.
enum TestDefaults {
    static func pin() {
        UserDefaults.standard.setVolatileDomain(
            [
                // No file is written by itself, none is noted as opened lately.
                ViewerModel.autosaveKey: false, "skipRecents": true,
                // A file changed by another program is asked about.
                ViewerModel.autoreloadKey: false,
                // No one answers a question in a test: none is asked, so that no test waits at a dialog.
                ViewerModel.unattendedKey: true,
                // Nothing is looked for in map data.
                ViewerModel.showSurfaceKey: false, ViewerModel.surfaceOnDiskKey: false, SupplySettings.showKey: false,
                // The time zones at the start of Fixture.line and of the tracks in Fixtures, by the
                // half degree: otherwise they are asked for over the network.
                "trackTimeZones": [
                    "0.0,0.0": "UTC",
                    "53.5,13.0": "Europe/Berlin", "54.0,13.0": "Europe/Berlin", "54.5,13.0": "Europe/Berlin",
                    "52.5,13.0": "Europe/Berlin", "49.0,13.0": "Europe/Berlin", "53.5,11.5": "Europe/Berlin",
                    "-17.0,180.0": "Pacific/Fiji", "-43.5,171.0": "Pacific/Auckland",
                ],
                ClimbSettings.minGainKey: 100, ClimbSettings.minGradeKey: 3,
                // On foot a climb needs 6 %: the 8 % of the line are one, its 5 % down are not.
                ClimbSettings.footMinGainKey: 100, ClimbSettings.footMinGradeKey: 6,
                GPXLoader.offTrackKey: 250.0,
                // A file without settings is a route for a bike, whatever a test set last.
                Sport.key: Sport.cycling.rawValue,
                // A file without a device profile is written for the Karoo, hidden waypoints left out.
                DeviceProfile.key: DeviceProfile.hammerheadKaroo.id, WaypointExport.key: WaypointExport.shown.rawValue,
                // Kilometres and metres, whatever the region of the Mac uses.
                Units.key: Units.metric.rawValue,
            ], forName: UserDefaults.argumentDomain)
    }
}

/// GPX files made up for the tests, so that every number a test expects can be worked out
/// from what is written here.
enum Fixture {
    static var compatibility: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
        return
            #"<gpeeks:compatibility xmlns:gpeeks="urn:gpeeks:compatibility:1" createdWith="\#(version)" minReader="1" minWriter="1"/>"#
    }

    static func titleElement(_ title: String) -> String {
        #"<gpeeks:title xmlns:gpeeks="urn:gpeeks:gpx:1">\#(title)</gpeeks:title>"#
    }

    /// The rest of a saved document must still match byte for byte. title is what the file calls
    /// its route, which a save keeps in GPeeks' own element too; nil for a file that says nothing.
    static func withRequirements(_ document: String, title: String? = nil) -> String {
        let own = title.map { "\(titleElement($0))\n      " } ?? ""
        let metadata = """
              <metadata>
                <extensions>
                  \(own)\(compatibility)
                </extensions>
              </metadata>
            """
        return document.replacingOccurrences(of: "GPX/1/1\">\n", with: "GPX/1/1\">\n" + metadata + "\n")
    }

    /// Two waypoints as another program would write them: the first with all that GPeeks does
    /// not read (a time, a link, an extension of the other program), 2 km along the line; the
    /// second 7 km along it.
    static let waypoints = """
          <wpt lat="53.618" lon="13.2">
            <ele>100</ele>
            <time>2026-05-01T10:00:00Z</time>
            <name>Well</name>
            <desc>Behind the church</desc>
            <link href="https://example.org/well"><text>Photo</text></link>
            <sym>Water</sym>
            <extensions>
              <other:tag xmlns:other="urn:other">kept</other:tag>
            </extensions>
          </wpt>
          <wpt lat="53.663" lon="13.2">
            <name>CP1 Mountain Pass</name>
            <sym>Checkpoint</sym>
          </wpt>

        """

    /// A track of 10 km due north from 53.6° N 13.2° E with a point every 100 m: 2 km flat at
    /// 100 m, then 5 km up at 8 % to 500 m, then 3 km down at 5 % to 350 m.
    static func line(
        declaration: String = #"<?xml version="1.0" encoding="UTF-8"?>"#, waypoints: String = Fixture.waypoints
    ) -> String {
        let points = (0...100).map { index -> String in
            let height = index <= 20 ? 100 : index <= 70 ? 100 + (index - 20) * 8 : 500 - (index - 70) * 5
            return String(
                format: "      <trkpt lat=\"%.4f\" lon=\"13.2\"><ele>%d</ele></trkpt>\n", 53.6 + Double(index) * 0.0009,
                height)
        }.joined()
        return """
            \(declaration)
            <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
              <metadata><name>Line</name></metadata>
            \(waypoints)  <trk>
                <name>Line</name>
                <trkseg>
            \(points)    </trkseg>
              </trk>
            </gpx>

            """
    }

    /// A new, empty folder for one test's files.
    static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "GPeeksTests-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Writes a text as a file of its own and says where it is.
    static func file(_ text: String, encoding: String.Encoding = .utf8, name: String = "in.gpx") throws -> URL {
        let url = try folder().appendingPathComponent(name)
        try #require(text.data(using: encoding)).write(to: url)
        return url
    }

    /// Writes the waypoints into a copy of the file, as saving does, and gives the copy.
    static func saved(_ waypoints: [Waypoint], settings: FileSettings? = nil, from source: URL) throws -> URL {
        let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
        try GPXWriter.write(waypoints, settings: settings, source: source, to: target)
        return target
    }

    /// All that GPeeks keeps of each waypoint, as text: two lists are the same when these are.
    static func told(_ list: [Waypoint]) -> [String] {
        list.map {
            [
                $0.name, $0.kind.rawValue, String($0.hidden), $0.note ?? "-",
                String($0.cutoff?.timeIntervalSince1970 ?? 0), String($0.stop ?? 0),
                String(format: "%.6f %.6f %.1f", $0.coordinate.latitude, $0.coordinate.longitude, $0.elevation ?? -1),
                String(describing: $0.stageEnd),
            ].joined(separator: "|")
        }.sorted()
    }
}
