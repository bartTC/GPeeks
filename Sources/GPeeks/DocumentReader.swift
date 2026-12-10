import Foundation

/// File access and GPX parsing run away from the UI. The window owns result validity.
enum DocumentReader {
    static func load(_ url: URL) async throws -> GPXTrack {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try GPXLoader.load(url: url) })
            }
        }
    }
}
