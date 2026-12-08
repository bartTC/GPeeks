import SwiftUI

extension GradePalette {
    /// The fill of the small profiles in the start window: the green of flat ground.
    static let dashboardProfile = Color(red: 0x1F / 255.0, green: 0x9D / 255.0, blue: 0x55 / 255.0).opacity(0.75)
}

/// Colours for gradients. Climbs use the Karoo palette, as in Barberfish; descents use the
/// blues of the Barberfish house palette. Each band starts at its threshold (in per cent)
/// and runs up to the next one.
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

    /// From the steepest descent to the steepest climb.
    static let all: [Band] = [
        Band(threshold: -.infinity, color: Color(hex: 0x104F89), darkBackground: true, label: "−10"),   // navy
        Band(threshold: -10, color: Color(hex: 0x1A74B3), darkBackground: true, label: "−6"),            // blue
        Band(threshold: -6, color: Color(hex: 0x3298C4), darkBackground: true, label: "−2"),             // azure
        Band(threshold: -2, color: Color(hex: 0x8CC6E2), darkBackground: false, label: ""),              // light blue: gentle descent
        Band(threshold: 0, color: Color(hex: 0x1F9D55), darkBackground: true, label: "0"),               // dark green: nearly flat, within a climb
        Band(threshold: 2, color: Color(hex: 0x40D078), darkBackground: false, label: "2"),              // mint green
        Band(threshold: 5, color: Color(hex: 0xF0D800), darkBackground: false, label: "5"),              // yellow
        Band(threshold: 8, color: Color(hex: 0xF08868), darkBackground: false, label: "8"),              // salmon
        Band(threshold: 11, color: Color(hex: 0xF06020), darkBackground: true, label: "11"),             // orange
        Band(threshold: 14, color: Color(hex: 0xD01020), darkBackground: true, label: "14"),             // red
        Band(threshold: 20, color: Color(hex: 0x9020A0), darkBackground: true, label: "20+"),            // purple
    ]

    /// Index into all of the band a gradient falls into.
    static func bandIndex(forGrade grade: Double) -> Int {
        all.lastIndex { grade >= $0.threshold } ?? 0
    }

    static func band(forGrade grade: Double) -> Band { all[bandIndex(forGrade: grade)] }

    /// The band for a whole climb or descent, from its average gradient. A long descent can
    /// average less than 2 %; that band is a light blue, so every descent is some blue.
    static func bandIndex(forAverage grade: Double) -> Int {
        bandIndex(forGrade: grade)
    }

    static func band(forAverage grade: Double) -> Band { all[bandIndex(forAverage: grade)] }

    static func color(forGrade grade: Double) -> Color { band(forGrade: grade).color }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// The palette as a strip, each band labelled with the gradient it starts at.
struct GradeLegend: View {
    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 0) {
                ForEach(GradePalette.all) { band in
                    Text(band.label)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(band.darkBackground ? .white : .black)
                        .frame(width: band.label.isEmpty ? 12 : 25, height: 15)
                        .background(band.color)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            Text("%").font(.caption)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Grade colour scale in percent, from steep descent to steep climb")
    }
}
