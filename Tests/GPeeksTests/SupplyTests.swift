import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// What Documentation/supply.md says a place is, its rank, and where it lies along the track.
    @Suite struct SupplyTests {
        @Test func supplySearchDistances() {
            #expect(SupplyLoader.reachChoices == [100, 500, 1000, 5000, 10_000, 25_000])
            #expect(SupplyLoader.defaultReach == 500)
            #expect(SupplySettings.selectedReach(300) == 500)
            for distance in SupplyLoader.reachChoices {
                #expect(SupplySettings.selectedReach(distance) == distance)
            }
        }

        @Test func widerSupplyCacheAlsoCoversShorterSearches() throws {
            let old = try JSONDecoder().decode(SupplyLoader.Cache.self, from: Data(#"{"places":[]}"#.utf8))
            #expect(old.covers(1000))
            #expect(!old.covers(5000))
            let data = try JSONEncoder().encode(SupplyLoader.Cache(places: [], reach: 10_000))
            let cached = try JSONDecoder().decode(SupplyLoader.Cache.self, from: data)
            #expect(cached.covers(500))
            #expect(cached.covers(10_000))
            #expect(!cached.covers(25_000))
        }

        @Test func wideSearchChecksNeighbouringRegions() {
            let track: [SupplyLoader.TrackPlace] = [(60, 10, 0), (60, 10.01, 556)]
            let narrow = SupplyLoader.regionSamples(along: track, reach: 1000)
            #expect(narrow.allSatisfy { $0.latitude == 60 })
            let wide = SupplyLoader.regionSamples(along: track, reach: 25_000)
            #expect(wide.contains { $0.latitude > 60.22 })
            #expect(wide.contains { $0.latitude < 59.78 })
            #expect(wide.contains { $0.longitude < 9.56 })
            #expect(wide.contains { $0.longitude > 10.45 })
        }

        @Test func distantCampsitesOnBothSidesOfTheTrack() {
            let sites = [
                Self.place(1, 0.045, 0.001, kind: .camping),
                Self.place(2, -0.224, 0.004, kind: .camping),
                Self.place(3, 0.225, 0.005, kind: .camping),
                Self.place(4, 0, 0.22, kind: .camping),
            ]
            let found = SupplyLoader.placed(sites, along: Self.line, reach: 25_000)
            #expect(found.map(\.id) == [1, 2, 4])
            #expect(SupplyLoader.chosen(from: found, kinds: [.camping], reach: 10_000).map(\.id) == [1])
            #expect(SupplyLoader.placed(sites, along: Self.line, reach: 5000).isEmpty)
        }

        @Test func theFirstRowThatFitsDecides() {
            let table: [(tags: [String: String], kind: SupplyKind?)] = [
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
                (["tourism": "hostel"], .lodging), (["tourism": "alpine_hut"], .hut),
                (["tourism": "wilderness_hut"], .hut),
                (["amenity": "shelter", "shelter_type": "public_transport"], nil),
                (["tourism": "camp_site", "tents": "no", "caravans": "no"], nil),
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

        @Test func overnightPlacesAndSheltersHaveSeparateFilters() {
            for (tags, kind) in [
                (["tourism": "camp_site"], "camping"),
                (["tourism": "caravan_site"], "caravan"),
                (["tourism": "camp_site", "tents": "no"], "caravan"),
                (["tourism": "caravan_site", "caravans": "no"], "camping"),
                (["tourism": "alpine_hut"], "hut"),
                (["tourism": "wilderness_hut"], "hut"),
                (["amenity": "shelter"], "shelter"),
            ] {
                #expect(SupplyLoader.kind(tags: tags)?.rawValue == kind)
            }
        }

        @Test func favoriteVisibilityDoesNotChangeSelection() {
            let collapsed = SupplySettings.Categories(pins: "shop,water", selection: "hut,water", expanded: false)
            #expect(collapsed.pinned == [.water, .shop])
            #expect(collapsed.others == [.hut])
            #expect(collapsed.hidden == 7)
            let expanded = SupplySettings.Categories(pins: "shop,water", selection: "hut,water", expanded: true)
            #expect(expanded.others == [.food, .lodging, .camping, .hut, .fuel, .toilet, .caravan, .shelter])
            #expect(expanded.hidden == 0)
            let none = SupplySettings.Categories(pins: "", selection: "", expanded: false)
            #expect(none.pinned.isEmpty && none.others.isEmpty && none.hidden == 10)
            let all = SupplySettings.Categories(
                pins: SupplySettings.encode(Set(SupplyKind.allCases)), selection: "", expanded: false)
            #expect(all.pinned.count == 10 && all.others.isEmpty && all.hidden == 0)
        }

        @Test func existingSelectionStillFindsHuts() {
            #expect(SupplySettings.initialKinds(legacy: "water,lodging") == "water,lodging,hut")
            #expect(SupplySettings.initialKinds(legacy: "shop,fuel") == "shop,fuel")
            #expect(SupplySettings.initialKinds(legacy: "") == "")
            #expect(SupplySettings.initialKinds(legacy: nil) == "water,shop,fuel")
            #expect(SupplySettings.kinds("lodging") == [.lodging])
        }

        @Test func sitesForBothTentsAndCaravansAppearOnce() throws {
            func site(_ id: Int64, _ tags: [String: String]) throws -> OSMFile.Place {
                try #require(OSMFile.place(id: id, tags: tags, latitude: 0, longitude: Double(id) * 0.001))
            }
            let sites = try [
                site(1, ["tourism": "camp_site"]),
                site(2, ["tourism": "caravan_site"]),
                site(3, ["tourism": "camp_site", "caravans": "no"]),
                site(4, ["tourism": "caravan_site", "tents": "no"]),
            ]
            let places = SupplyLoader.placed(sites, along: Self.line)
            let data = try JSONEncoder().encode(SupplyLoader.Cache(places: places))
            let cached = try JSONDecoder().decode(SupplyLoader.Cache.self, from: data).places
            #expect(cached == places)
            #expect((try? JSONDecoder().decode(SupplyLoader.Cache.self, from: Data("[]".utf8))) == nil)
            let tents = SupplyLoader.chosen(from: cached, kinds: [.camping], reach: 100)
            #expect(tents.map(\.id) == [1, 2, 3])
            #expect(tents.allSatisfy { $0.kind == .camping })
            let caravans = SupplyLoader.chosen(from: cached, kinds: [.caravan], reach: 100)
            #expect(caravans.map(\.id) == [1, 2, 4])
            #expect(caravans.allSatisfy { $0.kind == .caravan })
            let both = SupplyLoader.chosen(from: cached, kinds: [.camping, .caravan], reach: 100)
            #expect(both.map(\.id) == [1, 2, 3, 4])
            #expect(both.map(\.kind) == [.camping, .caravan, .camping, .caravan])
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

        static func place(_ id: Int64, _ latitude: Double, _ longitude: Double, kind: SupplyKind = .water)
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
            let back: [SupplyLoader.TrackPlace] = (0...10).map {
                (
                    latitude: 0.004, longitude: 0.01 - Double($0) * 0.001,
                    distance: (0.011 + Double($0) * 0.001) * Self.degree
                )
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
