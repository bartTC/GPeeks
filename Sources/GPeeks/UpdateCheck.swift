import Foundation

enum UpdateRequest: Equatable {
    case automatic, manual
    case file(GPXRequirements)
}

struct AppRelease: Decodable, Equatable {
    let version: String
    let minimumMacOS: String
    let reader: Int
    let writer: Int
}

/// Only the two supported version forms (1.2 and 1.2.3) take part in comparisons.
/// Missing or unrecognised data must never produce an "up to date" answer.
struct UpdateCheck {
    enum Decision { case current, available, readOnly, unsupported, systemTooOld }
    static let automaticKey = "automaticallyCheckForUpdates"
    private static let lastKey = "lastUpdateCheck"
    private static let skipKey = "skippedUpdateVersion"

    let defaults: UserDefaults
    let installed: String
    let system: String

    func shouldCheck(at now: Date) -> Bool {
        guard defaults.object(forKey: Self.automaticKey) as? Bool ?? true else { return false }
        guard let last = defaults.object(forKey: Self.lastKey) as? Date else { return true }
        return !(0..<86400).contains(now.timeIntervalSince(last))
    }

    func recordCheck(at now: Date) { defaults.set(now, forKey: Self.lastKey) }
    func remindLater(at now: Date) {
        defaults.removeObject(forKey: Self.skipKey)
        recordCheck(at: now)
    }

    func skip(_ version: String) { defaults.set(version, forKey: Self.skipKey) }

    /// Nil means that no notification is due. An explicit check always returns a result or an error.
    @MainActor func lookup(_ request: UpdateRequest, at now: Date, load: (URL) async throws -> Data)
        async throws -> (release: AppRelease, decision: Decision, notes: Data?)?
    {
        if request == .automatic && !shouldCheck(at: now) { return nil }
        recordCheck(at: now)
        do {
            let data = try await load(Services.updates)
            let release = try JSONDecoder().decode(AppRelease.self, from: data)
            guard !Task.isCancelled, let result = try decision(release, for: request) else { return nil }
            let notes = result == .available || result == .readOnly ? try? await load(Services.releaseNotes) : nil
            return (release, result, notes)
        } catch {
            if request == .automatic { return nil }
            throw error
        }
    }

    private func components(_ value: String) throws -> [Int] {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { throw URLError(.cannotParseResponse) }
        var result = try parts.map { part in
            guard part.utf8.allSatisfy({ (48...57).contains($0) }), let number = Int(part) else {
                throw URLError(.cannotParseResponse)
            }
            return number
        }
        if result.count == 2 { result.append(0) }
        return result
    }

    func decision(_ release: AppRelease, for request: UpdateRequest) throws -> Decision? {
        let newer = try components(installed).lexicographicallyPrecedes(components(release.version))
        let needsSystem = try components(system).lexicographicallyPrecedes(components(release.minimumMacOS))
        guard (1...999_999_999).contains(release.reader), (1...999_999_999).contains(release.writer) else {
            throw URLError(.cannotParseResponse)
        }
        if request == .automatic && (!newer || needsSystem || defaults.string(forKey: Self.skipKey) == release.version)
        {
            return nil
        }
        if case .file(let required) = request {
            guard newer, release.reader >= required.reader else { return .unsupported }
            if release.writer < required.writer {
                guard required.reader > GPXCompatibility.reader else { return .unsupported }
                return needsSystem ? .systemTooOld : .readOnly
            }
        }
        guard newer else { return .current }
        return needsSystem ? .systemTooOld : .available
    }
}
