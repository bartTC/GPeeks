import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @MainActor @Suite struct SavedSurfaceTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        func copy(_ name: String = "hiking") throws -> URL {
            try Fixture.file(String(contentsOf: FixtureFilesTests.url("surface/\(name).gpx"), encoding: .utf8))
        }

        @Test(arguments: Sport.allCases)
        func mountainSurfaceSlowsEverySport(_ sport: Sport) throws {
            let name = "mountains-" + sport.rawValue
            let mixed = try GPXLoader.load(url: copy(name))
            let plain = try GPXLoader.load(url: copy(name + "-plain"))
            let settings = try #require(mixed.settings)
            #expect(settings.sport == sport)
            #expect(plain.settings == settings)
            #expect(mixed.totalDistance == plain.totalDistance)
            #expect(plain.savedSurface.isEmpty)
            #expect(mixed.savedSurface.count == 2_000)
            let changes = zip(mixed.savedSurface, mixed.savedSurface.dropFirst()).filter { $0 != $1 }
            #expect(changes.count == 96)
            let rough = try #require(TimeEstimate(track: mixed, settings: settings.pace))
            let firm = try #require(TimeEstimate(track: plain, settings: settings.pace))
            // The first 50 m are flat gravel, before any fatigue or speed limit.
            let first = rough.movingTime(at: 50)
            #expect(first > firm.movingTime(at: 50))
            if sport.onFoot { #expect(abs(first * 0.95 - firm.movingTime(at: 50)) < 0.0001) }
            #expect(rough.movingTime > firm.movingTime)
        }

        // Each entry is one Situation in Documentation/surface.md. Change both
        // labels together. Expectations come from the rules, never from the prose.
        // Run from the repository root with just mac test --filter SavedSurfaceTests.
        struct Scenario: Sendable, CustomTestStringConvertible {
            let testDescription: String
            let check: @MainActor @Sendable (SavedSurfaceTests) async throws -> Void

            init(_ label: String, check: @escaping @MainActor @Sendable (SavedSurfaceTests) async throws -> Void) {
                testDescription = label
                self.check = check
            }
        }

        nonisolated static let scenarios: [Scenario] = [
            Scenario("Saved matches with the overlay on or off") { try $0.savedPlanWinsWithOrWithoutTheOverlay() },
            Scenario("All stretches unknown") { try await $0.onlyUnknownGround() },
            Scenario("Removal in a protected file") {
                try $0.removingMatchesKeepsForeignExtensionsAndRespectsReadOnly()
            },
            Scenario("Removal with two plans open") {
                try $0.removingSurfaceAffectsOnlyThisDocumentAndCanBeUndoneAfterSaving()
            },
            Scenario("Reversal after removal") { try await $0.removalSuppressesLookupUntilReloadAndFollowsReversal() },
            Scenario("Local matches and a reversed track") {
                try await $0.localMatchesSurviveSharingAutosaveAndReversal()
            },
            Scenario("Sharing during a local lookup") { try await $0.sharingDuringLookup() },
            Scenario("Missing regions after removal") {
                try await $0.explicitlyLoadingAfterRemovalWaitsForDownloadConsent()
            },
            Scenario("Region lookup fails before approval") { try await $0.retryBeforeConsent() },
            Scenario("New lookup with local maps") { _ in _ = try await Self.refreshedHike(needsDownload: false) },
            Scenario("New lookup with an approved download") { _ in
                _ = try await Self.refreshedHike(needsDownload: true)
            },
            Scenario("Cancelled download after removal") { try await $0.interruptedDownload() },
            Scenario("File change during a lookup") { try await $0.fileChangeDuringRefresh() },
            Scenario("New heights during a regional lookup") { try await $0.elevationsDuringRefresh() },
            Scenario("New heights during a local lookup") { try await $0.elevationsDuringLocalLookup() },
            Scenario("Undo during a new lookup") { try await $0.undoDuringRefresh() },
            Scenario("Undo while saving a removal") { try $0.undoDuringSave() },
            Scenario("Removal during a save") { try $0.removeDuringSave() },
            Scenario("Reload after an unsaved removal") { try $0.reloadAfterRemoval() },
            Scenario("Declined reload after removal") { try $0.keepRemoval() },
            Scenario("Changed matches in an external file") { try $0.externalSurfaceChange() },
            Scenario("Changed track coordinates") { try $0.replacingGeometryInvalidatesMatchesEvenAtTheSameLength() },
            Scenario("Reversed loop") { try $0.aReversedLoopCannotReuseTheOriginalSurfaceCache() },
        ]

        @Test(arguments: scenarios)
        func surfaceLifecycle(_ scenario: Scenario) async throws {
            try await scenario.check(self)
        }

        @Test func documentedSurfaceScenarios() throws {
            let file = FixtureFilesTests.folder.deletingLastPathComponent().appendingPathComponent(
                "Documentation/surface.md")
            let article = try String(contentsOf: file, encoding: .utf8)
            var documented: [String] = []
            var inTable = false
            for line in article.components(separatedBy: .newlines) {
                guard line.hasPrefix("|") else {
                    inTable = false
                    continue
                }
                let label = line.components(separatedBy: "|")[1].trimmingCharacters(in: .whitespaces)
                if label == "Situation" {
                    inTable = true
                } else if inTable, !label.allSatisfy({ "-:".contains($0) }) {
                    documented.append(label)
                }
            }
            let tested = Self.scenarios.map(\.testDescription)
            #expect(!documented.isEmpty)
            #expect(Set(documented).count == documented.count)
            #expect(Set(tested).count == tested.count)
            #expect(documented.sorted() == tested.sorted())
        }

        private func savedPlanWinsWithOrWithoutTheOverlay() throws {
            for shown in [false, true] {
                let model = Self.makeModel(shown: shown)
                model.surfaceOnDisk = { _ in
                    Issue.record("Unexpected lookup")
                    return nil
                }
                model.open(url: try copy())
                let track = try #require(model.track)
                #expect(model.surfaceState == .idle)
                #expect(model.surfaceDiskTask == nil)
                #expect(model.surfaceKind(at: track.totalDistance / 2) == .cobbles)
                #expect(model.surfaceKind(at: track.totalDistance) == .unknown)
                let expected = track.totalDistance / 6 / 1.25 * (4 + 1 / 0.95 + 1 / 0.9)
                let seconds = try #require(model.estimate?.movingTime)
                #expect(abs(seconds - expected) < 0.001)
                #expect(!model.hasUnsavedChanges)
            }
        }

        private func removingMatchesKeepsForeignExtensionsAndRespectsReadOnly() throws {
            let xml = try String(contentsOf: copy(), encoding: .utf8)
            let foreign = #"<other:surface xmlns:other="urn:other">Foreign</other:surface>"#
            let locked = #"<c:compatibility xmlns:c="urn:gpeeks:compatibility:1" minReader="1" minWriter="4"/>"#
            let model = ViewerModel()
            let file = try Fixture.file(
                xml.replacingOccurrences(of: "</gpeeks:surface>", with: "</gpeeks:surface>" + foreign))
            model.open(url: file)
            model.removeSurface()
            model.saveNow()
            #expect(try String(contentsOf: file, encoding: .utf8).contains(foreign))
            let protected = try Fixture.file(
                xml.replacingOccurrences(of: "</gpeeks:surface>", with: "</gpeeks:surface>" + locked))
            model.open(url: protected)
            #expect(model.readOnly)
            #expect(!model.canRemoveSurface)
            model.removeSurface()
            #expect(!model.surfaceSpans.isEmpty)
            #expect(!model.hasUnsavedChanges)
        }

        private func removingSurfaceAffectsOnlyThisDocumentAndCanBeUndoneAfterSaving() throws {
            let file = try copy()
            let model = Self.makeModel(shown: true)
            model.open(url: file)
            let other = Self.makeModel(shown: true)
            other.open(url: try copy())
            let original = try #require(model.track?.savedSurface)
            let slower = try #require(model.estimate?.movingTime)
            #expect(model.surfaceControlTitle == L("Show Surface"))
            #expect(model.canRemoveSurface)
            model.removeSurface()
            #expect(model.surfaceControlTitle == L("Load Surface Data"))
            #expect(!model.canRemoveSurface)
            #expect(!model.showsSurface)
            #expect(other.showsSurface)
            #expect(!UserDefaults.standard.bool(forKey: ViewerModel.showSurfaceKey))
            #expect(other.surfaceSpans.count == 6)
            #expect(other.estimate?.movingTime == slower)
            #expect(!other.hasUnsavedChanges)
            #expect(model.hasUnsavedChanges)
            #expect(model.surfaceSpans.isEmpty)
            let faster = try #require(model.estimate?.movingTime)
            #expect(faster < slower)
            model.updateSurface()
            #expect(model.surfaceState == .idle)
            #expect(model.surfaceDiskTask == nil)
            let shared = try #require(model.shared).written()
            #expect(try !String(contentsOf: shared, encoding: .utf8).contains("<gpeeks:surface"))
            #expect(try GPXLoader.load(url: file).savedSurface == original)
            model.saveInBackground()
            model.saveNow()
            #expect(!model.canSave)
            #expect(try GPXLoader.load(url: file).savedSurface.isEmpty)
            model.undo()
            #expect(model.showsSurface)
            #expect(model.estimate?.movingTime == slower)
            model.saveNow()
            #expect(try GPXLoader.load(url: file).savedSurface == original)
            model.redo()
            #expect(model.estimate?.movingTime == faster)
            model.saveNow()
            #expect(try GPXLoader.load(url: file).savedSurface.isEmpty)
        }

        private func explicitlyLoadingAfterRemovalWaitsForDownloadConsent() async throws {
            let model = try opened(shown: true)
            model.prepareSurfaceMaps = { _, download, _ in
                #expect(!download)
                return .needsData("Region", 500)
            }
            model.removeSurface()
            model.showSurface(true)
            #expect(model.surfaceControlTitle == L("Loading Surface Data…"))
            await model.surfaceTask?.value
            #expect(model.surfaceControlTitle == L("Load Surface Data…"))
            #expect(model.surfaceState == .needsData("Region", 500))
            #expect(model.surfaceSpans.isEmpty)
            model.undo()
            #expect(model.surfaceState == .idle)
            #expect(model.surfaceControlTitle == L("Show Surface"))
        }

        private func removalSuppressesLookupUntilReloadAndFollowsReversal() async throws {
            let model = ViewerModel()
            let file = try copy()
            let original = try GPXLoader.load(url: file).savedSurface
            model.surfaceOnDisk = { track in Array(repeating: .gravel, count: track.stretchCount) }
            model.open(url: file)
            model.removeSurface()
            model.setNotes("New notes")
            model.reverseTrack()
            model.updateSurface()
            #expect(model.surfaceDiskTask == nil)
            model.undo()
            #expect(model.surfaceSpans.isEmpty)
            model.undo()
            #expect(model.surfaceSpans.map(\.kind) == Array(original.reversed()))
            model.redo()
            model.saveNow()
            model.closeFile()
            model.open(url: file)
            await model.surfaceDiskTask?.value
            #expect(model.surfaceSpans.map(\.kind) == [.gravel])
        }

        private func localMatchesSurviveSharingAutosaveAndReversal() async throws {
            let file = try Fixture.file(Fixture.line())
            let model = ViewerModel()
            model.surfaceOnDisk = { [.natural] + Array(repeating: .gravel, count: $0.stretchCount - 1) }
            model.open(url: file)
            await model.surfaceDiskTask?.value
            let count = try #require(model.track?.stretchCount)
            let kinds: [SurfaceKind] = [.natural] + Array(repeating: .gravel, count: count - 1)
            #expect(!model.hasUnsavedChanges)
            #expect(model.canSave)
            let shared = try #require(model.shared).written()
            #expect(try GPXLoader.load(url: shared).savedSurface == kinds)
            model.setNotes("Save this plan")
            model.saveInBackground()
            model.saveNow()
            #expect(!model.canSave)
            #expect(try GPXLoader.load(url: file).savedSurface == kinds)
            model.reverseTrack()
            model.saveNow()
            let back = try GPXLoader.load(url: file)
            #expect(back.savedSurface == Array(kinds.reversed()))
            #expect(GPXLoader.track(back, withElevations: back.points.map { _ in 5 }).savedSurface == back.savedSurface)
            let xml = try String(contentsOf: file, encoding: .utf8)
            #expect(xml.components(separatedBy: "<gpeeks:surface ").count == 2)
            #expect(xml.components(separatedBy: "<gpeeks:span ").count == 3)
        }

        private func sharingDuringLookup() async throws {
            let model = ViewerModel()
            model.surfaceOnDisk = { Array(repeating: .gravel, count: $0.stretchCount) }
            model.open(url: try Fixture.file(Fixture.line()))
            let pending = try #require(model.shared)
            await model.surfaceDiskTask?.value
            #expect(model.canSave)
            #expect(try GPXLoader.load(url: pending.written()).savedSurface.isEmpty)
            let later = try #require(model.shared).written()
            #expect(try GPXLoader.load(url: later).savedSurface.first == .gravel)
        }

        private func onlyUnknownGround() async throws {
            let model = ViewerModel()
            let file = try Fixture.file(Fixture.line())
            model.surfaceOnDisk = { Array(repeating: .unknown, count: $0.stretchCount) }
            model.open(url: file)
            await model.surfaceDiskTask?.value
            #expect(!model.canSave)
            #expect(model.canRemoveSurface)
            #expect(model.surfaceControlTitle == L("Show Surface"))
            #expect(model.surfaceSpans.map(\.kind) == [.unknown])
            let shared = try #require(model.shared).written()
            #expect(try !String(contentsOf: shared, encoding: .utf8).contains("<gpeeks:surface"))
        }

        private static func makeModel(shown: Bool) -> ViewerModel {
            let model = ViewerModel(surfaceDefaults: nil)
            model.prepareSurfaceMaps = { _, _, _ in throw URLError(.notConnectedToInternet) }
            model.showSurface(shown)
            return model
        }

        private func opened(shown: Bool = false) throws -> ViewerModel {
            let model = Self.makeModel(shown: shown)
            let file = try copy()
            model.open(url: file)
            return model
        }

        private func changeExternally(_ model: ViewerModel, edit: (String) -> String) throws {
            let url = try #require(model.fileURL)
            let xml = try String(contentsOf: url, encoding: .utf8)
            try edit(xml).write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes(
                [.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: url.path)
            model.checkFile()
            model.checkFile()
        }

        private func reloadAfterRemoval() throws {
            let model = try opened()
            let url = try #require(model.fileURL)
            try #require(model.surfaceSpans.count == 6)
            model.removeSurface()
            model.askReload = { dirty in
                #expect(dirty)
                return true
            }
            try changeExternally(model) { xml in
                xml.replacingOccurrences(
                    of: "</gpeeks:surface>",
                    with:
                        #"</gpeeks:surface><gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">External</gpeeks:notes>"#)
            }
            try #require(model.notes == "External")
            #expect(!model.hasUnsavedChanges)
            #expect(model.undoName == nil)
            #expect(model.surfaceSpans.count == 6)
            #expect(try GPXLoader.load(url: url).savedSurface.count == 6)
            model.setNotes("next")
            model.saveNow()
            let saved = try GPXLoader.load(url: url)
            #expect(saved.notes == "next")
            #expect(saved.savedSurface.count == 6)
        }

        private func retryBeforeConsent() async throws {
            let model = try opened(shown: true)
            model.removeSurface()
            model.showSurface(true)
            await model.surfaceTask?.value
            guard case .failed = model.mapDataState else {
                Issue.record("Expected a failed region lookup")
                return
            }
            model.prepareSurfaceMaps = { _, download, _ in
                #expect(!download)
                return .needsData("Region", 500)
            }
            model.fetchMapData()
            await model.surfaceTask?.value
            #expect(model.surfaceState == .needsData("Region", 500))
        }

        // The parity suite also opens this fresh export in WebKit. Start with a
        // different file and cache so neither can pass for the new map result.
        static func refreshedHike(needsDownload: Bool) async throws -> URL {
            let original = FixtureFilesTests.url("surface/hiking.gpx")
            let xml = try String(contentsOf: original, encoding: .utf8)
            let file = try Fixture.file(xml.replacingOccurrences(of: "dirt", with: "asphalt"))
            let model = makeModel(shown: true)
            let matches: [SurfaceKind] = [.asphalt, .compacted, .gravel, .cobbles, .natural, .unknown]
            model.cachedSurface = { _ in
                Issue.record("A refresh must bypass the previous matches")
                return Array(repeating: .gravel, count: 6)
            }
            model.prepareSurfaceMaps = { _, download, _ in
                if needsDownload && !download { return .needsData("Region", 500) }
                #expect(download == needsDownload)
                return .ready([])
            }
            model.readSurface = { _, count, _, _ in
                #expect(count == 6)
                return matches
            }
            var cached: [SurfaceKind] = []
            model.storeSurface = { kinds, _ in cached = kinds }
            model.open(url: file)
            try #require(model.surfaceKind(at: 450) == .asphalt)
            model.removeSurface()
            model.showSurface(true)
            await model.surfaceTask?.value
            if needsDownload {
                try #require(model.surfaceState == .needsData("Region", 500))
                // A save while waiting must omit the old matches.
                model.saveNow()
                #expect(try GPXLoader.load(url: file).savedSurface.isEmpty)
                model.fetchMapData(download: true)
                await model.surfaceTask?.value
            }
            #expect(model.surfaceState == .idle)
            #expect(model.surfaceControlTitle == L("Show Surface"))
            #expect(model.surfaceSpans.map(\.kind) == matches)
            #expect(cached == matches)
            #expect(model.canSave)
            let shared = try #require(model.shared).written()
            #expect(try GPXLoader.load(url: shared).savedSurface == matches)
            if needsDownload {
                // The first save established the destination. Saving again needs no panel.
                model.save()
            } else {
                model.saveNow()
            }
            #expect(!model.canSave)
            #expect(try GPXLoader.load(url: file).savedSurface == matches)
            return file
        }

        private func interruptedDownload() async throws {
            let model = try opened(shown: true)
            model.removeSurface()
            model.prepareSurfaceMaps = { _, download, _ in
                if download { throw CancellationError() }
                return .needsData("Region", 500)
            }
            model.showSurface(true)
            await model.surfaceTask?.value
            try #require(model.surfaceState == .needsData("Region", 500))
            model.fetchMapData(download: true)
            await model.surfaceTask?.value
            #expect(model.surfaceState == .idle)
            #expect(model.surfaceSpans.isEmpty)
            #expect(model.surfaceControlTitle == L("Load Surface Data"))
            #expect(!model.showsSurface)
            model.updateSurface()
            #expect(model.surfaceState == .idle)
            let shared = try #require(model.shared).written()
            #expect(try GPXLoader.load(url: shared).savedSurface.isEmpty)
        }

        private func fileChangeDuringRefresh() async throws {
            let model = try opened(shown: true)
            let (gate, release) = AsyncStream<Void>.makeStream()
            model.prepareSurfaceMaps = { _, _, _ in
                for await _ in gate {}
                return .needsData("Old region", 500)
            }
            model.removeSurface()
            model.showSurface(true)
            let task = try #require(model.surfaceTask)
            let other = try copy("running")
            model.open(url: other)
            release.finish()
            await task.value
            #expect(model.fileURL == other)
            #expect(model.surfaceState == .idle)
            #expect(model.surfaceSpans.count == 6)
            #expect(!model.hasUnsavedChanges)
        }

        private func externalSurfaceChange() throws {
            let model = try opened()
            let slower = try #require(model.estimate?.movingTime)
            model.askReload = { dirty in
                #expect(!dirty)
                return true
            }
            try changeExternally(model) { $0.replacingOccurrences(of: "dirt", with: "asphalt") }
            #expect(model.surfaceKind(at: 450) == .asphalt)
            let faster = try #require(model.estimate?.movingTime)
            #expect(faster < slower)
            #expect(!model.hasUnsavedChanges)
        }

        private func keepRemoval() throws {
            let model = try opened()
            model.removeSurface()
            model.askReload = { _ in false }
            try changeExternally(model) { $0.replacingOccurrences(of: "dirt", with: "asphalt") }
            #expect(model.surfaceSpans.isEmpty)
            #expect(model.hasUnsavedChanges)
            model.undo()
            #expect(model.surfaceKind(at: 450) == .natural)
        }

        private func elevationsDuringRefresh() async throws {
            let model = try opened(shown: true)
            let (gate, release) = AsyncStream<Void>.makeStream()
            model.prepareSurfaceMaps = { _, _, _ in
                for await _ in gate {}
                return .needsData("Region", 500)
            }
            model.removeSurface()
            model.showSurface(true)
            let task = try #require(model.surfaceTask)
            model.heightSource = { places, _, _ in places.indices.map { 1000 + Double($0) } }
            model.replaceElevation()
            await model.elevationTask?.value
            release.finish()
            await task.value
            model.updateSurface()
            await model.surfaceTask?.value
            #expect(model.surfaceState == .needsData("Region", 500))
        }

        private func elevationsDuringLocalLookup() async throws {
            let model = ViewerModel()
            let (gate, release) = AsyncStream<Void>.makeStream()
            model.surfaceOnDisk = { track in
                for await _ in gate {}
                return Array(repeating: .gravel, count: track.stretchCount)
            }
            model.open(url: try Fixture.file(Fixture.line()))
            let task = try #require(model.surfaceDiskTask)
            model.heightSource = { places, _, _ in places.indices.map { 1000 + Double($0) } }
            model.replaceElevation()
            await model.elevationTask?.value
            release.finish()
            await task.value
            model.updateSurface()
            await model.surfaceDiskTask?.value
            #expect(model.surfaceSpans.count == 1)
            #expect(model.surfaceControlTitle == L("Show Surface"))
        }

        private func undoDuringRefresh() async throws {
            let model = try opened(shown: true)
            model.prepareSurfaceMaps = { _, _, _ in .needsData("Region", 500) }
            model.removeSurface()
            model.showSurface(true)
            let task = try #require(model.surfaceTask)
            model.undo()
            await task.value
            #expect(model.surfaceState == .idle)
            #expect(model.surfaceSpans.count == 6)
        }

        private func undoDuringSave() throws {
            let model = try opened()
            let url = try #require(model.fileURL)
            model.removeSurface()
            model.saveInBackground()
            model.undo()
            model.saveNow()
            #expect(try GPXLoader.load(url: url).savedSurface.count == 6)
            #expect(!model.canSave)
        }

        private func removeDuringSave() throws {
            let model = try opened()
            let url = try #require(model.fileURL)
            model.setNotes("first")
            model.saveInBackground()
            model.removeSurface()
            model.saveNow()
            #expect(try GPXLoader.load(url: url).savedSurface.isEmpty)
            #expect(!model.canSave)
        }

        private func replacingGeometryInvalidatesMatchesEvenAtTheSameLength() throws {
            let xml = try String(contentsOf: copy(), encoding: .utf8)
            let changed = try Fixture.file(xml.replacingOccurrences(of: #"lat="0.00000""#, with: #"lat="0.00100""#))
            #expect(try GPXLoader.load(url: changed).savedSurface.isEmpty)
            let moved = GPXWriter.text(xml, reversingTrack: true)
            #expect(try GPXLoader.load(url: Fixture.file(moved)).savedSurface.isEmpty)
        }

        private func aReversedLoopCannotReuseTheOriginalSurfaceCache() throws {
            let url = try Fixture.file(
                """
                <gpx><trk><trkseg>
                <trkpt lat="0" lon="0"/><trkpt lat="0" lon="0.01"/>
                <trkpt lat="0.01" lon="0"/><trkpt lat="0" lon="0"/>
                </trkseg></trk></gpx>
                """)
            let track = try GPXLoader.load(url: url)
            let forward = try #require(SurfaceLoader.cacheURL(for: track))
            #expect(SurfaceLoader.cacheURL(for: GPXLoader.reversed(track)) != forward)
        }

        @Test func surfaceSpansAreBoundedAndHalfOpen() throws {
            // Exact distances put the first midpoint on the boundary and
            // allow the size limit to be checked independently of the end.
            func line(_ metres: Double) -> GPXTrack {
                GPXTrack(
                    name: "Line", segments: [], points: [], totalDistance: metres,
                    ascent: 0, descent: 0, minElevation: nil, maxElevation: nil, stretches: [],
                    runs: [], waypoints: [], settings: nil)
            }
            var reader = GPXSurface.Reader()
            reader.begin("g:surface", ["unit": "m", "track": GPXSurface.trackID([])])
            reader.child("g:span", depth: 5, attributes: ["from": "0", "to": "50", "kind": "gravel"])
            reader.child("g:span", depth: 5, attributes: ["from": "50", "to": "600", "kind": "dirt"])
            #expect(reader.matches(line(600)) == Array(repeating: .natural, count: 6))
            var many = GPXSurface.Reader()
            many.begin("g:surface", ["unit": "m", "track": GPXSurface.trackID([])])
            for i in 0..<20_000 {
                many.child("g:span", depth: 5, attributes: ["from": String(i), "to": String(i + 1), "kind": "gravel"])
            }
            #expect(many.matches(line(20_000)) == Array(repeating: .gravel, count: 200))
            many.child("g:span", depth: 5, attributes: ["from": "20000", "to": "20001", "kind": "gravel"])
            #expect(many.matches(line(20_001)).isEmpty)
        }
    }
}
