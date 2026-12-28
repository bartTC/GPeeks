import CoreFoundation
import Foundation

/// Writes the waypoints, and the file's settings, into a GPX file. The rest of the file (track,
/// metadata, extensions) is copied from the source as it is; only its <wpt> elements and
/// GPeeks' own elements in <metadata> are replaced: the settings and the hidden waypoints.
enum GPXWriter {
    private static let cutoffPrefix = "Cut-off "

    /// Times are written with the offset of a time zone: that of the track, which whoever
    /// writes gives, or has set as Format.timeZone.
    private static func cutoffFormatter(in zone: TimeZone = Format.timeZone) -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = zone
        return f
    }

    /// The namespace of GPeeks' own element in a waypoint's <extensions>:
    /// <gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" kind="toilet" cutoff="…" stop="240" sym="…"/>.
    /// It says what the waypoint is to GPeeks, whatever <sym> and <type> had to become for a
    /// device. name is the whole name, for a <name> that was cut later; stop is in minutes;
    /// stage says whether a stage ends there, where that is not what its kind says; sym is the
    /// symbol a file from elsewhere came with.
    static let namespace = "urn:gpeeks:gpx:1"

    static func date(from text: String) -> Date? { cutoffFormatter().date(from: text) }
    static func text(for date: Date, in zone: TimeZone = Format.timeZone) -> String {
        cutoffFormatter(in: zone).string(from: date)
    }

    /// The text of a file with the settings put into its <metadata>, in place of those it had.
    static func text(_ original: String, with settings: FileSettings, in zone: TimeZone = Format.timeZone) -> String {
        text(original, own: "settings", elements: [settings.element(in: zone)])
    }

    /// The notes on the route as a whole as they stand in the file: an element of GPeeks' own in
    /// the <extensions> of <metadata>, with the text as its content, line breaks as they are:
    /// <gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Ferry at 14:00, book ahead</gpeeks:notes>.
    /// No device reads it. Nil for a text of nothing but spaces, which is no note.
    static func notesElement(for notes: String) -> String? {
        guard !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        // A carriage return written as it is would be read back as a line feed.
        let text = escape(notes).replacingOccurrences(of: "\r", with: "&#13;")
        return "<gpeeks:notes xmlns:gpeeks=\"\(namespace)\">" + text + "</gpeeks:notes>"
    }

    /// The text of a file with the notes put into its <metadata>, in place of those it had;
    /// without any, the file has none either.
    static func text(_ original: String, withNotes notes: String) -> String {
        text(original, own: "notes", elements: notesElement(for: notes).map { [$0] } ?? [])
    }

    /// The text of a file with elements of GPeeks' own put into the <extensions> of its
    /// <metadata>, in place of those of that name it had.
    private static func text(_ original: String, own name: String, elements: [String]) -> String {
        var text = original
        let own = elements.map { "      " + $0 + "\n" }.joined()
        let block = "    <extensions>\n" + own + "    </extensions>\n"
        guard let metadata = XMLText.elements(in: text, path: ["gpx", "metadata"]).first else {
            guard !elements.isEmpty, let root = XMLText.elements(in: text, path: ["gpx"]).first else { return text }
            let at = XMLText.afterOpeningLine(root.opening.upperBound, in: text)
            let newline = text[text.index(before: at)] == "\n" ? "" : "\n"
            text.insert(contentsOf: newline + "  <metadata>\n" + block + "  </metadata>\n", at: at)
            return text
        }
        // Scan only this real metadata container, not examples in comments or foreign subtrees.
        var fragment = String(text[metadata.range])
        let previous = XMLText.elements(in: fragment, path: ["metadata", "extensions", "*"])
            .filter { isOwn($0, named: name, in: fragment) }
        for element in previous.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
            fragment.removeSubrange(XMLText.withWhitespace(element.range, in: fragment))
        }
        if elements.isEmpty {
            if !previous.isEmpty {
                for container in XMLText.elements(in: fragment, path: ["metadata", "extensions"])
                    .sorted(by: { $0.range.lowerBound > $1.range.lowerBound })
                {
                    let tag = String(fragment[container.opening])
                    let inside =
                        container.closing.map { String(fragment[container.opening.upperBound..<$0.lowerBound]) } ?? ""
                    // A comment or an unknown attribute is content worth keeping, even if no
                    // recognised extension remains.
                    if XMLText.attributes(in: tag).isEmpty,
                        inside.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    {
                        fragment.removeSubrange(XMLText.withWhitespace(container.range, in: fragment))
                    }
                }
            }
        } else if let container = XMLText.elements(in: fragment, path: ["metadata", "extensions"]).first {
            append(own, to: container, closingIndent: "    ", in: &fragment)
        } else if let container = XMLText.elements(in: fragment, path: ["metadata"]).first {
            append(block, to: container, closingIndent: "  ", in: &fragment)
        }
        text.replaceSubrange(metadata.range, with: fragment)
        return text
    }

    /// Add children without losing attributes on self-closing containers or reserialising
    /// their foreign contents. Metadata extensions go last, as the GPX schema requires.
    private static func append(
        _ content: String, to element: XMLText.Element, closingIndent: String, in text: inout String
    ) {
        if let closing = element.closing {
            let at = XMLText.lineStart(before: closing.lowerBound, in: text)
            let newline = at > text.startIndex && text[text.index(before: at)] == "\n" ? "" : "\n"
            text.insert(contentsOf: newline + content, at: at)
        } else {
            var opening = String(text[element.opening])
            opening.removeLast(2)
            text.replaceSubrange(
                element.range, with: opening + ">\n" + content + closingIndent + "</" + (element.path.last ?? "") + ">")
        }
    }

    /// The Karoo shows the beginning of the description. Keep the times ahead of the rider's note.
    static func timingText(for waypoint: Waypoint, in zone: TimeZone, profile: DeviceProfile) -> String? {
        guard profile.timers == .inDescription else { return nil }
        var parts: [String] = []
        if let cutoff = waypoint.cutoff { parts.append(String(format: L("by %@"), Format.clock(cutoff, in: zone))) }
        if let stop = waypoint.stop, stop > 0 { parts.append(String(format: L("Stop %@"), Format.stop(stop))) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func description(note: String?, times: String?) -> String? {
        guard let note, !note.isEmpty else { return times }
        return times.map { $0 + "\n" + note } ?? note
    }

    private static func ownElement(for waypoint: Waypoint, in zone: TimeZone) -> String {
        var text = "<gpeeks:waypoint xmlns:gpeeks=\"\(namespace)\" kind=\"\(waypoint.kind.rawValue)\""
        if !waypoint.name.isEmpty { text += " name=\"\(attribute(waypoint.name))\"" }
        // A missing attribute imports the device description, which may contain only the Karoo times.
        text += " desc=\"\(attribute(waypoint.note ?? ""))\""
        if let cutoff = waypoint.cutoff { text += " cutoff=\"\(Self.text(for: cutoff, in: zone))\"" }
        if let stop = waypoint.stop, stop > 0 { text += " stop=\"\(Int((stop / 60).rounded()))\"" }
        // Only where hidden waypoints are written for the device too (WaypointExport.all).
        if waypoint.hidden { text += " hidden=\"true\"" }
        if let metres = waypoint.selectedDistance { text += String(format: " distance=\"%.2f\"", metres) }
        if let stage = waypoint.stageEnd { text += " stage=\"\(stage)\"" }
        if let symbol = waypoint.symbol, !symbol.isEmpty { text += " sym=\"\(attribute(symbol))\"" }
        return text + "/>"
    }

    /// A hidden waypoint as it stands in the file, unless all waypoints are written for the
    /// device (WaypointExport): not a <wpt>, which a device would show, but an
    /// element of GPeeks' own in the <extensions> of <metadata>, with all of it in attributes:
    /// <gpeeks:hidden xmlns:gpeeks="urn:gpeeks:gpx:1" lat="…" lon="…" ele="…" name="…" desc="…" kind="…" …/>.
    /// The other attributes are those of ownElement(for:).
    static func hiddenElement(for waypoint: Waypoint, in zone: TimeZone = Format.timeZone) -> String {
        var text = "<gpeeks:hidden xmlns:gpeeks=\"\(namespace)\""
        text += String(
            format: " lat=\"%.6f\" lon=\"%.6f\"", waypoint.coordinate.latitude, waypoint.coordinate.longitude)
        if let elevation = waypoint.elevation { text += String(format: " ele=\"%.1f\"", elevation) }
        text += " name=\"\(attribute(waypoint.name))\""
        if let note = waypoint.note, !note.isEmpty { text += " desc=\"\(attribute(note))\"" }
        text += " kind=\"\(waypoint.kind.rawValue)\""
        if let cutoff = waypoint.cutoff { text += " cutoff=\"\(Self.text(for: cutoff, in: zone))\"" }
        if let stop = waypoint.stop, stop > 0 { text += " stop=\"\(Int((stop / 60).rounded()))\"" }
        if let metres = waypoint.selectedDistance { text += String(format: " distance=\"%.2f\"", metres) }
        if let stage = waypoint.stageEnd { text += " stage=\"\(stage)\"" }
        if let symbol = waypoint.symbol, !symbol.isEmpty { text += " sym=\"\(attribute(symbol))\"" }
        if let original = waypoint.originalXML {
            text += " xml=\"\(Data(original.utf8).base64EncodedString())\""
        }
        return text + "/>"
    }

    /// Which of the file's <wpt> elements each waypoint is once the file is written: the
    /// ones written as <wpt> in their order; a hidden one kept in <metadata> is none of them.
    static func sources(of waypoints: [Waypoint], export: WaypointExport) -> [Int?] {
        var next = 0
        return waypoints.map { waypoint in
            if !export.includes(waypoint) { return nil }
            next += 1
            return next - 1
        }
    }

    /// A waypoint from the file keeps the text the file had for it, with everything this app
    /// does not know: links, times, other programs' extensions. Only what GPeeks itself sets
    /// is brought up to date in it: the place, the height, the name, cut-off and stop in
    /// <cmt>, and what depends on the device (<sym>, <type> and GPeeks' own element).
    static func patched(
        _ original: String, for waypoint: Waypoint, in zone: TimeZone = Format.timeZone,
        profile: DeviceProfile = .lastUsed
    ) -> String {
        guard let root = XMLText.elements(in: original, path: ["wpt"]).first else {
            return element(for: waypoint, in: zone, profile: profile)
        }
        var text = original
        if root.closing == nil {
            text.replaceSubrange(
                text.index(root.opening.upperBound, offsetBy: -2)..<root.opening.upperBound,
                with: "></wpt>")
        }
        func child(_ name: String) -> XMLText.Element? {
            XMLText.elements(in: text, path: ["wpt", name]).first
        }
        func remove(_ element: XMLText.Element) { text.removeSubrange(XMLText.withWhitespace(element.range, in: text)) }

        if let open = XMLText.elements(in: text, path: ["wpt"]).first?.opening {
            var tag = String(text[open])
            for (name, value) in [("lat", waypoint.coordinate.latitude), ("lon", waypoint.coordinate.longitude)] {
                guard let attribute = XMLText.attributes(in: tag).first(where: { $0.name == name }) else { continue }
                let old = XMLText.decoded(String(tag[attribute.value])).flatMap(Double.init)
                if let old, abs(old - value) < 5e-7 { continue }
                tag.replaceSubrange(attribute.value, with: String(format: "%.6f", value))
            }
            text.replaceSubrange(open, with: tag)
        }
        if let height = child("ele") {
            if let elevation = waypoint.elevation {
                let old = XMLText.content(of: height, in: text)?.trimmingCharacters(in: .whitespacesAndNewlines)
                if old.flatMap(Double.init).map({ abs($0 - elevation) >= 0.05 }) ?? true {
                    text.replaceSubrange(height.range, with: String(format: "<ele>%.1f</ele>", elevation))
                }
            } else {
                remove(height)
            }
        } else if let elevation = waypoint.elevation,
            let open = XMLText.elements(in: text, path: ["wpt"]).first?.opening
        {
            text.insert(contentsOf: String(format: "\n    <ele>%.1f</ele>", elevation), at: open.upperBound)
        }
        // Device fields belong to the waypoint, never to an example or a foreign extension.
        for field in XMLText.elements(in: text, paths: [["wpt", "sym"], ["wpt", "type"]])
            .sorted(by: { $0.range.lowerBound > $1.range.lowerBound })
        { remove(field) }
        for own in XMLText.elements(in: text, path: ["wpt", "extensions", "*"])
            .filter({ isOwn($0, named: "waypoint", in: text) })
            .sorted(by: { $0.range.lowerBound > $1.range.lowerBound })
        { remove(own) }

        let shown = escape(waypoint.name)
        if let name = child("name") {
            text.replaceSubrange(name.range, with: "<name>\(shown)</name>")
        } else {
            let children = XMLText.elements(
                in: text, paths: [["wpt", "ele"], ["wpt", "time"], ["wpt", "magvar"], ["wpt", "geoidheight"]])
            let before =
                children.map { $0.range.upperBound }.max()
                ?? XMLText.elements(in: text, path: ["wpt"]).first?.opening.upperBound
            if let before { text.insert(contentsOf: "\n    <name>\(shown)</name>", at: before) }
        }
        let comment = commentText(for: waypoint, in: zone).map { "<cmt>" + escape($0) + "</cmt>" }
        if let field = child("cmt") {
            let old = parts(of: XMLText.content(of: field, in: text) ?? "")
            if !old.isEmpty, old.allSatisfy({ $0.hasPrefix(cutoffPrefix) || $0.hasPrefix(stopPrefix) }) {
                if let comment { text.replaceSubrange(field.range, with: comment) } else { remove(field) }
            }
        } else if let comment, let name = child("name") {
            text.insert(contentsOf: "\n    " + comment, at: name.range.upperBound)
        }
        let times = timingText(for: waypoint, in: zone, profile: profile)
        let description = description(note: waypoint.note, times: times)
        let note = description.map { "<desc>" + escape($0) + "</desc>" }
        if let field = child("desc") {
            if let note {
                if XMLText.content(of: field, in: text) != description {
                    text.replaceSubrange(field.range, with: note)
                }
            } else {
                remove(field)
            }
        } else if let note, let before = child("cmt") ?? child("name") {
            text.insert(contentsOf: "\n    " + note, at: before.range.upperBound)
        }
        let device = escape(waypoint.kind.gpxName(for: profile))
        let later = Set(["fix", "sat", "hdop", "vdop", "pdop", "ageofdgpsdata", "dgpsid", "extensions"])
        let before =
            XMLText.elements(in: text, path: ["wpt", "*"])
            .filter { later.contains($0.path.last ?? "") }.map { $0.range.lowerBound }.min()
            ?? XMLText.elements(in: text, path: ["wpt"]).first?.closing?.lowerBound
        if let before {
            text.insert(
                contentsOf: "    <sym>\(device)</sym>\n    <type>\(device)</type>\n",
                at: XMLText.lineStart(before: before, in: text))
        }
        let own = "      " + ownElement(for: waypoint, in: zone) + "\n"
        if let extensions = child("extensions") {
            if extensions.closing != nil {
                let at = XMLText.afterOpeningLine(extensions.opening.upperBound, in: text)
                let newline = text[text.index(before: at)] == "\n" ? "" : "\n"
                text.insert(contentsOf: newline + own, at: at)
            } else {
                var open = String(text[extensions.opening])
                open.removeLast(2)
                text.replaceSubrange(extensions.range, with: open + ">\n" + own + "    </extensions>")
            }
        } else if let close = XMLText.elements(in: text, path: ["wpt"]).first?.closing {
            text.insert(
                contentsOf: "    <extensions>\n" + own + "    </extensions>\n",
                at: XMLText.lineStart(before: close.lowerBound, in: text))
        }
        return text
    }

    /// GPeeks declares the namespace on its own element. A similarly named foreign element
    /// or text merely mentioning that namespace is not owned by this writer.
    static func isOwn(_ element: XMLText.Element, named name: String, in text: String) -> Bool {
        let qualified = element.path.last ?? ""
        let parts = qualified.split(separator: ":", maxSplits: 1)
        guard parts.count == 2 else { return false }
        let tag = String(text[element.opening])
        guard let declaration = XMLText.attributes(in: tag).first(where: { $0.name == "xmlns:" + parts[0] }),
            let namespace = XMLText.decoded(String(tag[declaration.value]))
        else { return false }
        return isOwn(qualified, attributes: [declaration.name: namespace], named: name)
    }

    /// Reading and writing use the same namespace rule. A foreign element cannot claim
    /// ownership merely by mentioning our namespace in an unrelated attribute.
    static func isOwn(_ element: String, attributes: [String: String], named name: String) -> Bool {
        let qualified = element.split(separator: ":", maxSplits: 1)
        guard qualified.count == 2, qualified[1] == name else { return false }
        let expected = name == "compatibility" ? GPXCompatibility.namespace : namespace
        return attributes["xmlns:" + qualified[0]] == expected
    }

    /// Cut-off and stop as the text of a waypoint's <cmt>; nil when it has neither.
    private static func commentText(for waypoint: Waypoint, in zone: TimeZone) -> String? {
        var comment: [String] = []
        if let cutoff = waypoint.cutoff { comment.append(cutoffPrefix + text(for: cutoff, in: zone)) }
        if let stop = waypoint.stop, stop > 0 { comment.append("\(stopPrefix)\(Int((stop / 60).rounded())) min") }
        return comment.isEmpty ? nil : comment.joined(separator: "; ")
    }

    private static let stopPrefix = "Stop "

    /// The parts of a waypoint's <cmt> as written by element(for:), e.g.
    /// "Cut-off 2027-01-15T08:00:00Z; Stop 240 min".
    private static func parts(of comment: String) -> [String] {
        comment.split(separator: ";").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    /// The cut-off time in a waypoint's <cmt>, if it was written by element(for:).
    static func cutoff(fromComment comment: String) -> Date? {
        guard let text = parts(of: comment).first(where: { $0.hasPrefix(cutoffPrefix) }) else { return nil }
        return date(from: String(text.dropFirst(cutoffPrefix.count)))
    }

    /// The planned stop in a waypoint's <cmt>, in seconds.
    static func stop(fromComment comment: String) -> Double? {
        guard let text = parts(of: comment).first(where: { $0.hasPrefix(stopPrefix) && $0.hasSuffix(" min") }),
            let minutes = Double(text.dropFirst(stopPrefix.count).dropLast(4)), minutes > 0
        else { return nil }
        return minutes * 60
    }

    /// The text of a file with the track's name in place of the one it had: in every <trk> and
    /// <rte> that has a <name>, and in <metadata> if it has one, since the loader reads the
    /// name from all of these (ParserDelegate). A file that names its track nowhere gets the
    /// name in its first <trk> or <rte>, as the first thing in it, where GPX wants it.
    /// With cutOnly, a <name> that is not the beginning of the new one stays as it is.
    static func text(_ original: String, withName name: String, cutOnly: Bool = false) -> String {
        var text = original
        let escaped = escape(name)
        let fields = XMLText.elements(
            in: text,
            paths: [
                ["gpx", "trk", "name"], ["gpx", "rte", "name"], ["gpx", "metadata", "name"],
            ])
        if !fields.isEmpty {
            for field in fields.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
                if cutOnly, !OriginalName.isBeginning(XMLText.content(of: field, in: text) ?? "", of: name) { continue }
                // Keep the name element's attributes and closing-tag spelling; only its own
                // character data belongs to this edit. CDATA is not scanned as markup.
                let written: String
                if let closing = field.closing {
                    written = String(text[field.opening]) + escaped + String(text[closing])
                } else {
                    var opening = String(text[field.opening])
                    opening.removeLast(2)
                    written = opening + ">" + escaped + "</name>"
                }
                text.replaceSubrange(field.range, with: written)
            }
            return text
        }
        // Named nowhere: use the first real, nonempty track or route, then metadata.
        let carriers = XMLText.elements(in: text, paths: [["gpx", "trk"], ["gpx", "rte"], ["gpx", "metadata"]])
        let first =
            carriers.filter { $0.path.last != "metadata" && $0.closing != nil }
            .min(by: { $0.range.lowerBound < $1.range.lowerBound })
            ?? carriers.first(where: { $0.path.last == "metadata" })
        if let first {
            if first.closing != nil {
                text.insert(contentsOf: "\n    <name>" + escaped + "</name>", at: first.opening.upperBound)
            } else {
                var opening = String(text[first.opening])
                opening.removeLast(2)
                text.replaceSubrange(first.range, with: opening + ">\n    <name>" + escaped + "</name>\n  </metadata>")
            }
        }
        return text
    }

    /// The text of a file with the title of the route in GPeeks' own element in <metadata>:
    /// <gpeeks:title xmlns:gpeeks="urn:gpeeks:gpx:1">Round the lakes</gpeeks:title>.
    /// It is the new name, if there is one, or else the title the file has. Where the file's
    /// <name> was cut, it is restored. A file that names its track nowhere gets no title: the
    /// name GPeeks shows for it is that of the file, which can change.
    private static func text(_ original: String, withTitle name: String?) -> String {
        var text = original
        let title: String
        if let name {
            title = name
            text = Self.text(text, withName: name)
        } else {
            let found = XMLText.elements(
                in: text,
                paths: [
                    ["gpx", "trk", "name"], ["gpx", "rte", "name"], ["gpx", "metadata", "name"],
                    ["gpx", "metadata", "extensions", "*"],
                ]
            ).sorted { $0.range.lowerBound < $1.range.lowerBound }
            let field =
                found.last { $0.path[1] != "metadata" } ?? found.first { $0.path == ["gpx", "metadata", "name"] }
            let shown = field.flatMap { XMLText.content(of: $0, in: text) } ?? ""
            let own = found.first { $0.path.count == 4 && isOwn($0, named: "title", in: text) }
            title = OriginalName.restored(shown, stored: own.flatMap { XMLText.content(of: $0, in: text) })
            if title != shown.trimmingCharacters(in: .whitespacesAndNewlines) {
                text = Self.text(text, withName: title, cutOnly: true)
            }
        }
        let content = escape(title).replacingOccurrences(of: "\r", with: "&#13;")
        return Self.text(
            text, own: "title",
            elements: title.isEmpty
                ? [] : ["<gpeeks:title xmlns:gpeeks=\"\(namespace)\">" + content + "</gpeeks:title>"])
    }

    /// The XML declaration, which may only stand at the very start of a file; one further on is quoted text.
    static func declaration(in text: String) -> Range<String.Index>? {
        text.range(of: #"^\x{FEFF}?<\?xml\s[^?]*\?>"#, options: [.regularExpression, .caseInsensitive])
    }

    /// Decode XML according to its declared encoding, and write UTF-8 consistently.
    static func documentText(_ data: Data) throws -> String {
        let prefix = String(decoding: data.prefix(200), as: UTF8.self).lowercased()
        let encoding: String.Encoding
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0x3C, 0x00]) {
            encoding = .utf16LittleEndian
        } else if data.starts(with: [0xFE, 0xFF]) || data.starts(with: [0x00, 0x3C]) {
            encoding = .utf16BigEndian
        } else {
            if let start = declaration(in: prefix),
                let declared = prefix[start].range(of: #"encoding\s*=\s*["'][^"']*["']"#, options: .regularExpression),
                let name = prefix[declared].split(whereSeparator: { $0 == "\"" || $0 == "'" }).dropFirst().first
            {
                let code = CFStringConvertIANACharSetNameToEncoding(String(name) as CFString)
                guard code != kCFStringEncodingInvalidId else {
                    throw GPXError.unreadable(L("unknown text encoding"))
                }
                encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(code))
            } else {
                encoding = .utf8
            }
        }
        guard let text = String(data: data, encoding: encoding) else {
            throw GPXError.unreadable(L("unknown text encoding"))
        }
        return text
    }

    static func waypointTexts(in text: String) -> [String] {
        let elements = XMLText.elements(in: text, paths: [["gpx"], ["gpx", "wpt"]])
        // A waypoint moved into another document must bring inherited namespace declarations.
        let root = elements.first { $0.path == ["gpx"] }.map { String(text[$0.opening]) } ?? ""
        let namespaces = XMLText.attributes(in: root)
            .filter { $0.name == "xmlns" || $0.name.hasPrefix("xmlns:") }
            .map { (name: $0.name, text: String(root[$0.range])) }
        return elements.filter { $0.path == ["gpx", "wpt"] }.map { element in
            var original = String(text[element.range])
            // Locate the end from the scanned opening, never from a quoted '>'.
            let opening = String(text[element.opening])
            let end = original.utf8.index(original.utf8.startIndex, offsetBy: opening.utf8.count - 1)
            let declared = Set(XMLText.attributes(in: opening).map(\.name))
            let missing = namespaces.filter { !declared.contains($0.name) }.map(\.text)
            if !missing.isEmpty {
                let at = original.index(before: end)
                original.insert(contentsOf: " " + missing.joined(separator: " "), at: original[at] == "/" ? at : end)
            }
            return original
        }
    }

    /// Without settings, those the file has stay as they are; without notes, so do the file's;
    /// without a name, so does the track's, unless it was cut since GPeeks wrote it.
    /// elevations: a height for each of the file's track and route points, in place of those they
    /// have; with reversed, for the points in their new order. reversed: the track the other way round.
    static func write(
        _ waypoints: [Waypoint], settings: FileSettings? = nil, notes: String? = nil, elevations: [Double]? = nil,
        name: String? = nil,
        reversed: Bool = false,
        source: URL,
        to target: URL,
        in zone: TimeZone = Format.timeZone,
        device: DeviceProfile? = nil, export: WaypointExport? = nil, surface: GPXSurface? = nil
    ) throws {
        let data = try Data(contentsOf: source)
        var text = try documentText(data)
        try GPXCompatibility.requirements(text).requireWriter()
        // Without settings the file keeps its own, and so the device it is written for.
        let kept = settings ?? Self.settings(in: text)
        let device = device ?? kept?.profile ?? .lastUsed
        let export = export ?? kept?.export ?? .lastUsed
        if let declaration = declaration(in: text) {
            let utf8 = text[declaration].replacingOccurrences(
                of: #"(?i)encoding\s*=\s*["'][^"']*["']"#, with: "encoding=\"UTF-8\"", options: .regularExpression)
            text.replaceSubrange(declaration, with: utf8)
        }
        text = Self.text(text, reversingTrack: reversed)
        if let elevations { text = try Self.text(text, withElevations: elevations) }
        let portableOriginals = waypointTexts(in: text)
        var waypoints = waypoints
        for index in waypoints.indices {
            if let source = waypoints[index].source, portableOriginals.indices.contains(source) {
                waypoints[index].originalXML = portableOriginals[source]
            }
        }
        // Hidden waypoints are kept where no device looks for waypoints.
        text = Self.text(
            text, own: "hidden",
            elements: waypoints.filter { !export.includes($0) }.map { hiddenElement(for: $0, in: zone) })
        if let settings { text = Self.text(text, with: settings, in: zone) }
        if let notes { text = Self.text(text, withNotes: notes) }
        text = Self.text(text, withTitle: name)
        if let surface {
            text = Self.text(text, own: "surface", elements: surface.elements)
        }
        let level = waypoints.contains { $0.selectedDistance != nil } ? 2 : 1
        text = Self.text(text, own: "compatibility", elements: [GPXCompatibility.element(level: level)])
        // Only actual top-level waypoints are replaced. Commented examples stay byte-for-byte.
        let existing = XMLText.elements(in: text, path: ["gpx", "wpt"])
        let originals = existing.map { String(text[$0.range]) }
        for element in existing.reversed() {
            var start = element.range.lowerBound
            while start > text.startIndex, case let before = text.index(before: start),
                text[before] == " " || text[before] == "\t"
            { start = before }
            var end = element.range.upperBound
            while end < text.endIndex, text[end] == " " || text[end] == "\t" { end = text.index(after: end) }
            if end < text.endIndex, text[end] == "\r" { end = text.index(after: end) }
            if end < text.endIndex, text[end] == "\n" { end = text.index(after: end) }
            text.removeSubrange(start..<end)
        }

        let elements = waypoints.filter(export.includes).map { waypoint -> String in
            // A waypoint from the file keeps everything the file said about it.
            if let index = waypoint.source, originals.indices.contains(index) {
                return patched(originals[index], for: waypoint, in: zone, profile: device)
            }
            if let original = waypoint.originalXML {
                return patched(original, for: waypoint, in: zone, profile: device)
            }
            return element(for: waypoint, in: zone, profile: device)
        }
        let block = elements.map { "  " + $0 + "\n" }.joined()

        // A commented <trk> is not an insertion anchor either.
        let anchors = XMLText.elements(in: text, paths: [["gpx"], ["gpx", "trk"], ["gpx", "rte"]])
        let at: String.Index
        if let first = anchors.filter({ $0.path.count == 2 }).min(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            var start = first.range.lowerBound
            while start > text.startIndex, case let before = text.index(before: start),
                text[before] == " " || text[before] == "\t"
            { start = before }
            at = start
        } else if let end = anchors.first(where: { $0.path == ["gpx"] })?.closing {
            at = end.lowerBound
        } else {
            throw GPXError.unreadable(L("not a GPX document"))
        }
        text.insert(contentsOf: block, at: at)
        if target != source, FileManager.default.fileExists(atPath: target.path) {
            let existing = try documentText(Data(contentsOf: target))
            try GPXCompatibility.requirements(existing).requireWriter()
        }
        try Data(text.utf8).write(to: target, options: .atomic)
    }

    /// The settings a file has in GPeeks' own element in its <metadata>, if it has any.
    static func settings(in text: String) -> FileSettings? {
        guard
            let element = XMLText.elements(in: text, path: ["gpx", "metadata", "extensions", "*"])
                .first(where: { isOwn($0, named: "settings", in: text) })
        else { return nil }
        let tag = String(text[element.opening])
        var attributes: [String: String] = [:]
        for attribute in XMLText.attributes(in: tag) {
            attributes[attribute.name] = XMLText.decoded(String(tag[attribute.value]))
        }
        return FileSettings(attributes: attributes)
    }

    /// Where the points of the track are, as GPXLoader.trackSegments has it: the track points
    /// if the file has any at a place on Earth, else the route points.
    static func trackPointPaths(in text: String) -> Set<[String]> {
        let track = ["gpx", "trk", "trkseg", "trkpt"]
        let hasTrack = XMLText.elements(in: text, paths: [track]).contains { point in
            let opening = String(text[point.opening])
            let attributes = XMLText.attributes(in: opening)
            func value(_ name: String) -> String? {
                guard let attribute = attributes.first(where: { $0.name == name }) else { return nil }
                let raw = String(opening[attribute.value])
                return raw.contains("&") ? XMLText.decoded(raw) : raw
            }
            return GPXLoader.place(lat: value("lat"), lon: value("lon")) != nil
        }
        return hasTrack ? [track] : [track, ["gpx", "rte", "rtept"]]
    }

    /// The track the other way round, as GPXLoader.reversed has it: the points of the last
    /// segment come first, each segment backwards. Each point is moved as a whole, with its
    /// time and extensions; the segments themselves, with their names and extensions, stay
    /// where they are and take in as many points as their counterpart at the other end had.
    /// A point at no place on Earth is none of the track's and is not moved.
    static func text(_ text: String, reversingTrack: Bool) -> String {
        guard reversingTrack else { return text }
        let pointPaths = trackPointPaths(in: text)
        let containerPaths = Set(pointPaths.map { Array($0.dropLast()) })
        let found = XMLText.elements(in: text, paths: containerPaths.union(pointPaths))
            .sorted { $0.range.lowerBound < $1.range.lowerBound }
        var containers: [(element: XMLText.Element, points: [XMLText.Element])] = []
        for element in found {
            if containerPaths.contains(element.path) {
                containers.append((element, []))
                continue
            }
            guard let last = containers.indices.last, containers[last].element.range.contains(element.range.lowerBound)
            else { continue }
            let opening = String(text[element.opening])
            let attributes = XMLText.attributes(in: opening)
            func value(_ name: String) -> String? {
                guard let attribute = attributes.first(where: { $0.name == name }) else { return nil }
                let raw = String(opening[attribute.value])
                return raw.contains("&") ? XMLText.decoded(raw) : raw
            }
            guard GPXLoader.place(lat: value("lat"), lon: value("lon")) != nil else { continue }
            containers[last].points.append(element)
        }
        // A segment without points is none of the track's, as for GPXLoader.
        containers.removeAll { $0.points.isEmpty }
        guard containers.map(\.points.count).reduce(0, +) > 1 else { return text }
        var moved = containers.flatMap { $0.points.map { (tag: $0.path.last ?? "", text: String(text[$0.range])) } }
        moved.reverse()

        var result = ""
        result.reserveCapacity(text.utf8.count)
        var done = text.startIndex
        var next = 0
        for (index, container) in containers.enumerated() {
            let slots = container.points
            let count = containers[containers.count - 1 - index].points.count
            let tag = container.element.path == ["gpx", "rte"] ? "rtept" : "trkpt"
            // What stands between two points; for a point more than the segment had, the same again.
            var separator =
                "\n"
                + String(
                    text[XMLText.lineStart(before: slots[0].range.lowerBound, in: text)..<slots[0].range.lowerBound])
            if slots.count > 1 {
                let between = text[slots[slots.count - 2].range.upperBound..<slots[slots.count - 1].range.lowerBound]
                if between.allSatisfy(\.isWhitespace) { separator = String(between) }
            }
            for place in 0..<count {
                let point = moved[next]
                next += 1
                var written = point.text
                if point.tag != tag {
                    // A point of a route in a track segment, or the other way round.
                    written = "<" + tag + written.dropFirst(point.tag.count + 1)
                    if written.hasSuffix("</" + point.tag + ">") {
                        written = String(written.dropLast(point.tag.count + 3)) + "</" + tag + ">"
                    }
                }
                if place < slots.count {
                    result += text[done..<slots[place].range.lowerBound]
                    done = slots[place].range.upperBound
                } else {
                    result += separator
                }
                result += written
            }
            // Fewer points than the segment had: the places of the rest go.
            if count < slots.count { done = slots[slots.count - 1].range.upperBound }
        }
        result += text[done...]
        return result
    }

    /// Gives every track and route point its height: in place of the one it has, else as the
    /// first thing in it, where GPX wants it. A point at no place on Earth is none of the
    /// track's (GPXLoader.place): it has no height among these and stays as it is.
    private static func text(_ text: String, withElevations elevations: [Double]) throws -> String {
        let pointPaths = trackPointPaths(in: text)
        let paths = pointPaths.union(pointPaths.map { $0 + ["ele"] })
        let elements = XMLText.elements(in: text, paths: paths)
        var result = ""
        result.reserveCapacity(text.utf8.count + elevations.count * 20)
        var done = text.startIndex
        var next = 0
        var directHeights: [XMLText.Element] = []
        func mismatch() -> GPXError {
            .unreadable(L("the file's track points do not match the loaded heights"))
        }
        // Child heights close before their point. Collect them in one scan, then copy source
        // slices linearly; changing many points must not repeatedly rebuild the whole file.
        for point in elements {
            if point.path.last == "ele" {
                directHeights.append(point)
                continue
            }
            defer { directHeights.removeAll(keepingCapacity: true) }
            let tag = String(text[point.opening])
            let attributes = XMLText.attributes(in: tag)
            func value(_ name: String) -> String? {
                guard let attribute = attributes.first(where: { $0.name == name }) else { return nil }
                let raw = String(tag[attribute.value])
                return raw.contains("&") ? XMLText.decoded(raw) : raw
            }
            guard GPXLoader.place(lat: value("lat"), lon: value("lon")) != nil else { continue }
            guard next < elevations.count else { throw mismatch() }
            let number = String(format: "%.1f", elevations[next])
            next += 1
            result += text[done..<point.range.lowerBound]
            if point.closing == nil {
                var opening = tag
                opening.removeLast(2)
                result += opening + "><ele>" + number + "</ele></" + (point.path.last ?? "") + ">"
            } else if directHeights.isEmpty {
                result += tag + "<ele>" + number + "</ele>"
                result += text[point.opening.upperBound..<point.range.upperBound]
            } else {
                var from = point.range.lowerBound
                for (index, height) in directHeights.enumerated() {
                    result += text[from..<height.range.lowerBound]
                    if index == 0 {
                        if let closing = height.closing {
                            result += text[height.opening]
                            result += number
                            result += text[closing]
                        } else {
                            var opening = String(text[height.opening])
                            opening.removeLast(2)
                            result += opening + ">" + number + "</ele>"
                        }
                    }
                    from = height.range.upperBound
                }
                result += text[from..<point.range.upperBound]
            }
            done = point.range.upperBound
        }
        guard next == elevations.count else { throw mismatch() }
        result += text[done...]
        return result
    }

    static func element(for waypoint: Waypoint, in zone: TimeZone = Format.timeZone, profile: DeviceProfile = .lastUsed)
        -> String
    {
        var lines = [
            String(
                format: "<wpt lat=\"%.6f\" lon=\"%.6f\">", waypoint.coordinate.latitude, waypoint.coordinate.longitude)
        ]
        if let elevation = waypoint.elevation { lines.append(String(format: "    <ele>%.1f</ele>", elevation)) }
        lines.append("    <name>\(escape(waypoint.name))</name>")
        if let comment = commentText(for: waypoint, in: zone) { lines.append("    <cmt>\(comment)</cmt>") }
        let times = timingText(for: waypoint, in: zone, profile: profile)
        if let note = description(note: waypoint.note, times: times) {
            lines.append("    <desc>\(escape(note))</desc>")
        }
        let name = escape(waypoint.kind.gpxName(for: profile))
        lines.append("    <sym>\(name)</sym>")
        lines.append("    <type>\(name)</type>")
        lines.append("    <extensions>")
        lines.append("      \(ownElement(for: waypoint, in: zone))")
        lines.append("    </extensions>")
        lines.append("  </wpt>")
        return lines.joined(separator: "\n")
    }

    /// A text as the value of an attribute.
    private static func attribute(_ text: String) -> String {
        // A line break written as it is would be read back as a space.
        escape(text).replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "\r", with: "&#13;")
            .replacingOccurrences(of: "\n", with: "&#10;").replacingOccurrences(of: "\t", with: "&#9;")
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
