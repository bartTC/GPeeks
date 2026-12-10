import Foundation

/// Cumulative stop time for repeated arrival queries. A stop counts strictly after its distance,
/// including hidden waypoints; off-track waypoints have no distance and do not count.
struct PlannedStops {
    private let distances: [Double]
    private let totals: [Double]

    init(_ waypoints: [Waypoint]) {
        let stops = waypoints.compactMap { waypoint -> (Double, Double)? in
            guard let distance = waypoint.distance, let stop = waypoint.stop else { return nil }
            return (distance, stop)
        }.sorted { $0.0 < $1.0 }
        distances = stops.map(\.0)
        var sums = [0.0]
        sums.reserveCapacity(stops.count + 1)
        for (_, stop) in stops { sums.append(sums[sums.count - 1] + stop) }
        totals = sums
    }

    func before(_ distance: Double) -> Double {
        var lower = 0
        var upper = distances.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if distances[middle] < distance { lower = middle + 1 } else { upper = middle }
        }
        return totals[lower]
    }
}
