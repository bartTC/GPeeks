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
        for (number, extract) in missing.enumerated() {
            try Task.checkCancellation()
            let label = String(format: L("Downloading %@ …"), extract.name)
            progress(label, label, Double(number) / Double(missing.count))
            try await OSMExtracts.download(extract) { written, total in
                let megabytes = { (bytes: Int64) in Format.whole(Double(bytes) / 1_000_000) }
                let text =
                    total > 0
                    ? label + " " + megabytes(written) + " / " + megabytes(total) + " MB"
                    : label + " " + megabytes(written) + " MB"
                let value = total > 0 ? Double(written) / Double(total) : 0
                progress(label, text, (Double(number) + value) / Double(missing.count))
            }
        }
        try Task.checkCancellation()
        return .ready(extracts)
    }
}
