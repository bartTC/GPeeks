import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// What Documentation/surface.md says about a way's tags, the matching of the track to the
    /// ways, and the vote of each stretch.
    @Suite struct SurfaceTests {
        @Test func theSurfaceTagFollowsTheTable() {
            let table: [SurfaceKind: [String]] = [
                .asphalt: ["asphalt", "concrete", "paved", "chipseal", "metal", "wood"],
                .cobbles: [
                    "sett", "cobblestone", "unhewn_cobblestone", "paving_stones", "bricks", "brick", "concrete:plates",
                    "concrete:lanes", "grass_paver",
                ],
                .compacted: ["compacted", "fine_gravel"],
                .gravel: ["gravel", "pebblestone", "unpaved", "rock", "shells"],
                .natural: ["ground", "dirt", "earth", "grass", "sand", "mud", "woodchips", "snow", "ice"],
                .unknown: ["carpet", "unhewn"],
            ]
            for (kind, values) in table {
                for value in values {
                    #expect(SurfaceKind(tags: ["surface": value]) == kind, "surface=\(value)")
                }
            }
        }

        @Test func trackTypeAndThenTheKindOfRoad() {
            let tracktypes: [String: SurfaceKind] = [
                "grade1": .asphalt, "grade2": .compacted, "grade3": .gravel, "grade4": .natural, "grade5": .natural,
            ]
            for (grade, kind) in tracktypes {
                #expect(SurfaceKind(tags: ["tracktype": grade, "highway": "track"]) == kind, "tracktype=\(grade)")
            }
            let asphalt = [
                "motorway", "motorway_link", "trunk", "trunk_link", "primary", "primary_link", "secondary",
                "secondary_link", "tertiary", "tertiary_link", "unclassified", "residential", "living_street",
                "service", "cycleway", "road",
            ]
            for highway in asphalt {
                #expect(SurfaceKind(tags: ["highway": highway]) == .asphalt, "highway=\(highway)")
            }
            #expect(SurfaceKind(tags: ["highway": "track"]) == .gravel)
            #expect(SurfaceKind(tags: ["highway": "path"]) == .natural)
            #expect(SurfaceKind(tags: ["highway": "bridleway"]) == .natural)
            #expect(SurfaceKind(tags: ["highway": "footway"]) == .unknown)
            #expect(SurfaceKind(tags: [:]) == .unknown)
        }

        @Test func theSurfaceTagComesFirst() {
            #expect(SurfaceKind(tags: ["surface": "gravel", "tracktype": "grade1", "highway": "primary"]) == .gravel)
            #expect(SurfaceKind(tags: ["tracktype": "grade2", "highway": "primary"]) == .compacted)
            // A value of surface that is not in the table is unknown: the kind of road is not asked.
            #expect(SurfaceKind(tags: ["surface": "carpet", "highway": "primary"]) == .unknown)
        }

        // At the equator a degree is 111,195 m both ways. The place is at 0° 0°, the track runs
        // north there.
        static let metre = 1 / 111_195.0
        static let place = SurfaceLoader.Sample(latitude: 0, longitude: 0, east: 0, north: 1)

        /// A piece of way 222 m long running north, so many metres east of the place.
        static func along(_ east: Double, _ kind: SurfaceKind, penalty: Double = 0) -> SurfaceLoader.Segment {
            SurfaceLoader.Segment(
                ax: east * metre, ay: -100 * metre, bx: east * metre, by: 100 * metre, kind: kind, penalty: penalty)
        }

        /// A piece of way running east, so many metres north of the place.
        static func across(_ north: Double, _ kind: SurfaceKind) -> SurfaceLoader.Segment {
            SurfaceLoader.Segment(
                ax: -100 * metre, ay: north * metre, bx: 100 * metre, by: north * metre, kind: kind, penalty: 0)
        }

        static func match(_ segments: [SurfaceLoader.Segment]) -> SurfaceKind? {
            SurfaceLoader.Grid(segments: segments).match(place)
        }

        @Test func theNearestWayWithin30Metres() {
            #expect(Self.match([Self.along(20, .gravel), Self.along(-10, .asphalt)]) == .asphalt)
            #expect(Self.match([Self.along(29, .gravel)]) == .gravel)
            #expect(Self.match([Self.along(31, .gravel)]) == nil)
            #expect(Self.match([]) == nil)
        }

        @Test func aWayThatCrossesIsAsGoodAsOne25MetresFurtherOff() {
            // Across at 0 m costs 25: a way along at 20 m (20) wins, one at 28 m (28) does not.
            #expect(Self.match([Self.across(0, .asphalt), Self.along(20, .gravel)]) == .gravel)
            #expect(Self.match([Self.across(0, .asphalt), Self.along(28, .gravel)]) == .asphalt)
        }

        @Test func aPavementCounts8MetresFurther() {
            // A footway under the track costs 8: a road 5 m off wins, one 10 m off does not.
            #expect(Self.match([Self.along(0, .cobbles, penalty: 8), Self.along(5, .asphalt)]) == .asphalt)
            #expect(Self.match([Self.along(0, .cobbles, penalty: 8), Self.along(10, .asphalt)]) == .cobbles)
        }

        @Test func aStretchTakesWhatMostOfItsPlacesSay() {
            let (a, g, c, u) = (SurfaceKind.asphalt, SurfaceKind.gravel, SurfaceKind.compacted, SurfaceKind.unknown)
            #expect(SurfaceLoader.kinds(found: [g, g, a], stretchCount: 1) == [g])
            // Unknown does not vote, unless all three say it.
            #expect(SurfaceLoader.kinds(found: [u, u, g], stretchCount: 1) == [g])
            #expect(SurfaceLoader.kinds(found: [u, u, u], stretchCount: 1) == [u])
            // A tie goes to the kind higher in the table: asphalt before compacted before gravel.
            #expect(SurfaceLoader.kinds(found: [g, u, c], stretchCount: 1) == [c])
            #expect(SurfaceLoader.kinds(found: [g, a, c], stretchCount: 1) == [a])
        }

        @Test func aSingleStretchBetweenTwoOfTheSameTakesTheirSurface() {
            func kinds(_ stretches: [SurfaceKind]) -> [SurfaceKind] {
                SurfaceLoader.kinds(found: stretches.flatMap { [$0, $0, $0] }, stretchCount: stretches.count)
            }
            let (a, g) = (SurfaceKind.asphalt, SurfaceKind.gravel)
            #expect(kinds([a, g, a]) == [a, a, a])
            // Two that differ are no crossing; the first and the last have only one neighbour.
            #expect(kinds([a, g, g, a]) == [a, g, g, a])
            #expect(kinds([g, a, a]) == [g, a, a])
            #expect(kinds([a, a, g]) == [a, a, g])
            // From the start on: a stretch that took the surface of its neighbours counts with it.
            #expect(kinds([g, a, g, a]) == [g, g, g, a])
        }
    }
}
