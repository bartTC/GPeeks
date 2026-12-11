import Foundation

/// The shared region lookup, consent and download flow for surface and supply.
/// It owns no window state; the caller checks its file generation before using the result.
enum MapDataLoader {
    enum Result {
        case ready([OSMExtract])
        case needsData(String, Int64)
    }

    static func prepare(
        places: [(latitude: Double, longitude: Double)], download: Bool,
        progress: @escaping @Sendable (_ phase: String, _ text: String, _ value: Double) -> Void
    ) async throws -> Result {
        let extracts = try await OSMExtracts.covering(places)
        try Task.checkCancellation()
        guard !extracts.isEmpty else {
            throw SurfaceError(errorDescription: L("No map data is available for this region."))
        }
        let missing = extracts.filter { !$0.isDownloaded }
        if !missing.isEmpty, !download {
            var total: Int64 = 0
            for extract in missing {
                try Task.checkCancellation()
                total += await OSMExtracts.downloadSize(of: extract) ?? 0
            }
            try Task.checkCancellation()
            return .needsData(missing.map(\.name).joined(separator: ", "), total)
        }
        // Up to three regions at once: Geofabrik gives each connection only so much.
        let label = String(format: L("Downloading %@ …"), missing.map(\.name).joined(separator: ", "))
        progress(label, label, 0)
        let combined = CombinedProgress(count: missing.count)
        try await OSMExtracts.forEach(missing, atMost: 3) { index, extract in
            try await OSMExtracts.download(extract) { written, total in
                let (megabytes, value) = combined.update(index, written: written, total: total)
                progress(label, label + " " + megabytes, value)
            }
        }
        try Task.checkCancellation()
        return .ready(extracts)
    }
}
