import AppKit

/// How an assistant is told to start GPeeks as its MCP server: the extension that Claude Desktop
/// installs from a file, and the entry for a configuration written by hand. Both name the app
/// where it lies on this Mac, so after GPeeks is moved they are made anew.
enum AgentSetup {
    /// The name GPeeks has among the servers of an assistant.
    static let name = "gpeeks"

    /// The program of the running app.
    static var executable: String { Bundle.main.executablePath ?? CommandLine.arguments[0] }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    // MARK: By hand

    /// The entry for the `mcpServers` of a configuration such as Claude Desktop's.
    static func configuration(executable: String) -> String {
        """
        "\(name)": {
          "command": \(RouteInfo.quoted(executable)),
          "args": ["--mcp"]
        }
        """
    }

    @MainActor static func copyConfiguration() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(configuration(executable: executable), forType: .string)
    }

    // MARK: The extension

    /// The extension's manifest.json. Its version has three numbers, as the format asks: 0.1 is 0.1.0.
    /// It lists neither tools nor prompts: both are what the server names when it is asked.
    static func manifest(version: String) -> String {
        let numbers = version.split(separator: ".").map(String.init)
        let manifest: [String: Any] = [
            "manifest_version": "0.3",
            "name": name,
            "display_name": "GPeeks",
            "version": (numbers + ["0", "0", "0"]).prefix(max(3, numbers.count)).joined(separator: "."),
            "description":
                "Reads and changes the GPX routes that are open in GPeeks, with what GPeeks works out for them: "
                + "times, stages, climbs, night, surface and places of supply.",
            "author": ["name": "GPeeks"],
            "server": [
                "type": "binary",
                "entry_point": "server/gpeeks-mcp",
                "mcp_config": [
                    "command": "${__dirname}/server/gpeeks-mcp", "args": [String](), "env": [String: String](),
                ],
            ],
            "tools_generated": true,
            "prompts_generated": true,
            "compatibility": ["platforms": ["darwin"]],
        ]
        let data = try? JSONSerialization.data(
            withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return data.map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    /// The extension's program: a script that becomes GPeeks in the mode that speaks the
    /// protocol. The extension holds no copy of the app, so it is always the app as it is.
    static func launcher(executable: String) -> String {
        let quoted = "'" + executable.replacingOccurrences(of: "'", with: "'\\''") + "'"
        return "#!/bin/sh\n# Starts GPeeks as an MCP server: the app itself, in the mode that speaks the protocol.\n"
            + "exec \(quoted) --mcp\n"
    }

    /// Writes the extension, a zip archive with the manifest and the program (.mcpb).
    static func writeExtension(to url: URL, executable: String, version: String) throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(
            "GPeeks-mcpb-" + UUID().uuidString, isDirectory: true)
        let server = folder.appendingPathComponent("server", isDirectory: true)
        try files.createDirectory(at: server, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        try Data(manifest(version: version).utf8).write(to: folder.appendingPathComponent("manifest.json"))
        let program = server.appendingPathComponent("gpeeks-mcp")
        try Data(launcher(executable: executable).utf8).write(to: program)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)

        // zip would add to an archive that is there.
        try? files.removeItem(at: url)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.arguments = ["-qrX", url.path, "manifest.json", "server"]
        zip.currentDirectoryURL = folder
        zip.standardOutput = FileHandle.nullDevice
        zip.standardError = FileHandle.nullDevice
        try zip.run()
        zip.waitUntilExit()
        guard zip.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    /// Makes the extension for this app and opens it: Claude Desktop then asks whether to
    /// install it. Where no program takes such a file, the Finder shows it.
    @MainActor static func addToClaudeDesktop() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("GPeeks.mcpb")
        do {
            try writeExtension(to: url, executable: executable, version: appVersion)
        } catch {
            NSApp.presentError(error)
            return
        }
        if NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }
}
