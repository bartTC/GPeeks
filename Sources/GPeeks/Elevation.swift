import CoreLocation
import Foundation
import ImageIO

/// Heights for a track whose file has none, as a route exported from a Karoo: read from the
/// terrain tiles that Mapzen made and Amazon hosts (Terrarium format, no key needed). A tile
/// is a PNG of 256 × 256 heights, coded in red, green and blue.
enum ElevationLoader {
    /// About 25 m per pixel in central Europe, near what the data behind the tiles has.
    private static let zoom = 12
    private static let size = 256

    struct Tile: Hashable {
        let x: Int
        let y: Int
    }

    /// Where a place lies in the grid of tiles: tile numbers with the fraction within the tile.
    static func position(_ place: CLLocationCoordinate2D) -> (x: Double, y: Double) {
        let n = Double(1 << zoom)
        let latitude = max(-85, min(85, place.latitude)) * .pi / 180
        let x = (place.longitude + 180) / 360 * n
        let y = (1 - asinh(tan(latitude)) / .pi) / 2 * n
        return (min(n - 1e-9, max(0, x)), min(n - 1e-9, max(0, y)))
    }

    /// The height at each of the places, in metres. progress runs from 0 to 1.
    static func load(
        _ places: [CLLocationCoordinate2D], distances: [Double], progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Double] {
        let positions = places.map(position)
        let needed = Array(Set(positions.map { Tile(x: Int($0.x), y: Int($0.y)) }))
        var tiles: [Tile: [Float]] = [:]
        try await withThrowingTaskGroup(of: (Tile, [Float]).self) { group in
            var next = 0
            func add() {
                guard next < needed.count else { return }
                let tile = needed[next]
                next += 1
                group.addTask { (tile, try await heights(of: tile)) }
            }
            for _ in 0..<6 { add() }
            while let (tile, heights) = try await group.next() {
                tiles[tile] = heights
                progress(Double(tiles.count) / Double(needed.count))
                add()
            }
        }
        let raw = positions.map { position -> Double in
            guard let heights = tiles[Tile(x: Int(position.x), y: Int(position.y))] else { return 0 }
            return height(at: position, in: heights)
        }
        return smoothed(raw, distances: distances)
    }

    /// The height at a place, from the heights of the tile it lies in.
    static func height(at position: (x: Double, y: Double), in heights: [Float]) -> Double {
        let tile = Tile(x: Int(position.x), y: Int(position.y))
        // Between the centres of the four pixels around the place; at a tile's edge its last pixel counts.
        let px = (position.x - Double(tile.x)) * Double(size) - 0.5
        let py = (position.y - Double(tile.y)) * Double(size) - 0.5
        let x0 = Int(px.rounded(.down))
        let y0 = Int(py.rounded(.down))
        let fx = px - Double(x0)
        let fy = py - Double(y0)
        func at(_ x: Int, _ y: Int) -> Double {
            Double(heights[max(0, min(size - 1, y)) * size + max(0, min(size - 1, x))])
        }
        let top = at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx
        let bottom = at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx
        return top * (1 - fy) + bottom * fy
    }

    /// The average over 100 m of track around each point. A terrain model knows the hillside,
    /// not the road cut into it: read point by point, a road along a slope goes up and down
    /// with every step to the side, which adds up to climbing that is not there.
    static func smoothed(_ heights: [Double], distances: [Double]) -> [Double] {
        guard heights.count == distances.count, heights.count > 2 else { return heights }
        var sums = [0.0]
        for height in heights { sums.append(sums[sums.count - 1] + height) }
        var result = heights
        var low = 0
        var high = 0
        for index in heights.indices {
            while distances[index] - distances[low] > 50 { low += 1 }
            while high + 1 < heights.count, distances[high + 1] - distances[index] <= 50 { high += 1 }
            if high < index { high = index }
            result[index] = (sums[high + 1] - sums[low]) / Double(high - low + 1)
        }
        return result
    }

    private static func heights(of tile: Tile) async throws -> [Float] {
        guard let url = Services.tile(Services.terrainTiles, z: zoom, x: tile.x, y: tile.y) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw URLError(.cannotDecodeContentData) }
        return try heights(in: image)
    }

    /// The heights a Terrarium tile codes in its pixels, row by row.
    static func heights(in image: CGImage) throws -> [Float] {
        // The bytes as the PNG has them: drawn into a context, colour matching could change them.
        guard image.width == size, image.height == size, image.bitsPerComponent == 8,
            let pixels = image.dataProvider?.data, let bytes = CFDataGetBytePtr(pixels)
        else {
            throw URLError(.cannotDecodeContentData)
        }
        let step = image.bitsPerPixel / 8
        guard step >= 3, CFDataGetLength(pixels) >= (size - 1) * image.bytesPerRow + size * step else {
            throw URLError(.cannotDecodeContentData)
        }
        // With the alpha first, the colours come one byte later.
        let alphaFirst = [CGImageAlphaInfo.first, .premultipliedFirst, .noneSkipFirst].contains(image.alphaInfo)
        let offset = alphaFirst ? 1 : 0
        guard step >= 3 + offset else { throw URLError(.cannotDecodeContentData) }
        var heights = [Float](repeating: 0, count: size * size)
        for y in 0..<size {
            for x in 0..<size {
                let at = y * image.bytesPerRow + x * step + offset
                heights[y * size + x] =
                    Float(bytes[at]) * 256 + Float(bytes[at + 1]) + Float(bytes[at + 2]) / 256 - 32768
            }
        }
        return heights
    }
}
