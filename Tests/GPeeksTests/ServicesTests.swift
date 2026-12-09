import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The addresses of the servers GPeeks fetches from (Services).
    @Suite struct ServicesTests {
        @Test func aTileHasItsNumbersInItsAddress() {
            #expect(
                Services.tile(Services.osmTiles, z: 12, x: 2200, y: 1310)?.absoluteString
                    == "https://tile.openstreetmap.org/12/2200/1310.png")
            #expect(
                Services.tile(Services.terrainTiles, z: 12, x: 2200, y: 1310)?.absoluteString
                    == "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/12/2200/1310.png")
        }

        /// Neighbouring tiles go to different servers of a/b/c, and one tile always to the same.
        @Test func theSubdomainFollowsTheTile() {
            #expect(
                Services.tile(Services.cyclosmTiles, z: 5, x: 3, y: 0)?.absoluteString
                    == "https://a.tile-cyclosm.openstreetmap.fr/cyclosm/5/3/0.png")
            #expect(Services.tile(Services.cyclosmTiles, z: 5, x: 3, y: 1)?.host == "b.tile-cyclosm.openstreetmap.fr")
            #expect(Services.tile(Services.cyclosmTiles, z: 5, x: 3, y: 2)?.host == "c.tile-cyclosm.openstreetmap.fr")
        }

        @Test func aPlaceInGoogleMaps() {
            #expect(
                GoogleMaps.url(latitude: 54.3155, longitude: 13.0907)?.absoluteString
                    == "https://www.google.com/maps/search/?api=1&query=54.315500,13.090700")
        }
    }
}
