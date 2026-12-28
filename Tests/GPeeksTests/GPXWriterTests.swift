import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct GPXWriterTests {
        @Test func commentedWaypointsStayCommentsAndDoNotShiftSources() throws {
            let comment = #"<!-- <wpt lat="1" lon="2"><name>Example only</name></wpt><trk>example</trk> -->"#
            let source = try Fixture.file(Fixture.line(waypoints: comment + "\n" + Fixture.waypoints))
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].name = "Changed"
            let saved = try Fixture.saved(waypoints, from: source)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(text.contains(comment))
            #expect(text.contains("https://example.org/well"))
            #expect(try GPXLoader.load(url: saved).waypoints.map(\.name) == ["Changed", "CP1 Mountain Pass"])
        }

        @Test func greaterThanInAttributesDoesNotEndAWaypointTag() throws {
            let original = Fixture.line().replacingOccurrences(
                of: #"<wpt lat="53.618" lon="13.2">"#,
                with: #"<wpt lat="53.618" lon="13.2" custom="a > b">"#)
            let source = try Fixture.file(original)
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].name = "Changed"
            let saved = try Fixture.saved(waypoints, from: source)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(text.contains(#"custom="a > b""#))
            #expect(try GPXLoader.load(url: saved).waypoints[0].name == "Changed")
        }

        @Test func renamingDoesNotChangeNamesInsideForeignExtensions() throws {
            let original = Fixture.line().replacingOccurrences(
                of: "<other:tag xmlns:other=\"urn:other\">kept</other:tag>",
                with: "<other:tag xmlns:other=\"urn:other\"><name>Foreign name</name></other:tag>")
            let source = try Fixture.file(original)
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].name = "Changed"
            let saved = try Fixture.saved(waypoints, from: source)
            #expect(try String(contentsOf: saved, encoding: .utf8).contains("<name>Foreign name</name>"))
        }

        @Test func cdataCanContainSomethingThatLooksLikeAClosingTag() throws {
            let original = Fixture.line().replacingOccurrences(
                of: "<name>Well</name>", with: "<name><![CDATA[Example </name> text]]></name>")
            let source = try Fixture.file(original)
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].name = "Changed"
            let saved = try Fixture.saved(waypoints, from: source)
            #expect(try GPXLoader.load(url: saved).waypoints[0].name == "Changed")
        }

        @Test func editingWaypointFieldsKeepsForeignFieldsAndCommentedExamples() throws {
            let foreign = """
                <other:data xmlns:other="urn:other"><ele>999</ele><sym>Foreign symbol</sym><type>Foreign type</type><cmt>Cut-off 2027-01-15T08:00:00Z</cmt></other:data>
                """
            let comment = "<!-- <ele>888</ele><sym>Example symbol</sym><type>Example type</type> -->"
            var original = Fixture.line().replacingOccurrences(
                of: "<other:tag xmlns:other=\"urn:other\">kept</other:tag>", with: foreign)
            if let height = original.range(of: "<ele>100</ele>") {
                original.replaceSubrange(height, with: comment + "<ele>100</ele>")
            }
            let source = try Fixture.file(original)
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].elevation = 123
            waypoints[0].stop = 600
            let saved = try Fixture.saved(waypoints, from: source)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(text.contains(foreign))
            #expect(text.contains(comment))
            #expect(try GPXLoader.load(url: saved).waypoints[0].elevation == 123)
        }

        @Test func selfClosingWaypointExtensionsAreReused() throws {
            let original = Fixture.line().replacingOccurrences(
                of: "<extensions>\n      <other:tag xmlns:other=\"urn:other\">kept</other:tag>\n    </extensions>",
                with: "<extensions custom=\"a > b\"/>")
            let source = try Fixture.file(original)
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].stop = 600
            let saved = try Fixture.saved(waypoints, from: source)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(text.contains(#"<extensions custom="a > b">"#))
            #expect(try GPXLoader.load(url: saved).waypoints[0].stop == 600)
        }

        @Test func coordinatesAreNotReadFromAnotherAttributesValue() throws {
            let original = Fixture.line().replacingOccurrences(
                of: #"<wpt lat="53.618" lon="13.2">"#,
                with: #"<wpt custom="lat='1' lon='2' > example" lat="53.618" lon="13.2">"#)
            let source = try Fixture.file(original)
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].coordinate.latitude = 53.619
            waypoints[0].coordinate.longitude = 13.201
            let saved = try Fixture.saved(waypoints, from: source)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(text.contains(#"custom="lat='1' lon='2' > example""#))
            let back = try GPXLoader.load(url: saved).waypoints[0]
            #expect(abs(back.coordinate.latitude - 53.619) < 1e-8)
            #expect(abs(back.coordinate.longitude - 13.201) < 1e-8)
        }

        @Test func editingAnExistingNoteIsSavedAndCanBeRemoved() throws {
            let source = try source()
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].note = "Revised <note> & more"
            let saved = try Fixture.saved(waypoints, from: source)
            var back = try GPXLoader.load(url: saved).waypoints
            #expect(back[0].note == "Revised <note> & more")
            back[0].note = nil
            let removed = try Fixture.saved(back, from: saved)
            #expect(try GPXLoader.load(url: removed).waypoints[0].note == nil)
        }

        @Test func metadataExamplesInCommentsAreNotEdited() throws {
            let comment =
                #"<!-- <metadata><extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" power="1"/></extensions></metadata> -->"#
            let original = Fixture.line().replacingOccurrences(of: "<metadata>", with: comment + "<metadata>")
            let source = try Fixture.file(original)
            let waypoints = try GPXLoader.load(url: source).waypoints
            var settings = FileSettings.defaults
            settings.sport = .cycling
            settings.ride.power = 222
            let saved = try Fixture.saved(waypoints, settings: settings, from: source)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(text.contains(comment))
            #expect(try GPXLoader.load(url: saved).settings?.ride.power == 222)
        }

        @Test(arguments: [
            #"<metadata custom="a > b"/>"#,
            #"<metadata custom="a > b"><name>Line</name><extensions custom="x > y"/></metadata>"#,
        ])
        func selfClosingMetadataContainersAreReused(_ metadata: String) throws {
            let source = try Fixture.file(
                Fixture.line().replacingOccurrences(
                    of: "<metadata><name>Line</name></metadata>", with: metadata))
            let waypoints = try GPXLoader.load(url: source).waypoints
            var settings = FileSettings.defaults
            settings.sport = .cycling
            settings.ride.power = 222
            let saved = try Fixture.saved(waypoints, settings: settings, from: source)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(XMLText.elements(in: text, path: ["gpx", "metadata"]).count == 1)
            #expect(XMLText.elements(in: text, path: ["gpx", "metadata", "extensions"]).count == 1)
            if metadata.contains("extensions custom") { #expect(text.contains(#"<extensions custom="x > y">"#)) }
            #expect(try GPXLoader.load(url: saved).settings?.ride.power == 222)
        }

        @Test func metadataKeepsForeignAndNestedLookalikeExtensions() throws {
            let foreign = #"<other:settings xmlns:other="urn:other" note="urn:gpeeks:gpx:1" power="111"/>"#
            let nested =
                #"<other:group xmlns:other="urn:other"><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" power="111"/></other:group>"#
            let example = #"<!-- <gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" power="1"/> -->"#
            let metadata = "<metadata><extensions>" + foreign + nested + example + "</extensions></metadata>"
            let source = try Fixture.file(
                Fixture.line().replacingOccurrences(
                    of: "<metadata><name>Line</name></metadata>", with: metadata))
            let loaded = try GPXLoader.load(url: source)
            #expect(loaded.settings == nil)
            var settings = FileSettings.defaults
            settings.sport = .cycling
            settings.ride.power = 222
            let saved = try Fixture.saved(loaded.waypoints, settings: settings, from: source)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(text.contains(foreign))
            #expect(text.contains(nested))
            #expect(text.contains(example))
            #expect(try GPXLoader.load(url: saved).settings?.ride.power == 222)
        }

        @Test func renamingTheRoutePreservesCommentedAndForeignNames() throws {
            let comment =
                "<!-- <trk><name>Example track</name></trk><metadata><name>Example metadata</name></metadata> -->"
            let foreign = "<other:data xmlns:other=\"urn:other\"><name>Foreign route name</name></other:data>"
            let original = Fixture.line().replacingOccurrences(of: "<metadata>", with: comment + "<metadata>")
                .replacingOccurrences(of: "<trkseg>", with: "<extensions>" + foreign + "</extensions><trkseg>")
            let renamed = GPXWriter.text(original, withName: "New route")
            #expect(renamed.contains(comment))
            #expect(renamed.contains(foreign))
            #expect(try GPXLoader.load(url: Fixture.file(renamed)).name == "New route")
        }

        @Test func routeNameCDATAWithAClosingTagCanBeReplaced() throws {
            let original = Fixture.line().replacingOccurrences(
                of: "<name>Line</name>", with: "<name><![CDATA[Example </name> text]]></name>")
            let renamed = GPXWriter.text(original, withName: "New & better")
            #expect(try GPXLoader.load(url: Fixture.file(renamed)).name == "New & better")
        }

        @Test func anUnnamedTrackWithQuotedAttributesGetsItsOwnName() throws {
            let original = Fixture.line().replacingOccurrences(of: "<name>Line</name>", with: "")
                .replacingOccurrences(of: "<trk>", with: #"<trk custom="https://example.org/a > b">"#)
            let renamed = GPXWriter.text(original, withName: "New route")
            #expect(renamed.contains(#"custom="https://example.org/a > b""#))
            #expect(XMLText.elements(in: renamed, path: ["gpx", "trk", "name"]).count == 1)
            #expect(XMLText.elements(in: renamed, path: ["gpx", "metadata", "name"]).isEmpty)
            #expect(try GPXLoader.load(url: Fixture.file(renamed)).name == "New route")
        }

        @Test func nestedForeignTracksDoNotRenameTheRoute() throws {
            let foreign = "<other:data xmlns:other=\"urn:other\"><trk><name>Foreign route</name></trk></other:data>"
            let original = Fixture.line().replacingOccurrences(
                of: "<trkseg>", with: "<extensions>" + foreign + "</extensions><trkseg>")
            #expect(try GPXLoader.load(url: Fixture.file(original)).name == "Line")
            let renamed = GPXWriter.text(original, withName: "New route")
            #expect(renamed.contains(foreign))
            #expect(try GPXLoader.load(url: Fixture.file(renamed)).name == "New route")
        }

        private func savedHeights(_ original: String, _ heights: [Double]) throws -> (GPXTrack, String) {
            let source = try Fixture.file(original)
            let loaded = try GPXLoader.load(url: source)
            let target = source.deletingLastPathComponent().appendingPathComponent("heights.gpx")
            try GPXWriter.write(loaded.waypoints, elevations: heights, source: source, to: target)
            return (try GPXLoader.load(url: target), try String(contentsOf: target, encoding: .utf8))
        }

        @Test func replacingHeightsDoesNotCountCommentedTrackPoints() throws {
            let comment = #"<!-- <trkpt lat="1" lon="2"><ele>999</ele></trkpt> -->"#
            let original = Fixture.line().replacingOccurrences(of: "<trkseg>", with: "<trkseg>" + comment)
            let heights = (0...100).map { 1000 + Double($0) }
            let (back, text) = try savedHeights(original, heights)
            #expect(text.contains(comment))
            #expect(back.points.map(\.elevation) == heights)
        }

        @Test func replacingHeightsAddsTheDirectFieldAndKeepsForeignHeights() throws {
            let foreign = #"<extensions><other:data xmlns:other="urn:other"><ele>777</ele></other:data></extensions>"#
            let original = Fixture.line().replacingOccurrences(
                of: #"<trkpt lat="53.6000" lon="13.2"><ele>100</ele></trkpt>"#,
                with: #"<trkpt lat="53.6000" lon="13.2">"# + foreign + "</trkpt>")
            let heights = (0...100).map { 1000 + Double($0) }
            let (back, text) = try savedHeights(original, heights)
            #expect(text.contains(foreign))
            #expect(back.points.map(\.elevation) == heights)
        }

        @Test func replacingHeightsKeepsQuotedAttributeExamplesOnEmptyPoints() throws {
            let example = #"custom="lat='1' lon='2' > example""#
            let original = Fixture.line().replacingOccurrences(
                of: #"<trkpt lat="53.6000" lon="13.2"><ele>100</ele></trkpt>"#,
                with: "<trkpt " + example + #" lat="53.6000" lon="13.2"/>"#)
            let heights = (0...100).map { 1000 + Double($0) }
            let (back, text) = try savedHeights(original, heights)
            #expect(text.contains(example))
            #expect(back.points.map(\.elevation) == heights)
        }

        @Test func nestedForeignPointsAreNotPartOfTheTrackOrHeightList() throws {
            let foreign =
                #"<extensions><other:data xmlns:other="urn:other"><trkpt lat="1" lon="2"><ele>777</ele></trkpt></other:data></extensions>"#
            let original = Fixture.line().replacingOccurrences(of: "</gpx>", with: foreign + "</gpx>")
            let source = try Fixture.file(original)
            #expect(try GPXLoader.load(url: source).points.count == 101)
            let heights = (0...100).map { 1000 + Double($0) }
            let (back, text) = try savedHeights(original, heights)
            #expect(text.contains(foreign))
            #expect(back.points.map(\.elevation) == heights)
        }

        @Test func duplicateDirectHeightsBecomeOne() throws {
            let original =
                #"<gpx version="1.1"><trk><trkseg><trkpt lat="53.6" lon="13.2"><ele>1</ele><!-- <ele>Example</ele> --><ele>2</ele></trkpt></trkseg></trk></gpx>"#
            let (back, text) = try savedHeights(original, [42])
            #expect(back.points.map(\.elevation) == [42])
            #expect(XMLText.elements(in: text, path: ["gpx", "trk", "trkseg", "trkpt", "ele"]).count == 1)
            #expect(text.contains("<!-- <ele>Example</ele> -->"))
        }

        @Test func nestedForeignWaypointsCannotOverwriteTheRealWaypoint() throws {
            let foreign =
                #"<other:data xmlns:other="urn:other"><wpt lat="1" lon="2"><ele>777</ele><name>Foreign point</name><desc>Foreign note</desc><sym>Food</sym></wpt></other:data>"#
            let original = Fixture.line().replacingOccurrences(
                of: "<other:tag xmlns:other=\"urn:other\">kept</other:tag>", with: foreign)
            let loaded = try GPXLoader.load(url: Fixture.file(original))
            #expect(loaded.waypoints.count == 2)
            #expect(loaded.waypoints[0].name == "Well")
            #expect(loaded.waypoints[0].elevation == 100)
            #expect(loaded.waypoints[0].kind == .water)
            let (back, text) = try savedHeights(original, (0...100).map { 1000 + Double($0) })
            #expect(text.contains(foreign))
            #expect(back.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
        }

        @Test(arguments: [1, 102])
        func aHeightCountMismatchLeavesSourceAndTargetUntouched(_ count: Int) throws {
            let original = Fixture.line()
            let source = try Fixture.file(original)
            let loaded = try GPXLoader.load(url: source)
            let target = try Fixture.file("Keep this file", name: "existing.gpx")
            #expect(throws: (any Error).self) {
                try GPXWriter.write(
                    loaded.waypoints, elevations: Array(repeating: 42, count: count), source: source, to: target)
            }
            #expect(try String(contentsOf: source, encoding: .utf8) == original)
            #expect(try String(contentsOf: target, encoding: .utf8) == "Keep this file")
        }

        private func source() throws -> URL { try Fixture.file(Fixture.line()) }

        /// Everything from the first <trk on: what GPeeks must never touch.
        private func trackText(_ url: URL) throws -> Substring {
            let text = try String(contentsOf: url, encoding: .utf8)
            return text[try #require(text.range(of: "<trk>")).lowerBound...]
        }

        @Test func savingWithoutAChangeKeepsTheWaypoints() throws {
            let source = try source()
            let waypoints = try GPXLoader.load(url: source).waypoints
            let target = try Fixture.saved(waypoints, from: source)
            #expect(Fixture.told(try GPXLoader.load(url: target).waypoints) == Fixture.told(waypoints))
            #expect(try trackText(target) == trackText(source))
            // And saving that again changes nothing more.
            let again = try Fixture.saved(try GPXLoader.load(url: target).waypoints, from: target)
            #expect(try String(contentsOf: again, encoding: .utf8) == String(contentsOf: target, encoding: .utf8))
        }

        @Test func anEditedWaypointKeepsWhatOthersWrote() throws {
            let source = try source()
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].name = "Market well"
            waypoints[0].kind = .food
            waypoints[0].cutoff = Date(timeIntervalSince1970: 1_800_000_000)
            waypoints[0].stop = 1800
            waypoints[0].coordinate.latitude += 0.001
            waypoints[0].elevation = 123.4
            waypoints[1].stageEnd = false
            let target = try Fixture.saved(waypoints, from: source)

            let back = try GPXLoader.load(url: target).waypoints
            #expect(Fixture.told(back) == Fixture.told(waypoints))
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(text.contains("<time>2026-05-01T10:00:00Z</time>"))
            #expect(text.contains(#"<link href="https://example.org/well"><text>Photo</text></link>"#))
            #expect(text.contains(#"<other:tag xmlns:other="urn:other">kept</other:tag>"#))
            #expect(text.contains(" · Stop 30 min\nBehind the church</desc>"))
            #expect(text.contains("creator=\"Somebody else\""))
            #expect(try trackText(target) == trackText(source))
        }

        /// A place that was not moved keeps the digits the file gave it.
        @Test func anUnmovedWaypointKeepsItsDigits() throws {
            let source = try source()
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].name = "Other"
            let text = try String(contentsOf: Fixture.saved(waypoints, from: source), encoding: .utf8)
            #expect(text.contains(#"<wpt lat="53.618" lon="13.2">"#))
            #expect(text.contains("<ele>100</ele>"))
        }

        @Test func aNewWaypointStandsBeforeTheTrack() throws {
            let source = try source()
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints.append(
                Waypoint(
                    id: 99, name: "Bakery <Müller> & Sons \"on the corner\"", kind: .shop, symbol: nil,
                    coordinate: CLLocationCoordinate2D(latitude: 53.64, longitude: 13.2), distance: 4_448, stop: 600,
                    note: "Closed on Mondays"))
            let target = try Fixture.saved(waypoints, from: source)
            let back = try GPXLoader.load(url: target).waypoints
            #expect(back.count == 3)
            #expect(Fixture.told(back) == Fixture.told(waypoints))
            #expect(back.map(\.name) == ["Well", "Bakery <Müller> & Sons \"on the corner\"", "CP1 Mountain Pass"])
            let text = try String(contentsOf: target, encoding: .utf8)
            let lastWaypoint = try #require(text.range(of: "</wpt>", options: .backwards))
            #expect(lastWaypoint.upperBound < (try #require(text.range(of: "<trk>"))).lowerBound)
        }

        /// A <wpt> without a <name> gets one when it is named.
        @Test func aWaypointWithoutANameIsNamed() throws {
            let nameless = """
                  <wpt lat="53.618" lon="13.2">
                    <ele>100</ele>
                    <time>2026-05-01T10:00:00Z</time>
                    <sym>Water</sym>
                  </wpt>
                  <wpt lat="53.663" lon="13.2"></wpt>

                """
            let source = try Fixture.file(Fixture.line(waypoints: nameless))
            var waypoints = try GPXLoader.load(url: source).waypoints
            #expect(waypoints.map(\.name) == ["Waypoint 1", "Waypoint 2"])
            waypoints[0].name = "Well"
            waypoints[1].name = "Pass"
            let target = try Fixture.saved(waypoints, from: source)
            #expect(try GPXLoader.load(url: target).waypoints.map(\.name) == ["Well", "Pass"])
            // GPX wants the name after the height and the time.
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(text.contains("<time>2026-05-01T10:00:00Z</time>\n    <name>Well</name>"))
        }

        @Test func aDeletedWaypointLeavesTheFile() throws {
            let source = try source()
            let waypoints = Array(try GPXLoader.load(url: source).waypoints.dropFirst())
            let target = try Fixture.saved(waypoints, from: source)
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(!text.contains("Well"))
            #expect(try GPXLoader.load(url: target).waypoints.map(\.name) == ["CP1 Mountain Pass"])
        }

        /// $ and \\ in a name are not references for the regular expression that writes it.
        @Test(arguments: ["Hut $1 \\0", "50 % & more", "a\\b $0", "<b>"])
        func aNameWithSigns(_ name: String) throws {
            let source = try source()
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].name = name
            let back = try GPXLoader.load(url: Fixture.saved(waypoints, from: source)).waypoints
            #expect(back[0].name == name)
        }

        @Test func aHiddenWaypointIsNoWaypointForADevice() throws {
            let source = try source()
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[1].hidden = true
            let target = try Fixture.saved(waypoints, from: source)
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(text.components(separatedBy: "<wpt ").count - 1 == 1)
            #expect(text.contains("<gpeeks:hidden "))
            let back = try GPXLoader.load(url: target).waypoints
            #expect(Fixture.told(back) == Fixture.told(waypoints))
            #expect(back.map(\.hidden) == [false, true])

            // Shown again, it is a <wpt> again and the element in <metadata> is gone.
            var shown = back
            shown[1].hidden = false
            let again = try Fixture.saved(shown, from: target)
            let textAgain = try String(contentsOf: again, encoding: .utf8)
            #expect(textAgain.components(separatedBy: "<wpt ").count - 1 == 2)
            #expect(!textAgain.contains("<gpeeks:hidden "))
            #expect(Fixture.told(try GPXLoader.load(url: again).waypoints) == Fixture.told(shown))
        }

        /// Fixture.line names its track twice, in <metadata> and in <trk>: both get the new
        /// name, and nothing else in the file changes.
        @Test func aNewNameForTheTrack() throws {
            let source = try source()
            let waypoints = try GPXLoader.load(url: source).waypoints
            let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
            try GPXWriter.write(waypoints, name: "Round the lakes", source: source, to: target)
            let back = try GPXLoader.load(url: target)
            #expect(back.name == "Round the lakes")
            #expect(Fixture.told(back.waypoints) == Fixture.told(waypoints))
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(text.components(separatedBy: "<name>Round the lakes</name>").count - 1 == 2)
            #expect(!text.contains("<name>Line</name>"))
            // Written without a name, the one in the file stays.
            let kept = try Fixture.saved(waypoints, from: target)
            #expect(try GPXLoader.load(url: kept).name == "Round the lakes")
        }

        /// What a name may be made of: the signs XML keeps for itself, and those a regular
        /// expression would take for a reference.
        @Test func aNameWithSignsOfXML() throws {
            let name = #"Tom & Jerry <fast> $1 \0 "quoted""#
            let text = GPXWriter.text(Fixture.line(), withName: name)
            #expect(text.contains(#"<name>Tom &amp; Jerry &lt;fast&gt; $1 \0 "quoted"</name>"#))
            #expect(try GPXLoader.load(url: try Fixture.file(text)).name == name)
        }

        @Test func theNameOfTheAuthorAndOfAWaypointStay() throws {
            let file = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                  <metadata>
                    <author><name>The Planner</name></author>
                  </metadata>
                  <wpt lat="53.6" lon="13.2"><name>Well</name></wpt>
                  <trk>
                    <name><![CDATA[Old & gone]]></name>
                    <trkseg>
                      <trkpt lat="53.6" lon="13.2"><name>A point</name></trkpt>
                      <trkpt lat="53.7" lon="13.2"/>
                    </trkseg>
                  </trk>
                </gpx>
                """
            let text = GPXWriter.text(file, withName: "New")
            #expect(text.contains("<author><name>The Planner</name></author>"))
            #expect(text.contains("<wpt lat=\"53.6\" lon=\"13.2\"><name>Well</name></wpt>"))
            #expect(text.contains("<trkpt lat=\"53.6\" lon=\"13.2\"><name>A point</name></trkpt>"))
            #expect(text.contains("<trk>\n    <name>New</name>\n"))
            #expect(!text.contains("Old"))
            // One name was replaced: the text is that much shorter, and no more.
            #expect(text.count == file.count - "<![CDATA[Old & gone]]>".count + "New".count)
        }

        /// A file that names its track nowhere: the loader shows the name of the file, and a
        /// name given in GPeeks goes into the track, as the first thing in it.
        @Test func aNameForATrackThatHadNone() throws {
            let file = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                  <trk>
                    <trkseg>
                      <trkpt lat="53.6" lon="13.2"/>
                      <trkpt lat="53.7" lon="13.2"/>
                    </trkseg>
                  </trk>
                </gpx>
                """
            #expect(try GPXLoader.load(url: try Fixture.file(file, name: "tour.gpx")).name == "tour")
            let text = GPXWriter.text(file, withName: "Named")
            #expect(text.contains("<trk>\n    <name>Named</name>\n    <trkseg>"))
            #expect(try GPXLoader.load(url: try Fixture.file(text, name: "tour.gpx")).name == "Named")
        }

        /// A route, two tracks, and a name written as an empty element: each name there is
        /// becomes the new one, since the loader takes the last of them.
        @Test func everyTrackAndRouteGetsTheName() throws {
            let file = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                  <rte><name>Route</name><rtept lat="53.6" lon="13.2"/><rtept lat="53.7" lon="13.2"/></rte>
                  <trk><name/><trkseg><trkpt lat="53.6" lon="13.2"/><trkpt lat="53.7" lon="13.2"/></trkseg></trk>
                  <trk><trkseg><trkpt lat="53.7" lon="13.2"/><trkpt lat="53.8" lon="13.2"/></trkseg></trk>
                </gpx>
                """
            let text = GPXWriter.text(file, withName: "All")
            #expect(text.contains("<rte><name>All</name><rtept"))
            #expect(text.contains("<trk><name>All</name><trkseg>"))
            // The track without a name stays without: the others say it.
            #expect(text.contains("<trk><trkseg><trkpt lat=\"53.7\""))
            #expect(try GPXLoader.load(url: try Fixture.file(text)).name == "All")
        }

        @Test func settingsInTheFile() throws {
            let source = try source()
            let settings = FileSettings(
                start: Date(timeIntervalSince1970: 1_800_000_000), dayNight: true,
                ride: RideSettings(
                    power: 180, mass: 82.5, bike: .road, maxSpeed: 50, pauseMinutes: 5, fatigue: 1.5, offset: -1))
            let waypoints = try GPXLoader.load(url: source).waypoints
            #expect(try GPXLoader.load(url: source).settings == nil)
            let target = try Fixture.saved(waypoints, settings: settings, from: source)
            let back = try GPXLoader.load(url: target)
            #expect(back.settings == settings)
            #expect(Fixture.told(back.waypoints) == Fixture.told(waypoints))
            #expect(try trackText(target) == trackText(source))

            // Saved without settings, those of the file stay; saved with others, there is still one element.
            let kept = try Fixture.saved(waypoints, from: target)
            #expect(try GPXLoader.load(url: kept).settings == settings)
            var other = settings
            other.ride.power = 200
            let changed = try Fixture.saved(waypoints, settings: other, from: target)
            #expect(try GPXLoader.load(url: changed).settings == other)
            let text = try String(contentsOf: changed, encoding: .utf8)
            #expect(text.components(separatedBy: "<gpeeks:settings").count - 1 == 1)
        }

        /// When the finish closes is kept as the start is, after day and night; without it there is
        /// no attribute. It is read without a start too; one that is no date is none.
        @Test func theFinishCutOffInTheFile() throws {
            let source = try source()
            let waypoints = try GPXLoader.load(url: source).waypoints
            let start = try #require(GPXWriter.date(from: "2027-07-23T06:00:00+02:00"))
            let settings = FileSettings(start: start, dayNight: true, cutoff: start.addingTimeInterval(13.5 * 3600))
            let target = try Fixture.saved(waypoints, settings: settings, from: source)
            #expect(try GPXLoader.load(url: target).settings == settings)
            let zone = try #require(TimeZone(identifier: "Europe/Berlin"))
            #expect(
                settings.element(in: zone).contains(
                    #"start="2027-07-23T06:00:00+02:00" daynight="true" cutoff="2027-07-23T19:30:00+02:00" sport="cycling""#
                ))
            var none = settings
            none.cutoff = nil
            #expect(!none.element().contains("cutoff="))
            #expect(
                FileSettings(attributes: ["cutoff": "2027-07-30T12:00:00+02:00"]).cutoff
                    == GPXWriter.date(from: "2027-07-30T12:00:00+02:00"))
            #expect(FileSettings(attributes: ["cutoff": "soon"]).cutoff == nil)
        }

        /// A route on foot keeps its sport and what that needs, and nothing of a bike.
        @Test func settingsOfARouteOnFoot() throws {
            let source = try source()
            let settings = FileSettings(
                start: Date(timeIntervalSince1970: 1_800_000_000), dayNight: true, sport: .hiking,
                hiking: FootSettings(pace: 4.2, climbRate: 350, pauseMinutes: 10, fatigue: 2, offset: -0.5))
            let waypoints = try GPXLoader.load(url: source).waypoints
            let target = try Fixture.saved(waypoints, settings: settings, from: source)
            #expect(try GPXLoader.load(url: target).settings == settings)
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(
                text.contains(
                    #"sport="hiking" flatspeed="4.2" climbrate="350" pause="10" fatigue="2" offset="-0.5" profile="hammerhead_karoo"/>"#
                ))
            #expect(!text.contains("power="))
            #expect(!text.contains("bike="))

            // The file keeps the numbers of its sport only: those for hiking are gone from it.
            let running = FileSettings(
                start: settings.start, dayNight: true, sport: .running,
                running: FootSettings(pace: 9.5, climbRate: 700, pauseMinutes: 0, fatigue: 3))
            let other = try Fixture.saved(waypoints, settings: running, from: target)
            #expect(try GPXLoader.load(url: other).settings == running)
            #expect(
                try String(contentsOf: other, encoding: .utf8).contains(
                    #"sport="running" flatspeed="9.5" climbrate="700" pause="0""#))

            // A bike says that it is one.
            var cycling = settings
            cycling.sport = .cycling
            #expect(cycling.element().contains(#"sport="cycling" power="#))
        }

        /// An element without a sport, as written by hand, is of a route for a bike; so is one
        /// with a sport GPeeks does not know. A speed that cannot be is the one last used.
        @Test func sportReadFromTheFile() {
            #expect(FileSettings(attributes: ["power": "200"]).sport == .cycling)
            #expect(FileSettings(attributes: ["sport": "kayaking", "power": "200"]).sport == .cycling)
            #expect(FileSettings(attributes: ["sport": "kayaking", "power": "200"]).ride.power == 200)
            let hiking = FileSettings(attributes: [
                "sport": "hiking", "flatspeed": "3.5", "climbrate": "250", "pause": "15", "power": "200",
            ])
            #expect(hiking.sport == .hiking)
            #expect(hiking.hiking.pace == 3.5)
            #expect(hiking.hiking.climbRate == 250)
            #expect(hiking.hiking.pauseMinutes == 15)
            // What is about a bike is not read from a route on foot.
            #expect(hiking.ride == RideSettings.lastUsed)
            #expect(
                FileSettings(attributes: ["sport": "running", "flatspeed": "0"]).running
                    == FootSettings.lastUsed(.running))
        }

        /// Heights for a file that has some take the place of those: no point has two.
        @Test func heightsReplaceThoseOfTheFile() throws {
            let source = try source()
            let track = try GPXLoader.load(url: source)
            let heights = track.points.indices.map { 1000 + Double($0) }
            let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
            try GPXWriter.write(track.waypoints, elevations: heights, source: source, to: target)
            let back = try GPXLoader.load(url: target)
            #expect(back.points.map(\.elevation) == heights)
            #expect(Fixture.told(back.waypoints) == Fixture.told(track.waypoints))
            #expect(try trackText(target).components(separatedBy: "<ele").count - 1 == 101)
        }

        /// A point over several lines keeps its lines and what else is in it; one without a
        /// height among them gets one.
        @Test func heightsReplaceWhereTheyStand() throws {
            let points = """
                <trkpt lat="53.6000" lon="13.2">
                        <ele>12.5</ele>
                        <time>2026-05-01T10:00:00Z</time>
                      </trkpt>
                      <trkpt lat="53.6009" lon="13.2"><time>2026-05-01T10:01:00Z</time></trkpt>
                      <trkpt lat="53.6018" lon="13.2"/>
                      <trkpt lat="53.6027" lon="13.2"><ele>NaN</ele></trkpt>
                """
            let text = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                  <trk>
                    <trkseg>
                      \(points)
                    </trkseg>
                  </trk>
                </gpx>

                """
            let source = try Fixture.file(text)
            let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
            try GPXWriter.write([], elevations: [1, 2, 3, 4], source: source, to: target)
            let expected = """
                <trkpt lat="53.6000" lon="13.2">
                        <ele>1.0</ele>
                        <time>2026-05-01T10:00:00Z</time>
                      </trkpt>
                      <trkpt lat="53.6009" lon="13.2"><ele>2.0</ele><time>2026-05-01T10:01:00Z</time></trkpt>
                      <trkpt lat="53.6018" lon="13.2"><ele>3.0</ele></trkpt>
                      <trkpt lat="53.6027" lon="13.2"><ele>4.0</ele></trkpt>
                """
            #expect(
                try String(contentsOf: target, encoding: .utf8)
                    == Fixture.withRequirements(text).replacingOccurrences(of: points, with: expected)
            )
        }

        /// Beside a track, a route is the plan it was made from and none of the track's points:
        /// the heights go to the track points only, and the route point keeps its own.
        @Test func heightsPassARouteBesideATrack() throws {
            let text = """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="TomTom MyDrive" xmlns="http://www.topografix.com/GPX/1/1">
                  <rte>
                    <rtept lat="53.6000" lon="13.2"><ele>5</ele></rtept>
                  </rte>
                  <trk>
                    <trkseg>
                      <trkpt lat="53.6000" lon="13.2"><ele>7</ele></trkpt>
                      <trkpt lat="53.6009" lon="13.2"><ele>8</ele></trkpt>
                    </trkseg>
                  </trk>
                </gpx>

                """
            let source = try Fixture.file(text)
            let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
            try GPXWriter.write([], elevations: [1, 2], source: source, to: target)
            #expect(
                try String(contentsOf: target, encoding: .utf8)
                    == Fixture.withRequirements(text).replacingOccurrences(of: "<ele>7</ele>", with: "<ele>1.0</ele>")
                    .replacingOccurrences(of: "<ele>8</ele>", with: "<ele>2.0</ele>"))
        }

        /// A point at no place on Earth is none of the track's: it gets no height, and the
        /// heights of the others are not counted wrong because of it.
        @Test func heightsPassAPointThatIsNone() throws {
            let text = Fixture.line().replacingOccurrences(
                of: #"<trkpt lat="53.6090" lon="13.2">"#, with: #"<trkpt lat="153.6090" lon="13.2">"#)
            let source = try Fixture.file(text)
            let track = try GPXLoader.load(url: source)
            #expect(track.points.count == 100)
            let heights = track.points.indices.map { 1000 + Double($0) }
            let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
            try GPXWriter.write(track.waypoints, elevations: heights, source: source, to: target)
            #expect(try GPXLoader.load(url: target).points.map(\.elevation) == heights)
            #expect(
                try String(contentsOf: target, encoding: .utf8).contains(
                    #"<trkpt lat="153.6090" lon="13.2"><ele>100</ele>"#))
        }

        /// The notes on the route go into <metadata> as an element of GPeeks' own, with their
        /// line breaks and with the signs of XML made plain; the track and the waypoints stay.
        @Test func notesOnTheRoute() throws {
            let source = try source()
            let waypoints = try GPXLoader.load(url: source).waypoints
            let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
            let notes = "Ferry at 14:00, book ahead\n\nTom & Jerry <fast> \"quoted\""
            try GPXWriter.write(waypoints, notes: notes, source: source, to: target)
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(
                text.contains(
                    #"<gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Ferry at 14:00, book ahead"#
                        + "\n\n" + #"Tom &amp; Jerry &lt;fast&gt; "quoted"</gpeeks:notes>"#))
            let back = try GPXLoader.load(url: target)
            #expect(back.notes == notes)
            #expect(back.name == "Line")
            #expect(Fixture.told(back.waypoints) == Fixture.told(waypoints))
            #expect(try trackText(target) == (try trackText(source)))

            // Written without notes, those of the file stay.
            try GPXWriter.write(waypoints, source: target, to: target)
            #expect(try GPXLoader.load(url: target).notes == notes)
            // Other notes take their place: there is one element, not two.
            try GPXWriter.write(waypoints, notes: "Other", source: target, to: target)
            let again = try String(contentsOf: target, encoding: .utf8)
            #expect(again.components(separatedBy: "<gpeeks:notes ").count - 1 == 1)
            #expect(try GPXLoader.load(url: target).notes == "Other")
        }

        /// Removing blank notes leaves the title, the compatibility declaration and any settings intact.
        @Test func noNotesOnTheRoute() throws {
            let source = try source()
            let waypoints = try GPXLoader.load(url: source).waypoints
            let target = source.deletingLastPathComponent().appendingPathComponent("out.gpx")
            try GPXWriter.write(waypoints, notes: "Ferry at 14:00", source: source, to: target)
            try GPXWriter.write(waypoints, notes: " \n ", source: target, to: target)
            let none = try String(contentsOf: target, encoding: .utf8)
            #expect(!none.contains("gpeeks:notes"))
            let metadata = none[
                try #require(none.range(of: "<metadata>"))
                    .upperBound..<(try #require(none.range(of: "</metadata>")))
                    .lowerBound]
            #expect(
                metadata.trimmingCharacters(in: .whitespacesAndNewlines) == """
                    <name>Line</name>
                        <extensions>
                          \(Fixture.titleElement("Line"))
                          \(Fixture.compatibility)
                        </extensions>
                    """)
            #expect(try GPXLoader.load(url: target).notes == "")
            #expect(try GPXLoader.load(url: target).name == "Line")

            let settings = FileSettings(start: Date(timeIntervalSince1970: 1_800_000_000), dayNight: true)
            try GPXWriter.write(waypoints, settings: settings, notes: "Ferry at 14:00", source: source, to: target)
            try GPXWriter.write(waypoints, notes: "", source: target, to: target)
            let back = try GPXLoader.load(url: target)
            #expect(back.notes == "")
            #expect(back.settings?.start == settings.start)
            // And the other way round: new settings leave the notes.
            try GPXWriter.write(waypoints, notes: "Ferry at 14:00", source: target, to: target)
            try GPXWriter.write(
                waypoints, settings: FileSettings(start: nil, dayNight: false), source: target, to: target)
            #expect(try GPXLoader.load(url: target).notes == "Ferry at 14:00")
            #expect(try GPXLoader.load(url: target).settings?.start == nil)
        }

        /// A carriage return in the notes, as a text pasted from Windows has it, is read back
        /// as it was: written as it is, XML would make a line feed of it.
        @Test func aCarriageReturnInTheNotes() throws {
            let text = GPXWriter.text(Fixture.line(), withNotes: "one\r\ntwo")
            #expect(text.contains(">one&#13;\ntwo</gpeeks:notes>"))
            #expect(try GPXLoader.load(url: try Fixture.file(text)).notes == "one\r\ntwo")
        }

        @Test func cutoffAndStopFromAComment() {
            #expect(
                GPXWriter.cutoff(fromComment: "Cut-off 2027-01-15T08:00:00Z")
                    == ISO8601DateFormatter().date(from: "2027-01-15T08:00:00Z"))
            #expect(GPXWriter.stop(fromComment: "Stop 240 min") == 14_400.0)
            #expect(GPXWriter.stop(fromComment: "Nice view") == nil)
            #expect(GPXWriter.cutoff(fromComment: "Nice view") == nil)
        }
    }
}
