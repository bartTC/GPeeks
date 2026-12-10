import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// Saving preserves names, encodings and unknown waypoint fields.
    @Suite struct FilePreservationTests {
        @Test func aFileThatIsNotUTF8() throws {
            let line = Fixture.line(declaration: #"<?xml version="1.0" encoding="ISO-8859-1"?>"#)
            let source = try Fixture.file(line, encoding: .isoLatin1)
            let waypoints = try GPXLoader.load(url: source).waypoints
            #expect(waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            let back = try GPXLoader.load(url: Fixture.saved(waypoints, from: source)).waypoints
            #expect(back.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
        }

        @Test func utf16WithoutABOMIsSavedWithAMatchingDeclaration() throws {
            for encoding: String.Encoding in [.utf16LittleEndian, .utf16BigEndian] {
                let text = Fixture.line(declaration: #"<?xml version="1.0" encoding="UTF-16"?>"#)
                let file = try Fixture.file(text, encoding: encoding)
                let waypoints = try GPXLoader.load(url: file).waypoints
                let saved = try Fixture.saved(waypoints, from: file)
                #expect(try String(contentsOf: saved, encoding: .utf8).contains(#"encoding="UTF-8""#))
                #expect(try GPXLoader.load(url: saved).waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            }
        }

        @Test func otherDeclaredEncodingsRemainReadableAndSaveAsUTF8() throws {
            let text = Fixture.line(declaration: #"<?xml version="1.0" encoding="windows-1252"?>"#)
            let file = try Fixture.file(text, encoding: .windowsCP1252)
            let waypoints = try GPXLoader.load(url: file).waypoints
            let saved = try Fixture.saved(waypoints, from: file)
            #expect(try GPXLoader.load(url: saved).waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
        }

        @Test func aFileWithoutADeclarationIsUTF8WhateverItsCommentsSay() throws {
            let text = Fixture.line(declaration: #"<!-- converted, was encoding="ISO-8859-1" -->"#)
                .replacingOccurrences(of: "<name>Line</name>", with: "<name>Grünten</name>")
            let file = try Fixture.file(text)
            let waypoints = try GPXLoader.load(url: file).waypoints
            #expect(waypoints.map(\.name) == ["Brunnen", "CP1 Passhöhe"])
            let saved = try String(contentsOf: Fixture.saved(waypoints, from: file), encoding: .utf8)
            #expect(saved.contains("<name>Grünten</name>"))
        }

        @Test func aQuotedDeclarationIsNotTheFilesOwn() throws {
            let example = #"<!-- <?xml version="1.0" encoding="ISO-8859-1"?> -->"#
            let text = Fixture.line(declaration: "")
                .replacingOccurrences(of: "<metadata>", with: example + "\n  <metadata>")
            let file = try Fixture.file(text)
            let waypoints = try GPXLoader.load(url: file).waypoints
            let saved = try String(contentsOf: Fixture.saved(waypoints, from: file), encoding: .utf8)
            #expect(saved.contains(example))
        }

        @Test func aNameThatIsCDATA() throws {
            let text = Fixture.line().replacingOccurrences(
                of: "<name>Brunnen</name>", with: "<name><![CDATA[Brunnen]]></name>")
            let source = try Fixture.file(text)
            var waypoints = try GPXLoader.load(url: source).waypoints
            #expect(waypoints[0].name == "Brunnen")
            waypoints[0].name = "Quelle"
            let back = try GPXLoader.load(url: Fixture.saved(waypoints, from: source)).waypoints
            #expect(back[0].name == "Quelle")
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
            #expect(text.contains("https://example.org/brunnen"))
            #expect(text.contains("<time>2026-05-01T10:00:00Z</time>"))
        }

        @Test func transferredWaypointsKeepInheritedNamespaces() throws {
            let original = Fixture.line().replacingOccurrences(
                of: #"xmlns="http://www.topografix.com/GPX/1/1""#,
                with: #"xmlns="http://www.topografix.com/GPX/1/1" xmlns:custom="urn:custom""#
            )
            .replacingOccurrences(
                of: "<other:tag xmlns:other=\"urn:other\">kept</other:tag>",
                with: "<custom:tag>kept</custom:tag>")
            let source = try Fixture.file(original)
            var kept = try GPXLoader.load(url: source).waypoints
            for index in kept.indices { kept[index].source = nil }
            let new = try Fixture.file(Fixture.line(waypoints: ""), name: "new.gpx")
            let saved = try Fixture.saved(kept, from: new)
            let text = try String(contentsOf: saved, encoding: .utf8)
            #expect(text.contains(#"xmlns:custom="urn:custom""#))
            #expect(text.contains("<custom:tag>kept</custom:tag>"))
            #expect(try GPXLoader.load(url: saved).waypoints.count == 2)
        }

        @Test func hidingKeepsWhatOthersAdded() throws {
            let source = try Fixture.file(Fixture.line())
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].hidden = true
            let hidden = try Fixture.saved(waypoints, from: source)
            var back = try GPXLoader.load(url: hidden).waypoints
            back[0].hidden = false
            let text = try String(contentsOf: Fixture.saved(back, from: hidden), encoding: .utf8)
            #expect(text.contains("https://example.org/brunnen"))
            #expect(text.contains("<time>2026-05-01T10:00:00Z</time>"))
        }
    }
}
