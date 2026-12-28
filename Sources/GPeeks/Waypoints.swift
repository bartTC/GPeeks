import AppKit
import CoreFoundation
import SwiftUI
import UniformTypeIdentifiers

/// What a waypoint is, for its icon and colour here. The file keeps the kind itself in an
/// extension (see GPXWriter); <sym> and <type> carry what the chosen device makes of it.
enum WaypointKind: String, CaseIterable, Identifiable {
    case food, water, shop, toilet, lodging, camping, checkpoint, summit, danger, parking, ferry, transport, fuel,
        other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .food: return L("Food")
        case .water: return L("Water")
        case .shop: return L("Shop")
        case .toilet: return L("Toilet")
        case .lodging: return L("Lodging")
        case .camping: return L("Camping")
        case .checkpoint: return L("Checkpoint")
        case .summit: return L("Summit")
        case .danger: return L("Danger")
        case .parking: return L("Parking")
        case .ferry: return L("Ferry")
        case .transport: return L("Transport")
        case .fuel: return L("Gas Station")
        case .other: return L("Other")
        }
    }

    var systemImage: String {
        switch self {
        case .food: return "fork.knife"
        case .water: return "drop.fill"
        case .shop: return "cart.fill"
        case .toilet: return "toilet.fill"
        case .lodging: return "bed.double.fill"
        case .camping: return "tent.fill"
        case .checkpoint: return "flag.checkered"
        case .summit: return "mountain.2.fill"
        case .danger: return "exclamationmark.triangle.fill"
        case .parking: return "parkingsign"
        case .ferry: return "ferry.fill"
        case .transport: return "tram.fill"
        case .fuel: return "fuelpump.fill"
        case .other: return "mappin"
        }
    }

    var nsColor: NSColor {
        switch self {
        case .food: return .systemOrange
        case .water: return .systemBlue
        case .shop: return .systemGreen
        case .toilet: return .systemBrown
        case .lodging: return .systemPurple
        case .camping: return .systemTeal
        case .checkpoint: return .systemRed
        case .summit: return .systemIndigo
        case .danger: return NSColor(red: 0.85, green: 0.55, blue: 0, alpha: 1)
        case .parking: return NSColor(red: 0.15, green: 0.4, blue: 0.75, alpha: 1)
        case .ferry: return .systemCyan
        case .transport: return .systemPink
        case .fuel: return .systemMint
        case .other: return .systemGray
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    /// The name written as <sym> and <type> for the device of a profile.
    func gpxName(for profile: DeviceProfile) -> String { profile.gpxType(for: self) }
}

/// What a GPX file keeps of the settings, so that it opens again as it was left: the planned
/// start with day and night, when the finish closes, the sport, what the time estimate assumes for that
/// sport, and the device its waypoints are written for. How
/// things are drawn (colours, flags, the kind of map) is not part of it and stays with the app.
///
/// In the file it is one element of GPeeks' own in the <extensions> of <metadata>:
/// <gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="2027-07-23T06:00:00+02:00"
///     daynight="true" cutoff="2027-07-23T19:30:00+02:00" sport="cycling" power="150" mass="90" bike="gravel" maxspeed="45" pause="5" fatigue="1"
///     offset="-1" profile="hammerhead_karoo" includehidden="true"/>
/// and for a route on foot, in place of what is about the bike:
///     sport="hiking" flatspeed="4.5" climbrate="300" pause="10" fatigue="1"
struct FileSettings: Equatable {
    /// The planned start; nil until one is set.
    var start: Date?
    var dayNight: Bool
    /// When the finish closes, as the event sets it; nil without one.
    var cutoff: Date?
    /// The texts of the file's start and finish cut-off where they could not be read, to be
    /// said; nil when there is none or it was read. They are not written back.
    var unreadableStart: String?
    var unreadableCutoff: String?
    var sport: Sport
    /// The settings of each sport. The file keeps those of its sport only; the others are as
    /// last used in any file, so that a route switched to another sport starts from them.
    var ride: RideSettings
    var hiking: FootSettings
    var running: FootSettings
    /// The device the waypoints are written for. A file that names none starts from the one
    /// used last, and gets it with its next save.
    var profile: DeviceProfile
    /// Whether the hidden waypoints are written for the device too.
    var export: WaypointExport

    /// What a file without settings of its own starts from: no start, and the sport and its
    /// numbers as they were last set in any file.
    static var defaults: FileSettings { FileSettings(start: nil, dayNight: false, sport: .lastUsed) }

    /// The settings of the route's sport where that is on foot; on a bike those for hiking,
    /// which nothing reads then.
    var foot: FootSettings {
        get { sport == .running ? running : hiking }
        set {
            switch sport {
            case .cycling: break
            case .hiking: hiking = newValue
            case .running: running = newValue
            }
        }
    }

    /// What the time estimate runs on: the settings of the route's sport, checked.
    var pace: PaceSettings { sport.onFoot ? .onFoot(foot.checked(for: sport)) : .cycling(ride.checked) }

    /// Remembers the sport and its settings as the ones used last.
    func storeLastUsed() {
        UserDefaults.standard.set(sport.rawValue, forKey: Sport.key)
        if sport.onFoot { foot.checked(for: sport).store(for: sport) } else { ride.checked.store() }
    }

    /// The text of a time in the file that could not be read; nil for none or an empty one.
    static func unreadable(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    /// What is wrong with a time in the file that could not be read, said to the athlete: a
    /// time of day without the offset of its zone, or something else.
    static func unreadableWarning(_ text: String) -> String {
        let local = text.range(of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?$"#, options: .regularExpression)
        let format = local != nil ? L("No time zone in the file: %@") : L("Cannot be read in the file: %@")
        return String(format: format, text)
    }

    /// The start that times of day are worked out from, whether or not day and night are shaded.
    var shownStart: Date? { start }

    init(
        start: Date?, dayNight: Bool, cutoff: Date? = nil, sport: Sport = .cycling, ride: RideSettings = .lastUsed,
        hiking: FootSettings = .lastUsed(.hiking), running: FootSettings = .lastUsed(.running),
        profile: DeviceProfile = .lastUsed, export: WaypointExport = .lastUsed
    ) {
        self.start = start
        self.dayNight = dayNight
        self.cutoff = cutoff
        self.sport = sport
        self.ride = ride
        self.hiking = hiking
        self.running = running
        self.profile = profile
        self.export = export
    }

    /// From the element's attributes; what it does not say is as in defaults, but for the sport:
    /// an element without one is of a route for a bike.
    init(attributes: [String: String]) {
        var settings = FileSettings.defaults
        func number(_ key: String, atLeast least: Double) -> Double? {
            attributes[key].flatMap(Double.init).flatMap { $0 >= least ? $0 : nil }
        }
        if let start = attributes["start"].flatMap(GPXWriter.date(from:)) {
            settings.start = start
        } else {
            settings.unreadableStart = Self.unreadable(attributes["start"])
        }
        if let dayNight = attributes["daynight"] { settings.dayNight = dayNight == "true" && settings.start != nil }
        if let cutoff = attributes["cutoff"].flatMap(GPXWriter.date(from:)) {
            settings.cutoff = cutoff
        } else {
            settings.unreadableCutoff = Self.unreadable(attributes["cutoff"])
        }
        settings.sport = attributes["sport"].flatMap(Sport.init(rawValue:)) ?? .cycling
        if let name = attributes["profile"] {
            // A profile this version does not know gets the plain names, which assume nothing
            // about the device.
            settings.profile = DeviceProfile.named(name) ?? .generic
            settings.export = attributes["includehidden"] == "true" ? .all : .shown
        }
        if settings.sport.onFoot {
            var foot = settings.foot
            if let speed = number("flatspeed", atLeast: 0.1) { foot.pace = speed }
            if let rate = number("climbrate", atLeast: 1) { foot.climbRate = rate }
            if let pause = number("pause", atLeast: 0) { foot.pauseMinutes = pause }
            if let fatigue = number("fatigue", atLeast: 0) { foot.fatigue = fatigue }
            foot.offset = attributes["offset"].flatMap(Double.init) ?? 0
            settings.foot = foot
            self = settings
            return
        }
        if let power = number("power", atLeast: 1) { settings.ride.power = power }
        if let mass = number("mass", atLeast: 1) { settings.ride.mass = mass }
        if let bike = attributes["bike"].flatMap(BikeKind.init(rawValue:)) { settings.ride.bike = bike }
        if let speed = number("maxspeed", atLeast: 1) { settings.ride.maxSpeed = speed }
        if let pause = number("pause", atLeast: 0) { settings.ride.pauseMinutes = pause }
        if let fatigue = number("fatigue", atLeast: 0) { settings.ride.fatigue = fatigue }
        settings.ride.offset = attributes["offset"].flatMap(Double.init) ?? 0
        self = settings
    }

    func element(in zone: TimeZone = Format.timeZone) -> String {
        var element = "<gpeeks:settings xmlns:gpeeks=\"\(GPXWriter.namespace)\""
        for (key, value) in attributes(in: zone) { element += " \(key)=\"\(value)\"" }
        return element + "/>"
    }

    /// The attributes of the element, in the order they are written; also the settings an
    /// assistant is given (RouteInfo).
    func attributes(in zone: TimeZone = Format.timeZone) -> [(String, String)] {
        func text(_ value: Double) -> String { value == value.rounded() ? String(Int(value)) : String(value) }
        var list: [(String, String)] = []
        if let start { list.append(("start", GPXWriter.text(for: start, in: zone))) }
        list.append(("daynight", String(dayNight && start != nil)))
        if let cutoff { list.append(("cutoff", GPXWriter.text(for: cutoff, in: zone))) }
        list.append(("sport", sport.rawValue))
        if sport.onFoot {
            list += [
                ("flatspeed", text(foot.pace)), ("climbrate", text(foot.climbRate)),
                ("pause", text(foot.pauseMinutes)), ("fatigue", text(foot.fatigue)),
            ]
            if foot.offset != 0 { list.append(("offset", text(foot.offset))) }
        } else {
            list += [
                ("power", text(ride.power)), ("mass", text(ride.mass)), ("bike", ride.bike.rawValue),
                ("maxspeed", text(ride.maxSpeed)), ("pause", text(ride.pauseMinutes)),
                ("fatigue", text(ride.fatigue)),
            ]
            if ride.offset != 0 { list.append(("offset", text(ride.offset))) }
        }
        list.append(("profile", profile.id))
        if export == .all { list.append(("includehidden", "true")) }
        return list
    }
}

/// The open file for the share button: not the file on disk, which is only rewritten when
/// something changes, but a copy written at that moment for the file's device profile. So a
/// file that was only opened leaves with the types the device takes, and not with those it
/// came with.
struct SharedGPX: Transferable {
    let source: URL
    let waypoints: [Waypoint]
    let settings: FileSettings
    let notes: String
    let elevations: [Double]?
    let reversed: Bool
    let zone: TimeZone
    var surface: GPXSurface? = nil
    /// The name of the copy, where it is not to have the name of the file.
    var name: String? = nil

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: UTType(filenameExtension: "gpx") ?? .xml) { item in
            SentTransferredFile(try await file(for: item))
        }
    }

    /// The copy the share menu asks for.
    /// Not on the main thread: the share menu holds that one while it waits for the file, and
    /// gives up after a second and a half.
    static func file(for item: SharedGPX) async throws -> URL { try item.written() }

    /// The copy, under the given name or else the file's own, in a folder of its own.
    func written() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("GPeeks-share", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(name ?? source.lastPathComponent)
        // Cut-offs are written with the offset of the track's time zone.
        try GPXWriter.write(
            waypoints, settings: settings, notes: notes, elevations: elevations, reversed: reversed, source: source,
            to: target, in: zone, surface: surface)
        return target
    }
}

/// One file of an export for a device, as the share button of Export for Device hands it on.
enum SharedExport: Transferable {
    case gpx(SharedGPX)
    case course(Data, name: String)

    var name: String {
        switch self {
        case .gpx(let file): return file.name ?? file.source.lastPathComponent
        case .course(_, let name): return name
        }
    }

    private var isCourse: Bool { if case .course = self { true } else { false } }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: UTType(filenameExtension: "gpx") ?? .xml) { item in
            SentTransferredFile(try await file(for: item))
        }
        .exportingCondition { !$0.isCourse }
        FileRepresentation(exportedContentType: UTType(filenameExtension: "fit") ?? .data) { item in
            SentTransferredFile(try await file(for: item))
        }
        .exportingCondition { $0.isCourse }
    }

    /// Not on the main thread, as SharedGPX.file(for:).
    static func file(for item: SharedExport) async throws -> URL { try item.written() }

    /// The file, under its name, in a folder of its own.
    func written() throws -> URL {
        switch self {
        case .gpx(let file): return try file.written()
        case .course(let data, let name):
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("GPeeks-share", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(name)
            try data.write(to: target, options: .atomic)
            return target
        }
    }
}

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

    /// What is added to a waypoint's name in the file, for a device that shows the name of an
    /// imported waypoint and nothing else of it (DeviceProfile.Timers): the cut-off and the
    /// stop. GPeeks' own element says what was added (label), and reading the file takes it
    /// off again.
    static func label(
        for waypoint: Waypoint, in zone: TimeZone = Format.timeZone, profile: DeviceProfile = .lastUsed
    ) -> String? {
        guard profile.timers == .inName else { return nil }
        var parts: [String] = []
        if let cutoff = waypoint.cutoff { parts.append(String(format: L("by %@"), Format.clock(cutoff, in: zone))) }
        if let stop = waypoint.stop, stop > 0 { parts.append(String(format: L("Stop %@"), Format.stop(stop))) }
        return parts.isEmpty ? nil : " · " + parts.joined(separator: " · ")
    }

    static func ownElement(
        for waypoint: Waypoint, in zone: TimeZone = Format.timeZone, profile: DeviceProfile = .lastUsed
    ) -> String {
        var text = "<gpeeks:waypoint xmlns:gpeeks=\"\(namespace)\" kind=\"\(waypoint.kind.rawValue)\""
        if !waypoint.name.isEmpty { text += " name=\"\(attribute(waypoint.name))\"" }
        if let cutoff = waypoint.cutoff { text += " cutoff=\"\(Self.text(for: cutoff, in: zone))\"" }
        if let stop = waypoint.stop, stop > 0 { text += " stop=\"\(Int((stop / 60).rounded()))\"" }
        // Only where hidden waypoints are written for the device too (WaypointExport.all).
        if waypoint.hidden { text += " hidden=\"true\"" }
        if let metres = waypoint.selectedDistance { text += String(format: " distance=\"%.2f\"", metres) }
        if let stage = waypoint.stageEnd { text += " stage=\"\(stage)\"" }
        if let symbol = waypoint.symbol, !symbol.isEmpty { text += " sym=\"\(attribute(symbol))\"" }
        if let label = label(for: waypoint, in: zone, profile: profile) { text += " label=\"\(attribute(label))\"" }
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

        let shown = escape(waypoint.name + (label(for: waypoint, in: zone, profile: profile) ?? ""))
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
        let note = waypoint.note.flatMap { $0.isEmpty ? nil : "<desc>" + escape($0) + "</desc>" }
        if let field = child("desc") {
            if let note {
                if XMLText.content(of: field, in: text) != waypoint.note {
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
        let own = "      " + ownElement(for: waypoint, in: zone, profile: profile) + "\n"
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
        lines.append(
            "    <name>\(escape(waypoint.name + (label(for: waypoint, in: zone, profile: profile) ?? "")))</name>")
        if let comment = commentText(for: waypoint, in: zone) { lines.append("    <cmt>\(comment)</cmt>") }
        if let note = waypoint.note, !note.isEmpty { lines.append("    <desc>\(escape(note))</desc>") }
        let name = escape(waypoint.kind.gpxName(for: profile))
        lines.append("    <sym>\(name)</sym>")
        lines.append("    <type>\(name)</type>")
        lines.append("    <extensions>")
        lines.append("      \(ownElement(for: waypoint, in: zone, profile: profile))")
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
