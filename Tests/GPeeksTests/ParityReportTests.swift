import AppKit
import Testing

@testable import GPeeks

extension AllTests {
    /// Writes what the Mac app reads and works out from every file in Fixtures, for Companion to be
    /// compared with. `just gpx parity` says where the report goes; without it there is none.
    @MainActor @Suite struct ParityReportTests {
        /// Companion/tests/parity/report.ts describes the fields.
        struct Report: Encodable {
            let files: [String: Entry]
        }

        struct Entry: Encodable {
            enum Status: String, Encodable { case read, refused, knownIssue }

            var status: Status
            @Null var sport: String? = nil
            @Null var surface: [String]? = nil
            @Null var waypoints: [Place]? = nil
            @Null var plan: Plan? = nil
        }

        struct Place: Encodable {
            let name: String
            let kind: String
            @Null var symbol: String?
            @Null var note: String?
            let lat: Double
            let lon: Double
            @Null var elevation: Double?
            @Null var distance: Double?
            @Null var stop: Double?
            @Null var cutoff: Double?
            @Null var unreadableCutoff: String?
            let hidden: Bool
            let endsStage: Bool

            init(_ waypoint: Waypoint) {
                name = waypoint.name
                kind = waypoint.kind.rawValue
                symbol = waypoint.symbol
                note = waypoint.note
                lat = waypoint.coordinate.latitude
                lon = waypoint.coordinate.longitude
                elevation = waypoint.elevation
                distance = waypoint.distance
                stop = waypoint.stop
                cutoff = waypoint.cutoff?.timeIntervalSince1970
                unreadableCutoff = waypoint.unreadableCutoff
                hidden = waypoint.hidden
                endsStage = waypoint.endsStage
            }
        }

        struct Plan: Encodable {
            let movingEvery50m: [Double]
            let moving: Double
            let elapsed: Double
            let arrivals: [Double]
            let margins: [Double?]
        }

        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        @Test(.enabled(if: ProcessInfo.processInfo.environment["GPEEKS_PARITY_REPORT"] != nil))
        func writesTheReport() async throws {
            let folder = URL(
                fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GPEEKS_PARITY_REPORT"]))
            // Use the factory defaults for fields missing from the GPX, even on a developer's Mac.
            let defaults = UserDefaults.standard
            let original = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
            defer { defaults.setVolatileDomain(original, forName: UserDefaults.argumentDomain) }
            var rideDefaults: [String: Any] = [
                RideSettings.powerKey: RideSettings.defaultPower, RideSettings.massKey: RideSettings.defaultMass,
                RideSettings.bikeKey: RideSettings.defaultBike.rawValue,
                RideSettings.maxSpeedKey: RideSettings.defaultMaxSpeed,
                RideSettings.pauseKey: RideSettings.defaultPause, RideSettings.fatigueKey: RideSettings.defaultFatigue,
            ]
            for sport in [Sport.hiking, .running] {
                rideDefaults[FootSettings.paceKey(sport)] = FootSettings.defaultPace(sport)
                rideDefaults[FootSettings.climbRateKey(sport)] = FootSettings.defaultClimbRate(sport)
                rideDefaults[FootSettings.pauseKey(sport)] = FootSettings.defaultPause
                rideDefaults[FootSettings.fatigueKey(sport)] = FootSettings.defaultFatigue
            }
            defaults.setVolatileDomain(
                original.merging(rideDefaults) { _, value in value }, forName: UserDefaults.argumentDomain)

            var files: [String: Entry] = [:]
            for path in try FixtureFilesTests.catalog.get().keys {
                if FixtureFilesTests.knownIssues.contains(path) {
                    files[path] = Entry(status: .knownIssue)
                    continue
                }
                let track: GPXTrack
                do {
                    track = try GPXLoader.load(url: FixtureFilesTests.url(path))
                } catch is GPXError {
                    files[path] = Entry(status: .refused)
                    continue
                }
                let settings = track.settings ?? .defaults
                files[path] = Entry(
                    status: .read, sport: settings.sport.rawValue, surface: track.savedSurface.map(\.gpxName),
                    waypoints: track.waypoints.map(Place.init), plan: Self.plan(track, settings))
                if !track.savedSurface.isEmpty {
                    try await Self.save(track, path, to: folder.appendingPathComponent("saved/" + path))
                }
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(Report(files: files)).write(to: folder.appendingPathComponent("swift.json"))
        }

        private static func plan(_ track: GPXTrack, _ settings: FileSettings) -> Plan? {
            guard let estimate = TimeEstimate(track: track, settings: settings.pace) else { return nil }
            // The same distances as in Companion's report, independent of either model's stretches.
            var samples: [Double] = []
            var metres = 50.0
            while metres <= track.totalDistance {
                samples.append(estimate.movingTime(at: metres))
                metres += 50
            }
            let times = RouteTimes(
                estimate: estimate, start: settings.start, waypoints: track.waypoints, darkSpans: [], sunEvents: [])
            let located = track.waypoints.filter { $0.distance != nil }
            // Companion retains a timing for each GPX pin, but all pins at the destination share
            // the single deadline in the Mac app's Companion preview.
            let finish = TimelineRow.rows(
                of: located, length: track.totalDistance, finishCutoff: settings.cutoff
            ).first?.cutoff
            var margins = located.map { point in
                let cutoff = point.distance == track.totalDistance ? finish : point.cutoff
                return times.reserve(before: cutoff, at: point.distance)?.seconds
            }
            margins.append(times.reserve(before: finish, at: track.totalDistance)?.seconds)
            return Plan(
                movingEvery50m: samples, moving: estimate.movingTime, elapsed: times.elapsed(at: track.totalDistance),
                arrivals: located.compactMap { $0.distance.map(times.elapsed(at:)) }, margins: margins)
        }

        /// A fresh export for Companion to open, including newly grouped and rounded surface ranges.
        private static func save(_ track: GPXTrack, _ path: String, to target: URL) async throws {
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if path == "surface/hiking.gpx" {
                let refreshed = try await SavedSurfaceTests.refreshedHike(needsDownload: true)
                try FileManager.default.copyItem(at: refreshed, to: target)
            } else {
                try GPXWriter.write(
                    track.waypoints, settings: track.settings ?? .defaults, source: FixtureFilesTests.url(path),
                    to: target, in: .gmt, surface: GPXSurface(track, kinds: track.savedSurface))
            }
        }
    }
}

/// Writes nil as null. A synthesized encoder leaves the key out, and a field missing from the
/// report could then not be told from one that has no value.
@propertyWrapper struct Null<Value: Encodable>: Encodable {
    var wrappedValue: Value?

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let wrappedValue { try container.encode(wrappedValue) } else { try container.encodeNil() }
    }
}
