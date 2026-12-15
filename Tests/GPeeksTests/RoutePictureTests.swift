import AppKit
import Foundation
import MapKit
import Testing

@testable import GPeeks

extension AllTests {
    /// The pictures an assistant asks for with take_picture: how their files are named and
    /// written, the small picture that goes back with an answer, the profile, and the map a
    /// picture is taken of, with its size and the part it shows. That map is loaded and drawn
    /// by MapKit, over the network, which no test waits for.
    @MainActor @Suite struct RoutePictureTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        /// A picture of one colour.
        private func picture(wide: Int, high: Int) throws -> NSBitmapImageRep {
            let made = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            let picture = try #require(made)
            let context = try #require(NSGraphicsContext(bitmapImageRep: picture))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            NSColor.systemTeal.setFill()
            NSRect(x: 0, y: 0, width: wide, height: high).fill()
            NSGraphicsContext.restoreGraphicsState()
            return picture
        }

        private func read(_ url: URL) throws -> NSBitmapImageRep {
            try #require(NSBitmapImageRep(data: try Data(contentsOf: url)))
        }

        @Test func theNameSaysTheRouteWhatItIsOfAndWhichPart() {
            let file = URL(fileURLWithPath: "/tmp/Tour d'Ötztal.gpx")
            #expect(RoutePicture.name(of: file, subject: .map, part: nil) == "Tour d'Ötztal-map-whole.png")
            // Climb 4 of the fixture with the mountains, as the window zooms to it: 45.02 to 68.31 km.
            #expect(
                RoutePicture.name(of: file, subject: .profile, part: 45_020...68_310)
                    == "Tour d'Ötztal-profile-km-45.0-68.3.png")
            #expect(RoutePicture.name(of: nil, subject: .map, part: 0...500) == "route-map-km-0.0-0.5.png")
        }

        /// 1024 pixels on the longer side at most; the other side in proportion.
        @Test func thePictureThatGoesBackIsMadeSmaller() {
            // The map, 1200 by 800 points with two pixels to the point: 1600 × 1024 / 2400 = 682.7.
            #expect(RoutePicture.previewSize(wide: 2400, high: 1600) == (1024, 683))
            // The profile: 600 × 1024 / 2000 = 307.2.
            #expect(RoutePicture.previewSize(wide: 2000, high: 600) == (1024, 307))
            #expect(RoutePicture.previewSize(wide: 600, high: 2000) == (307, 1024))
            // What is small enough stays as it is.
            #expect(RoutePicture.previewSize(wide: 819, high: 485) == (819, 485))
            #expect(RoutePicture.previewSize(wide: 1024, high: 1024) == (1024, 1024))
        }

        @Test func thePictureThatGoesBackIsAJPEG() throws {
            let data = try #require(RoutePicture.preview(of: try picture(wide: 2000, high: 600)))
            #expect(Array(data.prefix(3)) == [0xFF, 0xD8, 0xFF])
            let small = try #require(NSBitmapImageRep(data: data))
            #expect(small.pixelsWide == 1024)
            #expect(small.pixelsHigh == 307)
        }

        /// The folder is made when the first picture is written; the same picture asked for
        /// again takes the place of the one before.
        @Test func aPictureIsWrittenAsPNG() throws {
            let folder = try Fixture.folder().appendingPathComponent("Pictures", isDirectory: true)
            let url = try RoutePicture.write(try picture(wide: 40, high: 30), named: "a-map-whole.png", to: folder)
            #expect(url.path == folder.appendingPathComponent("a-map-whole.png").path)
            #expect(Array(try Data(contentsOf: url).prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
            #expect(try read(url).pixelsWide == 40)
            #expect(try read(url).pixelsHigh == 30)
            _ = try RoutePicture.write(try picture(wide: 20, high: 10), named: "a-map-whole.png", to: folder)
            #expect(try read(url).pixelsWide == 20)
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["a-map-whole.png"])
        }

        /// 1000 by 300 points with two pixels to the point, whatever the window is like, and
        /// with something on it.
        @Test func theProfileIsDrawnWithoutAWindow() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let picture = try RoutePicture.profile(of: model, track: track)
            #expect(picture.pixelsWide == 2000)
            #expect(picture.pixelsHigh == 600)
            var colours = Set<String>()
            for x in stride(from: 100, to: 2000, by: 100) {
                for y in stride(from: 50, to: 600, by: 50) {
                    guard let colour = picture.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    colours.insert(
                        String(
                            format: "%.2f %.2f %.2f", colour.redComponent, colour.greenComponent, colour.blueComponent))
                }
            }
            #expect(colours.count > 2)
        }

        @Test func aRouteWithoutHeightsHasNoProfile() throws {
            let flat = Fixture.line().replacingOccurrences(
                of: #"<ele>\d+</ele>"#, with: "", options: .regularExpression)
            let model = ViewerModel()
            model.open(url: try Fixture.file(flat))
            let track = try #require(model.track)
            #expect(!track.hasElevation)
            #expect(throws: MCPTools.Problem.self) { try RoutePicture.profile(of: model, track: track) }
        }

        /// A part of the route is drawn while the model is at the whole of it, and the model is
        /// there again after: the window does not follow a picture.
        @Test func theProfileOfAPartLeavesTheWindowAsItIs() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let whole = try RoutePicture.profile(of: model, track: track)
            let part = try RoutePicture.profile(of: model, track: track, part: 2_000...7_000)
            #expect(part.pixelsWide == 2000)
            #expect(part.pixelsHigh == 600)
            #expect(
                part.representation(using: .png, properties: [:]) != whole.representation(using: .png, properties: [:]))
            #expect(model.zoom == nil)
            // And from a part the window is at.
            model.setZoom(1_000...3_000)
            _ = try RoutePicture.profile(of: model, track: track)
            #expect(model.zoom == 1_000...3_000)
        }

        /// The map of a picture is 1200 by 800 points, whatever the window of the route is
        /// like: here there is none. All of the track is on it, with what the display has on.
        @Test func theMapOfAPictureHasASizeOfItsOwn() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let stage = RoutePicture.Stage()
            #expect(stage.container.bounds.size == CGSize(width: 1200, height: 800))
            stage.show(model, track, part: nil, active: nil)
            #expect(stage.container.bounds.size == CGSize(width: 1200, height: 800))
            let seen = stage.container.map.visibleMapRect
            let first = try #require(track.points.first)
            let last = try #require(track.points.last)
            #expect(seen.contains(MKMapPoint(first.coordinate)))
            #expect(seen.contains(MKMapPoint(last.coordinate)))
            let names = Set(stage.container.map.annotations.map { String(describing: type(of: $0)) })
            // The flag of the climb, the two waypoints, start and finish.
            #expect(names.isSuperset(of: ["ClimbAnnotation", "WaypointAnnotation", "EndAnnotation"]))
        }

        /// A part of the route fills the map: from 4 to 6 km of the line of 10 km, neither its
        /// start nor its finish is on it. The model stays at the whole route.
        @Test func theMapOfAPictureShowsThePartAskedFor() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let whole = RoutePicture.Stage()
            whole.show(model, track, part: nil, active: nil)
            let stage = RoutePicture.Stage()
            stage.show(model, track, part: 4_000...6_000, active: nil)
            let seen = stage.container.map.visibleMapRect
            #expect(seen.contains(MKMapPoint(track.coordinate(at: 4_000))))
            #expect(seen.contains(MKMapPoint(track.coordinate(at: 6_000))))
            let first = try #require(track.points.first)
            let last = try #require(track.points.last)
            #expect(!seen.contains(MKMapPoint(first.coordinate)))
            #expect(!seen.contains(MKMapPoint(last.coordinate)))
            #expect(seen.height < whole.container.map.visibleMapRect.height / 2)
            #expect(model.zoom == nil)
        }
    }
}
