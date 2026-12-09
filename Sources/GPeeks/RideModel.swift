import Foundation

/// Every number the time estimate assumes, in one place. What they mean, where they come from
/// and how sure they are is in Documentation/time-estimate.md; a number changed here is to be changed
/// there, and in Contrib/Skills/gpeeks-waypoints/set_settings.py, which has the model once more.
///
/// None of them is a measured or official value: they are common figures for a rider on that
/// kind of bike, and for the surfaces estimates of this app.
enum RideModel {
    /// m/s².
    static let gravity = 9.81
    /// kg/m³, air at about 20 °C near sea level.
    static let airDensity = 1.2
    /// The share of the rider's power that reaches the wheel.
    static let drivetrain = 0.97
    /// Power fades with the hours ridden (RideSettings.fatigue), but not below this share of
    /// what the rider started with.
    static let fatigueFloor = 0.6
    /// Downhill beyond this gradient in per cent the rider brakes harder ...
    static let steepDescent = -8.0
    /// ... and lets the bike run only this share of the fastest speed of the settings.
    static let steepDescentSpeed = 0.7
    /// m/s; nobody is slower than pushing the bike, 3.6 km/h.
    static let slowest = 1.0
    /// m/s; the upper end of where the speed is looked for, 144 km/h.
    static let fastest = 40.0

    /// Drag area in m² (rider and bike, in the riding position typical for the kind).
    static func dragArea(_ bike: BikeKind) -> Double {
        switch bike {
        case .road: return 0.32
        case .gravel: return 0.38
        case .loaded: return 0.50
        case .mountain: return 0.48
        }
    }

    /// Coefficient of rolling resistance of the kind's tyres on asphalt.
    static func rollingResistance(_ bike: BikeKind) -> Double {
        switch bike {
        case .road: return 0.005
        case .gravel: return 0.007
        case .loaded: return 0.008
        case .mountain: return 0.012
        }
    }

    /// What the surface makes of the rolling resistance: the factor it is multiplied by.
    /// Unknown counts as asphalt, so a track without surface data is estimated as before.
    static func surfaceFactor(_ surface: SurfaceKind) -> Double {
        switch surface {
        case .asphalt, .unknown: return 1.0
        case .compacted: return 1.3
        case .gravel: return 1.7
        case .cobbles: return 1.8
        case .natural: return 2.5
        }
    }
}
