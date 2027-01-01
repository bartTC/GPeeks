import Compression
import Foundation

/// An OpenStreetMap extract of a region, as offered for download by Geofabrik.
struct OSMExtract: Equatable {
    let id: String
    let name: String
    let url: URL
    /// The folder of the downloaded files; the tests put them elsewhere.
    var directory = OSMExtracts.directory

    /// Where the downloaded file is kept.
    var file: URL { directory.appendingPathComponent(id + ".osm.pbf") }
    var isDownloaded: Bool { FileManager.default.fileExists(atPath: file.path) }
    /// What has arrived of a download that broke off, and what it was a download of.
    var partFile: URL { directory.appendingPathComponent(id + ".osm.pbf.part") }
    var partInfo: URL { directory.appendingPathComponent(id + ".osm.pbf.part.json") }
}

/// Finds and downloads the extracts a track needs.
enum OSMExtracts {
    static var directory: URL {
        let caches =
            FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches.appendingPathComponent("GPeeks/osm", isDirectory: true)
    }

    private static let indexURL = URL(string: Services.osmExtractIndex)!

    struct Region {
        let extract: OSMExtract
        let west: Double, south: Double, east: Double, north: Double
        /// Polygons of rings of (longitude, latitude); a polygon's first ring is its outline,
        /// the others are holes.
        let polygons: [[[(Double, Double)]]]

        var boxArea: Double { (east - west) * (north - south) }

        func contains(latitude: Double, longitude: Double) -> Bool {
            guard longitude >= west, longitude <= east, latitude >= south, latitude <= north else { return false }
            return polygons.contains { rings in
                guard let outline = rings.first, Self.inside(outline, longitude, latitude) else { return false }
                return !rings.dropFirst().contains { Self.inside($0, longitude, latitude) }
            }
        }

        private static func inside(_ ring: [(Double, Double)], _ x: Double, _ y: Double) -> Bool {
            var inside = false
            var j = ring.count - 1
            for i in ring.indices {
                let (xi, yi) = ring[i]
                let (xj, yj) = ring[j]
                if (yi > y) != (yj > y), x < (xj - xi) * (y - yi) / (yj - yi) + xi { inside.toggle() }
                j = i
            }
            return inside
        }
    }

    /// The smallest extracts that together cover the places. Only the list of regions is
    /// fetched for this; it is kept for a month.
    static func covering(_ places: [(latitude: Double, longitude: Double)]) async throws -> [OSMExtract] {
        covering(places, in: try await regions())
    }

    /// The extracts that cover the places, from the list of regions on disk, whatever its age;
    /// nil without one. Nothing is fetched.
    static func coveringOnDisk(_ places: [(latitude: Double, longitude: Double)]) throws -> [OSMExtract]? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("index-v1.json")) else { return nil }
        return covering(places, in: try regions(from: data))
    }

    /// For each place the smallest region that holds it, by the area of its bounding box; each
    /// extract once, in the order of the places.
    static func covering(_ places: [(latitude: Double, longitude: Double)], in regions: [Region]) -> [OSMExtract] {
        var chosen: [OSMExtract] = []
        for place in places {
            let best = regions.filter { $0.contains(latitude: place.latitude, longitude: place.longitude) }
                .min { $0.boxArea < $1.boxArea }
            if let best, !chosen.contains(best.extract) { chosen.append(best.extract) }
        }
        return chosen
    }

    private static func regions() async throws -> [Region] {
        let file = directory.appendingPathComponent("index-v1.json")
        var data: Data?
        if let modified = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date,
            modified.timeIntervalSinceNow > -30 * 86_400
        {
            data = try? Data(contentsOf: file)
        }
        if data == nil {
            var request = URLRequest(url: indexURL)
            request.setValue(Services.userAgent, forHTTPHeaderField: "User-Agent")
            let (fetched, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw SurfaceError(errorDescription: L("The list of map regions could not be loaded."))
            }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? fetched.write(to: file, options: .atomic)
            data = fetched
        }
        guard let data else {
            throw SurfaceError(errorDescription: L("The list of map regions could not be read."))
        }
        return try regions(from: data)
    }

    static func regions(from data: Data) throws -> [Region] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let features = root["features"] as? [[String: Any]]
        else {
            throw SurfaceError(errorDescription: L("The list of map regions could not be read."))
        }
        return features.compactMap { feature -> Region? in
            guard let properties = feature["properties"] as? [String: Any], let id = properties["id"] as? String,
                let urls = properties["urls"] as? [String: Any],
                let pbf = (urls["pbf"] as? String).flatMap(URL.init(string:)),
                let geometry = feature["geometry"] as? [String: Any],
                let coordinates = geometry["coordinates"] as? [Any]
            else { return nil }
            func ring(_ raw: Any) -> [(Double, Double)] {
                (raw as? [[Any]] ?? []).compactMap { point in
                    guard point.count >= 2, let x = (point[0] as? NSNumber)?.doubleValue,
                        let y = (point[1] as? NSNumber)?.doubleValue
                    else { return nil }
                    return (x, y)
                }
            }
            let polygons: [[[(Double, Double)]]]
            if geometry["type"] as? String == "Polygon" {
                polygons = [coordinates.map(ring)]
            } else {
                polygons = coordinates.map { ($0 as? [Any] ?? []).map(ring) }
            }
            let all = polygons.flatMap { $0.first ?? [] }
            guard !all.isEmpty else { return nil }
            let xs = all.map(\.0)
            let ys = all.map(\.1)
            return Region(
                extract: OSMExtract(
                    id: id.replacingOccurrences(of: "/", with: "_"),
                    name: (properties["name"] as? String).map(plain) ?? id,
                    url: pbf
                ),
                west: xs.min()!, south: ys.min()!, east: xs.max()!, north: ys.max()!, polygons: polygons)
        }
    }

    /// A region's name as one line. Geofabrik writes some with HTML line breaks in them
    /// ("Vestlandet<br />(Western Norway)"); each becomes a space.
    static func plain(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s*<br\s*/?>\s*"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The size of an extract's download in bytes, if the server tells.
    static func downloadSize(of extract: OSMExtract) async -> Int64? {
        var request = URLRequest(url: extract.url)
        request.httpMethod = "HEAD"
        request.setValue(Services.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (_, response) = try? await URLSession.shared.data(for: request, delegate: ProgressWatcher { _ in }),
            response.expectedContentLength > 0
        else { return nil }
        return response.expectedContentLength
    }

    private final class ProgressWatcher: NSObject, URLSessionTaskDelegate {
        let report: @Sendable (Double) -> Void
        var observation: NSKeyValueObservation?

        init(report: @escaping @Sendable (Double) -> Void) { self.report = report }

        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(OSMExtracts.secure(request))
        }

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            let report = self.report
            observation = task.progress.observe(\.fractionCompleted) { progress, _ in report(progress.fractionCompleted)
            }
        }
    }

    /// Geofabrik redirects to the dated file over plain http; it is asked for over https.
    fileprivate static func secure(_ request: URLRequest) -> URLRequest {
        var secure = request
        if let url = request.url, url.scheme == "http",
            var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        {
            parts.scheme = "https"
            secure.url = parts.url
        }
        return secure
    }

    /// What is known of a download that broke off: the dated file the address of the extract
    /// led to, and the ETag or Last-Modified that says whether it is still the same.
    struct PartInfo: Codable, Equatable {
        let url: URL
        let validator: String
    }

    /// A download that tells how far it is with every piece that arrives, and writes what
    /// arrives into the part file, so that a download that breaks off can go on from there.
    private final class Download: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        let extract: OSMExtract
        let offset: Int64
        let progress: @Sendable (Int64, Int64) -> Void
        var continuation: CheckedContinuation<Void, Error>?
        var failure: Error?
        var handle: FileHandle?
        var written: Int64 = 0
        var total: Int64 = -1
        var lastReport = Date.distantPast

        init(extract: OSMExtract, offset: Int64, progress: @escaping @Sendable (Int64, Int64) -> Void) {
            self.extract = extract
            self.offset = offset
            self.progress = progress
        }

        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(OSMExtracts.secure(request))
        }

        func urlSession(
            _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
            completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
        ) {
            do {
                let http = response as? HTTPURLResponse
                let manager = FileManager.default
                switch http?.statusCode {
                case 206
                where offset > 0
                    && (http?.value(forHTTPHeaderField: "Content-Range") ?? "").hasPrefix("bytes \(offset)-"):
                    // The same file, from where the part ends.
                    let handle = try FileHandle(forWritingTo: extract.partFile)
                    try handle.seekToEnd()
                    self.handle = handle
                    written = offset
                    total = response.expectedContentLength > 0 ? offset + response.expectedContentLength : -1
                case 200:
                    // A new download, or the file has changed since the part arrived: from the start.
                    try manager.createDirectory(at: extract.directory, withIntermediateDirectories: true)
                    try? manager.removeItem(at: extract.partInfo)
                    guard manager.createFile(atPath: extract.partFile.path, contents: nil) else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    handle = try FileHandle(forWritingTo: extract.partFile)
                    written = 0
                    total = response.expectedContentLength
                    let validator =
                        http?.value(forHTTPHeaderField: "ETag") ?? http?.value(forHTTPHeaderField: "Last-Modified")
                    if let url = response.url, let validator {
                        try JSONEncoder().encode(PartInfo(url: url, validator: validator)).write(to: extract.partInfo)
                    }
                case let status? where offset > 0 && [404, 410, 416].contains(status):
                    // The dated file is gone, or the part is no beginning of it.
                    throw OSMExtracts.Restart()
                default:
                    throw OSMExtracts.failed(extract)
                }
                completionHandler(.allow)
            } catch {
                failure = error
                completionHandler(.cancel)
            }
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            do {
                try handle?.write(contentsOf: data)
                written += Int64(data.count)
            } catch {
                failure = error
                dataTask.cancel()
                return
            }
            // Ten times a second is plenty for a progress bar.
            let now = Date()
            guard now.timeIntervalSince(lastReport) >= 0.1 || written == total else { return }
            lastReport = now
            progress(written, total)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            try? handle?.close()
            handle = nil
            if failure == nil, error == nil {
                do {
                    if total > 0, written != total { throw OSMExtracts.failed(extract) }
                    try? FileManager.default.removeItem(at: extract.file)
                    try FileManager.default.moveItem(at: extract.partFile, to: extract.file)
                    try? FileManager.default.removeItem(at: extract.partInfo)
                    progress(written, total)
                } catch {
                    failure = error
                }
            }
            if let error = failure ?? error { continuation?.resume(throwing: error) } else { continuation?.resume() }
            continuation = nil
            session.finishTasksAndInvalidate()
        }
    }

    /// The answer to a download that went on from a part: start again.
    struct Restart: Error {}

    static func failed(_ extract: OSMExtract) -> SurfaceError {
        SurfaceError(errorDescription: String(format: L("The map data for %@ could not be downloaded."), extract.name))
    }

    /// Downloads an extract; progress gets the bytes that have arrived and the bytes in all
    /// (0 or less if the server does not tell). A download that broke off goes on where it
    /// stopped, as long as the dated file it was of is still the same; else it starts again.
    static func download(
        _ extract: OSMExtract, configuration: URLSessionConfiguration = .default,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws {
        let manager = FileManager.default
        let size = (try? manager.attributesOfItem(atPath: extract.partFile.path)[.size] as? Int64) ?? 0
        if size > 0, let data = try? Data(contentsOf: extract.partInfo),
            let info = try? JSONDecoder().decode(PartInfo.self, from: data)
        {
            var request = URLRequest(url: info.url)
            request.setValue("bytes=\(size)-", forHTTPHeaderField: "Range")
            request.setValue(info.validator, forHTTPHeaderField: "If-Range")
            do {
                try await run(request, extract, offset: size, configuration: configuration, progress: progress)
                return
            } catch is Restart {}
        }
        try? manager.removeItem(at: extract.partFile)
        try? manager.removeItem(at: extract.partInfo)
        try await run(
            URLRequest(url: extract.url), extract, offset: 0, configuration: configuration, progress: progress)
    }

    private static func run(
        _ request: URLRequest, _ extract: OSMExtract, offset: Int64, configuration: URLSessionConfiguration,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws {
        var request = request
        request.setValue(Services.userAgent, forHTTPHeaderField: "User-Agent")
        let download = Download(extract: extract, offset: offset, progress: progress)
        // One queue for the delegate, so its calls come one after the other.
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: configuration, delegate: download, delegateQueue: queue)
        let task = session.dataTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                queue.addOperation {
                    download.continuation = continuation
                    task.resume()
                }
            }
        } onCancel: {
            task.cancel()
        }
    }

    /// Runs the body for each item, at most limit at a time, each with its place in the list.
    /// The first error ends it: the others are cancelled.
    static func forEach<Item: Sendable>(
        _ items: [Item], atMost limit: Int, _ body: @escaping @Sendable (Int, Item) async throws -> Void
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            var next = 0
            func start() {
                let index = next
                let item = items[index]
                group.addTask { try await body(index, item) }
                next += 1
            }
            while next < min(limit, items.count) { start() }
            while try await group.next() != nil {
                if next < items.count { start() }
            }
        }
    }
}

/// The progress of several downloads at once, as one bar and one count of megabytes that
/// say the same: the bytes that have arrived of all the bytes, once every download has said
/// how large it is; until then each download counts the same.
final class CombinedProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var written: [Int64]
    private var totals: [Int64]

    init(count: Int) {
        written = Array(repeating: 0, count: count)
        totals = Array(repeating: 0, count: count)
    }

    /// The megabytes for the label, and how far it is from 0 to 1.
    func update(_ index: Int, written bytes: Int64, total: Int64) -> (megabytes: String, value: Double) {
        lock.lock()
        defer { lock.unlock() }
        written[index] = bytes
        totals[index] = total
        let megabytes = { (bytes: Int64) in Format.whole(Double(bytes) / 1_000_000) }
        let arrived = written.reduce(0, +)
        if totals.allSatisfy({ $0 > 0 }) {
            let whole = totals.reduce(0, +)
            return (
                String(format: L("%@ of %@ MB"), megabytes(arrived), megabytes(whole)),
                min(1, Double(arrived) / Double(whole))
            )
        }
        let value =
            zip(written, totals).reduce(0.0) { $0 + ($1.1 > 0 ? min(1, Double($1.0) / Double($1.1)) : 0) }
            / Double(max(1, written.count))
        return (megabytes(arrived) + " MB", value)
    }
}

/// Reads an OpenStreetMap file in PBF format: just enough of it to get the roads and paths
/// near a track.
enum OSMFile {
    /// A reader for the protocol buffer encoding the format is built on.
    struct Reader {
        let bytes: UnsafeRawBufferPointer
        var position: Int
        let end: Int
        private(set) var valid = true

        init(_ bytes: UnsafeRawBufferPointer, from: Int, to: Int) {
            self.bytes = bytes
            position = from
            end = to
        }

        var atEnd: Bool { position >= end }

        mutating func varint() -> UInt64 {
            var value: UInt64 = 0
            for shift in stride(from: 0, through: 63, by: 7) {
                guard position < end else { break }
                let byte = bytes[position]
                position += 1
                // A UInt64 has only one bit left in the tenth byte.
                guard shift < 63 || byte <= 1 else { break }
                value |= UInt64(byte & 0x7F) << shift
                if byte & 0x80 == 0 { return value }
            }
            valid = false
            position = end
            return 0
        }

        mutating func signed() -> Int64 {
            let value = varint()
            return Int64(bitPattern: (value >> 1) ^ (0 &- (value & 1)))
        }

        /// Deltas in dense nodes and way references must not overflow their accumulated ID.
        mutating func addSigned(to value: inout Int64) -> Bool {
            let delta = signed()
            let sum = value.addingReportingOverflow(delta)
            guard valid, !sum.overflow else {
                valid = false
                position = end
                return false
            }
            value = sum.partialValue
            return true
        }

        /// The next field's number and wire type.
        mutating func field() -> (number: Int, wire: Int) {
            let key = varint()
            return (Int(key >> 3), Int(key & 7))
        }

        /// The byte range of a length-delimited field.
        mutating func range() -> (from: Int, to: Int) {
            let length = varint()
            guard valid, length <= UInt64(end - position) else {
                valid = false
                position = end
                return (end, end)
            }
            let from = position
            position += Int(length)
            return (from, position)
        }

        mutating func skip(wire: Int) {
            switch wire {
            case 0: _ = varint()
            case 1, 5:
                let count = wire == 1 ? 8 : 4
                guard count <= end - position else {
                    valid = false
                    position = end
                    return
                }
                position += count
            case 2: _ = range()
            default:
                valid = false
                position = end
            }
        }
    }

    // Bound allocations and header parsing for downloaded or damaged local cache files.
    static let maximumBlobSize = 32 * 1024 * 1024

    private struct Cell: Hashable { let x: Int32, y: Int32 }
    private static let cellSize = 0.005

    /// The pieces of the roads and paths that lie within some hundred metres of the samples.
    static func segments(
        in file: URL, near samples: [SurfaceLoader.Sample],
        progress: @escaping @Sendable (Double) -> Void
    ) throws -> [SurfaceLoader.Segment] {
        // The corridor around the track, as a set of grid cells.
        var corridor = Set<Cell>()
        for sample in samples {
            let x = Int32((sample.longitude / cellSize).rounded(.down))
            let y = Int32((sample.latitude / cellSize).rounded(.down))
            for dx in Int32(-2)...2 { for dy in Int32(-2)...2 { corridor.insert(Cell(x: x + dx, y: y + dy)) } }
        }

        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        return try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> [SurfaceLoader.Segment] in
            let blobs = try dataBlobs(bytes)

            let lock = NSLock()
            var finished = 0
            func step(of total: Int, offset: Double) {
                lock.lock()
                finished += 1
                let value = offset + 0.5 * Double(finished) / Double(total)
                lock.unlock()
                progress(value)
            }

            // First the nodes inside the corridor, then the ways that run through them. Nodes
            // come before ways in the file, so blobs with ways are noted for the second round.
            var nodes: [Int64: (Double, Double)] = [:]
            var wayBlobs: [Int] = []
            // A part that cannot be unpacked would leave roads out without a word, and the
            // track would be matched to whatever lies next to them.
            var unreadable = 0
            DispatchQueue.concurrentPerform(iterations: blobs.count) { index in
                guard let block = inflate(bytes, blobs[index]) else {
                    lock.lock()
                    unreadable += 1
                    lock.unlock()
                    return
                }
                var found: [(Int64, Double, Double)] = []
                let hasWays = block.withUnsafeBytes { readNodes($0, corridor: corridor, into: &found) }
                lock.lock()
                for (id, latitude, longitude) in found { nodes[id] = (latitude, longitude) }
                if hasWays { wayBlobs.append(index) }
                lock.unlock()
                step(of: blobs.count, offset: 0)
            }

            finished = 0
            var segments: [SurfaceLoader.Segment] = []
            let wayCount = max(1, wayBlobs.count)
            let frozenNodes = nodes
            let frozenWays = wayBlobs
            DispatchQueue.concurrentPerform(iterations: frozenWays.count) { index in
                guard let block = inflate(bytes, blobs[frozenWays[index]]) else {
                    lock.lock()
                    unreadable += 1
                    lock.unlock()
                    return
                }
                var found: [SurfaceLoader.Segment] = []
                block.withUnsafeBytes { readWays($0, nodes: frozenNodes, into: &found) }
                lock.lock()
                segments += found
                lock.unlock()
                step(of: wayCount, offset: 0.5)
            }
            guard unreadable == 0 else {
                throw SurfaceError(errorDescription: L("The map data file could not be read."))
            }
            return segments
        }
    }

    /// The file is a sequence of blobs, each with a small header in front: those with data.
    private static func dataBlobs(_ bytes: UnsafeRawBufferPointer) throws -> [(from: Int, to: Int)] {
        var blobs: [(from: Int, to: Int)] = []
        var position = 0
        func unreadable() -> SurfaceError { SurfaceError(errorDescription: L("The map data file could not be read.")) }
        while position < bytes.count {
            guard bytes.count - position >= 4 else { throw unreadable() }
            let headerLength =
                Int(bytes[position]) << 24 | Int(bytes[position + 1]) << 16 | Int(bytes[position + 2]) << 8
                | Int(bytes[position + 3])
            position += 4
            guard headerLength > 0, headerLength < 64 * 1024, headerLength <= bytes.count - position else {
                throw unreadable()
            }
            var header = Reader(bytes, from: position, to: position + headerLength)
            var isData = false
            var size: UInt64 = 0
            while !header.atEnd {
                let (number, wire) = header.field()
                if number == 1, wire == 2 {
                    let (from, to) = header.range()
                    isData = String(decoding: bytes[from..<to], as: UTF8.self) == "OSMData"
                } else if number == 3, wire == 0 {
                    size = header.varint()
                } else {
                    header.skip(wire: wire)
                }
            }
            position += headerLength
            guard header.valid, size > 0, size <= UInt64(maximumBlobSize), size <= UInt64(bytes.count - position)
            else { throw unreadable() }
            let end = position + Int(size)
            if isData { blobs.append((position, end)) }
            position = end
        }
        guard !blobs.isEmpty else { throw SurfaceError(errorDescription: L("The map data file could not be read.")) }
        return blobs
    }

    // MARK: Places

    /// A place of a kind an athlete looks for, as the file has it: a node, or the middle of a way.
    struct Place {
        /// The node's id; for a way its id, negative.
        let id: Int64
        let kind: SupplyKind
        var alternative: SupplyKind? = nil
        let name: String
        let hours: String?
        /// How much there is to get, see SupplyLoader.rank.
        let rank: Int
        let latitude: Double
        let longitude: Double
    }

    /// The keys read from a node or way to tell what it is.
    private static let placeKeys: Set<String> = [
        "amenity", "shop", "tourism", "man_made", "natural", "drinking_water",
        "access", "name", "brand", "operator", "opening_hours", "tents", "caravans", "shelter_type",
    ]
    /// Without one of these it is no place to look at further.
    private static let placeMainKeys: Set<String> = ["amenity", "shop", "tourism", "man_made", "natural"]

    /// Where the keys that matter are in a block's string table.
    private static func placeKeyIndexes(_ block: Block, _ bytes: UnsafeRawBufferPointer) -> [Int: String] {
        var wanted: [Int: String] = [:]
        for (index, range) in block.strings.enumerated() where range.to - range.from <= 14 && range.to - range.from >= 4
        {
            let key = String(decoding: UnsafeRawBufferPointer(rebasing: bytes[range.from..<range.to]), as: UTF8.self)
            if placeKeys.contains(key) { wanted[index] = key }
        }
        return wanted
    }

    /// The places for supply (SupplyLoader.kind) within reach metres of the points, which are
    /// places along a track about as close together as the reach.
    static func places(
        in file: URL, near points: [(latitude: Double, longitude: Double)], reach: Double,
        progress: @escaping @Sendable (Double) -> Void
    ) throws -> [Place] {
        var corridor = Set<Cell>()
        for point in points {
            let x = Int32((point.longitude / cellSize).rounded(.down))
            let y = Int32((point.latitude / cellSize).rounded(.down))
            let ny = Int32((reach / (cellSize * 111_195)).rounded(.up))
            let nx = Int32((reach / (cellSize * 111_195 * max(0.01, cos(point.latitude * .pi / 180)))).rounded(.up))
            for dx in -nx...nx { for dy in -ny...ny { corridor.insert(Cell(x: x + dx, y: y + dy)) } }
        }
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        return try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> [Place] in
            let blobs = try dataBlobs(bytes)
            let lock = NSLock()
            var finished = 0
            func step(of total: Int, offset: Double) {
                lock.lock()
                finished += 1
                let value = offset + 0.5 * Double(finished) / Double(total)
                lock.unlock()
                progress(value)
            }
            // A wide corridor can contain millions of nodes. Read the ways first so only
            // nodes belonging to a place need to be kept for its centre.
            var ways: [PlaceWay] = []
            var nodeBlobs: [Int] = []
            var unreadable = 0
            DispatchQueue.concurrentPerform(iterations: blobs.count) { index in
                guard let block = inflate(bytes, blobs[index]) else {
                    lock.lock()
                    unreadable += 1
                    lock.unlock()
                    return
                }
                var found: [PlaceWay] = []
                let hasNodes = block.withUnsafeBytes { readPlaceWays($0, into: &found) }
                lock.lock()
                ways += found
                if hasNodes { nodeBlobs.append(index) }
                lock.unlock()
                step(of: blobs.count, offset: 0)
            }
            try Task.checkCancellation()
            finished = 0
            let referenced = Set(ways.lazy.flatMap { $0.refs })
            var nodes: [Int64: (Double, Double)] = [:]
            var places: [Place] = []
            let frozenBlobs = nodeBlobs
            DispatchQueue.concurrentPerform(iterations: frozenBlobs.count) { index in
                guard let block = inflate(bytes, blobs[frozenBlobs[index]]) else {
                    lock.lock()
                    unreadable += 1
                    lock.unlock()
                    return
                }
                var found: [(Int64, Double, Double)] = []
                var foundPlaces: [Place] = []
                block.withUnsafeBytes {
                    readPlaceNodes($0, corridor: corridor, referenced: referenced, into: &found, places: &foundPlaces)
                }
                lock.lock()
                for (id, latitude, longitude) in found { nodes[id] = (latitude, longitude) }
                places += foundPlaces
                lock.unlock()
                step(of: frozenBlobs.count, offset: 0.5)
            }
            for way in ways {
                let points = way.refs.compactMap { nodes[$0] }
                guard !points.isEmpty else { continue }
                let latitude = points.reduce(0) { $0 + $1.0 } / Double(points.count)
                let longitude = points.reduce(0) { $0 + $1.1 } / Double(points.count)
                if let place = place(id: -way.id, tags: way.tags, latitude: latitude, longitude: longitude) {
                    places.append(place)
                }
            }
            guard unreadable == 0 else {
                throw SurfaceError(errorDescription: L("The map data file could not be read."))
            }
            return places
        }
    }

    static func place(id: Int64, tags: [String: String], latitude: Double, longitude: Double) -> Place? {
        guard let kind = SupplyLoader.kind(tags: tags) else { return nil }
        // Keep one OSM id even when either filter would find the same site.
        let alternative: SupplyKind?
        switch kind {
        case .camping where tags["caravans"] != "no": alternative = .caravan
        case .caravan where tags["tents"] != "no": alternative = .camping
        default: alternative = nil
        }
        return Place(
            id: id, kind: kind, alternative: alternative, name: tags["name"] ?? tags["brand"] ?? tags["operator"] ?? "",
            hours: tags["opening_hours"], rank: SupplyLoader.rank(tags: tags), latitude: latitude, longitude: longitude)
    }

    private static func readPlaceNodes(
        _ bytes: UnsafeRawBufferPointer, corridor: Set<Cell>, referenced: Set<Int64>,
        into found: inout [(Int64, Double, Double)], places: inout [Place]
    ) {
        let block = Block(bytes, withStrings: true)
        let wanted = placeKeyIndexes(block, bytes)
        func text(_ index: Int) -> String {
            guard block.strings.indices.contains(index) else { return "" }
            let range = block.strings[index]
            return String(decoding: UnsafeRawBufferPointer(rebasing: bytes[range.from..<range.to]), as: UTF8.self)
        }
        for group in block.groups {
            var reader = Reader(bytes, from: group.from, to: group.to)
            while !reader.atEnd {
                let (number, wire) = reader.field()
                guard number == 2, wire == 2 else {
                    reader.skip(wire: wire)
                    continue
                }
                let (from, to) = reader.range()
                var dense = Reader(bytes, from: from, to: to)
                var ids: (from: Int, to: Int)?
                var latitudes: (from: Int, to: Int)?
                var longitudes: (from: Int, to: Int)?
                var keysValues: (from: Int, to: Int)?
                while !dense.atEnd {
                    let (n, w) = dense.field()
                    switch (n, w) {
                    case (1, 2): ids = dense.range()
                    case (8, 2): latitudes = dense.range()
                    case (9, 2): longitudes = dense.range()
                    case (10, 2): keysValues = dense.range()
                    default: dense.skip(wire: w)
                    }
                }
                guard let ids, let latitudes, let longitudes else { continue }
                var idReader = Reader(bytes, from: ids.from, to: ids.to)
                var latitudeReader = Reader(bytes, from: latitudes.from, to: latitudes.to)
                var longitudeReader = Reader(bytes, from: longitudes.from, to: longitudes.to)
                // The tags of all nodes in one list: key, value, key, value, 0 for each node.
                var tagReader = keysValues.map { Reader(bytes, from: $0.from, to: $0.to) }
                var id: Int64 = 0
                var rawLatitude: Int64 = 0
                var rawLongitude: Int64 = 0
                var tags: [String: String] = [:]
                while !idReader.atEnd, !latitudeReader.atEnd, !longitudeReader.atEnd {
                    guard idReader.addSigned(to: &id), latitudeReader.addSigned(to: &rawLatitude),
                        longitudeReader.addSigned(to: &rawLongitude),
                        let latitude = coordinate(
                            rawLatitude, granularity: block.granularity, offset: block.latitudeOffset),
                        let longitude = coordinate(
                            rawLongitude, granularity: block.granularity, offset: block.longitudeOffset),
                        (-90...90).contains(latitude), (-180...180).contains(longitude)
                    else { break }
                    let cell = Cell(
                        x: Int32((longitude / cellSize).rounded(.down)), y: Int32((latitude / cellSize).rounded(.down)))
                    let inside = corridor.contains(cell)
                    if inside, referenced.contains(id) { found.append((id, latitude, longitude)) }
                    guard tagReader != nil else { continue }
                    tags.removeAll(keepingCapacity: true)
                    while !tagReader!.atEnd {
                        let key = Int(clamping: tagReader!.varint())
                        if key == 0 { break }
                        let value = Int(clamping: tagReader!.varint())
                        if inside, !wanted.isEmpty, let name = wanted[key] { tags[name] = text(value) }
                    }
                    if inside, !tags.isEmpty, !placeMainKeys.isDisjoint(with: tags.keys),
                        let place = place(id: id, tags: tags, latitude: latitude, longitude: longitude)
                    {
                        places.append(place)
                    }
                }
            }
        }
    }

    private struct PlaceWay {
        let id: Int64
        let tags: [String: String]
        let refs: [Int64]
    }

    /// Collects ways that are places. True if the block also needs to be read for dense nodes.
    private static func readPlaceWays(_ bytes: UnsafeRawBufferPointer, into found: inout [PlaceWay]) -> Bool {
        var hasNodes = false
        let block = Block(bytes, withStrings: true)
        let wanted = placeKeyIndexes(block, bytes)
        let mayHavePlaces = !placeMainKeys.isDisjoint(with: wanted.values)
        func text(_ index: Int) -> String {
            guard block.strings.indices.contains(index) else { return "" }
            let range = block.strings[index]
            return String(decoding: UnsafeRawBufferPointer(rebasing: bytes[range.from..<range.to]), as: UTF8.self)
        }
        for group in block.groups {
            var reader = Reader(bytes, from: group.from, to: group.to)
            while !reader.atEnd {
                let (number, wire) = reader.field()
                if number == 2 { hasNodes = true }
                guard number == 3, wire == 2, mayHavePlaces else {
                    reader.skip(wire: wire)
                    continue
                }
                let (from, to) = reader.range()
                var way = Reader(bytes, from: from, to: to)
                var wayID: Int64 = 0
                var keys: (from: Int, to: Int)?
                var values: (from: Int, to: Int)?
                var refs: (from: Int, to: Int)?
                while !way.atEnd {
                    let (n, w) = way.field()
                    switch (n, w) {
                    case (1, 0): wayID = Int64(bitPattern: way.varint())
                    case (2, 2): keys = way.range()
                    case (3, 2): values = way.range()
                    case (8, 2): refs = way.range()
                    default: way.skip(wire: w)
                    }
                }
                guard let keys, let values, let refs else { continue }
                var tags: [String: String] = [:]
                var keyReader = Reader(bytes, from: keys.from, to: keys.to)
                var valueReader = Reader(bytes, from: values.from, to: values.to)
                while !keyReader.atEnd, !valueReader.atEnd {
                    let key = Int(clamping: keyReader.varint())
                    let value = Int(clamping: valueReader.varint())
                    if let name = wanted[key] { tags[name] = text(value) }
                }
                guard !tags.isEmpty, !placeMainKeys.isDisjoint(with: tags.keys), SupplyLoader.kind(tags: tags) != nil
                else { continue }
                var refReader = Reader(bytes, from: refs.from, to: refs.to)
                var id: Int64 = 0
                var ids: [Int64] = []
                while !refReader.atEnd {
                    guard refReader.addSigned(to: &id) else { break }
                    ids.append(id)
                }
                if wayID > 0, !ids.isEmpty { found.append(PlaceWay(id: wayID, tags: tags, refs: ids)) }
            }
        }
        return hasNodes
    }

    /// The uncompressed content of a blob.
    static func inflate(_ bytes: UnsafeRawBufferPointer, _ blob: (from: Int, to: Int)) -> [UInt8]? {
        var reader = Reader(bytes, from: blob.from, to: blob.to)
        var rawSize = 0
        var raw: (from: Int, to: Int)?
        var zlib: (from: Int, to: Int)?
        while !reader.atEnd {
            let (number, wire) = reader.field()
            switch (number, wire) {
            case (1, 2): raw = reader.range()
            case (2, 0): rawSize = Int(clamping: reader.varint())
            case (3, 2): zlib = reader.range()
            default: reader.skip(wire: wire)
            }
        }
        guard reader.valid, rawSize <= maximumBlobSize else { return nil }
        if let raw {
            guard raw.to - raw.from <= maximumBlobSize else { return nil }
            return Array(UnsafeRawBufferPointer(rebasing: bytes[raw.from..<raw.to]))
        }
        // zlib data: two bytes of header, then a deflate stream.
        guard let zlib, rawSize > 0, zlib.to - zlib.from > 6, let base = bytes.baseAddress else { return nil }
        var output = [UInt8](repeating: 0, count: rawSize)
        let written = output.withUnsafeMutableBytes { target in
            compression_decode_buffer(
                target.bindMemory(to: UInt8.self).baseAddress!, rawSize,
                base.advanced(by: zlib.from + 2).assumingMemoryBound(to: UInt8.self), zlib.to - zlib.from - 2,
                nil, COMPRESSION_ZLIB)
        }
        return written == rawSize ? output : nil
    }

    static func coordinate(_ raw: Int64, granularity: Int64, offset: Int64) -> Double? {
        let scaled = raw.multipliedReportingOverflow(by: granularity)
        guard !scaled.overflow else { return nil }
        let shifted = scaled.partialValue.addingReportingOverflow(offset)
        guard !shifted.overflow else { return nil }
        return 1e-9 * Double(shifted.partialValue)
    }

    private struct Block {
        var strings: [(from: Int, to: Int)] = []
        var groups: [(from: Int, to: Int)] = []
        var granularity: Int64 = 100
        var latitudeOffset: Int64 = 0
        var longitudeOffset: Int64 = 0

        init(_ bytes: UnsafeRawBufferPointer, withStrings: Bool) {
            var reader = Reader(bytes, from: 0, to: bytes.count)
            while !reader.atEnd {
                let (number, wire) = reader.field()
                switch (number, wire) {
                case (1, 2):
                    let (from, to) = reader.range()
                    guard withStrings else { continue }
                    var table = Reader(bytes, from: from, to: to)
                    while !table.atEnd {
                        let (n, w) = table.field()
                        if n == 1, w == 2 { strings.append(table.range()) } else { table.skip(wire: w) }
                    }
                case (2, 2): groups.append(reader.range())
                case (17, 0): granularity = Int64(clamping: reader.varint())
                case (19, 0): latitudeOffset = Int64(bitPattern: reader.varint())
                case (20, 0): longitudeOffset = Int64(bitPattern: reader.varint())
                default: reader.skip(wire: wire)
                }
            }
        }
    }

    /// Collects the block's nodes that lie in the corridor. True if the block holds ways.
    private static func readNodes(
        _ bytes: UnsafeRawBufferPointer, corridor: Set<Cell>, into found: inout [(Int64, Double, Double)]
    ) -> Bool {
        let block = Block(bytes, withStrings: false)
        var hasWays = false
        for group in block.groups {
            var reader = Reader(bytes, from: group.from, to: group.to)
            while !reader.atEnd {
                let (number, wire) = reader.field()
                if number == 3 { hasWays = true }
                guard number == 2, wire == 2 else {
                    reader.skip(wire: wire)
                    continue
                }
                // Dense nodes: ids, latitudes and longitudes as three packed lists of differences.
                let (from, to) = reader.range()
                var dense = Reader(bytes, from: from, to: to)
                var ids: (from: Int, to: Int)?
                var latitudes: (from: Int, to: Int)?
                var longitudes: (from: Int, to: Int)?
                while !dense.atEnd {
                    let (n, w) = dense.field()
                    switch (n, w) {
                    case (1, 2): ids = dense.range()
                    case (8, 2): latitudes = dense.range()
                    case (9, 2): longitudes = dense.range()
                    default: dense.skip(wire: w)
                    }
                }
                guard let ids, let latitudes, let longitudes else { continue }
                var idReader = Reader(bytes, from: ids.from, to: ids.to)
                var latitudeReader = Reader(bytes, from: latitudes.from, to: latitudes.to)
                var longitudeReader = Reader(bytes, from: longitudes.from, to: longitudes.to)
                var id: Int64 = 0
                var rawLatitude: Int64 = 0
                var rawLongitude: Int64 = 0
                while !idReader.atEnd, !latitudeReader.atEnd, !longitudeReader.atEnd {
                    guard idReader.addSigned(to: &id), latitudeReader.addSigned(to: &rawLatitude),
                        longitudeReader.addSigned(to: &rawLongitude),
                        let latitude = coordinate(
                            rawLatitude, granularity: block.granularity, offset: block.latitudeOffset),
                        let longitude = coordinate(
                            rawLongitude, granularity: block.granularity, offset: block.longitudeOffset),
                        (-90...90).contains(latitude), (-180...180).contains(longitude)
                    else { break }
                    let cell = Cell(
                        x: Int32((longitude / cellSize).rounded(.down)), y: Int32((latitude / cellSize).rounded(.down)))
                    if corridor.contains(cell) { found.append((id, latitude, longitude)) }
                }
            }
        }
        return hasWays
    }

    /// Collects the pieces of the block's roads and paths whose two ends are known nodes.
    private static func readWays(
        _ bytes: UnsafeRawBufferPointer, nodes: [Int64: (Double, Double)], into found: inout [SurfaceLoader.Segment]
    ) {
        let block = Block(bytes, withStrings: true)
        func text(_ index: Int) -> String {
            guard block.strings.indices.contains(index) else { return "" }
            let range = block.strings[index]
            return String(decoding: UnsafeRawBufferPointer(rebasing: bytes[range.from..<range.to]), as: UTF8.self)
        }
        // Where the keys that matter are in this block's string table.
        var wanted: [Int: String] = [:]
        for (index, range) in block.strings.enumerated() where range.to - range.from <= 9 {
            let key = text(index)
            if key == "highway" || key == "surface" || key == "tracktype" || key == "area" { wanted[index] = key }
        }
        guard wanted.values.contains("highway") else { return }

        for group in block.groups {
            var reader = Reader(bytes, from: group.from, to: group.to)
            while !reader.atEnd {
                let (number, wire) = reader.field()
                guard number == 3, wire == 2 else {
                    reader.skip(wire: wire)
                    continue
                }
                let (from, to) = reader.range()
                var way = Reader(bytes, from: from, to: to)
                var keys: (from: Int, to: Int)?
                var values: (from: Int, to: Int)?
                var refs: (from: Int, to: Int)?
                while !way.atEnd {
                    let (n, w) = way.field()
                    switch (n, w) {
                    case (2, 2): keys = way.range()
                    case (3, 2): values = way.range()
                    case (8, 2): refs = way.range()
                    default: way.skip(wire: w)
                    }
                }
                guard let keys, let values, let refs else { continue }
                var tags: [String: String] = [:]
                var keyReader = Reader(bytes, from: keys.from, to: keys.to)
                var valueReader = Reader(bytes, from: values.from, to: values.to)
                while !keyReader.atEnd, !valueReader.atEnd {
                    let key = Int(clamping: keyReader.varint())
                    let value = Int(clamping: valueReader.varint())
                    if let name = wanted[key] { tags[name] = text(value) }
                }
                guard let highway = tags["highway"], !SurfaceLoader.ignoredHighways.contains(highway),
                    tags["area"] != "yes"
                else { continue }
                let kind = SurfaceKind(tags: tags)
                let penalty = highway == "footway" || highway == "pedestrian" ? 8.0 : 0

                var refReader = Reader(bytes, from: refs.from, to: refs.to)
                var id: Int64 = 0
                var previous: (Double, Double)?
                while !refReader.atEnd {
                    guard refReader.addSigned(to: &id) else { break }
                    let here = nodes[id]
                    if let previous, let here {
                        found.append(
                            SurfaceLoader.Segment(
                                ax: previous.1, ay: previous.0, bx: here.1, by: here.0, kind: kind, penalty: penalty))
                    }
                    previous = here
                }
            }
        }
    }
}

/// What the surface feature keeps on disk: the regions' map data and the surfaces found for
/// the tracks. For the settings window, which shows its size and can delete it.
final class SurfaceStore: ObservableObject {
    static let shared = SurfaceStore()

    @Published private(set) var usedBytes: Int64 = 0
    @Published private(set) var regionCount = 0

    private var directories: [URL] {
        [OSMExtracts.directory]
            + ["surface", "supply"].map {
                OSMExtracts.directory.deletingLastPathComponent().appendingPathComponent($0, isDirectory: true)
            }
    }

    private func files() -> [URL] {
        directories.flatMap {
            (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        }
    }

    func refresh() {
        let all = files()
        usedBytes = all.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        regionCount = all.filter { $0.pathExtension == "pbf" }.count
    }

    func clear() {
        for file in files() { try? FileManager.default.removeItem(at: file) }
        refresh()
    }
}
