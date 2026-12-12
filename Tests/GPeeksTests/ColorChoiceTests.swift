import Testing

@testable import GPeeks

extension AllTests {
    /// What the colours of the track show, and what a switch in the Display panel makes of the
    /// settings. Three switches say it, with no choice above them: climbs, descents, surface.
    /// Only ever one of gradient and surface, and all three off is no colours.
    @Suite struct ColorChoiceTests {
        /// As the app starts out: the gradient, on the climbs alone.
        @Test func asItStartsOut() {
            let choice = ColorChoice()
            #expect(choice.mode(hasElevation: true) == .grade)
            #expect(choice.climbsColoured)
            #expect(!choice.descentsColoured)
            #expect(!choice.surface)
        }

        /// A track without heights has no gradient: the same settings show no colours there, and
        /// the surface as on any other track.
        @Test func withoutHeights() {
            var choice = ColorChoice()
            #expect(choice.mode(hasElevation: false) == .none)
            choice.color(surface: true)
            #expect(choice.mode(hasElevation: false) == .surface)
        }

        /// Climbs and descents are switched each by itself; with both off nothing is coloured.
        @Test func climbsAndDescents() {
            var choice = ColorChoice()
            choice.color(descents: true)
            #expect(choice == ColorChoice(surface: false, climbs: true, descents: true))
            #expect(choice.mode(hasElevation: true) == .grade)
            choice.color(climbs: false)
            #expect(choice == ColorChoice(surface: false, climbs: false, descents: true))
            #expect(choice.mode(hasElevation: true) == .grade)
            choice.color(descents: false)
            #expect(choice.mode(hasElevation: true) == .none)
        }

        /// The surface switched on switches both of the gradient off, and for good: switched off
        /// again it leaves no colours, not the gradient that was there before.
        @Test func theSurfaceTakesThePlaceOfTheGradient() {
            var choice = ColorChoice(surface: false, climbs: true, descents: true)
            choice.color(surface: true)
            #expect(choice == ColorChoice(surface: true, climbs: false, descents: false))
            #expect(choice.mode(hasElevation: true) == .surface)
            choice.color(surface: false)
            #expect(choice.mode(hasElevation: true) == .none)
        }

        /// Either switch of the gradient switched on switches the surface off, and colours only
        /// what was switched on.
        @Test func theGradientTakesThePlaceOfTheSurface() {
            var choice = ColorChoice(surface: true, climbs: false, descents: false)
            choice.color(descents: true)
            #expect(choice == ColorChoice(surface: false, climbs: false, descents: true))
            #expect(choice.mode(hasElevation: true) == .grade)

            choice = ColorChoice(surface: true, climbs: false, descents: false)
            choice.color(climbs: true)
            #expect(choice == ColorChoice(surface: false, climbs: true, descents: false))
        }

        /// Settings that say surface and gradient at once, as no switch leaves them: the surface
        /// is what is shown, the switches of the gradient read off, and one of them switched on
        /// does not bring the other with it.
        @Test func bothAtOnceIsTheSurface() {
            var choice = ColorChoice(surface: true, climbs: true, descents: true)
            #expect(choice.mode(hasElevation: true) == .surface)
            #expect(!choice.climbsColoured)
            #expect(!choice.descentsColoured)
            choice.color(climbs: true)
            #expect(choice == ColorChoice(surface: false, climbs: true, descents: false))
        }
    }
}
