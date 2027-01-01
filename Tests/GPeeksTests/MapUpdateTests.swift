import AppKit
import CoreLocation
import Foundation
import MapKit
import SwiftUI
import Testing

@testable import GPeeks

extension AllTests {
    /// The rule of the map: whenever something on it changes, only what has gone is taken off
    /// and only what is new is put on. Each test brings a map in no window up to date twice and
    /// looks at which annotations and overlays are other objects than before.
    @MainActor @Suite struct MapUpdateTests {
        /// What ContentView hands to the map.
        private struct Scene {
            var track: GPXTrack
            var loadCount = 1
            var fitCount = 0
            var units = Units.metric
            var colorByGrade = false
            var gradeSpans: [ViewerModel.GradeSpan] = []
            var surfaceSpans: [SurfaceSpan] = []
            var darkSpans: [DarkSpan] = []
            var nightShade = 0.5
            var climbs: [Climb]
            var waypoints: [Waypoint]
            var waypointVersion = 1
            var stageNumbers: [Int: Int] = [:]
            var finishCutoff: String?
            var activeWaypoint: Int?
            var hoveredWaypoint: Int?
            var showKmMarkers = false
            var zoom: ClosedRange<Double>?
            var hoverIndex: Int?
            var lineWidth: CGFloat = 3.5
            var highlight: ClosedRange<Double>?
            var panelInset: CGFloat = 0
            var supply: [SupplyPlace] = []
            var kind = MapKind.dark
            var relief = true

            var view: TrackMapView {
                TrackMapView(
                    track: track, loadCount: loadCount, fitCount: fitCount, kind: kind, relief: relief, units: units,
                    timeZone: TimeZone(identifier: "Europe/Berlin")!, colorByGrade: colorByGrade,
                    gradeSpans: gradeSpans, surfaceSpans: surfaceSpans, darkSpans: darkSpans, nightShade: nightShade,
                    climbs: climbs, waypoints: waypoints,
                    waypointVersion: waypointVersion, stageNumbers: stageNumbers, finishCutoff: finishCutoff,
                    activeWaypoint: activeWaypoint,
                    hoveredWaypoint: hoveredWaypoint, showKmMarkers: showKmMarkers, zoom: zoom,
                    hoverIndex: hoverIndex, lineWidth: lineWidth, highlight: highlight,
                    onHoverClimb: { _ in }, onHoverWaypoint: { _, _ in }, onSelectClimb: { _ in },
                    onZoomClimb: { _ in }, onZoomWaypoint: { _ in }, onSelectWaypoint: { _ in },
                    onAddWaypoint: { _, _ in }, onMoveWaypoint: { _, _ in }, panelInset: panelInset, supply: supply)
            }
        }

        /// What an update took off the map and put on it, by the names of the classes.
        private struct Change: Equatable {
            var gone: [String] = []
            var new: [String] = []
            var overlaysGone = 0
            var overlaysNew = 0

            static let none = Change()
        }

        private let container: MapContainer
        private let state = TrackMapView.Coordinator()
        private let model: ViewerModel
        private var scene: Scene

        init() throws {
            TestDefaults.pin()
            _ = NSApplication.shared
            model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            scene = Scene(track: track, climbs: model.climbs + model.descents, waypoints: model.waypoints)
            container = MapContainer()
            container.frame = NSRect(x: 0, y: 0, width: 900, height: 600)
            container.layoutSubtreeIfNeeded()
            container.map.delegate = state
            // The track is new to the map: everything is put on.
            scene.view.update(container, state: state)
        }

        /// Brings the map up to date with the scene as it is now.
        private func update() -> Change {
            let map = container.map
            // Held on to until they are compared: an object that has gone must not lend its
            // address to a new one.
            let annotations = map.annotations
            let overlays = map.overlays
            scene.view.update(container, state: state)
            func name(_ object: AnyObject) -> String { String(describing: type(of: object)) }
            let before = Set(annotations.map { ObjectIdentifier($0) })
            let after = Set(map.annotations.map { ObjectIdentifier($0) })
            let overlaysBefore = Set(overlays.map { ObjectIdentifier($0) })
            let overlaysAfter = Set(map.overlays.map { ObjectIdentifier($0) })
            return Change(
                gone: annotations.filter { !after.contains(ObjectIdentifier($0)) }.map(name).sorted(),
                new: map.annotations.filter { !before.contains(ObjectIdentifier($0)) }.map(name).sorted(),
                overlaysGone: overlaysBefore.subtracting(overlaysAfter).count,
                overlaysNew: overlaysAfter.subtracting(overlaysBefore).count)
        }

        private func count(_ name: String) -> Int {
            container.map.annotations.filter { String(describing: type(of: $0)) == name }.count
        }

        private func place(_ id: Int64, at distance: Double, name: String = "Kiosk", hours: String? = nil)
            -> SupplyPlace
        {
            let spot = scene.track.coordinate(at: distance)
            return SupplyPlace(
                id: id, kind: .shop, name: name, hours: hours, rank: 1, latitude: spot.latitude,
                longitude: spot.longitude + 0.001, distance: distance, offset: 66)
        }

        /// The map view draws the map and the track into a picture; what stands on the map as a
        /// view of its own, flags and markers, is drawn into it one by one. The map is 900 by 600.
        ///
        /// On a runner of GitHub the picture has come out without its flags and markers, for a
        /// reason not yet found. There, and only there, that is a known issue: it is reported and
        /// does not fail the run. On a Mac at hand the test is as strict as it was.
        @Test(
            .bug(
                "https://github.com/bartTC/GPeeks/issues/14",
                "The test of the map's picture fails on GitHub and stops a release"))
        func aPictureOfTheMapHasItsFlagsAndMarkers() throws {
            let with = try #require(container.picture(credit: "Somebody's map"))
            #expect(with.pixelsWide >= 900)
            #expect(with.pixelsWide * 600 == with.pixelsHigh * 900)
            let views = container.map.annotations.compactMap { container.map.view(for: $0) }
            #expect(!views.isEmpty)
            views.forEach { $0.isHidden = true }
            let without = try #require(container.picture(credit: "Somebody's map"))
            withKnownIssue("On a runner of GitHub no flag and no marker is in the picture", isIntermittent: true) {
                #expect(
                    with.representation(using: .png, properties: [:])
                        != without.representation(using: .png, properties: [:]))
            } when: {
                ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true"
            }
            // Whose map it is stands in the picture: another credit is another picture.
            let other = try #require(container.picture(credit: "Nobody's"))
            #expect(
                other.representation(using: .png, properties: [:])
                    != without.representation(using: .png, properties: [:]))
        }

        @Test func whatANewTrackPutsOn() {
            #expect(count("WaypointAnnotation") == 2)
            #expect(count("ClimbAnnotation") == 2)
            #expect(count("EndAnnotation") == 2)
            #expect(count("DotAnnotation") == 2)
            #expect(count("KmAnnotation") == 0)
            // The casing and the line.
            #expect(container.map.overlays.count == 2)
        }

        /// A track in two segments has a dashed line across the gap between them, beside the
        /// casing and the line; the coloured line itself does not cross it.
        @Test mutating func theGapBetweenSegmentsIsDashed() throws {
            scene.track = try GPXLoader.load(url: AllTests.FixtureFilesTests.url("tracks/two-segments-apart.gpx"))
            scene.loadCount += 1
            _ = update()
            let overlays = container.map.overlays.compactMap { $0 as? MKMultiPolyline }
            #expect(overlays.count == 3)
            let dashed = overlays.filter {
                (state.mapView(container.map, rendererFor: $0) as? MKMultiPolylineRenderer)?.lineDashPattern?.isEmpty
                    == false
            }
            #expect(dashed.count == 1)
            #expect(dashed.first?.polylines.count == 1)
            #expect((dashed.first?.polylines.first?.pointCount ?? 0) > 2)
            // Coloured by gradient, the gap is still there once, and still dashed.
            scene.colorByGrade = true
            scene.gradeSpans = [ViewerModel.GradeSpan(id: 0, range: scene.track.fullRange, band: 3)]
            _ = update()
            let again = container.map.overlays.compactMap { $0 as? MKMultiPolyline }.filter {
                (state.mapView(container.map, rendererFor: $0) as? MKMultiPolylineRenderer)?.lineDashPattern?.isEmpty
                    == false
            }
            #expect(again.count == 1)
        }

        @Test mutating func nothingChangedNothingTouched() {
            #expect(update() == .none)
            // The waypoints say they changed, but none of them looks any different.
            scene.waypointVersion += 1
            #expect(update() == .none)
        }

        @Test mutating func whatMovesTheMapOnly() {
            scene.zoom = 2_000...7_000
            #expect(update() == .none)
            scene.zoom = nil
            scene.fitCount += 1
            scene.panelInset = 312
            #expect(update() == .none)
        }

        @Test mutating func oneWaypointChanged() {
            scene.waypoints[0].stop = 1_800
            scene.waypointVersion += 1
            #expect(update() == Change(gone: ["WaypointAnnotation"], new: ["WaypointAnnotation"]))

            scene.waypoints[1].coordinate.latitude += 0.002
            scene.waypointVersion += 1
            #expect(update() == Change(gone: ["WaypointAnnotation"], new: ["WaypointAnnotation"]))
        }

        /// The number of the stage a waypoint ends is on its marker. CP1, a checkpoint at 7 km,
        /// ends the first stage; when Well at 2 km comes to end one too, both numbers change.
        /// Only the markers whose number changed are replaced.
        @Test mutating func stageNumbersOnTheMarkers() {
            #expect(model.stageNumbers == [2: 1])
            scene.stageNumbers = model.stageNumbers
            scene.waypointVersion += 1
            #expect(update() == Change(gone: ["WaypointAnnotation"], new: ["WaypointAnnotation"]))

            scene.stageNumbers = [1: 1, 2: 2]
            scene.waypointVersion += 1
            #expect(
                update()
                    == Change(
                        gone: ["WaypointAnnotation", "WaypointAnnotation"],
                        new: ["WaypointAnnotation", "WaypointAnnotation"]))

            scene.waypointVersion += 1
            #expect(update() == .none)
        }

        /// The finish's cut-off is in the finish's label, which is drawn again: neither it nor
        /// anything else is replaced.
        @Test mutating func theFinishCutOffInItsLabel() {
            scene.finishCutoff = "Sat 19:30"
            #expect(update() == .none)
            scene.finishCutoff = "Sat 20:00"
            #expect(update() == .none)
            scene.finishCutoff = nil
            #expect(update() == .none)
        }

        @Test mutating func waypointsAddedDeletedHidden() {
            var third = scene.waypoints[0]
            third.id = 3
            third.coordinate = scene.track.coordinate(at: 4_000)
            third.distance = 4_000
            scene.waypoints.insert(third, at: 1)
            scene.waypointVersion += 1
            #expect(update() == Change(new: ["WaypointAnnotation"]))

            scene.waypoints.remove(at: 0)
            scene.waypointVersion += 1
            #expect(update() == Change(gone: ["WaypointAnnotation"]))

            // Waypoints switched off in the panel, and on again.
            let shown = scene.waypoints
            scene.waypoints = []
            #expect(update() == Change(gone: ["WaypointAnnotation", "WaypointAnnotation"]))
            scene.waypoints = shown
            #expect(update() == Change(new: ["WaypointAnnotation", "WaypointAnnotation"]))
        }

        /// Several waypoints added, changed and deleted in one step each, as an assistant does:
        /// the markers that were there stay on the map, whatever the list is sorted into.
        @Test mutating func severalWaypointsInOneStep() {
            let ids = model.addWaypoints([
                ViewerModel.WaypointEdit(kind: .food, distance: 4_000),
                ViewerModel.WaypointEdit(kind: .water, distance: 9_000),
                ViewerModel.WaypointEdit(kind: .shop, distance: 500),
            ])
            #expect(ids == [3, 4, 5])
            scene.waypoints = model.waypoints
            scene.waypointVersion += 1
            #expect(update() == Change(new: ["WaypointAnnotation", "WaypointAnnotation", "WaypointAnnotation"]))

            // Two of the five are changed, one of them to before all the others.
            model.changeWaypoints([
                (id: 3, edit: ViewerModel.WaypointEdit(name: "Hut")),
                (id: 4, edit: ViewerModel.WaypointEdit(distance: 100)),
            ])
            #expect(model.waypoints.first?.id == 4)
            scene.waypoints = model.waypoints
            scene.waypointVersion += 1
            #expect(
                update()
                    == Change(
                        gone: ["WaypointAnnotation", "WaypointAnnotation"],
                        new: ["WaypointAnnotation", "WaypointAnnotation"]))

            model.deleteWaypoints([3, 5])
            scene.waypoints = model.waypoints
            scene.waypointVersion += 1
            #expect(update() == Change(gone: ["WaypointAnnotation", "WaypointAnnotation"]))
        }

        /// The marker of the waypoint that is edited or under the mouse is drawn anew; no
        /// marker leaves the map for it.
        @Test mutating func theActiveWaypoint() {
            scene.activeWaypoint = 1
            #expect(update() == .none)
            scene.hoveredWaypoint = 2
            #expect(update() == .none)
            scene.activeWaypoint = nil
            scene.hoveredWaypoint = nil
            #expect(update() == .none)
        }

        @Test mutating func theDotUnderTheMouseInTheProfile() {
            scene.hoverIndex = 10
            #expect(update() == Change(new: ["DotAnnotation"]))
            // It moves; it is not replaced.
            scene.hoverIndex = 50
            #expect(update() == .none)
            scene.hoverIndex = nil
            #expect(update() == Change(gone: ["DotAnnotation"]))
        }

        /// The track turned round: start and finish change places, and nothing else is replaced.
        @Test mutating func theTrackTurnedRound() {
            scene.track = GPXLoader.reversed(scene.track)
            #expect(
                update()
                    == Change(
                        gone: ["DotAnnotation", "DotAnnotation", "EndAnnotation", "EndAnnotation"],
                        new: ["DotAnnotation", "DotAnnotation", "EndAnnotation", "EndAnnotation"]))
            #expect(update() == .none)
        }

        private func labels(in view: NSView) -> [String] {
            if let label = view as? NSTextField { return [label.stringValue] }
            return view.subviews.flatMap { labels(in: $0) }
        }

        @Test mutating func waypointAndSupplyFlagsHaveOpaqueGreyBackgroundsAndDistinctBorders() throws {
            scene.waypoints[0].kind = .shop
            scene.waypoints[0].stop = 600
            scene.waypointVersion += 1
            _ = update()
            let well = try #require(container.map.annotations.first { $0.title == "Well" })
            let waypoint = try #require(state.mapView(container.map, viewFor: well)?.image)
            let shop = SupplyAnnotation(place(1, at: 1_000), zone: .gmt)
            let view = try #require(state.mapView(container.map, viewFor: shop))
            let labels = view.subviews.compactMap { ($0 as? NSImageView)?.image }
            let supply = try #require(labels.first)
            for image in [waypoint, supply] {
                let data = try #require(image.tiffRepresentation)
                let bitmap = try #require(NSBitmapImageRep(data: data))
                // Sample the gap between the symbol and the label, in points from the top left.
                let scale = CGFloat(bitmap.pixelsHigh) / image.size.height
                let pixel = try #require(bitmap.colorAt(x: Int(23 * scale), y: Int(10 * scale)))
                #expect(pixel.alphaComponent == 1)
                #expect(abs(pixel.redComponent * 255 - 28) < 2)
                #expect(abs(pixel.greenComponent * 255 - 28) < 2)
                #expect(abs(pixel.blueComponent * 255 - 30) < 2)

                // Skip the rounded corners. A planned stop keeps its shop outline.
                let inset = Int(15 * scale)
                let rim = (inset..<(bitmap.pixelsWide - inset)).compactMap { bitmap.colorAt(x: $0, y: 0) }
                if image === waypoint {
                    #expect(!rim.isEmpty)
                    #expect(
                        rim.allSatisfy { $0.redComponent < 0.25 && $0.greenComponent > 0.75 && $0.blueComponent < 0.4 })
                } else {
                    #expect(rim.contains { $0.alphaComponent < 0.6 })
                    #expect(rim.contains { $0.alphaComponent > 0.95 && abs($0.redComponent * 255 - 151) < 3 })
                }
            }
        }

        @Test mutating func supplyCardsShowArrivalWithoutOpeningHours() throws {
            let arrival = Date(timeIntervalSince1970: 0)
            let zone = try #require(TimeZone(identifier: "Europe/Berlin"))
            for hours in ["Mo-Fr 09:00-17:00", "24/7", nil] {
                var shop = place(1, at: 1_000, hours: hours)
                shop.arrival = arrival
                scene.supply = [shop]
                _ = update()
                let flag = try #require(container.map.annotations.compactMap { $0 as? SupplyAnnotation }.first)
                #expect(flag.flag.color == NSColor(Color(hex: 0x30D158)))
                let maps = NSButton()
                let adopt = NSButton()
                let card = flag.details(adopt: adopt, maps: maps)
                let offset = String(format: L("%@ off the track"), Format.metres(70))
                #expect(
                    labels(in: card) == [
                        "Kiosk", SupplyKind.shop.title, L("Route"), Format.position(1_000) + " · " + offset,
                        L("Arrival"), Format.clock(arrival, in: zone),
                    ])
                #expect(card.appearance == nil)
                #expect(maps.title == "Google Maps")
                #expect(adopt.title == L("Add Waypoint"))
                #expect(adopt.bezelColor == .controlAccentColor)
                #expect(maps.bezelColor == nil)
                let buttons = try #require(card.arrangedSubviews.last as? NSStackView)
                #expect(buttons.arrangedSubviews.first === maps)
                #expect(buttons.arrangedSubviews.last === adopt)
                #expect(flag.mapsURL != nil)
                #expect(update() == .none)
            }
        }

        @Test func supplyCardWithoutStartHasOnlyLocationBelowName() {
            let shop = place(1, at: 1_000, name: "")
            let flag = SupplyAnnotation(shop, zone: .gmt)
            let card = flag.details(adopt: NSButton(), maps: NSButton())
            let offset = String(format: L("%@ off the track"), Format.metres(70))
            #expect(labels(in: card) == [SupplyKind.shop.title, L("Route"), Format.position(1_000) + " · " + offset])
        }

        @Test func supplyFlagAndPinStayOnTheSameAxis() throws {
            for name in ["Lidl", "A very long name for a lakeside campsite"] {
                let flag = SupplyAnnotation(place(1, at: 1_000, name: name), zone: .gmt)
                let view = try #require(state.mapView(container.map, viewFor: flag))
                let size = view.bounds.size
                let dot = try #require(view.image)
                let offset = view.centerOffset
                #expect(offset.x == 0)
                #expect(size.width > 40)
                _ = try #require(state.prepareSupplyPopover(for: view))
                #expect(view.bounds.size == size)
                #expect(view.centerOffset == offset)
                #expect(view.image === dot)
                #expect(state.prepareSupplyPopover(for: view) == nil)
                #expect(view.bounds.size == size)
                #expect(view.centerOffset == offset)
            }
        }

        @Test func selectingSupplyLeavesOverlappingNamesAlone() throws {
            let parent = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
            let first = SupplyAnnotation(place(1, at: 1_000), zone: .gmt)
            let other = SupplyAnnotation(place(2, at: 3_000), zone: .gmt)
            let selected = try #require(state.mapView(container.map, viewFor: first))
            let neighbour = try #require(state.mapView(container.map, viewFor: other))
            parent.addSubview(selected)
            parent.addSubview(neighbour)
            selected.setFrameOrigin(NSPoint(x: 100, y: 100))
            neighbour.setFrameOrigin(NSPoint(x: 100, y: 73))
            let name = try #require(neighbour.subviews.compactMap { $0 as? NSImageView }.last)
            _ = try #require(state.prepareSupplyPopover(for: selected))
            #expect(name.alphaValue == 1)
        }

        @Test mutating func switchingSupplyPointsRestoresThePreviousFlag() throws {
            scene.supply = [place(1, at: 1_000), place(2, at: 3_000)]
            _ = update()
            let map = container.map
            let places = map.annotations.compactMap { $0 as? SupplyAnnotation }
            let first = try #require(state.mapView(map, viewFor: places[0]))
            let second = try #require(state.mapView(map, viewFor: places[1]))
            let firstName = try #require(first.subviews.compactMap { $0 as? NSImageView }.last)
            let secondName = try #require(second.subviews.compactMap { $0 as? NSImageView }.last)
            let previous = try #require(state.prepareSupplyPopover(for: first))
            #expect(previous.behavior == .transient)
            #expect(firstName.alphaValue == 0)
            let current = try #require(state.prepareSupplyPopover(for: second))
            state.popoverDidClose(Notification(name: NSPopover.didCloseNotification, object: previous))
            #expect(firstName.alphaValue == 1)
            #expect(secondName.alphaValue == 0)
            #expect(state.supplyPopover === current)
            scene.supply = []
            _ = update()
            #expect(state.supplyPopover == nil)
            #expect(secondName.alphaValue == 1)
        }

        @Test func supplyPopoverClosesWhenItsPinLeavesTheMap() throws {
            let map = container.map
            let flag = SupplyAnnotation(place(1, at: 1_000), zone: .gmt)
            let view = try #require(state.mapView(map, viewFor: flag))
            map.setRegion(
                MKCoordinateRegion(center: flag.coordinate, latitudinalMeters: 1000, longitudinalMeters: 1000),
                animated: false)
            let popover = try #require(state.prepareSupplyPopover(for: view))
            state.mapViewDidChangeVisibleRegion(map)
            #expect(state.supplyPopover === popover)
            var elsewhere = flag.coordinate
            elsewhere.longitude += 1
            map.setCenter(elsewhere, animated: false)
            state.mapViewDidChangeVisibleRegion(map)
            #expect(state.supplyPopover == nil)
            #expect(view.zPriority != .max)
        }

        @Test mutating func suggestedPlaces() {
            scene.supply = [place(1, at: 1_000), place(2, at: 3_000), place(3, at: 6_000)]
            #expect(update() == Change(new: ["SupplyAnnotation", "SupplyAnnotation", "SupplyAnnotation"]))
            #expect(update() == .none)

            scene.supply.append(place(4, at: 8_000))
            #expect(update() == Change(new: ["SupplyAnnotation"]))

            scene.supply.remove(at: 1)
            #expect(update() == Change(gone: ["SupplyAnnotation"]))

            scene.supply[0] = place(1, at: 1_000, name: "Baker")
            #expect(update() == Change(gone: ["SupplyAnnotation"], new: ["SupplyAnnotation"]))

            scene.supply = []
            #expect(update() == Change(gone: ["SupplyAnnotation", "SupplyAnnotation", "SupplyAnnotation"]))
        }

        /// The band under a climb whose label the mouse is on: the track's own lines stay.
        @Test mutating func theHighlightedPart() {
            scene.highlight = 2_000...7_000
            #expect(update() == Change(overlaysNew: 1))
            #expect(update() == .none)
            scene.highlight = 7_000...10_000
            #expect(update() == Change(overlaysGone: 1, overlaysNew: 1))
            scene.highlight = nil
            #expect(update() == Change(overlaysGone: 1))
        }

        @Test mutating func theDayNightSwitchAndStartTimeAlsoApplyToMapPictures() throws {
            func picture() -> TrackMapView {
                RoutePicture.scene(of: model, track: scene.track, zoom: nil, active: nil, kind: .dark)
            }
            let midnight = try #require(ISO8601DateFormatter().date(from: "2027-01-01T00:00:00+01:00"))
            model.moveStart(to: midnight)
            model.fileSettings.dayNight = true
            let night = picture()
            #expect(night.darkSpans.count == 1)
            #expect(night.darkSpans.first?.isNight == true)
            scene.darkSpans = night.darkSpans
            #expect(update() == Change(overlaysNew: 1))

            model.fileSettings.dayNight = false
            #expect(!model.darkSpans.isEmpty)
            scene.darkSpans = picture().darkSpans
            #expect(update() == Change(overlaysGone: 1))

            model.fileSettings.dayNight = true
            model.moveStart(to: midnight.addingTimeInterval(12 * 3600))
            #expect(picture().darkSpans.isEmpty)
            model.removeStart()
            #expect(picture().darkSpans.isEmpty)
        }

        @Test mutating func theNightBandStopsAtGaps() throws {
            scene.track = try GPXLoader.load(url: AllTests.FixtureFilesTests.url("tracks/two-segments-apart.gpx"))
            scene.loadCount += 1
            scene.darkSpans = [DarkSpan(range: scene.track.fullRange, isNight: true)]
            _ = update()
            let band = try #require(container.map.overlays.first as? MKMultiPolyline)
            #expect(band.polylines.count == 2)
            let renderer = try #require(state.mapView(container.map, rendererFor: band) as? MKMultiPolylineRenderer)
            #expect(renderer.lineCap == .butt)
            #expect(renderer.lineWidth == 15.5)
        }

        @Test mutating func nightLiesBelowTheTrackAndItsHighlight() throws {
            scene.colorByGrade = true
            scene.gradeSpans = model.gradeSpans(detail: true, climbs: true, descents: true)
            scene.surfaceSpans = [SurfaceSpan(id: 0, range: scene.track.fullRange, kind: .gravel)]
            scene.highlight = 2_000...7_000
            _ = update()
            let map = container.map
            let original = map.overlays.map { ObjectIdentifier($0) }
            let colours = original.map { state.lineStyles[$0]?.color }
            scene.darkSpans = [
                DarkSpan(range: 2_000...4_000, isNight: false),
                DarkSpan(range: 4_000...9_000, isNight: true),
            ]
            #expect(update() == Change(overlaysNew: 2))
            #expect(map.overlays.dropFirst(2).map { ObjectIdentifier($0) } == original)
            #expect(original.map { state.lineStyles[$0]?.color } == colours)
            let bands = map.overlays.prefix(2).compactMap { $0 as? MKMultiPolyline }
            try #require(bands.count == 2)
            for band in bands {
                let line = try #require(band.polylines.first)
                let night = line.points()[0].coordinate.latitude > 53.63
                let style = try #require(state.lineStyles[ObjectIdentifier(band)])
                #expect(style.width == 15.5)
                let color = try #require(style.color.usingColorSpace(.sRGB))
                #expect(abs(color.redComponent - 0.05) < 0.001)
                #expect(abs(color.greenComponent - 0.08) < 0.001)
                #expect(abs(color.blueComponent - 0.3) < 0.001)
                #expect(color.alphaComponent == (night ? 0.5 : 0.25))
            }
            scene.nightShade = 0.75
            #expect(update() == .none)
            #expect(
                bands.compactMap { state.lineStyles[ObjectIdentifier($0)]?.color.alphaComponent }.sorted() == [
                    0.375, 0.75,
                ])
            scene.highlight = nil
            #expect(update() == Change(overlaysGone: 1))
            scene.darkSpans = []
            #expect(update() == Change(overlaysGone: 2))
        }

        @Test mutating func onlyTheNightThatMovesIsReplaced() {
            let dusk = DarkSpan(range: 1_000...2_000, isNight: false)
            scene.darkSpans = [dusk, DarkSpan(range: 2_000...7_000, isNight: true)]
            #expect(update() == Change(overlaysNew: 2))
            #expect(update() == .none)
            scene.darkSpans[1] = DarkSpan(range: 2_000...8_000, isNight: true)
            #expect(update() == Change(overlaysGone: 1, overlaysNew: 1))
            scene.lineWidth = 6
            #expect(update() == Change(overlaysGone: 2, overlaysNew: 2))
            let widths = container.map.overlays.compactMap { state.lineStyles[ObjectIdentifier($0)]?.width }
            #expect(widths == [18, 18, 9, 6])
            scene.loadCount += 1
            let change = update()
            #expect(change.overlaysGone == 4 && change.overlaysNew == 4)
        }

        /// Another colouring draws the line anew, and nothing that stands on it.
        @Test mutating func theColoursOfTheLine() {
            scene.colorByGrade = true
            scene.gradeSpans = model.gradeSpans(detail: true, climbs: true, descents: true)
            let coloured = update()
            #expect(coloured.gone.isEmpty && coloured.new.isEmpty)
            #expect(coloured.overlaysGone == 2)
            #expect(coloured.overlaysNew > 2)
            #expect(update() == .none)

            scene.lineWidth = 5
            let wider = update()
            #expect(wider.gone.isEmpty && wider.new.isEmpty)
            #expect(wider.overlaysNew == wider.overlaysGone)
            #expect(update() == .none)
        }

        /// The gradient lies on the surface: with both shown, the line has the colours of the
        /// surface, and a climb that is coloured lies on it in the colour of its gradient. What is
        /// no climb is not drawn over in the neutral colour: there the surface shows. Without the
        /// surface it is, as before.
        @Test mutating func theGradientLiesOnTheSurface() throws {
            func rgb(_ color: NSColor?) -> [Int] {
                guard let color = color?.usingColorSpace(.sRGB) else { return [] }
                return [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
            }
            func colours() -> [[Int]] {
                container.map.overlays.map { rgb(state.lineStyles[ObjectIdentifier($0)]?.color) }
            }
            let total = scene.track.totalDistance
            let neutral = rgb(NSColor(Color(hex: TrackColors.entry(for: .dark).flat)))
            let salmon = rgb(NSColor(GradePalette.all[7].color))
            scene.surfaceSpans = [
                SurfaceSpan(id: 0, range: 0...4_000, kind: .asphalt),
                SurfaceSpan(id: 1, range: 4_000...total, kind: .gravel),
            ]
            _ = update()
            // The casing and one line for each surface.
            #expect(
                colours().dropFirst() == [
                    rgb(NSColor(SurfaceKind.asphalt.color)), rgb(NSColor(SurfaceKind.gravel.color)),
                ])

            // A climb from 2 to 7 km at 8 %, the rest of the track is none.
            scene.colorByGrade = true
            scene.gradeSpans = [
                ViewerModel.GradeSpan(id: 0, range: 0...2_000, band: ViewerModel.neutralBand),
                ViewerModel.GradeSpan(id: 1, range: 2_000...7_000, band: 7),
                ViewerModel.GradeSpan(id: 2, range: 7_000...total, band: ViewerModel.neutralBand),
            ]
            let coloured = update()
            #expect(coloured.gone.isEmpty && coloured.new.isEmpty)
            #expect(
                colours().dropFirst() == [
                    rgb(NSColor(SurfaceKind.asphalt.color)), rgb(NSColor(SurfaceKind.gravel.color)), salmon,
                ])
            let climb = try #require(container.map.overlays.last as? MKMultiPolyline)
            #expect(climb.polylines.count == 1)
            #expect(update() == .none)

            // Without the surface: what is no climb in the neutral colour, the climb on it.
            scene.surfaceSpans = []
            _ = update()
            #expect(colours().dropFirst() == [neutral, salmon])

            // All of it off: the one line in the colour of the track.
            scene.colorByGrade = false
            scene.gradeSpans = []
            _ = update()
            #expect(container.map.overlays.count == 2)
            #expect(colours().last == rgb(NSColor(Color(hex: TrackColors.entry(for: .dark).plain))))
        }

        @Test mutating func kilometreMarks() {
            scene.showKmMarkers = true
            let on = update()
            #expect(on.gone.isEmpty)
            #expect(!on.new.isEmpty)
            #expect(on.new.allSatisfy { $0 == "KmAnnotation" })
            #expect(on.overlaysGone == 0 && on.overlaysNew == 0)
            #expect(update() == .none)

            scene.showKmMarkers = false
            let off = update()
            #expect(off.new.isEmpty)
            #expect(off.gone == on.new)
        }

        /// Climbs switched off in the panel: their labels go, the waypoints stay.
        @Test mutating func climbLabels() {
            scene.climbs = []
            #expect(update() == Change(gone: ["ClimbAnnotation", "ClimbAnnotation"]))
            #expect(update() == .none)
            scene.climbs = model.climbs
            #expect(update() == Change(new: ["ClimbAnnotation"]))
        }

        /// Apple's maps can be tilted. The maps of tiles are set straight.
        @Test mutating func theKindOfMap() {
            for kind in [MapKind.hybrid, .satellite, .light, .dark] {
                scene.kind = kind
                #expect(update() == .none)
                #expect(container.map.isPitchEnabled && container.map.showsPitchControl)
            }
            scene.kind = .osm
            let tiles = update()
            #expect(tiles.gone.isEmpty && tiles.new.isEmpty)
            // The overlay of the tiles is the one thing more.
            #expect(tiles.overlaysNew == tiles.overlaysGone + 1)
            #expect(!container.map.isPitchEnabled && !container.map.showsPitchControl)
            #expect(container.map.camera.pitch == 0)
            #expect(update() == .none)
        }

        @Test mutating func appleMapColoursAreIndependentOfTheWindow() {
            let map = container.map
            container.appearance = NSAppearance(named: .aqua)
            #expect(map.effectiveAppearance.name == .darkAqua)
            scene.darkSpans = [DarkSpan(range: 1_000...6_000, isNight: true)]
            scene.highlight = 3_000...4_000
            _ = update()
            container.appearance = NSAppearance(named: .darkAqua)
            scene.kind = .light
            #expect(update() == .none)
            #expect(map.effectiveAppearance.name == .aqua)
            #expect(map.preferredConfiguration is MKStandardMapConfiguration)
            #expect(map.isPitchEnabled && map.showsPitchControl)
            #expect(update() == .none)
            #expect(container.effectiveAppearance.name == .darkAqua)
            scene.kind = .dark
            #expect(update() == .none)
            #expect(map.effectiveAppearance.name == .darkAqua)
            scene.kind = .light
            _ = update()
            scene.kind = .hybrid
            _ = update()
            #expect(map.appearance == nil)
        }

        /// Apple's maps without their relief, as a Quick Look preview shows them: flat, not to be
        /// tilted, and without the control for it. Nothing on the map is touched by the change, and
        /// with the relief the map can be tilted again.
        @Test mutating func aMapWithoutItsRelief() {
            let map = container.map
            #expect(map.preferredConfiguration.elevationStyle == .realistic)
            scene.relief = false
            #expect(update() == .none)
            #expect(map.preferredConfiguration is MKStandardMapConfiguration)
            #expect(map.preferredConfiguration.elevationStyle == .flat)
            #expect(!map.isPitchEnabled && !map.showsPitchControl)
            #expect(map.camera.pitch == 0)
            scene.kind = .satellite
            _ = update()
            #expect(map.preferredConfiguration is MKImageryMapConfiguration)
            #expect(map.preferredConfiguration.elevationStyle == .flat)
            #expect(!map.isPitchEnabled && !map.showsPitchControl)
            scene.relief = true
            _ = update()
            #expect(map.preferredConfiguration.elevationStyle == .realistic)
            #expect(map.isPitchEnabled && map.showsPitchControl)
        }

        /// The route becomes one on foot: the line gets the colours of the other scale and the
        /// climbs their labels anew, with the badge in the colour of that scale. Nothing else
        /// on the map is touched.
        @Test mutating func theSportOfTheRoute() {
            scene.colorByGrade = true
            scene.gradeSpans = model.gradeSpans(detail: true, climbs: true, descents: true)
            _ = update()
            model.fileSettings.sport = .hiking
            scene.climbs = model.climbs + model.descents
            scene.gradeSpans = model.gradeSpans(detail: true, climbs: true, descents: true)
            let change = update()
            #expect(change.gone == ["ClimbAnnotation", "ClimbAnnotation"])
            // The descent at 5 % is none on foot.
            #expect(change.new == ["ClimbAnnotation"])
            #expect(change.overlaysGone > 0 && change.overlaysNew > 0)
            #expect(update() == .none)

            // Hiking to running changes nothing that the map shows.
            model.fileSettings.sport = .running
            scene.climbs = model.climbs + model.descents
            scene.gradeSpans = model.gradeSpans(detail: true, climbs: true, descents: true)
            #expect(update() == .none)
        }

        @Test mutating func anotherFileReplacesEverything() {
            let all = container.map.annotations.count
            scene.loadCount += 1
            let change = update()
            #expect(change.gone.count == all)
            #expect(change.new.count == all)
            #expect(change.overlaysGone == 2 && change.overlaysNew == 2)
        }
    }
}
