import SwiftUI

/// Colours for gradients. Climbs use the Karoo palette, as in Barberfish; descents use the
/// blues of the Barberfish house palette. Each band starts at its threshold (in per cent)
/// and runs up to the next one.
///
/// There are two scales of the same colours. That of a bike is fine between 2 and 14 %, where
/// a road is, and has one blue for all that is steeper down than 10 %. On foot a gradient
/// costs less and paths are steeper, down as well as up, where steep is slow too: its scale
/// runs from −30 to 40 %.
enum GradePalette {
    struct Band: Identifiable {
        let threshold: Double
        let color: Color
        /// Whether text on this colour should be white rather than black.
        let darkBackground: Bool
        /// What the legend prints on the band: the gradient at which it begins, counted from flat.
        let label: String
        var id: Double { threshold }
    }

    private static let navy = Color(hex: 0x104F89)
    private static let blue = Color(hex: 0x1A74B3)
    private static let azure = Color(hex: 0x3298C4)
    private static let lightBlue = Color(hex: 0x8CC6E2)
    private static let darkGreen = Color(hex: 0x1F9D55)
    private static let mintGreen = Color(hex: 0x40D078)
    private static let yellow = Color(hex: 0xF0D800)
    private static let salmon = Color(hex: 0xF08868)
    private static let orange = Color(hex: 0xF06020)
    private static let red = Color(hex: 0xD01020)
    private static let purple = Color(hex: 0x9020A0)

    /// For a bike, from the steepest descent to the steepest climb.
    static let bike: [Band] = [
        Band(threshold: -.infinity, color: navy, darkBackground: true, label: "−10"),
        Band(threshold: -10, color: blue, darkBackground: true, label: "−6"),
        Band(threshold: -6, color: azure, darkBackground: true, label: "−2"),
        // A gentle descent.
        Band(threshold: -2, color: lightBlue, darkBackground: false, label: ""),
        // Nearly flat, within a climb.
        Band(threshold: 0, color: darkGreen, darkBackground: true, label: "0"),
        Band(threshold: 2, color: mintGreen, darkBackground: false, label: "2"),
        Band(threshold: 5, color: yellow, darkBackground: false, label: "5"),
        Band(threshold: 8, color: salmon, darkBackground: false, label: "8"),
        Band(threshold: 11, color: orange, darkBackground: true, label: "11"),
        Band(threshold: 14, color: red, darkBackground: true, label: "14"),
        Band(threshold: 20, color: purple, darkBackground: true, label: "20+"),
    ]

    /// On foot, hiking or running.
    static let foot: [Band] = [
        Band(threshold: -.infinity, color: navy, darkBackground: true, label: "−30"),
        Band(threshold: -30, color: blue, darkBackground: true, label: "−20"),
        Band(threshold: -20, color: azure, darkBackground: true, label: "−10"),
        // Down to 10 % a descent is no slower than the flat.
        Band(threshold: -10, color: lightBlue, darkBackground: false, label: ""),
        Band(threshold: 0, color: darkGreen, darkBackground: true, label: "0"),
        Band(threshold: 5, color: mintGreen, darkBackground: false, label: "5"),
        Band(threshold: 10, color: yellow, darkBackground: false, label: "10"),
        Band(threshold: 15, color: salmon, darkBackground: false, label: "15"),
        Band(threshold: 20, color: orange, darkBackground: true, label: "20"),
        Band(threshold: 30, color: red, darkBackground: true, label: "30"),
        Band(threshold: 40, color: purple, darkBackground: true, label: "40+"),
    ]

    /// Both scales, the bike's first. A band is known by its index into this list, so what
    /// draws a band (the line on the map, the profile) need not know which scale it is of.
    static let all = bike + foot

    static func bands(onFoot: Bool) -> [Band] { onFoot ? foot : bike }

    /// Index into all of the band a gradient falls into, on the scale of a bike or on foot.
    static func bandIndex(forGrade grade: Double, onFoot: Bool = false) -> Int {
        (bands(onFoot: onFoot).lastIndex { grade >= $0.threshold } ?? 0) + (onFoot ? bike.count : 0)
    }

    /// The band for a whole climb or descent, from its average gradient. A long descent can
    /// average very little; that band is a light blue, so every descent is some blue.
    static func band(for climb: Climb) -> Band { all[bandIndex(forGrade: climb.averageGrade, onFoot: climb.onFoot)] }
}

extension GradePalette {
    /// The fill of the small profiles in the start window: the green of flat ground.
    static let dashboardProfile = Color(red: 0x1F / 255.0, green: 0x9D / 255.0, blue: 0x55 / 255.0).opacity(0.75)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}

/// The palette as a strip, each band labelled with the gradient it starts at.
struct GradeLegend: View {
    /// The scale of a route on foot, in place of that of a bike.
    var onFoot = false

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 0) {
                ForEach(GradePalette.bands(onFoot: onFoot)) { band in
                    Text(band.label)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(band.darkBackground ? .white : .black)
                        .frame(width: band.label.isEmpty ? 12 : 25, height: 15)
                        .background(band.color)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(verbatim: "%").font(.caption)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Grade colour scale in percent, from steep descent to steep climb")
    }
}
