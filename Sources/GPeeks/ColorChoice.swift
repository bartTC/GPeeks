/// What the colours of the track and of the profile show, as the settings of the app hold it,
/// and what a switch in the Display panel makes of them. Three switches say it, with no choice
/// above them: climbs, descents, surface. Only ever one of gradient and surface, so the surface
/// switched on switches both of the gradient off, and either of those the surface. All three
/// off is no colours.
struct ColorChoice: Equatable {
    enum Mode: Hashable {
        case none, grade, surface
    }

    var surface = false
    var climbs = true
    var descents = false

    /// What the switches of the gradient show: the surface comes first, should the settings
    /// ever say both.
    var climbsColoured: Bool { !surface && climbs }
    var descentsColoured: Bool { !surface && descents }

    /// A track without heights has no gradient to colour.
    func mode(hasElevation: Bool) -> Mode {
        surface ? .surface : (hasElevation && (climbs || descents) ? .grade : .none)
    }

    mutating func color(climbs on: Bool) {
        (climbs, descents) = (on, descentsColoured)
        if on { surface = false }
    }

    mutating func color(descents on: Bool) {
        (climbs, descents) = (climbsColoured, on)
        if on { surface = false }
    }

    /// Switched off again, the surface leaves no colours: the gradient does not come back by
    /// itself, with a switch that moves without being touched.
    mutating func color(surface on: Bool) {
        surface = on
        if on { (climbs, descents) = (false, false) }
    }
}
