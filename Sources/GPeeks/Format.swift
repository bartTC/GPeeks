import Foundation

/// The text in the user's language: English as written here, or its translation from the
/// app's Localizable.strings.
func L(_ english: String) -> String {
    NSLocalizedString(english, comment: "")
}

/// Number formatting for the interface, in the user's locale.
enum Format {
    static func km(_ metres: Double, digits: Int = 1) -> String {
        (metres / 1000).formatted(.number.precision(.fractionLength(digits))) + " km"
    }

    /// A whole number with the thousands separator of the user's system settings.
    static func whole(_ value: Double) -> String {
        value.rounded().formatted(.number.precision(.fractionLength(0)))
    }

    static func metres(_ value: Double) -> String { whole(value) + " m" }

    /// Metres of climbing; German has a unit of its own for them ("Hm").
    static func gain(_ value: Double) -> String {
        whole(value) + " " + NSLocalizedString("gain.unit", value: "m", comment: "unit of metres climbed")
    }

    static func percent(_ value: Double, signed: Bool = false) -> String {
        let number = abs(value).formatted(.number.precision(.fractionLength(1)))
        let sign = value < -0.05 ? "−" : (signed && value > 0.05 ? "+" : "")
        return sign + number + " %"
    }

    /// The time zone of the track on show: times of day are those at the event, not those of
    /// the Mac, which may stand elsewhere.
    static var timeZone = TimeZone.current

    static var calendar: Calendar {
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        return calendar
    }

    private static func style(_ style: Date.FormatStyle) -> Date.FormatStyle {
        var style = style
        style.timeZone = timeZone
        return style
    }

    /// Weekday and time of day, e.g. "So. 03:12", in the track's time zone.
    static func clock(_ date: Date) -> String {
        date.formatted(style(.dateTime.weekday(.abbreviated).hour().minute()))
    }

    /// Time of day alone, e.g. "03:12".
    static func time(_ date: Date) -> String {
        date.formatted(style(.dateTime.hour().minute()))
    }

    static func weekday(_ date: Date) -> String {
        date.formatted(style(.dateTime.weekday(.abbreviated)))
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
