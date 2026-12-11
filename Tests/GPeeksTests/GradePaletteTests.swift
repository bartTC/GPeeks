import Testing

@testable import GPeeks

extension AllTests {
    /// The two scales of colours for gradients, as Documentation/distance-and-climbs.md has them.
    @Suite struct GradePaletteTests {
        /// The gradient at which the band of a gradient begins.
        static func from(_ grade: Double, onFoot: Bool) -> Double {
            GradePalette.all[GradePalette.bandIndex(forGrade: grade, onFoot: onFoot)].threshold
        }

        @Test func onABike() {
            let table: [(grade: Double, from: Double)] = [
                (-25, -.infinity), (-10, -10), (-7, -10), (-6, -6), (-3, -6), (-2, -2), (-0.5, -2), (0, 0),
                (1.9, 0), (2, 2), (5, 5), (8, 8), (11, 11), (13.9, 11), (14, 14), (20, 20), (45, 20),
            ]
            for (grade, from) in table { #expect(Self.from(grade, onFoot: false) == from, "\(grade) %") }
        }

        @Test func onFoot() {
            let table: [(grade: Double, from: Double)] = [
                (-45, -.infinity), (-30, -30), (-25, -30), (-20, -20), (-12, -20), (-10, -10), (-3, -10), (0, 0),
                (4.9, 0), (5, 5), (10, 10), (15, 15), (20, 20), (29, 20), (30, 30), (40, 40), (60, 40),
            ]
            for (grade, from) in table { #expect(Self.from(grade, onFoot: true) == from, "\(grade) %") }
            // The bands on foot come after those of a bike in the one list.
            #expect(GradePalette.bandIndex(forGrade: 0, onFoot: true) >= GradePalette.bike.count)
        }

        @Test func bothScalesHaveTheSameElevenColours() {
            #expect(GradePalette.bike.count == 11)
            #expect(GradePalette.bike.map(\.color) == GradePalette.foot.map(\.color))
        }
    }
}
