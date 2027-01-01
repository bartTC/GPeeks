import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// What a waypoint is, for its icon and colour here. The file keeps the kind itself in an
/// extension (see GPXWriter); <sym> and <type> carry what the chosen device makes of it.
enum WaypointKind: String, CaseIterable, Identifiable {
    case food, water, shop, toilet, lodging, shelter, camping
    case checkpoint, turnaround, summit, danger, parking, ferry, transport, fuel, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .food: return L("Food")
        case .water: return L("Water")
        case .shop: return L("Shop")
        case .toilet: return L("Toilet")
        case .lodging: return L("Lodging")
        case .shelter: return L("Shelter")
        case .camping: return L("Camping")
        case .checkpoint: return L("Checkpoint")
        case .turnaround: return L("Turnaround")
        case .summit: return L("Summit")
        case .danger: return L("Danger")
        case .parking: return L("Parking")
        case .ferry: return L("Ferry")
        case .transport: return L("Transport")
        case .fuel: return L("Gas Station")
        case .other: return L("Other")
        }
    }

    #if DEBUG
        // SwiftPM tests run without the app bundle assembled by Tools/build.sh.
        private static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Shared/Icons/Waypoints")
    #else
        private static let folder = Bundle.main.resourceURL!.appendingPathComponent("Waypoints")
    #endif

    /// One template per kind for menus, lists and the elevation profile.
    private static let icons = Dictionary(
        uniqueKeysWithValues: allCases.map { kind in
            let image =
                NSImage(contentsOf: folder.appendingPathComponent(kind.rawValue + ".svg"))
                ?? NSImage(systemSymbolName: "mappin", accessibilityDescription: nil)!
            image.size = NSSize(width: 16, height: 16)
            image.isTemplate = true
            return (kind, image)
        })

    var icon: NSImage { Self.icons[self]! }

    var image: Image { Image(nsImage: icon).renderingMode(.template) }

    private struct Adjustment: Decodable {
        let size, x, y: CGFloat
    }

    private static let adjustments: [String: Adjustment] = {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("adjustments.json")) else { return [:] }
        return (try? JSONDecoder().decode([String: Adjustment].self, from: data)) ?? [:]
    }()

    /// The shared offsets are measured down from the top. AppKit draws these images with Y increasing upwards.
    func iconRect(in box: CGRect) -> CGRect {
        guard let adjustment = Self.adjustments[rawValue] else { return box }
        let inset = -adjustment.size / 2
        return box.insetBy(dx: inset, dy: inset).offsetBy(dx: adjustment.x, dy: -adjustment.y)
    }

    private static func drawings(side: CGFloat, template: Bool) -> [WaypointKind: NSImage] {
        Dictionary(
            uniqueKeysWithValues: allCases.map { kind in
                let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
                    let frame = kind.iconRect(in: rect)
                    if template {
                        kind.icon.draw(in: frame)
                        return true
                    }
                    guard let context = NSGraphicsContext.current?.cgContext else { return false }
                    // Isolate the mask so the white fill cannot cover the coloured disc underneath.
                    context.beginTransparencyLayer(auxiliaryInfo: nil)
                    kind.icon.draw(in: frame)
                    NSColor.white.setFill()
                    rect.fill(using: .sourceAtop)
                    context.endTransparencyLayer()
                    return true
                }
                image.isTemplate = template
                return (kind, image)
            })
    }

    private static let listIcons = drawings(side: 19, template: true)
    private static let mapIcons = drawings(side: 14, template: false)

    var listImage: Image { Image(nsImage: Self.listIcons[self]!).renderingMode(.template) }
    var mapIcon: NSImage { Self.mapIcons[self]! }

    var nsColor: NSColor {
        switch self {
        case .food: return .systemOrange
        case .water: return .systemBlue
        case .shop: return .systemGreen
        case .toilet: return .systemBrown
        case .lodging: return .systemPurple
        case .shelter: return NSColor(Color(hex: 0x39CE9C))
        case .turnaround: return NSColor(Color(hex: 0x739DFF))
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
