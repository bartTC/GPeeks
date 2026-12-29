import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The route plan of Fixture.line: 10 km with a well (water) 2 km along it, which has a
    /// note, and a checkpoint 7 km along it, where a stage ends.
    @MainActor @Suite struct RoutePlanTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        private func opened() throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            _ = try #require(model.track)
            return model
        }

        @Test func theWayFromStartToFinish() throws {
            let sheet = try #require(try opened().routePlan)
            #expect(sheet.title == "Line")
            #expect(sheet.timeline.map(\.title) == ["Start", "Well", "CP1 Mountain Pass", "Finish"])
            #expect(sheet.timeline.map(\.kind) == [.start, .waypoint, .waypoint, .finish])
            let distances = try sheet.timeline.map { try #require($0.distance) }
            for (distance, expected) in zip(distances, [0.0, 2_000, 7_000, 10_000]) {
                #expect(abs(distance - expected) < 60)
            }
            // Every waypoint is on the way: there is no second list.
            #expect(sheet.all.isEmpty)
        }

        @Test func whatAnEntrySays() throws {
            let sheet = try #require(try opened().routePlan)
            let well = sheet.timeline[1]
            let checkpoint = sheet.timeline[2]
            // How far from the entry before, then the kind, then when: without a start, the time since.
            #expect(well.facts.first == "+" + Format.km(try #require(well.distance)))
            #expect(well.facts[1] == "Water")
            #expect(well.facts[2].hasPrefix("after "))
            #expect(
                checkpoint.facts.first == "+" + Format.km(try #require(checkpoint.distance) - (well.distance ?? 0)))
            #expect(well.note == "Behind the church")
            #expect(checkpoint.note == nil)
            #expect(well.link?.absoluteString == "https://www.google.com/maps/search/?api=1&query=53.618000,13.200000")
            // A stage ends at the checkpoint and at the finish, none at the well.
            #expect(well.stage == nil)
            #expect(checkpoint.stage?.hasPrefix("Stage: " + Format.km(try #require(checkpoint.distance))) == true)
            #expect(sheet.timeline[3].stage?.hasPrefix("Stage: ") == true)
            #expect(sheet.timeline[0].facts.isEmpty)
        }

        @Test func aStartTimeGivesTimesOfDay() throws {
            let model = try opened()
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            model.fileSettings.start = start
            let sheet = try #require(model.routePlan)
            #expect(sheet.timeline.first?.facts == [model.clock(start)])
            // The finish is reached later the same day, in the time zone of the track.
            let arrival = try #require(model.clockTime(at: 10_000))
            #expect(arrival > start)
            #expect(sheet.timeline.last?.facts.last == "Arrival " + model.clock(arrival))
        }

        /// A cut-off is said as it is, a stop with the time the athlete moves on: half an hour
        /// after the arrival.
        @Test func cutOffAndStop() throws {
            let model = try opened()
            model.fileSettings.start = Date(timeIntervalSince1970: 1_800_000_000)
            let cutoff = Date(timeIntervalSince1970: 1_800_010_000)
            model.binding(2, \.cutoff, default: nil).wrappedValue = cutoff
            model.binding(2, \.stop, default: nil).wrappedValue = 1_800
            let checkpoint = try #require(model.routePlan).timeline[2]
            let distance = try #require(checkpoint.distance)
            let arrival = try #require(model.clockTime(at: distance))
            let expected: [String] = [
                "Arrival " + model.clock(arrival), "Cut-off " + model.clock(cutoff), "Stop 30 min",
                "Departure " + model.clock(arrival.addingTimeInterval(1_800)),
            ]
            #expect(Array(checkpoint.facts.suffix(4)) == expected)
        }

        /// The finish's cut-off is the last fact of the finish, under the name it has in the
        /// window: the finish time. A waypoint's is its cut-off.
        @Test func theFinishCutOff() throws {
            let model = try opened()
            let cutoff = Date(timeIntervalSince1970: 1_800_050_000)
            model.fileSettings.cutoff = cutoff
            #expect(try #require(model.routePlan).timeline.last?.facts.last == "Finish time " + model.clock(cutoff))
        }

        /// A hidden waypoint is not on the way, and ends no stage; the list of all waypoints
        /// below has it, with the ones that are shown.
        @Test func aHiddenWaypointIsOnlyInTheListOfAll() throws {
            let model = try opened()
            model.setHidden(true) { $0.name == "CP1 Mountain Pass" }
            let sheet = try #require(model.routePlan)
            #expect(sheet.timeline.map(\.title) == ["Start", "Well", "Finish"])
            #expect(sheet.timeline.allSatisfy { $0.stage == nil })
            #expect(sheet.all.map(\.title) == ["Well", "CP1 Mountain Pass"])
            // The finish is as far from the well as the route is long after it.
            let well = try #require(sheet.timeline[1].distance)
            #expect(sheet.timeline[2].facts.first == "+" + Format.km(try #require(model.track).totalDistance - well))
        }

        @Test func asMarkdown() throws {
            let model = try opened()
            var text = try #require(model.routePlan).markdown
            #expect(text.hasPrefix("# Line\n\n"))
            #expect(
                text.contains(
                    "· [Well](https://www.google.com/maps/search/?api=1&query=53.618000,13.200000)** · +"))
            // What belongs to an entry is a list below it.
            #expect(text.contains(" h\n  - Behind the church\n- **"))
            #expect(text.contains("- **" + Format.position(0) + " · Start**\n"))
            #expect(!text.contains("## All Waypoints"))
            // One item for each entry.
            #expect(text.split(separator: "\n").filter { $0.hasPrefix("- ") }.count == 4)

            model.setHidden(true) { $0.name == "Well" }
            text = try #require(model.routePlan).markdown
            #expect(text.contains("\n## All Waypoints\n\n- **"))
            #expect(text.split(separator: "\n").filter { $0.hasPrefix("- ") }.count == 3 + 2)
        }

        /// A name is the user's own text: what means something to Markdown stays what it is.
        @Test func signsOfMarkdownInANameArePlain() throws {
            let model = ViewerModel()
            let waypoints = Fixture.waypoints.replacingOccurrences(of: "Well", with: "Well [old] *cold*")
            model.open(url: try Fixture.file(Fixture.line(waypoints: waypoints)))
            let text = try #require(model.routePlan).markdown
            #expect(text.contains(#"[Well \[old\] \*cold\*](https://"#))
        }

        /// The notes on the route stand below its figures, before the way from start to finish:
        /// every line a line again, an empty one between two parts, and what would be a
        /// heading or a rule in Markdown as it was typed. A list stays a list.
        @Test func theNotesOnTheRoute() throws {
            let model = try opened()
            #expect(try #require(model.routePlan).notes == nil)
            model.setNotes("\nFerry at 14:00 *sharp*\n- lights\n\n# 1 first\n---\n")
            let sheet = try #require(model.routePlan)
            #expect(sheet.notes == "Ferry at 14:00 *sharp*\n- lights\n\n# 1 first\n---")
            let facts = sheet.facts.joined(separator: " · ")
            #expect(
                sheet.markdown.hasPrefix(
                    "# Line\n\n" + facts + "\n\n" + #"Ferry at 14:00 \*sharp\*"# + "  \n- lights\n\n"
                        + "\\# 1 first  \n\\---\n\n- **"))
            let gap = "<div><br></div>\n"
            #expect(
                sheet.html.contains(
                    "</div>\n" + gap + "<div>Ferry at 14:00 *sharp*</div>\n<div>- lights</div>\n" + gap
                        + "<div># 1 first</div>\n<div>---</div>\n" + gap + "<div><b>"))
            #expect(
                sheet.attributed.string.hasPrefix(
                    "Line\n" + facts + "\n\nFerry at 14:00 *sharp*\n- lights\n\n# 1 first\n---\n\n"))
            // Nothing but spaces is no note.
            model.setNotes("  \n")
            #expect(try #require(model.routePlan).notes == nil)
        }

        /// On the clipboard in both forms: formatted for what shows formatted text, Markdown
        /// as the plain text. A clipboard of the test's own, not the user's.
        @Test func onTheClipboard() throws {
            let sheet = try #require(try opened().routePlan)
            let pasteboard = NSPasteboard(name: NSPasteboard.Name("GPeeksTests-" + UUID().uuidString))
            defer { pasteboard.releaseGlobally() }
            pasteboard.setString("what was there before", forType: .string)
            sheet.write(to: pasteboard)
            #expect(pasteboard.string(forType: .string) == sheet.markdown)
            #expect(pasteboard.string(forType: .html) == sheet.html)
            let data = try #require(pasteboard.data(forType: .rtf))
            let formatted = try #require(NSAttributedString(rtf: data, documentAttributes: nil))
            #expect(formatted.string == sheet.attributed.string)
            let name = (formatted.string as NSString).range(of: "Well")
            let link = formatted.attribute(.link, at: name.location, effectiveRange: nil) as? URL
            #expect(link?.absoluteString == "https://www.google.com/maps/search/?api=1&query=53.618000,13.200000")
        }

        /// Whole route plans: a file of Fixtures as the Markdown that Fixtures/route-plans has for
        /// it, to the letter. Numbers and days as in Britain, the words in English. Where the
        /// two differ, the text as it is now is written beside the test's other files, to
        /// compare; the expected file is changed by hand, once the difference is what is wanted.
        @Test(arguments: ["cutoffs-and-stops", "hidden", "names", "route-notes"])
        func aWholeFile(_ name: String) throws {
            let before = Format.locale
            defer { Format.locale = before }
            Format.locale = Locale(identifier: "en_GB")
            // A copy: a file is open in one window only, and other tests open these too.
            let copy = try Fixture.folder().appendingPathComponent(name + ".gpx")
            try FileManager.default.copyItem(at: FixtureFilesTests.url("waypoints/" + name + ".gpx"), to: copy)
            let model = ViewerModel()
            model.open(url: copy)
            let text = try #require(model.routePlan).markdown
            let expected = try String(contentsOf: FixtureFilesTests.url("route-plans/" + name + ".md"), encoding: .utf8)
            if text != expected {
                let actual = try Fixture.folder().appendingPathComponent(name + ".md")
                try text.write(to: actual, atomically: true, encoding: .utf8)
                Issue.record("The route plan of \(name).gpx is not the expected one; as it is now: \(actual.path)")
            }
        }

        /// As HTML, for Notes: a heading, then each entry as a few lines of its own (where
        /// and what in bold, the name as the link to its place; how far and when; its note)
        /// with an empty line before the next.
        @Test func asHTML() throws {
            let model = try opened()
            var text = try #require(model.routePlan).html
            let gap = "<div><br></div>\n"
            #expect(text.hasPrefix("<h1>Line</h1>\n<div>"))
            #expect(text.contains("</div>\n" + gap + "<div><b>" + Format.position(0) + " · Start</b></div>\n" + gap))
            // The & of the address is written as HTML wants it.
            #expect(
                text.contains(
                    #" · <a href="https://www.google.com/maps/search/?api=1&amp;query=53.618000,13.200000">Well</a></b></div>"#
                        + "\n<div>+"))
            #expect(text.contains(" h</div>\n<div>Behind the church</div>\n" + gap + "<div><b>"))
            // Start, two waypoints and the finish, and the empty line after the heading.
            #expect(text.components(separatedBy: gap).count - 1 == 4 + 1)
            #expect(!text.contains("<h2>"))
            #expect(text.hasSuffix("</div>\n" + gap))

            model.setHidden(true) { $0.name == "Well" }
            text = try #require(model.routePlan).html
            #expect(text.contains(gap + "<h2>All Waypoints</h2>\n" + gap + "<div><b>"))
        }

        /// A name is the user's own text: what means something to HTML is shown as it is, and
        /// what would end the text of the script that hands the note to Notes does not end it.
        @Test func signsOfHTMLAndAppleScriptInAName() throws {
            let model = ViewerModel()
            let waypoints = Fixture.waypoints.replacingOccurrences(
                of: "Well", with: #"&lt;b&gt; &amp;amp; "Spring" \ Valley"#)
            model.open(url: try Fixture.file(Fixture.line(waypoints: waypoints)))
            #expect(model.waypoints.first?.name == #"<b> &amp; "Spring" \ Valley"#)
            let sheet = try #require(model.routePlan)
            #expect(sheet.html.contains(#">&lt;b&gt; &amp;amp; &quot;Spring&quot; \ Valley</a>"#))
            let script = sheet.notesScript
            #expect(
                script.hasPrefix(
                    "tell application \"Notes\"\n    set made to make new note with properties {body:\"<h1>"))
            #expect(script.contains(#">&lt;b&gt; &amp;amp; &quot;Spring&quot; \\ Valley</a>"#))
            // The address of the link has quotes of its own, which are within the text.
            #expect(script.contains(#"<a href=\"https://www.google.com/maps/"#))
            #expect(script.hasSuffix("<div><br></div>\n\"}\n    show made\n    activate\nend tell"))
        }

        @Test func asFormattedText() throws {
            let model = try opened()
            let text = try #require(model.routePlan).attributed
            #expect(text.string.hasPrefix("Line\n"))
            let name = (text.string as NSString).range(of: "Well")
            #expect(name.location != NSNotFound)
            let link = text.attribute(.link, at: name.location, effectiveRange: nil) as? URL
            #expect(link == model.waypoints[0].mapsURL)
            // Start and finish are no places of their own to look up.
            let start = (text.string as NSString).range(of: "Start")
            #expect(text.attribute(.link, at: start.location, effectiveRange: nil) == nil)
            #expect(text.string.contains("Behind the church"))
        }
    }
}
