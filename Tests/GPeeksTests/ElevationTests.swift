import CoreGraphics
import CoreLocation
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// What Documentation/elevation-data.md says about the terrain tiles: where a place lies in
    /// them, how a height is coded and read between pixels, and the smoothing.
    @Suite struct ElevationTests {
        @Test func whereAPlaceLiesAmongTheTilesAtZoom12() {
            // 4,096 tiles each way; 0° 0° is in the middle.
            let middle = ElevationLoader.position(CLLocationCoordinate2D(latitude: 0, longitude: 0))
            #expect(middle.x == 2048 && middle.y == 2048)
            let east = ElevationLoader.position(CLLocationCoordinate2D(latitude: 0, longitude: 90))
            #expect(east.x == 3072)
            let west = ElevationLoader.position(CLLocationCoordinate2D(latitude: 0, longitude: -180))
            #expect(west.x == 0)
            // Web Mercator: y = (1 − asinh(tan φ) / π) / 2 · 4096; at 45° N asinh(tan φ) = asinh(1).
            let north = ElevationLoader.position(CLLocationCoordinate2D(latitude: 45, longitude: 0))
            #expect(abs(north.y - (1 - asinh(1.0) / .pi) / 2 * 4096) < 1e-9)
            // Beyond 85° the map ends: the pole is read as 85°.
            let pole = ElevationLoader.position(CLLocationCoordinate2D(latitude: 90, longitude: 0))
            let edge = ElevationLoader.position(CLLocationCoordinate2D(latitude: 85, longitude: 0))
            #expect(pole.y == edge.y)
        }

        /// A tile whose height is 10 times the column plus 1,000 times the row.
        static let ramp: [Float] = (0..<256 * 256).map { Float($0 % 256) * 10 + Float($0 / 256) * 1000 }

        /// The position in tile 7, 9 of a place so many pixels into it, from the tile's corner.
        static func at(_ x: Double, _ y: Double) -> (x: Double, y: Double) { (7 + x / 256, 9 + y / 256) }

        @Test func aHeightIsReadBetweenTheCentresOfFourPixels() {
            // The centre of a pixel is half a pixel into it.
            #expect(abs(ElevationLoader.height(at: Self.at(10.5, 20.5), in: Self.ramp) - 20_100) < 1e-6)
            // A quarter of the way to the next column, three quarters to the next row.
            #expect(abs(ElevationLoader.height(at: Self.at(10.75, 21.25), in: Self.ramp) - 20_852.5) < 1e-6)
        }

        @Test func atTheEdgeOfATileItsLastPixelCounts() {
            // Left of the centre of the first column and above that of the first row: pixel 0, 0.
            #expect(ElevationLoader.height(at: Self.at(0.1, 0.2), in: Self.ramp) == 0)
            // Right of the centre of the last column: that column alone, not the next tile's.
            #expect(abs(ElevationLoader.height(at: Self.at(255.9, 0.5), in: Self.ramp) - 2550) < 1e-6)
        }

        @Test func everyHeightIsTheAverageWithin50Metres() {
            let distances = [0.0, 30, 60, 90, 200]
            let heights = [0.0, 30, 60, 90, 500]
            // 0 and 30; 0, 30 and 60; 30, 60 and 90; 60 and 90; 200 alone.
            #expect(ElevationLoader.smoothed(heights, distances: distances) == [15, 30, 60, 75, 500])
            // Exactly 50 m away still counts.
            #expect(ElevationLoader.smoothed([0, 50, 100], distances: [0, 50, 100]) == [25, 50, 75])
        }

        @Test func twoPointsOrHeightsThatDoNotFitAreLeftAsTheyAre() {
            #expect(ElevationLoader.smoothed([0, 10], distances: [0, 10]) == [0, 10])
            #expect(ElevationLoader.smoothed([0, 10, 20], distances: [0, 10]) == [0, 10, 20])
        }

        /// A Terrarium tile: every pixel red 128, green 0, blue 0 (0 m), but for three.
        static func tile(bytesPerPixel: Int, alpha: CGImageAlphaInfo, size: Int = 256) -> CGImage? {
            let first = [CGImageAlphaInfo.first, .premultipliedFirst, .noneSkipFirst].contains(alpha) ? 1 : 0
            var bytes = [UInt8](repeating: 255, count: size * size * bytesPerPixel)
            func set(_ x: Int, _ y: Int, _ red: UInt8, _ green: UInt8, _ blue: UInt8) {
                guard x < size, y < size else { return }
                let at = (y * size + x) * bytesPerPixel + first
                bytes[at] = red
                bytes[at + 1] = green
                bytes[at + 2] = blue
            }
            for y in 0..<size { for x in 0..<size { set(x, y, 128, 0, 0) } }
            set(1, 0, 128, 100, 128)  // 100.5 m
            set(5, 7, 127, 255, 0)  // −1 m
            set(255, 255, 136, 136, 64)  // 2,184.25 m
            guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
            return CGImage(
                width: size, height: size, bitsPerComponent: 8, bitsPerPixel: bytesPerPixel * 8,
                bytesPerRow: size * bytesPerPixel, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue), provider: provider, decode: nil,
                shouldInterpolate: false, intent: .defaultIntent)
        }

        @Test(arguments: [
            (3, CGImageAlphaInfo.none), (4, .noneSkipLast), (4, .premultipliedLast), (4, .noneSkipFirst),
            (4, .premultipliedFirst),
        ])
        func aHeightIsCodedInRedGreenAndBlue(bytesPerPixel: Int, alpha: CGImageAlphaInfo) throws {
            let image = try #require(Self.tile(bytesPerPixel: bytesPerPixel, alpha: alpha))
            let heights = try ElevationLoader.heights(in: image)
            #expect(heights.count == 256 * 256)
            #expect(heights[0] == 0)
            #expect(heights[1] == 100.5)
            #expect(heights[7 * 256 + 5] == -1)
            #expect(heights[255 * 256 + 255] == 2184.25)
        }

        @Test func aTileOfAnotherSizeIsNotRead() throws {
            let image = try #require(Self.tile(bytesPerPixel: 4, alpha: .noneSkipLast, size: 128))
            #expect(throws: (any Error).self) { _ = try ElevationLoader.heights(in: image) }
        }
    }
}
