import Foundation

/// The devices a file can be written for, each with all its rules. Another device is another
/// entry here, and its place in `all`.
extension DeviceProfile {
    /// A plain English name for every kind, for programs that show the text.
    static let generic = DeviceProfile(
        id: "generic", title: L("Generic"), shortName: L("Generic"), isDevice: false,
        gpxTypes: [
            .food: "Food", .water: "Water", .shop: "Convenience Store", .toilet: "Restroom", .lodging: "Lodging",
            .shelter: "Shelter", .turnaround: "Turnaround",
            .camping: "Campground", .checkpoint: "Control", .summit: "Summit", .danger: "Danger", .parking: "Parking",
            .ferry: "Ferry", .transport: "Ground Transportation", .fuel: "Gas Station", .other: "Generic",
        ], timers: .ownFieldsOnly, notices: [])

    /// The nine POI types of the Hammerhead Karoo: Food, Water, Parking, Camping, Lodging,
    /// Geocache, Summit, Generic, Danger. Its import drops a waypoint whose <sym> and <type>
    /// are not both exactly one of these (tried in December 2026).
    static let hammerheadKaroo = DeviceProfile(
        id: "hammerhead_karoo", title: "Hammerhead Karoo", shortName: "Karoo", isDevice: true,
        gpxTypes: [
            // A petrol station is where a long route buys food and water at night.
            .food: "Food", .shop: "Food", .fuel: "Food",
            .water: "Water", .lodging: "Lodging", .camping: "Camping", .summit: "Summit", .danger: "Danger",
            .parking: "Parking", .shelter: "Generic", .turnaround: "Generic",
            // The dashboard has types Ferry and Transit Center, but its import drops a waypoint of either name.
            .toilet: "Generic", .checkpoint: "Generic", .ferry: "Generic", .transport: "Generic", .other: "Generic",
        ], timers: .inDescription,
        notices: [
            .oneMarkerForOnePlace, .pinText(nameCharacters: 50, descriptionLines: 3, charactersPerLine: 25),
            .notesNotShown,
        ])

    /// The Garmin Edge, by way of Garmin Connect, where both files were tried in December 2026.
    /// The id names the Edge 1050, the model the profile is for; the title names the family,
    /// since its other large models are expected to read a file as the 1050 does. The GPX file has the plain names; the FIT course beside it is what keeps more
    /// types, the stops and the cut-offs. The types are those a course exported by Connect had.
    static let garminEdge1050 = DeviceProfile(
        id: "garmin_edge_1050", title: "Garmin Edge", shortName: "Edge", isDevice: true,
        gpxTypes: generic.gpxTypes, timers: .inCourse,
        notices: [
            .nameCut(to: 15), .laterVisitMoved, .besideTrack(missingFrom: 40), .notesNotShown, .noCoursePointNote,
        ],
        fitTypes: [
            .food: .food, .water: .water, .shop: .store, .toilet: .toilet, .lodging: .lodging, .camping: .campsite,
            .shelter: .shelter, .turnaround: .uTurn,
            .checkpoint: .checkpoint, .summit: .summit, .danger: .danger, .ferry: .transport,
            .transport: .transport, .parking: .generic, .fuel: .generic, .other: .generic,
        ], fitStandIns: [.ferry, .parking, .fuel])

    static let all = [generic, hammerheadKaroo, garminEdge1050]
}

/// A device a file is written for, with everything GPeeks does differently for it: its names for
/// the kinds of waypoint, and where a cut-off and a stop go. Some devices drop a waypoint whose
/// name they do not know. A profile is named after the model it was tried on, since another
/// model of the same maker may read a file differently. The file keeps the profile it is
/// written for (FileSettings).
struct DeviceProfile: Identifiable, Hashable {
    /// Where a waypoint's cut-off and stop are written, beside GPeeks' own element, which always
    /// has them.
    enum Timers {
        /// Nowhere else.
        case ownFieldsOnly
        /// Plain text at the beginning of the waypoint description.
        case inDescription
        /// In the course points of a FIT course, which is exported beside the GPX file.
        case inCourse
    }

    /// Behaviour observed on the device or in its route library. See the device guides
    /// in Documentation for the examples behind each notice.
    enum Notice: Hashable {
        /// Waypoints at one place get a single marker between them.
        case oneMarkerForOnePlace
        /// A single-line name and a description that preserves line breaks. Character counts are estimates.
        case pinText(nameCharacters: Int, descriptionLines: Int, charactersPerLine: Int)
        /// Waypoints this many metres or more from the track were seen to be missing, and
        /// nearer ones to arrive.
        case besideTrack(missingFrom: Double)
        /// The notes on the route are not shown.
        case notesNotShown
        /// The FIT course has no field for a waypoint note.
        case noCoursePointNote
        /// A name is cut to so many characters.
        case nameCut(to: Int)
        /// A waypoint at a later pass of a place is put at the first pass.
        case laterVisitMoved
    }

    /// The value of `profile` in gpeeks:settings.
    let id: String
    let title: String
    /// The name where it has to be short: in the name of an exported file, and in a text that
    /// names the device.
    let shortName: String
    /// Whether the profile stands for a GPS device, for which the window says what becomes of
    /// each waypoint on it.
    let isDevice: Bool
    /// What is written as <sym> and <type> for each kind. A kind the device does not have goes
    /// to the nearest of its types.
    let gpxTypes: [WaypointKind: String]
    let timers: Timers
    let notices: [Notice]
    /// The course point type for each kind, for a device that takes a FIT course; nil for one
    /// that takes the GPX file alone.
    var fitTypes: [WaypointKind: FITCourse.PointType]?
    /// The kinds for which the FIT course has no type of their own, and which stand under the
    /// nearest one.
    var fitStandIns: Set<WaypointKind> = []

    /// The extensions of the files an export for the device writes, all under one name.
    var fileExtensions: [String] { fitTypes == nil ? ["gpx"] : ["gpx", "fit"] }

    static func named(_ id: String) -> DeviceProfile? { all.first { $0.id == id } }

    /// The profile chosen last in any file: what a file without one starts from.
    static let key = "deviceProfile"
    /// The key and the names under which versions without profiles kept the device, as a
    /// setting of the app.
    private static let formerKey = "waypointTarget"
    private static let formerNames = ["karoo": hammerheadKaroo, "plain": generic]

    static var lastUsed: DeviceProfile {
        let defaults = UserDefaults.standard
        if let profile = defaults.string(forKey: key).flatMap(named) { return profile }
        // The Karoo where nothing was ever chosen: it is the device that drops a waypoint
        // written with another device's types.
        return defaults.string(forKey: formerKey).flatMap { formerNames[$0] } ?? hammerheadKaroo
    }

    func storeLastUsed(in defaults: UserDefaults = .standard) { defaults.set(id, forKey: Self.key) }

    func gpxType(for kind: WaypointKind) -> String { gpxTypes[kind] ?? "Generic" }
}

/// Which waypoints a file has as <wpt>, where a device finds and shows them. The file keeps the
/// choice with its device profile (FileSettings).
enum WaypointExport: String {
    /// Only the shown ones; the hidden ones are kept in GPeeks' own element in <metadata>.
    case shown
    /// All of them: the hidden ones too, marked as hidden for GPeeks alone.
    case all

    /// The choice made last in any file: what a file without a device profile starts from.
    static let key = "waypointExport"
    static var lastUsed: WaypointExport {
        UserDefaults.standard.string(forKey: key).flatMap(WaypointExport.init(rawValue:)) ?? .shown
    }

    func storeLastUsed(in defaults: UserDefaults = .standard) { defaults.set(rawValue, forKey: Self.key) }

    /// Whether the waypoint is written as a <wpt>.
    func includes(_ waypoint: Waypoint) -> Bool { self == .all || !waypoint.hidden }
}

extension FITCourse {
    /// The course point types that GPeeks writes, by their number in the FIT profile.
    enum PointType: UInt8 {
        case generic = 0
        case summit = 1
        case water = 3
        case food = 4
        case danger = 5
        case uTurn = 23
        case campsite = 27
        case checkpoint = 35
        case shelter = 36
        case toilet = 39
        case store = 48
        case transport = 51
        case lodging = 93

        /// The name of the type in Garmin Connect.
        var title: String {
            switch self {
            case .generic: return "Generic"
            case .summit: return "Summit"
            case .water: return "Water"
            case .food: return "Food"
            case .danger: return "Danger"
            case .uTurn: return "U-Turn"
            case .shelter: return "Shelter"
            case .campsite: return "Campsite"
            case .checkpoint: return "Checkpoint"
            case .toilet: return "Toilet"
            case .store: return "Store"
            case .transport: return "Transport"
            case .lodging: return "Lodging"
            }
        }
    }
}

extension DeviceProfile {
    /// The picture on the profile's card.
    var cardSymbol: String { isDevice ? "iphone.gen1" : "doc.text" }

    /// The Karoo's symbol for each of the types GPeeks writes, as seen in the Hammerhead dashboard.
    func symbol(for type: String) -> String? {
        guard self == .hammerheadKaroo else { return nil }
        switch type {
        case "Food": return "fork.knife"
        case "Water": return "waterbottle.fill"
        case "Lodging": return "bed.double.fill"
        case "Camping": return "tent.fill"
        case "Summit": return "mountain.2.fill"
        case "Danger": return "exclamationmark.triangle.fill"
        case "Parking": return "car.fill"
        default: return "circle.fill"
        }
    }
}
