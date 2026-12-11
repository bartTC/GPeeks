import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// Which of Geofabrik's extracts a track needs, as Documentation/surface.md says: for each
    /// place the smallest region whose outline holds it.
    @Suite struct MapRegionsTests {
        /// A made-up list of regions in the form of Geofabrik's index: Europe, Germany with a hole
        /// around 50.5° N 8.5° E, Denmark overlapping Germany between 54.5 and 55° N, a triangle
        /// in Asia, and one without a file to download.
        static let index = """
            {"type": "FeatureCollection", "features": [
              {"properties": {"id": "europe", "name": "Europe", "urls": {"pbf": "https://example.org/europe.pbf"}},
               "geometry": {"type": "Polygon", "coordinates": [[[-10, 35], [30, 35], [30, 70], [-10, 70], [-10, 35]]]}},
              {"properties": {"id": "europe/germany", "name": "Germany",
                              "urls": {"pbf": "https://example.org/germany.pbf"}},
               "geometry": {"type": "MultiPolygon", "coordinates": [[
                 [[6, 47], [15, 47], [15, 55], [6, 55], [6, 47]],
                 [[8, 50], [9, 50], [9, 51], [8, 51], [8, 50]]]]}},
              {"properties": {"id": "europe/denmark", "name": "Denmark",
                              "urls": {"pbf": "https://example.org/denmark.pbf"}},
               "geometry": {"type": "Polygon", "coordinates": [[[8, 54.5], [13, 54.5], [13, 58], [8, 58], [8, 54.5]]]}},
              {"properties": {"id": "asia/triangle", "urls": {"pbf": "https://example.org/triangle.pbf"}},
               "geometry": {"type": "Polygon", "coordinates": [[[100, 0], [110, 0], [100, 10], [100, 0]]]}},
              {"properties": {"id": "europe/nofile", "urls": {}},
               "geometry": {"type": "Polygon", "coordinates": [[[9, 51], [11, 51], [11, 53], [9, 53], [9, 51]]]}}
            ]}
            """

        static func covering(_ places: [(latitude: Double, longitude: Double)]) throws -> [String] {
            let regions = try OSMExtracts.regions(from: Data(index.utf8))
            return OSMExtracts.covering(places, in: regions).map(\.id)
        }

        @Test func theSmallestRegionThatHoldsThePlace() throws {
            #expect(try Self.covering([(52, 10)]) == ["europe_germany"])
            #expect(try Self.covering([(40, 0)]) == ["europe"])
            // Germany and Denmark both hold it; Denmark's box is the smaller.
            #expect(try Self.covering([(54.8, 10)]) == ["europe_denmark"])
        }

        @Test func aPlaceInAHoleBelongsToTheRegionAround() throws {
            #expect(try Self.covering([(50.5, 8.5)]) == ["europe"])
        }

        @Test func insideTheOutlineNotOnlyItsBox() throws {
            #expect(try Self.covering([(2, 102)]) == ["asia_triangle"])
            #expect(try Self.covering([(8, 108)]).isEmpty)
            #expect(try Self.covering([(0, -50)]).isEmpty)
        }

        @Test func eachRegionOnceInTheOrderOfThePlaces() throws {
            #expect(
                try Self.covering([(52, 10), (52.5, 11), (40, 0), (57, 10), (53, 12)])
                    == ["europe_germany", "europe", "europe_denmark"])
        }

        @Test func aRegionWithoutAFileIsLeftOut() throws {
            let regions = try OSMExtracts.regions(from: Data(Self.index.utf8))
            #expect(regions.map(\.extract.name) == ["Europe", "Germany", "Denmark", "asia/triangle"])
        }

        /// Geofabrik writes some names with HTML line breaks in them, as Norway's parts:
        /// "Vestlandet<br />(Western Norway)". They are shown as one line.
        @Test func aNameWithLineBreaksOfHTML() throws {
            let index = """
                {"type": "FeatureCollection", "features": [
                  {"properties": {"id": "europe/norway/vestland", "name": "Vestlandet<br />(Western Norway)",
                                  "urls": {"pbf": "https://example.org/vestland.pbf"}},
                   "geometry": {"type": "Polygon", "coordinates": [[[4, 58], [8, 58], [8, 63], [4, 63], [4, 58]]]}},
                  {"properties": {"id": "europe/norway/ost", "name": "Østlandet<br>(Eastern<BR/>Norway) ",
                                  "urls": {"pbf": "https://example.org/ost.pbf"}},
                   "geometry": {"type": "Polygon", "coordinates": [[[8, 58], [12, 58], [12, 63], [8, 63], [8, 58]]]}}
                ]}
                """
            let regions = try OSMExtracts.regions(from: Data(index.utf8))
            #expect(regions.map(\.extract.name) == ["Vestlandet (Western Norway)", "Østlandet (Eastern Norway)"])
        }

        @Test func aListThatIsNoIndexIsAnError() {
            #expect(throws: (any Error).self) { _ = try OSMExtracts.regions(from: Data("[]".utf8)) }
        }
    }
}
