import AppKit
import Foundation
import MapKit
import Testing

@testable import GPeeks

extension AllTests {
    /// The pictures an assistant asks for with take_picture: how their files are named and
    /// written, the profile, and the map a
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
            try read(try Data(contentsOf: url))
        }

        private func read(_ data: Data) throws -> NSBitmapImageRep {
            try #require(NSBitmapImageRep(data: data))
        }

        @Test func theNameSaysTheRouteWhatItIsOfAndWhichPart() {
            let file = URL(fileURLWithPath: "/tmp/Tour d'Ötztal.gpx")
            #expect(RoutePicture.name(of: file, subject: .map, part: nil) == "Tour d'Ötztal-map-whole.jpg")
            // Climb 4 of the fixture with the mountains, as the window zooms to it: 45.02 to 68.31 km.
            #expect(
                RoutePicture.name(of: file, subject: .profile, part: 45_020...68_310)
                    == "Tour d'Ötztal-profile-km-45.0-68.3.png")
            #expect(RoutePicture.name(of: nil, subject: .map, part: 0...500) == "route-map-km-0.0-0.5.jpg")
        }

        /// A map is written as JPEG at nine tenths of the full quality, a profile as PNG; the
        /// name of the file, the kind the protocol is told and the save dialog go by the same.
        /// The JPEG has the pixels of the picture, and is not the full quality: that one is
        /// heavier for a picture in which no pixel is like the one beside it.
        @Test func aMapIsAJPEGAndAProfileAPNG() throws {
            #expect(RoutePicture.mapQuality == 0.9)
            #expect(RoutePicture.Subject.map.ending == "jpg")
            #expect(RoutePicture.Subject.map.mimeType == "image/jpeg")
            #expect(RoutePicture.Subject.map.contentType == .jpeg)
            #expect(RoutePicture.Subject.profile.ending == "png")
            #expect(RoutePicture.Subject.profile.mimeType == "image/png")
            #expect(RoutePicture.Subject.profile.contentType == .png)

            let made = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 200, pixelsHigh: 100, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            let noise = try #require(made)
            let bytes = try #require(noise.bitmapData)
            var seed: UInt32 = 7
            for index in 0..<(noise.bytesPerRow * 100) {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                bytes[index] = index % 4 == 3 ? 255 : UInt8(truncatingIfNeeded: seed >> 16)
            }
            let map = try RoutePicture.data(of: noise, subject: .map)
            #expect(Array(map.prefix(3)) == [0xFF, 0xD8, 0xFF])
            #expect(try read(map).pixelsWide == 200)
            #expect(try read(map).pixelsHigh == 100)
            let full = try #require(noise.representation(using: .jpeg, properties: [.compressionFactor: 1.0]))
            #expect(map.count < full.count)
            let profile = try RoutePicture.data(of: noise, subject: .profile)
            #expect(Array(profile.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
            #expect(try read(profile).pixelsWide == 200)
        }

        /// The folder is made when the first picture is written; the same picture asked for
        /// again takes the place of the one before.
        @Test func aPictureIsWrittenToItsFile() throws {
            let folder = try Fixture.folder().appendingPathComponent("Pictures", isDirectory: true)
            let url = try RoutePicture.write(
                try RoutePicture.data(of: try picture(wide: 40, high: 30), subject: .profile),
                named: "a-profile-whole.png",
                to: folder)
            #expect(url.path == folder.appendingPathComponent("a-profile-whole.png").path)
            #expect(Array(try Data(contentsOf: url).prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
            #expect(try read(url).pixelsWide == 40)
            #expect(try read(url).pixelsHigh == 30)
            _ = try RoutePicture.write(
                try RoutePicture.data(of: try picture(wide: 20, high: 10), subject: .profile),
                named: "a-profile-whole.png",
                to: folder)
            #expect(try read(url).pixelsWide == 20)
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["a-profile-whole.png"])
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

        // MARK: From the menu

        /// File › Save Picture names the file after the route, what the picture is of and the
        /// part the window is zoomed to: the line of 10 km, zoomed to 2 to 7 km.
        @Test func thePictureOfTheMenuIsNamedAfterWhatTheWindowShows() throws {
            let model = ViewerModel()
            let file = try Fixture.file(Fixture.line())
            model.open(url: file)
            let route = file.deletingPathExtension().lastPathComponent
            #expect(model.pictureName(of: .map) == "\(route)-map-whole.jpg")
            model.setZoom(2_000...7_000)
            #expect(model.pictureName(of: .map) == "\(route)-map-km-2.0-7.0.jpg")
            #expect(model.pictureName(of: .profile) == "\(route)-profile-km-2.0-7.0.png")
        }

        /// The picture that is saved is of the part the window is zoomed to, at the size every
        /// picture of the profile has, 2000 by 600 pixels, and is written where the user said.
        /// The window stays at its part.
        @Test func thePictureOfTheMenuIsOfThePartTheWindowIsZoomedTo() async throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let whole = try RoutePicture.data(of: try RoutePicture.profile(of: model, track: track), subject: .profile)
            let part = try RoutePicture.data(
                of: try RoutePicture.profile(of: model, track: track, part: 2_000...7_000), subject: .profile)
            let folder = try Fixture.folder()

            let first = folder.appendingPathComponent("whole.png")
            await model.writePicture(of: .profile, to: first)
            #expect(try Data(contentsOf: first) == whole)

            model.setZoom(2_000...7_000)
            let second = folder.appendingPathComponent("part.png")
            await model.writePicture(of: .profile, to: second)
            #expect(try Data(contentsOf: second) == part)
            #expect(part != whole)
            #expect(try read(second).pixelsWide == 2000)
            #expect(try read(second).pixelsHigh == 600)
            #expect(model.zoom == 2_000...7_000)
            #expect(model.errorMessage == nil)
        }

        /// A place that cannot be written to is told in the window, and so is a profile of a
        /// route without heights; neither leaves a file.
        @Test func aPictureThatCannotBeSavedIsTold() async throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let nowhere = try Fixture.folder().appendingPathComponent("no such folder/profile.png")
            await model.writePicture(of: .profile, to: nowhere)
            #expect(model.errorMessage?.hasPrefix("Saving failed") == true)
            #expect(!FileManager.default.fileExists(atPath: nowhere.path))

            let flat = ViewerModel()
            let plain = Fixture.line().replacingOccurrences(
                of: #"<ele>\d+</ele>"#, with: "", options: .regularExpression)
            flat.open(url: try Fixture.file(plain))
            #expect(try #require(flat.track).hasElevation == false)
            let there = try Fixture.folder().appendingPathComponent("profile.png")
            await flat.writePicture(of: .profile, to: there)
            #expect(flat.errorMessage == "The picture could not be made.")
            #expect(!FileManager.default.fileExists(atPath: there.path))
        }

        /// A map knows whether the user has moved it. With the line fitted in it has not been;
        /// zoomed in by hand to a third around 5 km of the line it has, and says the part of
        /// the world it shows; with the line fitted in again it has not.
        @Test func aMapSaysWhatItWasMovedToByHand() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let window = RoutePicture.Stage(size: CGSize(width: 900, height: 500))
            window.show(model, track, part: nil, active: nil)
            let container = window.container
            container.regionChanged()
            #expect(container.movedTo == nil)

            let fitted = container.map.visibleMapRect
            let middle = MKMapPoint(track.coordinate(at: 5_000))
            let near = MKMapRect(
                x: middle.x - fitted.width / 6, y: middle.y - fitted.height / 6, width: fitted.width / 3,
                height: fitted.height / 3)
            container.map.setVisibleMapRect(near, animated: false)
            container.regionChanged()
            let moved = try #require(container.movedTo)
            #expect(abs(moved.midX - middle.x) < fitted.width / 100)
            #expect(abs(moved.midY - middle.y) < fitted.height / 100)
            #expect(abs(moved.width - fitted.width / 3) < fitted.width / 100)

            // And a picture of it shows that part of the world: at 3 to 2 where the window is
            // at 9 to 5, so all of its width and more above and below, around the same middle.
            let stage = RoutePicture.Stage()
            stage.show(model, track, part: nil, active: nil, world: moved)
            let seen = stage.container.map.visibleMapRect
            #expect(abs(seen.midX - middle.x) < fitted.width / 100)
            #expect(abs(seen.midY - middle.y) < fitted.height / 100)
            #expect(seen.width >= moved.width * 0.99)
            #expect(seen.height >= moved.height * 0.99)
            #expect(seen.width < fitted.width / 2)
            #expect(!seen.contains(MKMapPoint(try #require(track.points.first).coordinate)))

            container.fit(fitted)
            container.regionChanged()
            #expect(container.movedTo == nil)
        }

        /// The part of the world that can be seen in a map: where the map says the corners of
        /// its container are. A map of tiles is larger than its container on every side.
        private func seen(in container: MapContainer) -> MKMapRect {
            let bounds = container.bounds
            let one = MKMapPoint(
                container.map.convert(CGPoint(x: bounds.minX, y: bounds.minY), toCoordinateFrom: container))
            let other = MKMapPoint(
                container.map.convert(CGPoint(x: bounds.maxX, y: bounds.maxY), toCoordinateFrom: container))
            return MKMapRect(
                x: min(one.x, other.x), y: min(one.y, other.y), width: abs(other.x - one.x),
                height: abs(other.y - one.y))
        }

        /// A map of tiles (OpenStreetMap, CyclOSM) reaches 512 points beyond what can be seen
        /// of it on every side. Zoomed in by hand to a third around 5 km of the line, it says
        /// the part of the world that can be seen, from edge to edge of the 900 by 500 points
        /// of the window, and not a smaller part in its middle; and the picture, a map of tiles
        /// as well, shows that part whole and no more than its other shape asks for: all of its
        /// width, around the same middle.
        @Test func aMapOfTilesSaysWhatCanBeSeenOfIt() throws {
            UserDefaults.standard.set(MapKind.osm.rawValue, forKey: MapKind.key)
            defer { UserDefaults.standard.removeObject(forKey: MapKind.key) }
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let window = RoutePicture.Stage(size: CGSize(width: 900, height: 500))
            window.show(model, track, part: nil, active: nil)
            let container = window.container
            #expect(container.margin == 512)
            #expect(container.map.bounds.size == CGSize(width: 900 + 1024, height: 500 + 1024))
            container.regionChanged()
            #expect(container.movedTo == nil)

            let fitted = seen(in: container)
            let middle = MKMapPoint(track.coordinate(at: 5_000))
            let near = MKMapRect(
                x: middle.x - fitted.width / 6, y: middle.y - fitted.height / 6, width: fitted.width / 3,
                height: fitted.height / 3)
            container.map.setVisibleMapRect(near, animated: false)
            container.regionChanged()
            let moved = try #require(container.movedTo)
            let visible = seen(in: container)
            #expect(abs(moved.midX - middle.x) < visible.width / 100)
            #expect(abs(moved.midY - middle.y) < visible.height / 100)
            #expect(abs(moved.minX - visible.minX) < visible.width / 100)
            #expect(abs(moved.maxX - visible.maxX) < visible.width / 100)
            #expect(abs(moved.minY - visible.minY) < visible.height / 100)
            #expect(abs(moved.maxY - visible.maxY) < visible.height / 100)

            let stage = RoutePicture.Stage()
            stage.show(model, track, part: nil, active: nil, world: moved)
            let picture = seen(in: stage.container)
            #expect(abs(picture.midX - middle.x) < visible.width / 100)
            #expect(abs(picture.midY - middle.y) < visible.height / 100)
            // At 3 to 2 where the window is at 9 to 5: as wide, and with more above and below.
            #expect(abs(picture.width - visible.width) < visible.width / 100)
            #expect(picture.height > visible.height)
            #expect(abs(picture.height - visible.width / 1.5) < visible.height / 100)

            container.fit(fitted)
            container.regionChanged()
            #expect(container.movedTo == nil)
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

        /// The sizes are set in one place. As they are: the map 1200 by 800 points, the profile
        /// 1000 by 300, two pixels to the point, which the description of the tool says in pixels.
        @Test func theSizesOfThePicturesAreSetInOnePlace() throws {
            #expect(RoutePicture.mapSize == CGSize(width: 1200, height: 800))
            #expect(RoutePicture.profileSize == CGSize(width: 1000, height: 300))
            #expect(RoutePicture.scale == 2)
            #expect(RoutePicture.pixels(RoutePicture.mapSize) == (2400, 1600))
            #expect(RoutePicture.pixels(RoutePicture.profileSize) == (2000, 600))
            let tool = try #require(MCPTools.definitions.first { $0.name == "take_picture" })
            #expect(tool.description.contains("2400 by 1600 pixels for the map and 2000 by 600 for the profile"))
        }

        /// Another size gives another picture, with two pixels to each of its points: the map
        /// at 600 by 400 points is 1200 by 800 pixels, the profile at 500 by 150 is 1000 by 300.
        @Test func aPictureIsAsLargeAsItsSizeSays() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let stage = RoutePicture.Stage(size: CGSize(width: 600, height: 400))
            stage.show(model, track, part: nil, active: nil)
            let map = try #require(stage.container.picture(credit: "Apple Maps"))
            #expect(map.pixelsWide == 1200)
            #expect(map.pixelsHigh == 800)
            let profile = try RoutePicture.profile(of: model, track: track, size: CGSize(width: 500, height: 150))
            #expect(profile.pixelsWide == 1000)
            #expect(profile.pixelsHigh == 300)
        }

        /// It is the map's own window that says how many pixels a point has, and not the screen
        /// of the Mac: no screen has three to the point where another has two, and a map told
        /// three is 1800 by 1200 pixels at 600 by 400 points, one told one is 600 by 400.
        @Test func theScreenDoesNotSayHowLargeAPictureIs() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            for (scale, wide, high) in [(3.0, 1800, 1200), (1.0, 600, 400)] {
                let stage = RoutePicture.Stage(size: CGSize(width: 600, height: 400), scale: scale)
                stage.show(model, track, part: nil, active: nil)
                let map = try #require(stage.container.picture(credit: "Apple Maps"))
                #expect(map.pixelsWide == wide)
                #expect(map.pixelsHigh == high)
            }
        }

        /// A picture of that map is 2400 by 1600 pixels, two to the point, whatever screen the Mac
        /// of the test has: the map's own window says how many pixels a point has. No map is
        /// waited for here; the size is there before one is drawn.
        @Test func aPictureOfTheMapIsAlwaysAsManyPixels() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            let track = try #require(model.track)
            let stage = RoutePicture.Stage()
            stage.show(model, track, part: 2_000...7_000, active: nil)
            let picture = try #require(stage.container.picture(credit: "Apple Maps"))
            #expect(picture.pixelsWide == 2400)
            #expect(picture.pixelsHigh == 1600)
            // And its file, a JPEG, has as many.
            let file = try RoutePicture.data(of: picture, subject: .map)
            #expect(Array(file.prefix(3)) == [0xFF, 0xD8, 0xFF])
            #expect(try #require(NSBitmapImageRep(data: file)).pixelsWide == 2400)
            #expect(try #require(NSBitmapImageRep(data: file)).pixelsHigh == 1600)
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
