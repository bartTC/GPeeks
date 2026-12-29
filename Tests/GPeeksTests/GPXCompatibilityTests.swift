import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @MainActor @Suite struct GPXCompatibilityTests {
        init() { TestDefaults.pin() }

        private func copy(_ name: String) throws -> URL {
            let url = FixtureFilesTests.url("compatibility/" + name + ".gpx")
            return try Fixture.file(String(contentsOf: url, encoding: .utf8))
        }

        @Test(arguments: ["future", "invalid"])
        func refusalKeepsOpenRoute(_ name: String) throws {
            let existing = try Fixture.file(Fixture.line())
            let model = ViewerModel()
            model.open(url: existing)
            let other = try copy(name)
            #expect(throws: GPXError.self) { try GPXLoader.load(url: other) }
            model.open(url: other)
            #expect(model.fileURL == existing)
            #expect(model.errorMessage != nil)
        }

        @Test(arguments: ["read-only", "future", "invalid"])
        func refusesEveryWrite(_ name: String) throws {
            let file = try copy(name)
            let original = try Data(contentsOf: file)
            let target = try Fixture.file(Fixture.line())
            let before = try Data(contentsOf: target)
            for url in [file, target] {
                #expect(throws: GPXError.self) { try GPXWriter.write([], source: file, to: url) }
                #expect(try Data(contentsOf: file) == original)
                #expect(try Data(contentsOf: target) == before)
            }
        }

        @Test func readOnlyCannotAutosaveOrShare() throws {
            let file = try copy("read-only")
            let original = try Data(contentsOf: file)
            let model = ViewerModel()
            model.open(url: file)
            #expect(model.track != nil)
            #expect(model.shared == nil)
            model.setNotes("New notes")
            model.saveInBackground()
            model.saveNow()
            #expect(model.notes.isEmpty)
            #expect(!model.hasUnsavedChanges)
            #expect(try Data(contentsOf: file) == original)
        }

        @Test func cancelAndReadOnlyLeaveThePlanAlone() async throws {
            let model = ViewerModel()
            let old = try Fixture.file(Fixture.line())
            let file = try copy("read-only")
            model.open(url: old)
            model.askReadOnly = { _ in false }
            await model.openInBackground(url: file)?.value
            #expect(model.fileURL == old)
            model.askReadOnly = { _ in true }
            await model.openInBackground(url: file)?.value
            #expect(model.readOnly)
            #expect(model.fileURL == file)
            let settings = model.fileSettings
            model.fileSettings.cutoff = Date()
            model.addWaypoint(at: try #require(model.track?.points.first?.coordinate), kind: .food)
            model.rename(to: "Edit")
            #expect(model.trackName == "Read only")
            #expect(model.waypoints.isEmpty)
            #expect(model.fileSettings == settings)
            #expect(!model.hasUnsavedChanges)
            #expect(throws: Error.self) {
                try MCPTools.call("set_notes", arguments: ["notes": "Edit"], models: [model])
            }
            let route = try #require(MCPTools.routeID(of: model))
            let edits: [(String, [String: Any])] = [
                ("set_name", ["name": "Edit"]), ("reverse_track", [:]),
                ("set_surface", ["parts": [["from_km": 0, "to_km": 1, "kind": "gravel"]]]),
            ]
            for (tool, more) in edits {
                var arguments = more
                arguments["route"] = route
                #expect(throws: MCPTools.Problem(text: "This route is read-only. Update GPeeks to edit it.")) {
                    try MCPTools.call(tool, arguments: arguments, models: [model])
                }
            }
            #expect(model.surfaceSpans.isEmpty)
            model.open(url: old)
            #expect(!model.readOnly)
            model.setNotes("Writable")
            #expect(model.hasUnsavedChanges)
        }

        @Test func recheckWhenAnotherProgramReplacesTheFile() throws {
            let url = try Fixture.file(Fixture.line())
            let model = ViewerModel()
            model.open(url: url)
            model.setNotes("Edit")
            let replacement = try Data(contentsOf: copy("read-only"))
            try replacement.write(to: url)
            model.saveNow()
            #expect(model.hasUnsavedChanges)
            #expect(model.errorMessage != nil)
            #expect(model.updateRequirements == GPXRequirements(reader: 1, writer: 3))
            #expect(try Data(contentsOf: url) == replacement)
        }

        @Test(arguments: ["future", "invalid"])
        func incompatibleExternalReloadWarnsOnce(_ name: String) throws {
            let url = try Fixture.file(Fixture.line())
            let model = ViewerModel()
            model.open(url: url)
            let previous = model.trackName
            let replacement = try Data(contentsOf: copy(name))
            try replacement.write(to: url)
            try FileManager.default.setAttributes(
                [.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: url.path)
            model.checkFile()
            model.checkFile()
            let issue: GPXError = name == "future" ? .newerReader(.init(reader: 3, writer: 3)) : .invalidCompatibility
            #expect(model.errorMessage == issue.localizedDescription)
            #expect(model.updateRequirements == issue.updateRequirements)
            #expect(model.trackName == previous)
            model.errorMessage = nil
            model.checkFile()
            model.checkFile()
            #expect(model.errorMessage == nil)
            #expect(try Data(contentsOf: url) == replacement)
        }

        @Test func saveAsCannotOverwriteAProtectedFile() throws {
            let source = try Fixture.file(Fixture.line())
            let target = try copy("future")
            let before = try Data(contentsOf: target)
            #expect(throws: GPXError.newerReader(.init(reader: 3, writer: 3))) {
                try GPXWriter.write([], source: source, to: target)
            }
            #expect(try Data(contentsOf: target) == before)
        }

        @Test(arguments: ["compatible", "foreign"])
        func savesOneDeclaration(_ name: String) throws {
            let file = try copy(name)
            for _ in 1...2 {
                try GPXWriter.write([], source: file, to: file)
                let xml = try String(contentsOf: file, encoding: .utf8)
                #expect(xml.components(separatedBy: "urn:gpeeks:compatibility:1").count == 2)
                #expect(xml.contains(#"minReader="1" minWriter="1""#))
                #expect(xml.contains(#"creator="GPeeks fixtures""#))
                if name == "foreign" {
                    #expect(xml.contains("urn:other"))
                } else {
                    #expect(!xml.contains(#"createdWith="9.0""#))
                }
            }
        }
    }
}
