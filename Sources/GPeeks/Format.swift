import Foundation

/// The text in the user's language: English as written here, or its translation from the
/// app's Localizable.strings. A `LocalizationValue`, not a `String`, so that the compiler
/// lists every text given to it, as it lists those of SwiftUI (`just mac translation check`).
func L(_ english: String.LocalizationValue) -> String {
    String(localized: english)
}

/// Kilometres and metres, or miles and feet. Chosen in the settings; until then it is what
/// the region of the system uses. Everything is kept and calculated in metres: the units
/// only say how a number is shown.
enum Units: String, CaseIterable, Identifiable {
    case metric, imperial

    static let key = "units"
    static var current: Units {
        UserDefaults.standard.string(forKey: key).flatMap(Units.init(rawValue:))
            ?? (Locale.current.measurementSystem == .metric ? .metric : .imperial)
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .metric: return L("Metric (km, m)")
        case .imperial: return L("Imperial (mi, ft)")
        }
    }

    /// Metres in a kilometre or in a mile.
    var distance: Double { self == .metric ? 1000 : 1609.344 }
    var distanceName: String { self == .metric ? "km" : "mi" }
    /// Metres in a metre or in a foot.
    var height: Double { self == .metric ? 1 : 0.3048 }
    var heightName: String { self == .metric ? "m" : "ft" }
    var speedName: String { self == .metric ? "km/h" : "mph" }
}

/// Number formatting for the interface, in the user's locale and units.
enum Format {
    /// How numbers and days are written: as the user's system has it. A test sets its own, so
    /// that what it expects is the same on every Mac.
    static var locale = Locale.current

    /// A distance given in metres, in kilometres or miles.
    static func km(_ metres: Double, digits: Int = 1) -> String {
        let units = Units.current
        return (metres / units.distance).formatted(.number.precision(.fractionLength(digits)).locale(locale)) + " "
            + units.distanceName
    }

    /// A place along the track: "km 12.3" or "mi 7.6".
    static func position(_ metres: Double) -> String {
        let units = Units.current
        return units.distanceName + " "
            + (metres / units.distance).formatted(.number.precision(.fractionLength(1)).locale(locale))
    }

    /// A height given in metres as a number of metres or feet, without the unit.
    static func height(_ metres: Double) -> String { whole(metres / Units.current.height) }

    /// A speed given in metres per second.
    static func speed(_ metresPerSecond: Double) -> String {
        let units = Units.current
        return (metresPerSecond * 3600 / units.distance).formatted(.number.precision(.fractionLength(1)).locale(locale))
            + " "
            + units.speedName
    }

    /// A speed given in metres per second as the time a kilometre or a mile takes: "6:40 min/km".
    static func pace(_ metresPerSecond: Double) -> String {
        let units = Units.current
        guard metresPerSecond > 0 else { return "–" }
        return paceText(units.distance / metresPerSecond) + " min/" + units.distanceName
    }

    /// The seconds a kilometre or a mile takes as minutes and seconds: "6:40".
    static func paceText(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        return "\(whole / 60):" + String(format: "%02d", whole % 60)
    }

    /// What a typed pace means in seconds: "5:30" is minutes and seconds, a number alone is
    /// minutes ("6", "5,5"). Nil for anything else, and for no time at all.
    static func paceSeconds(_ typed: String) -> Double? {
        let text = typed.trimmingCharacters(in: .whitespaces)
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2, let minutes = Int(parts[0]), let seconds = Int(parts[1]), minutes >= 0,
            (0..<60).contains(seconds), minutes + seconds > 0
        {
            return Double(minutes * 60 + seconds)
        }
        guard parts.count == 1, let minutes = Double(text.replacingOccurrences(of: ",", with: ".")), minutes > 0
        else { return nil }
        return (minutes * 60).rounded()
    }

    /// A whole number with the thousands separator of the user's system settings.
    static func whole(_ value: Double) -> String {
        value.rounded().formatted(.number.precision(.fractionLength(0)).locale(locale))
    }

    /// A height given in metres, in metres or feet.
    static func metres(_ value: Double) -> String { height(value) + " " + Units.current.heightName }

    /// Metres of climbing; German has a unit of its own for them ("Hm"). In feet they are feet.
    static func gain(_ value: Double) -> String {
        guard Units.current == .metric else { return metres(value) }
        return whole(value) + " " + NSLocalizedString("gain.unit", value: "m", comment: "unit of metres climbed")
    }

    static func percent(_ value: Double, signed: Bool = false) -> String {
        let number = abs(value).formatted(.number.precision(.fractionLength(1)).locale(locale))
        let sign = value < -0.05 ? "−" : (signed && value > 0.05 ? "+" : "")
        return sign + number + " %"
    }

    /// The time zone of the file that is being written (set by whoever writes): times of day
    /// are those at the event, not those of the Mac, which may stand elsewhere. Each window
    /// has a track and a time zone of its own, so what is shown takes the zone as "in:"
    /// (ViewerModel.clock and its like).
    static var timeZone = TimeZone.current

    static func calendar(in zone: TimeZone) -> Calendar {
        var calendar = Calendar.current
        calendar.timeZone = zone
        return calendar
    }

    private static func style(_ style: Date.FormatStyle, _ zone: TimeZone) -> Date.FormatStyle {
        var style = style
        style.timeZone = zone
        style.locale = locale
        return style
    }

    /// How far a zone is from UTC at a moment, summer time included: "UTC−5", "UTC+5:30", "UTC".
    static func offset(of zone: TimeZone, at date: Date) -> String {
        let minutes = zone.secondsFromGMT(for: date) / 60
        guard minutes != 0 else { return "UTC" }
        let hours = abs(minutes) / 60
        let rest = abs(minutes) % 60
        return "UTC" + (minutes < 0 ? "−" : "+") + String(hours) + (rest == 0 ? "" : String(format: ":%02d", rest))
    }

    /// Weekday and time of day, e.g. "Sun 03:12", in the track's time zone.
    static func clock(_ date: Date, in zone: TimeZone = timeZone) -> String {
        date.formatted(style(.dateTime.weekday(.abbreviated).hour().minute(), zone))
    }

    /// Weekday, date and time of day, e.g. "Sun 13 Dec, 09:00".
    static func dateAndClock(_ date: Date, in zone: TimeZone) -> String {
        date.formatted(style(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute(), zone))
    }

    /// Time of day alone, e.g. "03:12".
    static func time(_ date: Date, in zone: TimeZone) -> String {
        date.formatted(style(.dateTime.hour().minute(), zone))
    }

    static func weekday(_ date: Date, in zone: TimeZone) -> String {
        date.formatted(style(.dateTime.weekday(.abbreviated), zone))
    }

    /// A planned stop: minutes below an hour, else hours and minutes.
    static func stop(_ seconds: Double) -> String {
        seconds < 3600 ? "\(Int((seconds / 60).rounded())) min" : duration(seconds)
    }

    /// Hours and minutes, e.g. "9:42 h".
    static func duration(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded())
        return "\(minutes / 60):" + String(format: "%02d", minutes % 60) + " h"
    }
}
