import SwiftUI

extension DarkSpan {
    /// Dusk and dawn have half the opacity of night on both the map and the profile.
    func color(nightShade: Double) -> Color {
        Color(red: 0.05, green: 0.08, blue: 0.3).opacity(isNight ? nightShade : nightShade / 2)
    }
}

/// The gradient and surface palettes stay the same on every map.
enum TrackColors {
    struct Entry: Equatable {
        /// What lies outside the climbs and descents that are coloured: the track in a
        /// neutral colour.
        let flat: UInt32
        /// Whether text on the flat colour should be white rather than black.
        let flatIsDark: Bool
        /// The whole track when the colours of the gradient are switched off.
        let plain: UInt32
    }

    private static let offWhite: UInt32 = 0xE4E7EA
    private static let blue: UInt32 = 0x2B6FF2
    private static let red: UInt32 = 0xF23340

    static func entry(for kind: MapKind) -> Entry {
        switch kind {
        case .dark, .light, .satellite, .hybrid:
            return Entry(flat: offWhite, flatIsDark: false, plain: red)
        case .osm, .cyclosm:
            // Off-white disappears among the roads on both sets of tiles.
            return Entry(flat: blue, flatIsDark: true, plain: red)
        }
    }
}
