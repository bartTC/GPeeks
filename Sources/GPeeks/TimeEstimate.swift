import Foundation

/// What a route is for. It says which model the time estimate uses, which settings that model
/// has, and what time in motion is called.
enum Sport: String, CaseIterable, Identifiable {
    case cycling, hiking, running

    /// The sport last set in any file: what a file without settings of its own starts from.
    static let key = "sport"
    static var lastUsed: Sport { UserDefaults.standard.string(forKey: key).flatMap(Sport.init) ?? .cycling }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cycling: return L("Cycling")
        case .hiking: return L("Hiking")
        case .running: return L("Running")
        }
    }

    /// Hiking and running share a model and its settings (FootSettings), each with numbers of its own.
    var onFoot: Bool { self != .cycling }

    /// What time in motion, without breaks and stops, is called.
    var movingTime: String {
        switch self {
        case .cycling: return L("Riding time")
        case .hiking: return L("Walking time")
        case .running: return L("Running time")
        }
    }

    var movingTimeAtNight: String {
        switch self {
        case .cycling: return L("Riding time at night")
        case .hiking: return L("Walking time at night")
        case .running: return L("Running time at night")
        }
    }

    /// Where the numbers behind the estimated time are set.
    var estimateHelp: String {
        switch self {
        case .cycling:
            return L(
                "Estimated riding time. Power, weight, bike, breaks and fatigue are set under “Route” in the side panel."
            )
        case .hiking:
            return L("Estimated walking time. Speed, breaks and fatigue are set under “Route” in the side panel.")
        case .running:
            return L("Estimated running time. Speed, breaks and fatigue are set under “Route” in the side panel.")
        }
    }
}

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

/// What counts as a climb. Stored in UserDefaults, once for a bike and once for routes on
/// foot, where a gradient that is a climb on a bike is hardly noticed.
struct ClimbSettings: Equatable {
    static let minGainKey = "climbMinGain"
    static let minGradeKey = "climbMinGrade"
    static let footMinGainKey = "footClimbMinGain"
    static let footMinGradeKey = "footClimbMinGrade"
    static let defaultMinGain = 100
    static let defaultMinGrade = 3
    static let defaultFootMinGrade = 5
    static let gainChoices = [50, 100, 150, 200, 300, 500]
    static let gradeChoices = [1, 2, 3, 4, 5, 6, 8]
    static let footGradeChoices = [3, 5, 8, 10, 12, 15, 20]

    /// Metres of height gain a climb needs at least.
    var minGain: Double
    /// Average gradient in per cent a climb needs at least.
    var minGrade: Double

    static func current(onFoot: Bool) -> ClimbSettings {
        let d = UserDefaults.standard
        let gain = d.integer(forKey: onFoot ? footMinGainKey : minGainKey)
        let grade = d.integer(forKey: onFoot ? footMinGradeKey : minGradeKey)
        return ClimbSettings(
            minGain: Double(gain > 0 ? gain : defaultMinGain),
            minGrade: Double(grade > 0 ? grade : (onFoot ? defaultFootMinGrade : defaultMinGrade)))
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

/// What the time estimate assumes about someone on foot, hiking or running. Stored in
/// UserDefaults for each of the two sports by itself.
struct FootSettings: Equatable {
    static func paceKey(_ sport: Sport) -> String { sport.rawValue + "Pace" }
    static func pauseKey(_ sport: Sport) -> String { sport.rawValue + "PauseMinutes" }
    static func fatigueKey(_ sport: Sport) -> String { sport.rawValue + "Fatigue" }
    static func climbRateKey(_ sport: Sport) -> String { sport.rawValue + "ClimbRate" }

    /// km/h on the flat: a hiker with a pack, a runner over a long distance.
    static func defaultPace(_ sport: Sport) -> Double { sport == .running ? 10 : 4.5 }
    /// Metres of height an hour: for hiking the figure of the rule on signposts (DIN 33466).
    static func defaultClimbRate(_ sport: Sport) -> Double { sport == .running ? 600 : 300 }
    static let defaultPause = 0.0
    static let defaultFatigue = 1.0

    /// Speed on flat, firm ground, in km/h.
    var pace: Double
    /// The most height gained in an hour, in metres: uphill nobody is faster than this allows,
    /// whatever the model gives for the gradient.
    var climbRate: Double
    /// Minutes of stops per hour on the way.
    var pauseMinutes: Double
    /// Per cent of the starting speed lost per hour on the way, down to 60 % at most.
    var fatigue: Double
    /// Added to the speed the model gives, in km/h, on every stretch. It belongs to the route
    /// and is not remembered for other files.
    var offset = 0.0

    /// Remembers these as the ones used last for the sport.
    func store(for sport: Sport) {
        let d = UserDefaults.standard
        d.set(pace, forKey: Self.paceKey(sport))
        d.set(climbRate, forKey: Self.climbRateKey(sport))
        d.set(pauseMinutes, forKey: Self.pauseKey(sport))
        d.set(fatigue, forKey: Self.fatigueKey(sport))
    }

    /// These with the defaults in place of what cannot be: no speed, no height in an hour.
    func checked(for sport: Sport) -> FootSettings {
        FootSettings(
            pace: pace > 0 ? pace : Self.defaultPace(sport),
            climbRate: climbRate > 0 ? climbRate : Self.defaultClimbRate(sport), pauseMinutes: max(0, pauseMinutes),
            fatigue: max(0, fatigue), offset: offset)
    }

    /// The settings last used for the sport in any file.
    static func lastUsed(_ sport: Sport) -> FootSettings {
        let d = UserDefaults.standard
        func number(_ key: String, _ fallback: Double) -> Double {
            d.object(forKey: key) == nil ? fallback : max(0, d.double(forKey: key))
        }
        let pace = d.double(forKey: paceKey(sport))
        let climbRate = d.double(forKey: climbRateKey(sport))
        return FootSettings(
            pace: pace > 0 ? pace : defaultPace(sport),
            climbRate: climbRate > 0 ? climbRate : defaultClimbRate(sport),
            pauseMinutes: number(pauseKey(sport), defaultPause),
            fatigue: number(fatigueKey(sport), defaultFatigue))
    }
}

/// What the time estimate runs on: the settings of the route's sport, checked.
enum PaceSettings: Equatable {
    case cycling(RideSettings)
    case onFoot(FootSettings)

    var pauseMinutes: Double {
        switch self {
        case .cycling(let ride): return ride.pauseMinutes
        case .onFoot(let foot): return foot.pauseMinutes
        }
    }

    /// m/s on flat ground as the settings say it, before any correction; on a bike what the
    /// model gives there.
    var flatSpeed: Double {
        switch self {
        case .cycling(let ride): return TimeEstimate.speed(grade: 0, settings: ride)
        case .onFoot(let foot): return foot.pace / 3.6
        }
    }
}

/// Time in motion along a track, called moving time in the code whatever the sport.
///
/// On a bike it comes from a simple physical model: on every 100 m stretch the speed
/// is the one at which the rider's power balances gravity, rolling resistance and air drag.
/// On foot the speed is the one on the flat, which the settings say, times a factor for the
/// gradient and one for the surface, and uphill no more than the height gained in an hour allows.
/// The numbers it assumes are in RideModel and FootModel, and Documentation/time-estimate.md
/// says what they are.
struct TimeEstimate {
    private let step: Double
    /// Seconds in motion up to each stretch boundary; one more entry than there are stretches.
    private let cumulative: [Double]
    private let pauseFactor: Double

    /// surface: what each stretch of the track is made of, where that is known; rougher ground
    /// rolls harder. Without it, or with one that does not fit the track, all is asphalt.
    init?(track: GPXTrack, settings: RideSettings, surface: [SurfaceKind]? = nil) {
        self.init(track: track, settings: .cycling(settings), surface: surface)
    }

    init?(track: GPXTrack, settings: PaceSettings, surface: [SurfaceKind]? = nil) {
        guard !track.stretches.isEmpty, track.totalDistance > 0 else { return nil }
        step = track.totalDistance / Double(track.stretches.count)
        var seconds = [0.0]
        seconds.reserveCapacity(track.stretches.count + 1)
        // An explicitly empty list previews a removal before the next save.
        let surface = surface ?? track.savedSurface
        let known = surface.count == track.stretches.count
        for (index, stretch) in track.stretches.enumerated() {
            let hours = seconds.last! / 3600
            let ground = known ? surface[index] : .unknown
            let speed: Double
            switch settings {
            case .cycling(let ride):
                // Power fades with the hours ridden, but not below a share of what the rider started with.
                let remaining = max(RideModel.fatigueFloor, 1 - ride.fatigue / 100 * hours)
                speed = Self.speed(grade: stretch.grade, settings: ride, power: ride.power * remaining, surface: ground)
            case .onFoot(let foot):
                // On foot it is the speed itself that fades.
                let remaining = max(FootModel.fatigueFloor, 1 - foot.fatigue / 100 * hours)
                speed = Self.speed(grade: stretch.grade, settings: foot, share: remaining, surface: ground)
            }
            seconds.append(seconds.last! + step / speed)
        }
        cumulative = seconds
        pauseFactor = 1 + settings.pauseMinutes / 60
    }

    var movingTime: Double { cumulative.last ?? 0 }

    /// Seconds in motion from the start to a distance along the track.
    func movingTime(at distance: Double) -> Double {
        let position = min(Double(cumulative.count - 1), max(0, distance / step))
        let index = min(cumulative.count - 2, Int(position))
        return cumulative[index] + (cumulative[index + 1] - cumulative[index]) * (position - Double(index))
    }

    func movingTime(in range: ClosedRange<Double>) -> Double {
        movingTime(at: range.upperBound) - movingTime(at: range.lowerBound)
    }

    /// Moving time plus the stops from the settings.
    func withPauses(_ moving: Double) -> Double { moving * pauseFactor }

    /// Seconds since the start, stops included, on reaching a distance along the track.
    func elapsedTime(at distance: Double) -> Double { withPauses(movingTime(at: distance)) }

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

    /// Speed in m/s on foot on a gradient given in per cent. share: what fatigue has left of
    /// the speed on the flat.
    static func speed(grade: Double, settings: FootSettings, share: Double = 1, surface: SurfaceKind = .unknown)
        -> Double
    {
        var model = settings.pace / 3.6 * share * FootModel.gradientFactor(grade) * FootModel.surfaceFactor(surface)
        // Uphill the height gained in an hour has a limit, which fades as the speed does: the
        // curve alone climbs faster on steep ground than anybody does.
        if grade > 0, settings.climbRate > 0 {
            model = min(model, settings.climbRate / 3600 * share / (grade / 100))
        }
        // The walker's own correction comes last, as on the bike.
        return max(FootModel.slowest, model + settings.offset / 3.6)
    }

    /// Speed in m/s on a gradient given in per cent, fresh and on ground that is not known.
    static func speed(grade: Double, settings: PaceSettings) -> Double {
        switch settings {
        case .cycling(let ride): return speed(grade: grade, settings: ride)
        case .onFoot(let foot): return speed(grade: grade, settings: foot)
        }
    }
}
