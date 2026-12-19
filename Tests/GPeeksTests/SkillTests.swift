import Foundation
import Testing

extension AllTests {
    /// The skill for an assistant in Contrib/Skills/gpeeks, and the zip of it that is uploaded
    /// to Claude: Claude takes it only as it requires, and the zip is to be the skill as it is.
    @Suite struct SkillTests {
        static let skills = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Contrib/Skills")
        static let folder = skills.appendingPathComponent("gpeeks")
        static let zip = skills.appendingPathComponent("gpeeks.zip")

        /// The value of a key in the front matter of SKILL.md.
        private func field(_ key: String) throws -> String {
            let text = try String(contentsOf: Self.folder.appendingPathComponent("SKILL.md"), encoding: .utf8)
            let head = try #require(text.components(separatedBy: "\n---").first)
            let line = try #require(head.split(separator: "\n").first { $0.hasPrefix(key + ": ") })
            return String(line.dropFirst(key.count + 2))
        }

        /// Claude refused the zip with a description of 1,366 characters: it takes 1,024 at most.
        @Test func theDescriptionFitsWhatClaudeTakes() throws {
            let description = try field("description")
            #expect(!description.isEmpty)
            #expect(description.count <= 1024)
        }

        /// The skill goes out to everybody who uses GPeeks: the description named its author
        /// ("Martin's macOS viewer"), and Claude shows it to every user in the list of skills.
        @Test func theSkillNamesNoPerson() throws {
            for file in ["SKILL.md", "add_waypoints.py", "set_settings.py"] {
                let text = try String(contentsOf: Self.folder.appendingPathComponent(file), encoding: .utf8)
                #expect(!text.contains("Martin"), "\(file)")
            }
        }

        /// A skill's name is that of its folder: lower case, digits and hyphens, 64 at most.
        @Test func theNameIsThatOfTheFolder() throws {
            let name = try field("name")
            #expect(name == Self.folder.lastPathComponent)
            #expect(name.count <= 64)
            #expect(name.allSatisfy { $0.isLowercase || $0.isNumber || $0 == "-" })
        }

        private func unzip(_ arguments: [String]) throws -> Data {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            #expect(process.terminationStatus == 0)
            return data
        }

        /// The zip was packed by hand and stayed two days behind the skill: it is to hold every
        /// file of the folder as it is, and nothing else. `just skill-zip` packs it anew.
        @Test func theZipHoldsTheSkillAsItIs() throws {
            let files = try FileManager.default.contentsOfDirectory(atPath: Self.folder.path)
                .filter { !$0.hasPrefix(".") && $0 != "__pycache__" }.sorted()
            let listed = String(decoding: try unzip(["-Z1", Self.zip.path]), as: UTF8.self)
                .split(separator: "\n").map(String.init).filter { !$0.hasSuffix("/") }.sorted()
            let name = Self.folder.lastPathComponent
            #expect(listed == files.map { name + "/" + $0 })
            for file in files {
                let packed = try unzip(["-p", Self.zip.path, name + "/" + file])
                let onDisk = try Data(contentsOf: Self.folder.appendingPathComponent(file))
                #expect(packed == onDisk, "\(file) differs in the zip: just skill-zip")
            }
        }

        @Test func onlyChangedSkillFilesAdvanceTheVersion() throws {
            let manager = FileManager.default
            let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let folder = root.appendingPathComponent("gpeeks")
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? manager.removeItem(at: root) }
            let script = Self.skills.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Tools/skill-zip.py")
            let archive = root.appendingPathComponent("gpeeks.zip")
            let manifest = folder.appendingPathComponent("manifest.json")
            let skill = folder.appendingPathComponent("SKILL.md")
            let text = "---\nname: gpeeks\ndescription: A test skill\n---\n"
            try Data(text.utf8).write(to: skill)

            struct Release: Decodable {
                let version: Int
                let updated: String
            }
            func pack() throws -> Release {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                process.arguments = ["python3", "-I", script.path, root.path]
                try process.run()
                process.waitUntilExit()
                try #require(process.terminationStatus == 0)
                let metadata = try Data(contentsOf: manifest)
                let packed = try unzip(["-p", archive.path, "gpeeks/manifest.json"])
                #expect(packed == metadata)
                return try JSONDecoder().decode(Release.self, from: metadata)
            }

            let first = try pack()
            #expect(first.version == 1)
            #expect(first.updated.count == 10)
            let original = try Data(contentsOf: archive)
            let repeatBuild = try pack()
            #expect(repeatBuild.version == first.version)
            #expect(repeatBuild.updated == first.updated)
            #expect(try Data(contentsOf: archive) == original)

            try Data((text + "Updated instructions.\n").utf8).write(to: skill)
            let changed = try pack()
            #expect(changed.version == 2)
            #expect(try Data(contentsOf: archive) != original)
        }
    }
}
