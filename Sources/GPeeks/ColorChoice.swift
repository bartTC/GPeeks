/// What the colours of the track and of the profile show, as the settings of the app hold it,
/// and what a choice in the Display panel makes of them. Only ever one of gradient and surface.
/// The gradient with neither climbs nor descents coloured would colour nothing: that is no
/// colours at all, so that the panel never says Grade over a track without colours.
struct ColorChoice: Equatable {
    enum Mode: Hashable {
        case none, grade, surface
    }

    var byGrade = true
    var surface = false
    var climbs = true
    var descents = false

    /// A track without heights has no gradient to colour.
    func mode(hasElevation: Bool) -> Mode {
        surface ? .surface : (byGrade && hasElevation && (climbs || descents) ? .grade : .none)
    }

    /// Grade colours what was coloured last, and the climbs where that was nothing.
    mutating func choose(_ mode: Mode) {
        byGrade = mode == .grade
        surface = mode == .surface
        if mode == .grade, !climbs, !descents { climbs = true }
    }

    mutating func color(climbs on: Bool) {
        climbs = on
        if !climbs, !descents { byGrade = false }
    }

    mutating func color(descents on: Bool) {
        descents = on
        if !climbs, !descents { byGrade = false }
    }
}
