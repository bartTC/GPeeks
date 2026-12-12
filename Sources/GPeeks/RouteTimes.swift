import Foundation

/// When the athlete is where along a route, for one set of settings: the time estimate, the
/// start, the planned stops of the waypoints, and the parts covered in the dark. The window has
/// those of the file's settings (ViewerModel.times); an assistant asks what they would be with
/// others (MCPTools, estimate_with). The calculation owns no window state.
struct RouteTimes {
    let estimate: TimeEstimate
    /// The planned start; without one there are no times of day and no night.
    let start: Date?
    let waypoints: [Waypoint]
    let darkSpans: [DarkSpan]
    let sunEvents: [SunEvent]

    /// Seconds spent at the planned stops of the waypoints in a part of the track. A stop
    /// counts from its waypoint on, not at it: arriving there, it is still to come.
    static func stopTime(of waypoints: [Waypoint], from lower: Double = -.infinity, before upper: Double) -> Double {
        waypoints.reduce(0) { sum, waypoint in
            guard let distance = waypoint.distance, let stop = waypoint.stop, distance >= lower, distance < upper else {
                return sum
            }
            return sum + stop
        }
    }

    func stopTime(from lower: Double = -.infinity, before upper: Double) -> Double {
        Self.stopTime(of: waypoints, from: lower, before: upper)
    }

    /// Seconds from the start to reaching a distance: moving, breaks and planned stops.
    func elapsed(at distance: Double) -> Double {
        estimate.elapsedTime(at: distance) + stopTime(before: distance)
    }

    /// Time of day on reaching a distance along the track; nil without a start time.
    func clockTime(at distance: Double) -> Date? {
        start?.addingTimeInterval(elapsed(at: distance))
    }

    /// How much time the estimate leaves before a cut-off at a distance (negative: too late),
    /// and how that is to be read. Tight is a reserve under a tenth of the time on the road until
    /// there, so being a tenth slower than planned would miss it; never less than 15 minutes.
    func reserve(before cutoff: Date?, at distance: Double?) -> (seconds: Double, state: CutoffState)? {
        guard let cutoff, let distance, let arrival = clockTime(at: distance) else { return nil }
        let reserve = cutoff.timeIntervalSince(arrival)
        if reserve < 0 { return (reserve, .late) }
        return (reserve, reserve < max(900, elapsed(at: distance) * 0.1) ? .tight : .ok)
    }

    /// Seconds in motion at night within a part of the track.
    func nightMovingTime(in range: ClosedRange<Double>) -> Double {
        darkSpans.filter(\.isNight).reduce(0) { sum, span in
            let lower = max(range.lowerBound, span.range.lowerBound)
            let upper = min(range.upperBound, span.range.upperBound)
            return upper > lower ? sum + estimate.movingTime(in: lower...upper) : sum
        }
    }
}
