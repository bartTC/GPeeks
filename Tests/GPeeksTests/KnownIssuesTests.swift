import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// What Documentation/known-issues.md lists about the file, each as a test of how it should be. A test
    /// here is expected to fail: when the issue is fixed it says so, and then the test moves to
    /// the suite it belongs to and the issue leaves the list.
    @Suite struct KnownIssuesTests {
        @Test func aFileThatIsNotUTF8() throws {
            let line = Fixture.line(declaration: #"<?xml version="1.0" encoding="ISO-8859-1"?>"#)
            let source = try Fixture.file(line, encoding: .isoLatin1)
            let waypoints = try GPXLoader.load(url: source).waypoints
            #expect(waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            withKnownIssue("A file that is not UTF-8 is spoilt by saving") {
                let back = try GPXLoader.load(url: Fixture.saved(waypoints, from: source)).waypoints
                #expect(back.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            }
        }

        @Test func aNameThatIsCDATA() throws {
            let text = Fixture.line().replacingOccurrences(
                of: "<name>Brunnen</name>", with: "<name><![CDATA[Brunnen]]></name>")
            let source = try Fixture.file(text)
            var waypoints = try GPXLoader.load(url: source).waypoints
            #expect(waypoints[0].name == "Brunnen")
            waypoints[0].name = "Quelle"
            let back = try GPXLoader.load(url: Fixture.saved(waypoints, from: source)).waypoints
            withKnownIssue("A waypoint whose name is CDATA cannot be renamed") {
                #expect(back[0].name == "Quelle")
            }
        }

        @MainActor @Test func replacingTheTrackKeepsWhatOthersAdded() throws {
            TestDefaults.pin()
            _ = NSApplication.shared
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            // The same route in another file, without waypoints.
            let new = try Fixture.file(Fixture.line(waypoints: ""), name: "new.gpx")
            model.replaceTrack(with: new)
            model.saveNow()
            let text = try String(contentsOf: new, encoding: .utf8)
            #expect(text.contains("<name>Brunnen</name>"))
            withKnownIssue("Replace Track writes the waypoints anew") {
                #expect(text.contains("https://example.org/brunnen"))
                #expect(text.contains("<time>2026-05-01T10:00:00Z</time>"))
            }
        }

        @Test func hidingKeepsWhatOthersAdded() throws {
            let source = try Fixture.file(Fixture.line())
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].hidden = true
            let hidden = try Fixture.saved(waypoints, from: source)
            var back = try GPXLoader.load(url: hidden).waypoints
            back[0].hidden = false
            let text = try String(contentsOf: Fixture.saved(back, from: hidden), encoding: .utf8)
            withKnownIssue("Hiding a waypoint drops what other programs added to it") {
                #expect(text.contains("https://example.org/brunnen"))
                #expect(text.contains("<time>2026-05-01T10:00:00Z</time>"))
            }
        }
    }
}
