import AppKit
import Foundation
import MapKit
import Testing

@testable import GPeeks

extension AllTests {
    /// The Quick Look preview of a GPX file: the model it reads the file into, the map it shows
    /// and the settings it runs with. That macOS finds the extension and that MapKit draws inside
    /// its sandbox is tried by hand, with `just mac quicklook`.
    @MainActor @Suite struct QuickLookPreviewTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        /// The whole route with its waypoints, over Apple's map without its relief, also where
        /// another map is chosen in the app. The line has one colour: the climb of the fixture, 400 m
        /// at 8 %, is neither coloured nor labelled, and no kilometre is marked.
        @Test func thePreviewShowsTheLineAndTheWaypointsOnApplesFlatMap() throws {
            UserDefaults.standard.set(MapKind.cyclosm.rawValue, forKey: MapKind.key)
            defer { UserDefaults.standard.removeObject(forKey: MapKind.key) }
            QuickLookPreview.pinSettings()
            defer { TestDefaults.pin() }
            let model = try #require(QuickLookPreview.model(of: try Fixture.file(Fixture.line())))
            #expect(model.climbs.count == 1)
            defer { model.retire() }
            let scene = try #require(QuickLookPreview.scene(of: model, appearance: NSAppearance(named: .darkAqua)!))
            #expect(scene.kind == .dark)
            #expect(QuickLookPreview.scene(of: model, appearance: NSAppearance(named: .aqua)!)?.kind == .light)
            #expect(!scene.relief)
            #expect(scene.zoom == nil)
            #expect(scene.track.points.count == 101)
            #expect(scene.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(!scene.colorByGrade)
            #expect(scene.gradeSpans.isEmpty)
            #expect(scene.surfaceSpans.isEmpty)
            #expect(scene.climbs.isEmpty)
            #expect(!scene.showKmMarkers)
        }

        /// One extension serves many previews, and the app may have the file open as well: the
        /// model of a preview is that of no window, so a file it holds is still free for another
        /// preview and for a window.
        @Test func aFileCanBeInTwoPreviewsAndInAWindow() throws {
            let url = try Fixture.file(Fixture.line())
            let windows = ViewerModel.all.count
            let first = try #require(QuickLookPreview.model(of: url))
            defer { first.retire() }
            let second = try #require(QuickLookPreview.model(of: url))
            defer { second.retire() }
            #expect(second.waypoints.count == 2)
            #expect(ViewerModel.all.count == windows)
            #expect(ViewerModel.holder(of: url) == nil)
            let window = ViewerModel()
            defer { window.retire() }
            window.open(url: url)
            #expect(window.track != nil)
            #expect(ViewerModel.holder(of: url) === window)
            // And the other way round: the window that has the file does not keep it from a preview.
            let third = try #require(QuickLookPreview.model(of: url))
            defer { third.retire() }
            #expect(third.waypoints.count == 2)
        }

        /// Every file in Fixtures in a preview, beside the same file in a window. A file the app
        /// does not open has no preview. One it opens has the points Tests/GPXFixtures.json says,
        /// the waypoints the window shows, each with a marker on the map of the preview, and is
        /// left as it is.
        @Test(arguments: FixtureFilesTests.expected.keys.sorted())
        func aFixtureIsInAPreviewWhatItIsInAWindow(_ path: String) throws {
            QuickLookPreview.pinSettings()
            defer { TestDefaults.pin() }
            let url = FixtureFilesTests.url(path)
            let before = try Data(contentsOf: url)
            // The window has a copy: other tests leave the files of Fixtures open in windows of theirs.
            let copy = try Fixture.folder().appendingPathComponent("in.gpx")
            try FileManager.default.copyItem(at: url, to: copy)
            let window = ViewerModel()
            defer { window.retire() }
            window.open(url: copy)
            let preview = QuickLookPreview.model(of: url)
            defer { preview?.retire() }
            #expect((preview == nil) == (window.track == nil))
            guard case .track(let row) = try #require(FixtureFilesTests.expected[path]) else {
                #expect(preview == nil)
                return
            }
            guard !FixtureFilesTests.knownIssues.contains(path) else { return }
            let model = try #require(preview)
            let scene = try #require(QuickLookPreview.scene(of: model, appearance: NSAppearance(named: .darkAqua)!))
            #expect(scene.track.points.count == row.points)
            #expect(model.readOnly == (row.readOnly ?? false))
            #expect(Fixture.told(scene.waypoints) == Fixture.told(window.shownWaypoints))

            let container = MapContainer()
            container.frame = NSRect(x: 0, y: 0, width: 900, height: 600)
            container.layoutSubtreeIfNeeded()
            let state = TrackMapView.Coordinator()
            container.map.delegate = state
            scene.update(container, state: state)
            let markers = container.map.annotations.filter { String(describing: type(of: $0)) == "WaypointAnnotation" }
            #expect(markers.count == scene.waypoints.count)
            // The casing and the line on it.
            #expect(container.map.overlays.count >= 2)
            #expect(try Data(contentsOf: url) == before)
        }

        /// The controller fills the map only once it is in a window and laid out: filled before
        /// that, MapKit draws neither its map nor the track inside a preview.
        @Test func theMapIsFilledOnceItIsInAWindow() throws {
            defer { TestDefaults.pin() }
            let controller = QuickLookPreviewController()
            let container = try #require(controller.view as? MapContainer)
            var failure: Error?
            controller.preparePreviewOfFile(at: try Fixture.file(Fixture.line())) { failure = $0 }
            #expect(failure == nil)
            #expect(container.map.overlays.isEmpty)
            #expect(container.map.annotations.isEmpty)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.borderless],
                backing: .buffered, defer: true)
            window.contentViewController = controller
            window.layoutIfNeeded()
            #expect(!container.map.overlays.isEmpty)
            let waypoints = container.map.annotations.filter {
                String(describing: type(of: $0)) == "WaypointAnnotation"
            }
            #expect(waypoints.count == 2)
        }

        @Test func aFileThatIsNoGPXHasNoPreview() throws {
            let windows = ViewerModel.all.count
            #expect(QuickLookPreview.model(of: try Fixture.file("This is no GPX file.")) == nil)
            #expect(ViewerModel.all.count == windows)
        }

        /// The settings of a preview come before whatever the extension has among its own, and
        /// leave the others as they are.
        @Test func aPreviewSavesNothingAsksNothingLooksNothingUpAndShowsOnlyWaypoints() {
            defer { TestDefaults.pin() }
            UserDefaults.standard.setVolatileDomain(
                [
                    "autosave": true, "skipRecents": false, "unattended": false, "showSurface": true,
                    "surfaceOnDisk": true, "showSupply": true, "showWaypoints": false, "showClimbColors": true,
                    "colorDescents": true, "showClimbPins": true, "showDescentPins": true, "showKmMarkers": true,
                    "units": "imperial",
                ], forName: UserDefaults.argumentDomain)
            QuickLookPreview.pinSettings()
            let defaults = UserDefaults.standard
            #expect(!defaults.bool(forKey: "autosave"))
            #expect(defaults.bool(forKey: "skipRecents"))
            #expect(defaults.bool(forKey: "unattended"))
            #expect(!defaults.bool(forKey: "showSurface"))
            #expect(!defaults.bool(forKey: "surfaceOnDisk"))
            #expect(!defaults.bool(forKey: "showSupply"))
            #expect(defaults.bool(forKey: "showWaypoints"))
            #expect(!defaults.bool(forKey: "showClimbColors"))
            #expect(!defaults.bool(forKey: "colorDescents"))
            #expect(!defaults.bool(forKey: "showClimbPins"))
            #expect(!defaults.bool(forKey: "showDescentPins"))
            #expect(!defaults.bool(forKey: "showKmMarkers"))
            #expect(defaults.string(forKey: "units") == "imperial")
        }
    }
}
