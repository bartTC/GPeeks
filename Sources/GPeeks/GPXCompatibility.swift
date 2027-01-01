import Foundation

struct GPXRequirements: Equatable, Sendable {
    let reader: Int
    let writer: Int

    var readOnly: Bool { writer > GPXCompatibility.writer }

    func requireWriter() throws {
        if readOnly { throw GPXError.newerWriter(self) }
    }
}

/// A fixed namespace independent of both GPX 1.1 and the version of GPeeks' plan elements.
/// Levels describe features in this particular file. Release numbers are informational only.
enum GPXCompatibility {
    static let namespace = "urn:gpeeks:compatibility:1"
    // The release tool publishes these same levels. SwiftPM has no app bundle.
    static let reader = Bundle.main.object(forInfoDictionaryKey: "GPeeksReaderLevel") as? Int ?? 2
    static let writer = Bundle.main.object(forInfoDictionaryKey: "GPeeksWriterLevel") as? Int ?? 3

    static func element(for waypoints: [Waypoint]) -> String {
        let minReader = waypoints.contains { $0.selectedDistance != nil } ? 2 : 1
        // Older writers replace an unknown kind with the device's symbol, or Other for a hidden point.
        let minWriter = waypoints.contains { $0.kind == .shelter || $0.kind == .turnaround } ? 3 : minReader
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
        return
            #"<gpeeks:compatibility xmlns:gpeeks="\#(namespace)" createdWith="\#(version)" minReader="\#(minReader)" minWriter="\#(minWriter)"/>"#
    }

    /// Check the exact source text on both open and save. Another editor can change a file
    /// after it was opened. Foreign extensions and commented examples never impose a limit.
    static func requirements(_ text: String) throws -> GPXRequirements {
        let legacy = GPXRequirements(reader: 1, writer: 1)
        guard text.contains("compatibility") else { return legacy }
        let entries = XMLText.elements(in: text, path: ["gpx", "metadata", "extensions", "*"])
            .filter { GPXWriter.isOwn($0, named: "compatibility", in: text) }
        guard let entry = entries.first else { return legacy }
        guard entries.count == 1 else { throw GPXError.invalidCompatibility }
        let tag = String(text[entry.opening])
        let attributes = XMLText.attributes(in: tag)
        func level(_ name: String) throws -> Int {
            guard let field = attributes.first(where: { $0.name == name }),
                let value = XMLText.decoded(String(tag[field.value])),
                (1...9).contains(value.utf8.count), value.first != "0",
                value.utf8.allSatisfy({ (48...57).contains($0) }), let number = Int(value)
            else { throw GPXError.invalidCompatibility }
            return number
        }
        let required = try GPXRequirements(reader: level("minReader"), writer: level("minWriter"))
        guard required.reader <= reader else { throw GPXError.newerReader(required) }
        return required
    }
}
