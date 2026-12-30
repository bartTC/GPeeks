import Foundation

/// Where the sun stands, for telling day from dusk and night along the route.
enum Sun {
    /// The sun's height above the horizon in degrees, at a place and time. Good to about a
    /// tenth of a degree, which is a minute of sunrise time; from the low-precision formulas
    /// of the Astronomical Almanac.
    static func elevation(at date: Date, latitude: Double, longitude: Double) -> Double {
        let rad = Double.pi / 180
        let days = date.timeIntervalSince1970 / 86400 - 10957.5  // since 1 Jan 2000, 12:00 UTC
        let anomaly = (357.529 + 0.98560028 * days) * rad
        let meanLongitude = 280.459 + 0.98564736 * days
        let eclipticLongitude = (meanLongitude + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly)) * rad
        let obliquity = (23.439 - 0.00000036 * days) * rad
        let rightAscension = atan2(cos(obliquity) * sin(eclipticLongitude), cos(eclipticLongitude))
        let declination = asin(sin(obliquity) * sin(eclipticLongitude))
        let siderealHours = 18.697374558 + 24.06570982441908 * days  // at Greenwich
        let hourAngle = (siderealHours * 15 + longitude) * rad - rightAscension
        let lat = latitude * rad
        return asin(sin(lat) * sin(declination) + cos(lat) * cos(declination) * cos(hourAngle)) / rad
    }
}

/// The sun going down or coming up while the athlete is under way, at a stop too: when, and how
/// far along the track the athlete is then.
struct SunEvent: Identifiable {
    let rising: Bool
    let time: Date
    /// Metres from the start of the track.
    let distance: Double
    var id: Date { time }
}

/// A part of the track covered without daylight, given the start time and the time estimate.
struct DarkSpan: Identifiable, Hashable {
    /// Metres from the start of the track.
    let range: ClosedRange<Double>
    /// Night (sun more than 6° below the horizon) rather than dusk or dawn.
    let isNight: Bool
    var id: Double { range.lowerBound }
}
