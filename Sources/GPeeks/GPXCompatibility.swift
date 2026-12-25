import Foundation

/// A fixed namespace independent of both GPX 1.1 and the version of GPeeks' plan elements.
/// Levels describe features in this particular file. Release numbers are informational only.
enum GPXCompatibility {
    static let namespace = "urn:gpeeks:compatibility:1"
    static let reader = 1
    static let writer = 1

    static var element: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
        return
            #"<gpeeks:compatibility xmlns:gpeeks="\#(namespace)" createdWith="\#(version)" minReader="1" minWriter="1"/>"#
    }

    /// Check the exact source text on both open and save. Another editor can change a file
    /// after it was opened. Foreign extensions and commented examples never impose a limit.
    static func isReadOnly(_ text: String) throws -> Bool {
        guard text.contains("compatibility") else { return false }
        let entries = XMLText.elements(in: text, path: ["gpx", "metadata", "extensions", "*"])
            .filter { GPXWriter.isOwn($0, named: "compatibility", in: text) }
        guard let entry = entries.first else { return false }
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
        let read = try level("minReader")
        let write = try level("minWriter")
        guard read <= reader else { throw GPXError.newerReader }
        return write > writer
    }
}
