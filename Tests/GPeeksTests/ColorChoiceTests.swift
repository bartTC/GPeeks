import Testing

@testable import GPeeks

extension AllTests {
    /// What the colours of the track show, and what a choice in the Display panel makes of the
    /// settings: one of gradient and surface, and never the gradient with nothing coloured.
    @Suite struct ColorChoiceTests {
        /// As the app starts out: the gradient, on the climbs alone.
        @Test func asItStartsOut() {
            let choice = ColorChoice()
            #expect(choice.mode(hasElevation: true) == .grade)
            #expect(choice.climbs)
            #expect(!choice.descents)
        }

        /// A track without heights has no gradient: the same settings show no colours there, and
        /// the surface as on any other track.
        @Test func withoutHeights() {
            var choice = ColorChoice()
            #expect(choice.mode(hasElevation: false) == .none)
            choice.choose(.surface)
            #expect(choice.mode(hasElevation: false) == .surface)
        }

        /// Only ever one of the two: the surface takes the place of the gradient and gives it
        /// back, and what was coloured by the gradient is still so afterwards.
        @Test func oneOfGradientAndSurface() {
            var choice = ColorChoice(byGrade: true, surface: false, climbs: true, descents: true)
            choice.choose(.surface)
            #expect(choice.mode(hasElevation: true) == .surface)
            #expect(!choice.byGrade)
            choice.choose(.grade)
            #expect(choice.mode(hasElevation: true) == .grade)
            #expect(!choice.surface)
            #expect(choice.climbs)
            #expect(choice.descents)
            choice.choose(.none)
            #expect(choice.mode(hasElevation: true) == .none)
            #expect(choice == ColorChoice(byGrade: false, surface: false, climbs: true, descents: true))
        }

        /// The last of climbs and descents switched off leaves nothing to colour: the choice is
        /// no colours then, not Grade over a plain track. One of the two alone is still Grade.
        @Test func theLastOneSwitchedOff() {
            var choice = ColorChoice(byGrade: true, surface: false, climbs: true, descents: true)
            choice.color(climbs: false)
            #expect(choice.mode(hasElevation: true) == .grade)
            choice.color(descents: false)
            #expect(choice.mode(hasElevation: true) == .none)
            #expect(!choice.byGrade)

            // The other way round, and from the climbs alone.
            choice = ColorChoice(byGrade: true, surface: false, climbs: true, descents: true)
            choice.color(descents: false)
            #expect(choice.mode(hasElevation: true) == .grade)
            choice.color(climbs: false)
            #expect(choice.mode(hasElevation: true) == .none)
        }

        /// Grade chosen with nothing left to colour colours the climbs; with the descents alone
        /// coloured before, it is the descents again and not the climbs.
        @Test func gradeAlwaysColoursSomething() {
            var choice = ColorChoice(byGrade: false, surface: false, climbs: false, descents: false)
            #expect(choice.mode(hasElevation: true) == .none)
            choice.choose(.grade)
            #expect(choice.mode(hasElevation: true) == .grade)
            #expect(choice.climbs)
            #expect(!choice.descents)

            choice = ColorChoice(byGrade: false, surface: true, climbs: false, descents: true)
            choice.choose(.grade)
            #expect(choice == ColorChoice(byGrade: true, surface: false, climbs: false, descents: true))
        }

        /// Settings that say Grade with neither coloured, as nothing in the app leaves them, are
        /// no colours all the same.
        @Test func gradeWithNothingColouredIsNoColours() {
            let choice = ColorChoice(byGrade: true, surface: false, climbs: false, descents: false)
            #expect(choice.mode(hasElevation: true) == .none)
        }
    }
}
