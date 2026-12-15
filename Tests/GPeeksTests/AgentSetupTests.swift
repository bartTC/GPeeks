import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// How an assistant is told to start GPeeks: the extension for Claude Desktop, and the entry
    /// for a configuration written by hand.
    @Suite struct AgentSetupTests {
        /// Runs a program and gives what it printed.
        private func run(_ program: String, _ arguments: [String] = [], in folder: URL? = nil) throws -> String {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: program)
            process.arguments = arguments
            process.currentDirectoryURL = folder
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            let printed = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            #expect(process.terminationStatus == 0)
            return String(decoding: printed, as: UTF8.self)
        }

        /// A program that prints what it was started with, at a path with a space, an apostrophe
        /// and a dollar sign in it: what a shell would read as its own.
        private func echo() throws -> String {
            let folder = try Fixture.folder().appendingPathComponent("Martin's $HOME Apps", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let program = folder.appendingPathComponent("GPeeks")
            try Data("#!/bin/sh\necho \"started with $*\"\n".utf8).write(to: program)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
            return program.path
        }

        /// The server is off until the user turns it on: nothing sets it for them.
        @Test func theServerIsOffUnlessTurnedOn() {
            let registered = UserDefaults.standard.volatileDomain(forName: UserDefaults.registrationDomain)
            #expect(registered[AgentAccess.key] == nil)
            #expect(UserDefaults(suiteName: "GPeeksTests-" + UUID().uuidString)?.bool(forKey: AgentAccess.key) == false)
        }

        /// Between the braces of `mcpServers` the entry is JSON, whatever the path has in it.
        @Test func theEntryForAConfigurationIsJSON() throws {
            let path = "/Users/a \"b\"/GPeeks.app/Contents/MacOS/GPeeks"
            let text = "{" + AgentSetup.configuration(executable: path) + "}"
            let object = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: [String: Any]]
            let entry = try #require(object?["gpeeks"])
            #expect(entry["command"] as? String == path)
            #expect(entry["args"] as? [String] == ["--mcp"])
            #expect(entry.count == 2)
        }

        /// The version of an extension has three numbers; GPeeks' own may have two.
        @Test func theManifestNamesTheProgramInTheExtension() throws {
            func read(_ version: String) throws -> [String: Any] {
                let object = try JSONSerialization.jsonObject(with: Data(AgentSetup.manifest(version: version).utf8))
                return try #require(object as? [String: Any])
            }
            let manifest = try read("0.1")
            #expect(manifest["manifest_version"] as? String == "0.3")
            #expect(manifest["name"] as? String == "gpeeks")
            #expect(manifest["display_name"] as? String == "GPeeks")
            #expect(manifest["version"] as? String == "0.1.0")
            let server = try #require(manifest["server"] as? [String: Any])
            #expect(server["type"] as? String == "binary")
            #expect(server["entry_point"] as? String == "server/gpeeks-mcp")
            let config = try #require(server["mcp_config"] as? [String: Any])
            #expect(config["command"] as? String == "$" + "{__dirname}/server/gpeeks-mcp")
            // It lists no tool and no prompt, and says that the server names both when asked.
            #expect(manifest["tools"] == nil)
            #expect(manifest["prompts"] == nil)
            #expect(manifest["tools_generated"] as? Bool == true)
            #expect(manifest["prompts_generated"] as? Bool == true)
            #expect(try read("1")["version"] as? String == "1.0.0")
            #expect(try read("1.2.3")["version"] as? String == "1.2.3")
        }

        /// The extension's program becomes the app with --mcp, wherever the app lies.
        @Test func theLauncherStartsTheAppInItsMCPMode() throws {
            let app = try echo()
            let launcher = try Fixture.folder().appendingPathComponent("gpeeks-mcp")
            try Data(AgentSetup.launcher(executable: app).utf8).write(to: launcher)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launcher.path)
            #expect(try run(launcher.path) == "started with --mcp\n")
        }

        /// The file Claude Desktop installs: a zip archive with the manifest at its top and the
        /// program beside it, which can be run as it comes out.
        @Test func theExtensionIsAnArchiveOfManifestAndProgram() throws {
            let app = try echo()
            let folder = try Fixture.folder()
            let file = folder.appendingPathComponent("GPeeks.mcpb")
            // One that is there is replaced, not added to.
            try Data("old".utf8).write(to: file)
            try AgentSetup.writeExtension(to: file, executable: app, version: "0.1")

            let listed = try run("/usr/bin/unzip", ["-Z1", file.path]).split(separator: "\n").map(String.init)
            #expect(listed.sorted() == ["manifest.json", "server/", "server/gpeeks-mcp"])

            let out = folder.appendingPathComponent("out", isDirectory: true)
            _ = try run("/usr/bin/unzip", ["-q", file.path, "-d", out.path])
            let manifest = try String(contentsOf: out.appendingPathComponent("manifest.json"), encoding: .utf8)
            #expect(manifest == AgentSetup.manifest(version: "0.1"))
            #expect(try run(out.appendingPathComponent("server/gpeeks-mcp").path) == "started with --mcp\n")
        }
    }
}
