import Foundation

/// The kind of bike the time estimate assumes: it sets the drag and the rolling resistance.
enum BikeKind: String, CaseIterable, Identifiable {
    case road, gravel, loaded, mountain

    var title: String {
        switch self {
        case .road: return L("Road bike")
        case .gravel: return L("Gravel bike")
        case .loaded: return L("Touring bike / bikepacking")
        case .mountain: return L("Mountain bike")
        }
    }

    var id: String { rawValue }

    /// Drag area in m² (rider and bike, riding position typical for the kind).
    var dragArea: Double { RideModel.dragArea(self) }

    /// On asphalt; see RideModel.surfaceFactor for other surfaces.
    var rollingResistance: Double { RideModel.rollingResistance(self) }
}

/// What counts as a climb. Stored in UserDefaults.
struct ClimbSettings: Equatable {
    static let minGainKey = "climbMinGain"
    static let minGradeKey = "climbMinGrade"
    static let defaultMinGain = 100
    static let defaultMinGrade = 3
    static let gainChoices = [50, 100, 150, 200, 300, 500]
    static let gradeChoices = [1, 2, 3, 4, 5, 6, 8]

    /// Metres of height gain a climb needs at least.
    var minGain: Double
    /// Average gradient in per cent a climb needs at least.
    var minGrade: Double

    static var current: ClimbSettings {
        let d = UserDefaults.standard
        let gain = d.integer(forKey: minGainKey)
        let grade = d.integer(forKey: minGradeKey)
        return ClimbSettings(
            minGain: Double(gain > 0 ? gain : defaultMinGain),
            minGrade: Double(grade > 0 ? grade : defaultMinGrade))
    }
}

/// What the time estimate assumes about rider and bike. Stored in UserDefaults.
struct RideSettings: Equatable {
    static let powerKey = "ridePower"
    static let massKey = "rideMass"
    static let bikeKey = "rideBike"
    static let maxSpeedKey = "rideMaxSpeed"
    static let pauseKey = "ridePauseMinutes"
    static let fatigueKey = "rideFatigue"

    static let defaultPower = 150.0
    static let defaultMass = 90.0
    static let defaultBike = BikeKind.gravel
    static let defaultMaxSpeed = 45.0
    static let defaultPause = 0.0
    static let defaultFatigue = 1.0

    /// Average power while riding, in watts.
    var power: Double
    /// Rider, bike and luggage, in kg.
    var mass: Double
    var bike: BikeKind
    /// Fastest speed the rider lets the bike run downhill, in km/h.
    var maxSpeed: Double
    /// Minutes of stops per hour of riding.
    var pauseMinutes: Double
    /// Per cent of the starting power lost per hour of riding, down to 60 % at most.
    var fatigue: Double
    /// Added to the speed the model gives, in km/h, on every stretch: the rider's own
    /// correction, faster or slower. It belongs to the route and is not remembered for other files.
    var offset = 0.0

    /// Remembers these as the ones used last: what a file without settings of its own starts from.
    func store() {
        let d = UserDefaults.standard
        d.set(power, forKey: Self.powerKey)
        d.set(mass, forKey: Self.massKey)
        d.set(bike.rawValue, forKey: Self.bikeKey)
        d.set(maxSpeed, forKey: Self.maxSpeedKey)
        d.set(pauseMinutes, forKey: Self.pauseKey)
        d.set(fatigue, forKey: Self.fatigueKey)
    }

    /// These with the defaults in place of what cannot be: no power, no weight, no speed.
    var checked: RideSettings {
        RideSettings(
            power: power > 0 ? power : Self.defaultPower, mass: mass > 0 ? mass : Self.defaultMass, bike: bike,
            maxSpeed: maxSpeed > 0 ? maxSpeed : Self.defaultMaxSpeed, pauseMinutes: max(0, pauseMinutes),
            fatigue: max(0, fatigue),
            offset: offset)
    }

    /// The settings last used in any file.
    static var lastUsed: RideSettings {
        let d = UserDefaults.standard
        func positive(_ key: String, _ fallback: Double) -> Double {
            let value = d.double(forKey: key)
            return value > 0 ? value : fallback
        }
        return RideSettings(
            power: positive(powerKey, defaultPower),
            mass: positive(massKey, defaultMass),
            bike: d.string(forKey: bikeKey).flatMap(BikeKind.init) ?? defaultBike,
            maxSpeed: positive(maxSpeedKey, defaultMaxSpeed),
            pauseMinutes: d.object(forKey: pauseKey) == nil ? defaultPause : max(0, d.double(forKey: pauseKey)),
            fatigue: d.object(forKey: fatigueKey) == nil ? defaultFatigue : max(0, d.double(forKey: fatigueKey))
        )
    }
}

/// Riding time along a track, from a simple physical model: on every 100 m stretch the speed
/// is the one at which the rider's power balances gravity, rolling resistance and air drag.
/// The numbers it assumes are in RideModel, and Documentation/time-estimate.md says what they are.
struct TimeEstimate {
    private let step: Double
    /// Seconds of riding up to each stretch boundary; one more entry than there are stretches.
    private let cumulative: [Double]
    private let pauseFactor: Double

    /// surface: what each stretch of the track is made of, where that is known; rougher ground
    /// rolls harder. Without it, or with one that does not fit the track, all is asphalt.
    init?(track: GPXTrack, settings: RideSettings, surface: [SurfaceKind] = []) {
        guard !track.stretches.isEmpty, track.totalDistance > 0 else { return nil }
        step = track.totalDistance / Double(track.stretches.count)
        var seconds = [0.0]
        seconds.reserveCapacity(track.stretches.count + 1)
        let known = surface.count == track.stretches.count
        for (index, stretch) in track.stretches.enumerated() {
            // Power fades with the hours ridden, but not below a share of what the rider started with.
            let remaining = max(RideModel.fatigueFloor, 1 - settings.fatigue / 100 * seconds.last! / 3600)
            let speed = Self.speed(
                grade: stretch.grade, settings: settings, power: settings.power * remaining,
                surface: known ? surface[index] : .unknown)
            seconds.append(seconds.last! + step / speed)
        }
        cumulative = seconds
        pauseFactor = 1 + settings.pauseMinutes / 60
    }

    var ridingTime: Double { cumulative.last ?? 0 }

    /// Seconds of riding from the start to a distance along the track.
    func ridingTime(at distance: Double) -> Double {
        let position = min(Double(cumulative.count - 1), max(0, distance / step))
        let index = min(cumulative.count - 2, Int(position))
        return cumulative[index] + (cumulative[index + 1] - cumulative[index]) * (position - Double(index))
    }

    func ridingTime(in range: ClosedRange<Double>) -> Double {
        ridingTime(at: range.upperBound) - ridingTime(at: range.lowerBound)
    }

    /// Riding time plus the stops from the settings.
    func withPauses(_ riding: Double) -> Double { riding * pauseFactor }

    /// Seconds since the start, stops included, on reaching a distance along the track.
    func elapsedTime(at distance: Double) -> Double { withPauses(ridingTime(at: distance)) }

    /// Speed in m/s on a gradient given in per cent, at the settings' power or the one given.
    static func speed(grade: Double, settings: RideSettings, power: Double? = nil, surface: SurfaceKind = .unknown)
        -> Double
    {
        let slope = grade / 100
        let norm = (1 + slope * slope).squareRoot()
        let drag = 0.5 * RideModel.airDensity * settings.bike.dragArea
        let rolling = settings.bike.rollingResistance * RideModel.surfaceFactor(surface)
        let resist = settings.mass * RideModel.gravity * (slope + rolling) / norm
        let power = (power ?? settings.power) * RideModel.drivetrain

        // drag·v³ + resist·v − power rises through zero exactly once for v > 0.
        var lo = 0.0
        var hi = RideModel.fastest
        for _ in 0..<40 {
            let v = (lo + hi) / 2
            if drag * v * v * v + resist * v - power < 0 { lo = v } else { hi = v }
        }
        // The fastest the rider lets the bike run is a limit for going down only: on the flat
        // and uphill the speed is what the power gives.
        // The rider's own correction comes last, on top of whatever the model and its limits give.
        let offset = settings.offset / 3.6
        guard grade < 0 else { return max(RideModel.slowest, lo + offset) }
        // Nobody lets the bike run freely down a steep road.
        let limit = settings.maxSpeed / 3.6 * (grade < RideModel.steepDescent ? RideModel.steepDescentSpeed : 1)
        return max(RideModel.slowest, min(lo, limit) + offset)
    }
}
