import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// Getting the map data for the supply: what the panel and the map are told while it is
    /// missing, being fetched or there, with the suggestions switched on or off.
    @MainActor @Suite struct SupplyDataTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        /// The setting "Suggest supply points" of one test. The stored one is shared: switched
        /// on there, the models other tests left behind would look for places in the map data
        /// on this Mac and ask Geofabrik for what is missing.
        @MainActor final class Setting {
            var shown = false
        }
        private let setting = Setting()

        private static let place = SupplyPlace(
            id: 1, kind: .water, name: "", hours: nil, rank: 1, latitude: 53.6, longitude: 13.2, distance: 0, offset: 0)

        /// A model with the line open whose map data is missing until a download is agreed to.
        /// lookups collects whether each lookup was allowed to download. A test closes the file
        /// at its end: the model outlives it and follows the setting, as every window does.
        private func opened(lookups: Lookups = Lookups(), shown: Bool = false, missingOnDisk: [String]?? = nil) throws
            -> ViewerModel
        {
            let setting = setting
            setting.shown = shown
            let model = ViewerModel(surfaceDefaults: nil)
            model.supplyShown = { setting.shown }
            if let missingOnDisk { model.missingMapsOnDisk = { _ in missingOnDisk } }
            model.showSupply = { setting.shown = $0 }
            model.cachedSupply = { _ in nil }
            model.storeSupply = { _, _ in }
            model.prepareSupplyMaps = { _, download, _ in
                await lookups.add(download)
                return download ? .ready([]) : .needsData("Region", 500)
            }
            model.readSupply = { _, _, _, _ in [Self.place] }
            model.open(url: try Fixture.file(Fixture.line()))
            return model
        }

        actor Lookups {
            private(set) var downloads: [Bool] = []
            func add(_ download: Bool) { downloads.append(download) }
        }

        @Test func switchedOffNothingIsLookedUpUntilThePanelOpens() async throws {
            let lookups = Lookups()
            let model = try opened(lookups: lookups)
            defer { model.closeFile() }
            await model.supplyTask?.value
            #expect(await lookups.downloads.isEmpty)
            #expect(model.supplyState == .idle)

            model.showSupplyPanel = true
            // What is on this Mac is not known: the panel waits for the lookup with nothing else in it.
            #expect(model.supplyState == .loading)
            await model.supplyTask?.value
            #expect(await lookups.downloads == [false])
            #expect(model.supplyState == .needsData("Region", 500))
            // The panel asked by itself: the map says nothing.
            #expect(!model.showsMapDataOnMap)

            // No closes the panel, and nothing is asked any more.
            model.declineMapData()
            #expect(!model.showSupplyPanel)
            #expect(model.supplyState == .idle)
        }

        @Test func whatIsMissingOnThisMacIsAskedForTheMomentThePanelOpens() async throws {
            let lookups = Lookups()
            let model = try opened(lookups: lookups, missingOnDisk: ["Region", "Other"])
            defer { model.closeFile() }
            await model.supplyMissingTask?.value
            #expect(await lookups.downloads.isEmpty)

            model.showSupplyPanel = true
            // Before anything is asked over the network, with the size still unknown.
            #expect(model.supplyState == .needsData("Region, Other", 0))
            await model.supplyTask?.value
            #expect(model.supplyState == .needsData("Region", 500))
        }

        @Test func withNothingMissingOnThisMacThePanelLooksNothingUp() async throws {
            let lookups = Lookups()
            let model = try opened(lookups: lookups, missingOnDisk: [])
            defer { model.closeFile() }
            await model.supplyMissingTask?.value
            model.showSupplyPanel = true
            #expect(model.supplyState == .idle)
            await model.supplyTask?.value
            #expect(await lookups.downloads.isEmpty)
            #expect(model.supplyState == .idle)
        }

        @Test func switchedOffWithTheMapDataThereNoPlaceIsRead() async throws {
            let model = try opened()
            defer { model.closeFile() }
            model.prepareSupplyMaps = { _, _, _ in .ready([]) }
            model.readSupply = { _, _, _, _ in
                Issue.record("Switched off, the places must not be read")
                return []
            }
            model.showSupplyPanel = true
            await model.supplyTask?.value
            #expect(model.supplyState == .idle)
            #expect(model.supplyCache == nil)
            #expect(!setting.shown)
        }

        @Test func aLookupForThePanelThatFailsSaysNothing() async throws {
            let model = try opened()
            defer { model.closeFile() }
            model.prepareSupplyMaps = { _, _, _ in throw URLError(.notConnectedToInternet) }
            model.showSupplyPanel = true
            await model.supplyTask?.value
            #expect(model.supplyState == .idle)
        }

        @Test func anAgreedDownloadFetchesTheMapDataAndLeavesTheSuggestionsOff() async throws {
            let lookups = Lookups()
            let model = try opened(lookups: lookups)
            defer { model.closeFile() }
            var read = 0
            model.readSupply = { _, _, _, _ in
                read += 1
                return [Self.place]
            }
            model.showSupplyPanel = true
            await model.supplyTask?.value
            try #require(model.supplyState == .needsData("Region", 500))

            model.fetchMapData(download: true)
            // The panel closes, the download goes on, and the map shows it.
            #expect(!model.showSupplyPanel)
            #expect(model.supplyState == .loading)
            #expect(model.showsMapDataOnMap)
            // Opened again, the panel shows the progress: the map does not show it a second time.
            model.showSupplyPanel = true
            #expect(model.supplyState == .loading)
            #expect(!model.showsMapDataOnMap)
            model.showSupplyPanel = false

            await model.supplyTask?.value
            #expect(await lookups.downloads == [false, true])
            #expect(model.supplyState == .idle)
            #expect(!model.showsMapDataOnMap)
            // Nobody switched the suggestions on: no place is read, none is shown.
            #expect(!setting.shown)
            #expect(read == 0)
            #expect(model.supplyCache == nil)

            // The panel opens with its settings and looks nothing up again.
            model.showSupplyPanel = true
            #expect(model.supplyState == .idle)
            await model.supplyTask?.value
            #expect(await lookups.downloads == [false, true])

            // Switched on there, the places are read.
            model.prepareSupplyMaps = { _, _, _ in .ready([]) }
            setting.shown = true
            model.updateSupply()
            await model.supplyTask?.value
            #expect(read == 1)
            #expect(model.supplyCache?.places == [Self.place])
        }

        @Test func cancellingADownloadAsksAgainAndLeavesTheSettingAlone() async throws {
            let model = try opened()
            defer { model.closeFile() }
            let (gate, _) = AsyncStream<Void>.makeStream()
            model.prepareSupplyMaps = { _, download, _ in
                guard download else { return .needsData("Region", 500) }
                for await _ in gate {}
                try Task.checkCancellation()
                return .ready([])
            }
            model.readSupply = { _, _, _, _ in
                Issue.record("A cancelled download must not go on to read the places")
                return []
            }
            model.showSupplyPanel = true
            await model.supplyTask?.value
            model.fetchMapData(download: true)
            let download = try #require(model.supplyTask)
            try #require(model.supplyState == .loading)

            model.cancelMapData()
            await download.value
            #expect(model.supplyState == .idle)
            #expect(!setting.shown)
            #expect(!model.showsMapDataOnMap)
            // The panel asks again when it is next opened.
            model.showSupplyPanel = true
            await model.supplyTask?.value
            #expect(model.supplyState == .needsData("Region", 500))
        }

        @Test func switchedOnTheMapAsksAndNoSwitchesTheSuggestionsOff() async throws {
            let lookups = Lookups()
            let model = try opened(lookups: lookups, shown: true)
            defer { model.closeFile() }
            await model.supplyTask?.value
            #expect(await lookups.downloads == [false])
            #expect(model.supplyState == .needsData("Region", 500))
            #expect(model.availableSupplyReach == nil)
            #expect(model.showsMapDataOnMap)
            // With the panel open the question stands there, and not on the map as well.
            model.showSupplyPanel = true
            #expect(!model.showsMapDataOnMap)
            model.showSupplyPanel = false
            #expect(model.showsMapDataOnMap)

            model.declineMapData()
            #expect(!setting.shown)
            #expect(model.supplyState == .idle)
            #expect(!model.showsMapDataOnMap)
        }

        @Test func decliningExtraMapDataReturnsToTheCachedDistance() async throws {
            let defaults = UserDefaults.standard
            let original = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
            defer { defaults.setVolatileDomain(original, forName: UserDefaults.argumentDomain) }
            func choose(_ metres: Double) {
                var settings = original
                settings[SupplySettings.kindsKey] = "water"
                settings[SupplySettings.reachKey] = metres
                defaults.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
            }
            choose(5000)
            let lookups = Lookups()
            let model = try opened(lookups: lookups)
            defer { model.closeFile() }
            model.cachedSupply = { _ in SupplyLoader.Cache(places: [Self.place], reach: 5000) }
            model.setSupplyReach = choose
            setting.shown = true
            model.showSupplyPanel = true
            try #require(model.shownSupply.count == 1)

            choose(10_000)
            model.updateSupply()
            await model.supplyTask?.value
            try #require(model.supplyState == .needsData("Region", 500))
            #expect(model.shownSupply.isEmpty)
            #expect(model.availableSupplyReach == 5000)

            model.declineMapData()
            #expect(setting.shown)
            #expect(model.showSupplyPanel)
            #expect(SupplySettings.reach == 5000)
            #expect(model.supplyState == .idle)
            #expect(model.shownSupply.count == 1)
            #expect(await lookups.downloads == [false])
        }

        @Test func noToTheSurfacesQuestionSwitchesTheSurfaceOff() async throws {
            let model = ViewerModel(surfaceDefaults: nil)
            model.cachedSurface = { _ in nil }
            model.prepareSurfaceMaps = { _, _, _ in .needsData("Region", 500) }
            model.showSurface(true)
            model.open(url: try Fixture.file(Fixture.line()))
            defer { model.closeFile() }
            await model.surfaceTask?.value
            try #require(model.showsMapDataOnMap)

            model.declineMapData()
            #expect(!model.showsSurface)
            #expect(!model.showsMapDataOnMap)
            #expect(model.mapDataState == .idle)
        }

        @Test func oneNoAnswersTheQuestionForTheSurfaceAndTheSuggestionsAlike() async throws {
            let model = try opened(shown: true)
            defer { model.closeFile() }
            model.cachedSurface = { _ in nil }
            model.prepareSurfaceMaps = { _, _, _ in .needsData("Region", 500) }
            model.showSurface(true)
            await model.surfaceTask?.value
            await model.supplyTask?.value
            try #require(model.surfaceState == .needsData("Region", 500))
            try #require(model.supplyState == .needsData("Region", 500))

            // Both wait for the same map data: the map asks once, and one no is the answer to both.
            model.declineMapData()
            #expect(!model.showsSurface)
            #expect(!setting.shown)
            #expect(!model.showsMapDataOnMap)
        }

        @Test func cancellingTheSurfacesDownloadAsksAgain() async throws {
            let model = ViewerModel(surfaceDefaults: nil)
            let (gate, _) = AsyncStream<Void>.makeStream()
            model.cachedSurface = { _ in nil }
            model.prepareSurfaceMaps = { _, download, _ in
                guard download else { return .needsData("Region", 500) }
                for await _ in gate {}
                try Task.checkCancellation()
                return .ready([])
            }
            model.readSurface = { _, _, _, _ in
                Issue.record("A cancelled download must not go on to read the surface")
                return []
            }
            model.showSurface(true)
            model.open(url: try Fixture.file(Fixture.line()))
            defer { model.closeFile() }
            await model.surfaceTask?.value
            try #require(model.surfaceState == .needsData("Region", 500))
            model.fetchMapData(download: true)
            let download = try #require(model.surfaceTask)

            model.cancelMapData()
            await download.value
            await model.surfaceTask?.value
            #expect(model.surfaceState == .needsData("Region", 500))
            #expect(model.showsSurface)
        }

        @Test func upToThreeMissingRegionsAreNamedInTheQuestionMoreAreListedBelowIt() {
            let three = MapDataStatus.needed(names: "A, B, C", bytes: 0)
            #expect(three.summary == "A, B, C")
            #expect(three.list == nil)
            let four = MapDataStatus.needed(names: "A, B, C, D", bytes: 0)
            #expect(four.list == "A, B, C, D")
            #expect(!four.summary.contains("A"))
        }
    }
}
