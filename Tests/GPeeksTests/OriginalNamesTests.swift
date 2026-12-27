import AppKit
import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The names of the waypoints and the title of the route stand twice in a file: where every
    /// program reads them, and in GPeeks' own elements, from which a cut name is restored.
    @MainActor @Suite struct OriginalNamesTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        private static let own = #"xmlns:gpeeks="urn:gpeeks:gpx:1""#
        private static let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/waypoints/cut-names.gpx")

        private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

        private func opened(_ url: URL) throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: url)
            _ = try #require(model.track)
            return model
        }

        /// Fixture.line without waypoints, with that <name> in <trk> and <metadata>, or none.
        private func line(named name: String?, title: String? = nil, metadataName: String? = nil) -> String {
            func element(_ name: String?) -> String { name.map { "<name>\($0)</name>" } ?? "" }
            let own = title.map { "<extensions><gpeeks:title \(Self.own)>\($0)</gpeeks:title></extensions>" } ?? ""
            return Fixture.line(waypoints: "")
                .replacingOccurrences(
                    of: "<metadata><name>Line</name></metadata>",
                    with: "<metadata>\(element(metadataName ?? name))\(own)</metadata>"
                )
                .replacingOccurrences(of: "<name>Line</name>", with: element(name))
        }

        /// Writes the file as a save without a new title does, and gives the copy.
        private func saved(_ url: URL) throws -> URL {
            try Fixture.saved(try GPXLoader.load(url: url).waypoints, settings: .defaults, from: url)
        }

        // MARK: Reading

        @Test func cutNamesAreRestoredAndChangedOnesStay() throws {
            let track = try GPXLoader.load(url: Self.fixture)
            #expect(track.name == "Harbour & Hills · 2027 edition")
            #expect(
                track.waypoints.map(\.name) == [
                    "Harbour Market", "Old Mill", "Fish Market", "Fish Stall", "Well", "Summit", "Rest 👩‍🚒 point",
                    "Café \"Tide\" & Co",
                ])
        }

        @Test(arguments: [
            // Untouched, cut, gone, empty.
            ("Tour of the lakes", "Tour of the lakes"), ("Tour of", "Tour of the lakes"),
            (nil, "Tour of the lakes"), ("", "Tour of the lakes"),
            // Renamed, also where the new title has the old one in it.
            ("Coast tour", "Coast tour"), ("Tour of the lakes 2", "Tour of the lakes 2"),
        ])
        func theTitle(inFile: String?, expected: String) throws {
            let url = try Fixture.file(line(named: inFile, title: "Tour of the lakes"))
            #expect(try GPXLoader.load(url: url).name == expected)
        }

        /// A file that is only looked at stays as it is.
        @Test func openingACutNameIsNoChange() throws {
            let url = try Fixture.file(try text(Self.fixture))
            let model = try opened(url)
            #expect(model.trackName == "Harbour & Hills · 2027 edition")
            #expect(!model.hasUnsavedChanges)
        }

        // MARK: Writing

        @Test func everyWaypointKeepsItsNameInGPeeksOwnElement() throws {
            let source = try Fixture.file(Fixture.line())
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].name = "Tom & \"Jerry\" <1>\nWell"
            waypoints[1].stop = 600
            waypoints[1].source = nil
            waypoints[1].originalXML = nil
            let saved = try Fixture.saved(waypoints, from: source)
            let text = try text(saved)
            #expect(text.contains(#" name="Tom &amp; &quot;Jerry&quot; &lt;1&gt;&#10;Well""#))
            // Without the stop that the Karoo gets behind the name.
            #expect(text.contains(#" name="CP1 Mountain Pass""#))
            #expect(try GPXLoader.load(url: saved).waypoints.map(\.name) == waypoints.map(\.name))
        }

        /// The next save puts whole names where other programs read them.
        @Test func savingRestoresCutNamesForOtherPrograms() throws {
            let url = try saved(try Fixture.file(try text(Self.fixture)))
            let text = try text(url)
            #expect(text.contains("<name>Harbour Market</name>"))
            #expect(text.contains("<name>Fish Market</name>"))
            #expect(text.components(separatedBy: "<name>Harbour &amp; Hills · 2027 edition</name>").count == 3)
            #expect(!text.contains("<name>Harbour &amp; Hills</name>"))
            // What was changed elsewhere is the original from then on.
            #expect(text.contains(#" name="Fish Stall""#))
            let back = try GPXLoader.load(url: url)
            #expect(Fixture.told(back.waypoints) == Fixture.told(try GPXLoader.load(url: Self.fixture).waypoints))
        }

        @Test func theTitleIsKeptAcrossSaves() throws {
            let first = try saved(try Fixture.file(line(named: "Tom &amp; Jerry")))
            let element = "<gpeeks:title \(Self.own)>Tom &amp; Jerry</gpeeks:title>"
            #expect(try text(first).components(separatedBy: element).count == 2)
            let again = try saved(try Fixture.file(try text(first)))
            #expect(try text(again) == text(first))
        }

        /// Its <name> elements may differ on purpose. Only those that were cut get the title back.
        @Test func restoringTheTitleLeavesAnotherNameInMetadata() throws {
            let url = try saved(
                try Fixture.file(line(named: "Tour of", title: "Tour of the lakes", metadataName: "Summer 2027")))
            let text = try text(url)
            #expect(text.contains("<name>Summer 2027</name>"))
            #expect(text.contains("<name>Tour of the lakes</name>"))
        }

        /// It is shown under the name of the file, which can change in the Finder.
        @Test func aFileWithoutATitleGetsNone() throws {
            let url = try saved(try Fixture.file(line(named: nil)))
            #expect(!(try text(url).contains("title")))
            #expect(try GPXLoader.load(url: url).name == "out")
        }

        // MARK: In the app

        /// A name shortened here to its own beginning is a new name, not a cut one.
        @Test func shorterNamesGivenInTheAppStay() throws {
            let model = try opened(try Fixture.file(try text(Self.fixture)))
            model.rename(to: "Harbour")
            model.binding(1, \.name, default: "").wrappedValue = "Harbour"
            model.saveNow()
            let back = try GPXLoader.load(url: try #require(model.fileURL))
            #expect(back.name == "Harbour")
            #expect(back.waypoints[0].name == "Harbour")
        }

        @Test func aSharedCopyHasTheOriginalNames() throws {
            let model = try opened(try Fixture.file(try text(Self.fixture)))
            let copy = try #require(model.shared).written()
            #expect(try text(copy).contains(">Harbour &amp; Hills · 2027 edition</gpeeks:title>"))
            #expect(try GPXLoader.load(url: copy).waypoints[0].name == "Harbour Market")
        }

        @Test func aHiddenWaypointComesBackWithItsWholeName() throws {
            let model = try opened(try Fixture.file(try text(Self.fixture)))
            model.setHidden(true) { $0.id == 1 }
            model.saveNow()
            let url = try #require(model.fileURL)
            #expect(try GPXLoader.load(url: url).waypoints[0].name == "Harbour Market")
            model.setHidden(false) { $0.id == 1 }
            model.saveNow()
            let back = try GPXLoader.load(url: url).waypoints[0]
            #expect(!back.hidden)
            #expect(back.name == "Harbour Market")
        }

        /// The waypoints move to the new file with their names. The title is that of the new route.
        @Test func anotherTrackBringsItsOwnTitle() throws {
            let model = try opened(try Fixture.file(try text(Self.fixture)))
            let route = line(named: "Coast", title: "Coast to coast").replacingOccurrences(of: "13.2", with: "13.09")
            model.replaceTrack(with: try Fixture.file(route, name: "new.gpx"))
            #expect(model.trackName == "Coast to coast")
            model.saveNow()
            let back = try GPXLoader.load(url: try #require(model.fileURL))
            #expect(back.name == "Coast to coast")
            #expect(back.waypoints.map(\.name).contains("Rest 👩‍🚒 point"))
        }
    }
}
