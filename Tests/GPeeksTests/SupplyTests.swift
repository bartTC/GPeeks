import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// What Documentation/supply.md says a place is, its rank, and where it lies along the track.
    @Suite struct SupplyTests {
        @Test func theFirstRowThatFitsDecides() {
            let table: [(tags: [String: String], kind: WaypointKind?)] = [
                (["amenity": "drinking_water"], .water),
                (["amenity": "water_point"], .water),
                (["amenity": "fountain", "drinking_water": "yes"], .water),
                (["amenity": "fountain"], nil),
                (["amenity": "fuel"], .fuel),
                (["amenity": "toilets"], .toilet),
                (["amenity": "restaurant"], .food), (["amenity": "cafe"], .food), (["amenity": "fast_food"], .food),
                (["amenity": "pub"], .food), (["amenity": "biergarten"], .food), (["amenity": "ice_cream"], .food),
                (["amenity": "food_court"], .food),
                (["shop": "supermarket"], .shop), (["shop": "convenience"], .shop), (["shop": "general"], .shop),
                (["shop": "bakery"], .shop), (["shop": "kiosk"], .shop), (["shop": "greengrocer"], .shop),
                (["shop": "farm"], .shop), (["shop": "deli"], .shop),
                (["shop": "clothes"], nil),
                (["tourism": "hotel"], .lodging), (["tourism": "motel"], .lodging),
                (["tourism": "guest_house"], .lodging),
                (["tourism": "hostel"], .lodging), (["tourism": "alpine_hut"], .lodging),
                (["tourism": "wilderness_hut"], .lodging),
                (["tourism": "camp_site"], nil),
                (["man_made": "water_tap"], .water),
                (["man_made": "water_tap", "drinking_water": "no"], nil),
                (["natural": "spring", "drinking_water": "yes"], .water),
                (["natural": "spring"], nil),
                (["man_made": "water_well", "drinking_water": "yes"], .water),
                (["man_made": "water_well"], nil),
                // A café in a bakery is food: the amenity comes first.
                (["amenity": "cafe", "shop": "bakery"], .food),
                (["access": "private", "amenity": "drinking_water"], nil),
                (["access": "no", "shop": "supermarket"], nil),
                (["access": "customers", "shop": "supermarket"], .shop),
                ([:], nil),
            ]
            for (tags, kind) in table {
                #expect(SupplyLoader.kind(tags: tags) == kind, "\(tags)")
            }
        }

        @Test func rankFrom1To4() {
            #expect(SupplyLoader.rank(tags: ["shop": "supermarket"]) == 3)
            #expect(SupplyLoader.rank(tags: ["shop": "supermarket", "brand": "Lidl"]) == 4)
            #expect(SupplyLoader.rank(tags: ["shop": "convenience"]) == 2)
            #expect(SupplyLoader.rank(tags: ["shop": "general"]) == 2)
            #expect(SupplyLoader.rank(tags: ["amenity": "fuel"]) == 2)
            #expect(SupplyLoader.rank(tags: ["amenity": "fuel", "brand": "Shell"]) == 3)
            #expect(SupplyLoader.rank(tags: ["amenity": "restaurant"]) == 2)
            #expect(SupplyLoader.rank(tags: ["amenity": "fast_food"]) == 2)
            #expect(SupplyLoader.rank(tags: ["amenity": "cafe"]) == 1)
            #expect(SupplyLoader.rank(tags: ["shop": "bakery", "brand": "Kamps"]) == 2)
            #expect(SupplyLoader.rank(tags: ["amenity": "drinking_water"]) == 1)
        }

        // A track along the equator from 0° to 0.01° E, a point every 0.001° (111.195 m).
        static let degree = 111_195.0
        static let line: [SupplyLoader.TrackPlace] = (0...10).map {
            (latitude: 0, longitude: Double($0) * 0.001, distance: Double($0) * 0.001 * degree)
        }

        static func place(_ id: Int64, _ latitude: Double, _ longitude: Double, kind: WaypointKind = .water)
            -> OSMFile.Place
        {
            OSMFile.Place(
                id: id, kind: kind, name: "", hours: nil, rank: 1, latitude: latitude, longitude: longitude)
        }

        @Test func aPlaceLiesAtTheNearestPointOfTheTrack() throws {
            // 0.001° north of the fifth point, a little east of it.
            let found = SupplyLoader.placed([Self.place(1, 0.001, 0.0052)], along: Self.line)
            let place = try #require(found.first)
            #expect(found.count == 1)
            #expect(abs(place.distance - 0.005 * Self.degree) < 1e-6)
            #expect(abs(place.offset - hypot(0.001, 0.0002) * Self.degree) < 1e-6)
        }

        @Test func placesFurtherThan1KilometreAreLeftOut() {
            let found = SupplyLoader.placed(
                [Self.place(1, 0.0089, 0.005), Self.place(2, 0.0091, 0.005)], along: Self.line)
            #expect(found.map(\.id) == [1])
        }

        @Test func eachPlaceOnceInRouteOrder() {
            let found = SupplyLoader.placed(
                [
                    Self.place(1, 0.002, 0.008), Self.place(2, 0.002, 0.003), Self.place(3, 0.001, 0.003),
                    Self.place(1, 0.002, 0.008),
                ], along: Self.line)
            // 3 and 2 at the same point, the nearer first; 1 further on, once.
            #expect(found.map(\.id) == [3, 2, 1])
        }

        @Test func onATrackThatPassesTwiceThePlaceIsAtTheNearerPass() throws {
            // Out along the equator and back 0.004° further north, 2 km in all.
            let back: [SupplyLoader.TrackPlace] = (0...10).map { (step: Int) -> SupplyLoader.TrackPlace in
                let west = Double(step) * 0.001
                return (latitude: 0.004, longitude: 0.01 - west, distance: (0.011 + west) * Self.degree)
            }
            let near = try #require(SupplyLoader.placed([Self.place(1, 0.003, 0.002)], along: Self.line + back).first)
            #expect(abs(near.distance - 0.019 * Self.degree) < 1e-6)
            #expect(abs(near.offset - 0.001 * Self.degree) < 1e-6)
            let far = try #require(SupplyLoader.placed([Self.place(1, 0.001, 0.002)], along: Self.line + back).first)
            #expect(abs(far.distance - 0.002 * Self.degree) < 1e-6)
        }

        @Test func aPlaceWithin50MetresOfAWaypointIsNoSuggestion() {
            // At 50° N a degree of latitude is 111,195 m, one of longitude 71,474 m.
            let waypoint = CLLocationCoordinate2D(latitude: 50, longitude: 10)
            func place(_ id: Int64, north: Double, east: Double) -> SupplyPlace {
                SupplyPlace(
                    id: id, kind: .water, name: "", hours: nil, rank: 1, latitude: 50 + north / 111_195,
                    longitude: 10 + east / 71_474, distance: 0, offset: 0)
            }
            let places = [
                place(1, north: 40, east: 0), place(2, north: 60, east: 0), place(3, north: 0, east: -40),
                place(4, north: 0, east: 60), place(5, north: 30, east: 30),
            ]
            #expect(SupplyLoader.notTaken(places, waypoints: [waypoint]).map(\.id) == [2, 4])
            #expect(SupplyLoader.notTaken(places, waypoints: []).map(\.id) == [1, 2, 3, 4, 5])
        }

        @Test func theLongestGapRunsFromTheStartOrToTheFinishToo() {
            #expect(SupplyLoader.longestGap(between: [3_000, 4_000], length: 10_000) == 4_000...10_000)
            #expect(SupplyLoader.longestGap(between: [6_000, 2_000], length: 10_000) == 2_000...6_000)
            #expect(SupplyLoader.longestGap(between: [7_000], length: 10_000) == 0...7_000)
            // Of two equal ones, the first.
            #expect(SupplyLoader.longestGap(between: [5_000], length: 10_000) == 0...5_000)
            #expect(SupplyLoader.longestGap(between: [], length: 10_000) == nil)
        }

        @Test func theKindsAndTheDistanceThePanelChooses() {
            let places = SupplyLoader.placed(
                [
                    Self.place(1, 0.001, 0.001, kind: .water), Self.place(2, 0.004, 0.002, kind: .water),
                    Self.place(3, 0.001, 0.003, kind: .lodging),
                ], along: Self.line)
            // 1 is 111 m off, 2 is 445 m, 3 is 111 m but lodging.
            #expect(SupplyLoader.chosen(from: places, kinds: [.water], reach: 300).map(\.id) == [1])
            #expect(SupplyLoader.chosen(from: places, kinds: [.water], reach: 500).map(\.id) == [1, 2])
            #expect(SupplyLoader.chosen(from: places, kinds: [.water, .lodging], reach: 300).map(\.id) == [1, 3])
        }
    }
}
