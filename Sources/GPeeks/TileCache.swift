import Foundation

/// The map tiles kept on disk: where they live, how much room they may take, and cleaning up.
/// Tiles are written and read by TileRenderer; this class only manages the folder.
final class TileCache: ObservableObject {
    static let shared = TileCache()

    /// UserDefaults key of the size limit in megabytes.
    static let limitKey = "tileCacheLimitMB"
    static let defaultLimitMB = 1024

    /// ~/Library/Caches/GPeeks/tiles, with one subfolder per map source.
    let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("GPeeks/tiles", isDirectory: true)

    @Published private(set) var usedBytes: Int64 = 0
    @Published private(set) var tileCount = 0

    private let queue = DispatchQueue(label: "tiles.cache", qos: .utility)
    private var storedSincePrune = 0  // only touched on queue

    private var limitBytes: Int64 {
        let megabytes = UserDefaults.standard.integer(forKey: Self.limitKey)
        return Int64(megabytes > 0 ? megabytes : Self.defaultLimitMB) << 20
    }

    /// Marks a tile as just used, so that pruning removes it last. Reading a file does not
    /// reliably update its access date on APFS, hence the explicit write.
    func noteRead(_ file: URL) {
        var file = file
        var values = URLResourceValues()
        values.contentAccessDate = Date()
        try? file.setResourceValues(values)
    }

    /// Called after a downloaded tile was written; checks the size limit every 200 tiles.
    func noteStored() {
        queue.async {
            self.storedSincePrune += 1
            if self.storedSincePrune >= 200 { self.scanAndPrune() }
        }
    }

    /// Measures the cache and, when it is over the limit, deletes the tiles that have not been
    /// used for the longest time until it is down to 80 % of the limit.
    func prune() {
        queue.async { self.scanAndPrune() }
    }

    func clear() {
        queue.async {
            try? FileManager.default.removeItem(at: self.directory)
            self.storedSincePrune = 0
            self.publish(bytes: 0, count: 0)
        }
    }

    private func scanAndPrune() {
        storedSincePrune = 0
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .totalFileAllocatedSizeKey,
            .contentAccessDateKey, .contentModificationDateKey,
        ]
        var files: [(url: URL, size: Int64, used: Date)] = []
        var total: Int64 = 0
        if let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: Array(keys)) {
            for case let url as URL in enumerator {
                guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else {
                    continue
                }
                let size = Int64(values.totalFileAllocatedSize ?? 0)
                let used = values.contentAccessDate ?? values.contentModificationDate ?? .distantPast
                files.append((url, size, used))
                total += size
            }
        }
        var count = files.count
        let limit = limitBytes
        if total > limit {
            let target = limit / 10 * 8
            for file in files.sorted(by: { $0.used < $1.used }) {
                if total <= target { break }
                if (try? FileManager.default.removeItem(at: file.url)) != nil {
                    total -= file.size
                    count -= 1
                }
            }
        }
        publish(bytes: total, count: count)
    }

    private func publish(bytes: Int64, count: Int) {
        DispatchQueue.main.async {
            self.usedBytes = bytes
            self.tileCount = count
        }
    }
}
