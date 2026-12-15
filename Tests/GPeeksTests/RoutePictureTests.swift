import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The pictures an assistant asks for with take_picture: how their files are named and
    /// written, the small picture that goes back with an answer, and the profile, which is drawn
    /// without a window. The picture of the map needs a window that can be seen, and no test has one.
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
            // The map of a window of 1100 by 800 points on a screen with two pixels to the point.
            #expect(RoutePicture.previewSize(wide: 1638, high: 970) == (1024, 606))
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

        @Test func aRouteInNoWindowHasNoMapToTakeAPictureOf() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            do {
                _ = try RoutePicture.container(of: model)
                Issue.record("a map was found where there is no window")
            } catch let problem as MCPTools.Problem {
                #expect(problem.text.contains("no window with a map"))
            }
        }
    }
}
