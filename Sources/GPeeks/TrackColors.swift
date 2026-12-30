import SwiftUI

extension DarkSpan {
    /// Dusk and dawn have half the opacity of night on both the map and the profile.
    func color(nightShade: Double) -> Color {
        Color(red: 0.05, green: 0.08, blue: 0.3).opacity(isNight ? nightShade : nightShade / 2)
    }
}

/// The colours of the track that depend on what lies under it: one entry for each kind of map,
/// in light and in dark mode. This is the one place to tune them.
///
/// The colours of the gradient are the same on every map and stand in GradePalette; those of
/// the surface in SurfaceKind.
enum TrackColors {
    struct Entry {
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

    //                                    flat        text on it        plain
    private static let table: [MapKind: (light: Entry, dark: Entry)] = [
        // Apple's map follows the system's appearance.
        .standard: (
            light: Entry(flat: offWhite, flatIsDark: false, plain: red),
            dark: Entry(flat: offWhite, flatIsDark: false, plain: red)
        ),
        // Aerial pictures look the same in both modes.
        .satellite: (
            light: Entry(flat: offWhite, flatIsDark: false, plain: red),
            dark: Entry(flat: offWhite, flatIsDark: false, plain: red)
        ),
        .hybrid: (
            light: Entry(flat: offWhite, flatIsDark: false, plain: red),
            dark: Entry(flat: offWhite, flatIsDark: false, plain: red)
        ),
        // The tiles of OpenStreetMap are light in both modes; off-white is lost among their roads,
        // and anthracite made a heavy black line. Blue is what routes on these maps usually have.
        .osm: (
            light: Entry(flat: blue, flatIsDark: true, plain: red),
            dark: Entry(flat: blue, flatIsDark: true, plain: red)
        ),
        .cyclosm: (
            light: Entry(flat: blue, flatIsDark: true, plain: red),
            dark: Entry(flat: blue, flatIsDark: true, plain: red)
        ),
    ]

    static func entry(for kind: MapKind, dark: Bool) -> Entry {
        let pair = table[kind] ?? table[.standard]!
        return dark ? pair.dark : pair.light
    }
}
