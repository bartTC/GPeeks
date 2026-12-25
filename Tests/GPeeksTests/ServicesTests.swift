import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The addresses of the servers GPeeks fetches from (Services).
    @Suite struct ServicesTests {
        @Test func helpAndSkillLinksOpenTheGPeeksWebsite() {
            #expect(Services.documentation.absoluteString == "https://gpeeks.app/go/docs")
            #expect(Services.website.absoluteString == "https://gpeeks.app/")
            #expect(Services.skillPage == "https://gpeeks.app/go/skill")
            #expect(Services.releases.absoluteString == "https://gpeeks.app/go/download")
        }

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

        /// What the sources of the data ask to be said, in their words.
        @Test func theSourcesAreCredited() {
            let text = Credits.text.string
            #expect(text.components(separatedBy: "© OpenStreetMap contributors").count - 1 == 2)
            #expect(text.contains("Mapzen"))
            #expect(
                text.contains(
                    "Europe terrain data produced using Copernicus data and information funded by the European Union - EU-DEM layers"
                ))
            #expect(text.contains("SRTM terrain data courtesy of the U.S. Geological Survey"))
            #expect(Credits.sources.allSatisfy { URL(string: $0.link)?.scheme == "https" })
        }

        /// What the GPL asks an app with a window to show, and where the legal notice is.
        @Test func aboutNamesTheLicenceAndTheLegalNotice() {
            let text = Credits.text.string
            #expect(text.contains("GNU General Public License, version 3 or later"))
            #expect(text.contains("It comes with no warranty."))
            #expect(text.contains("https://www.gnu.org/licenses/gpl-3.0.html"))
            #expect(text.contains("GPeeks is a planning aid."))
            #expect(text.contains("https://gpeeks.app/legal-notice/"))
        }

        /// The tile usage policy of OpenStreetMap asks for a User-Agent that names the app, and
        /// takes a contact: the version is the one of the app, the contact its website.
        @Test func theUserAgentNamesTheVersionAndTheWebsite() {
            #expect(Services.userAgent(version: "1.2") == "GPeeks/1.2 (+https://gpeeks.app)")
        }

        @Test func userAgentNamesTheAppAndItsWebsite() {
            #expect(Services.userAgent.hasPrefix("GPeeks/"))
            #expect(Services.userAgent.hasSuffix(" (+https://gpeeks.app)"))
        }

        @Test func aPlaceInGoogleMaps() {
            #expect(
                GoogleMaps.url(latitude: 54.3155, longitude: 13.0907)?.absoluteString
                    == "https://www.google.com/maps/search/?api=1&query=54.315500,13.090700")
        }
    }
}
