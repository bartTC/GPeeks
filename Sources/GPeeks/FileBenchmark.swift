import Foundation

/// Measures the file operations separately, without changing the input or opening a window.
enum FileBenchmark {
    static func run(_ source: URL) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let start = Date()
        let track = try GPXLoader.load(url: source)
        let read = Date().timeIntervalSince(start)
        let saving = Date()
        try GPXWriter.write(track.waypoints, source: source, to: folder.appendingPathComponent("saved.gpx"), in: .gmt)
        let write = Date().timeIntervalSince(saving)
        let replacing = Date()
        try GPXWriter.write(
            track.waypoints, elevations: track.points.map { $0.elevation ?? 0 },
            source: source, to: folder.appendingPathComponent("heights.gpx"), in: .gmt)
        let writeHeights = Date().timeIntervalSince(replacing)
        print(
            String(
                format: "points=%d waypoints=%d read=%.3fs write=%.3fs write_heights=%.3fs", track.points.count,
                track.waypoints.count,
                read, write, writeHeights))
    }
}
