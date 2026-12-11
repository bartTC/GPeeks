import Foundation

/// Daylight spans and sun crossings for a route plan. The calculation owns no window state.
struct DaylightPlan {
    let darkSpans: [DarkSpan]
    let sunEvents: [SunEvent]

    init(track: GPXTrack, estimate: TimeEstimate, startDate: Date, waypoints: [Waypoint]) {
        guard !track.stretches.isEmpty else {
            darkSpans = []
            sunEvents = []
            return
        }
        let stops = PlannedStops(waypoints)
        let step = track.totalDistance / Double(track.stretches.count)
        var spans: [DarkSpan] = []
        for index in track.stretches.indices {
            let middle = (Double(index) + 0.5) * step
            let place = track.coordinate(at: middle)
            let time = startDate.addingTimeInterval(estimate.elapsedTime(at: middle) + stops.before(middle))
            let height = Sun.elevation(at: time, latitude: place.latitude, longitude: place.longitude)
            guard height < -0.833 else { continue }  // sun's upper edge below the horizon
            let isNight = height < -6  // end of civil twilight
            let from = Double(index) * step
            let to = Double(index + 1) * step
            if let last = spans.last, last.isNight == isNight, abs(last.range.upperBound - from) < 1 {
                spans[spans.count - 1] = DarkSpan(range: last.range.lowerBound...to, isNight: isNight)
            } else {
                spans.append(DarkSpan(range: from...to, isNight: isNight))
            }
        }
        darkSpans = spans

        // Sunsets and sunrises: where the sun's upper edge passes the horizon along the athlete's
        // way through place and time. Looked at every five minutes at least, so that a night
        // slept through at a stop has its sunset and its sunrise.
        var events: [SunEvent] = []
        func moment(_ distance: Double) -> Date {
            startDate.addingTimeInterval(estimate.elapsedTime(at: distance) + stops.before(distance))
        }
        func sun(_ time: Date, _ distance: Double) -> Double {
            let place = track.coordinate(at: distance)
            return Sun.elevation(at: time, latitude: place.latitude, longitude: place.longitude) + 0.833
        }
        var lastTime = startDate
        var lastDistance = 0.0
        var lastHeight = sun(lastTime, 0)
        for index in 1...track.stretches.count {
            let distance = Double(index) * step
            let arrival = moment(distance)
            let parts = max(1, Int((arrival.timeIntervalSince(lastTime) / 300).rounded(.up)))
            for part in 1...parts {
                // Riding, the place moves with the time; in a stop, which is where a step takes long, it hardly does.
                let share = Double(part) / Double(parts)
                let time = lastTime.addingTimeInterval(arrival.timeIntervalSince(lastTime) * share)
                let place = lastDistance + (distance - lastDistance) * share
                let height = sun(time, place)
                if (height < 0) != (lastHeight < 0), height != lastHeight {
                    let before = time.addingTimeInterval(-arrival.timeIntervalSince(lastTime) / Double(parts))
                    let crossing = before.addingTimeInterval(
                        time.timeIntervalSince(before) * lastHeight / (lastHeight - height))
                    events.append(SunEvent(rising: height >= 0, time: crossing, distance: place))
                }
                lastHeight = height
            }
            lastTime = arrival
            lastDistance = distance
        }
        sunEvents = events
    }
}
