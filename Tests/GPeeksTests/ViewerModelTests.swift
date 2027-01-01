import AppKit
import CoreLocation
import Foundation
import SwiftUI
import Testing

@testable import GPeeks

extension AllTests {
    /// The model of a window without its window: what the views call, and what they then read.
    @MainActor @Suite struct ViewerModelTests {
        init() {
            TestDefaults.pin()
            // The model asks the application for its windows.
            _ = NSApplication.shared
        }

        @Test func supplyFavoritesAndFiltersChangeIndependently() {
            var pins = SupplySettings.defaultPins
            var kinds = "shop,water"
            let keep = SupplySettings.includes(.hut, in: Binding(get: { pins }, set: { pins = $0 }))
            let select = SupplySettings.includes(.hut, in: Binding(get: { kinds }, set: { kinds = $0 }))
            #expect(keep.wrappedValue && !select.wrappedValue)
            select.wrappedValue = true
            keep.wrappedValue = false
            #expect(kinds == "water,shop,hut")
            #expect(pins == "water,shop,food,lodging,camping")
            let model = ViewerModel()
            model.showSupplyPanel = true
            model.showMoreSupply = true
            model.showSupplyPanel = false
            #expect(!model.showMoreSupply)
        }

        @Test func expandedSupplyKeepsCheckboxesInPlaceUntilCollapsed() {
            let defaults = UserDefaults.standard
            let original = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
            defer { defaults.setVolatileDomain(original, forName: UserDefaults.argumentDomain) }
            var settings = original
            settings[SupplySettings.kindsKey] = "shelter"
            defaults.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
            let model = ViewerModel()
            model.showMoreSupply = true
            settings[SupplySettings.kindsKey] = "water,shelter"
            defaults.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
            #expect(model.supplySelectionAtExpansion == [.shelter])
            model.showMoreSupply = false
            #expect(model.supplySelectionAtExpansion == nil)
            model.showMoreSupply = true
            #expect(model.supplySelectionAtExpansion == [.water, .shelter])
        }

        @Test func adoptedCampsiteCountsInCaravanGaps() throws {
            let model = try opened()
            let defaults = UserDefaults.standard
            let original = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
            defer { defaults.setVolatileDomain(original, forName: UserDefaults.argumentDomain) }
            var settings = original
            settings[SupplySettings.kindsKey] = "caravan"
            defaults.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
            #expect(model.supplyGap == nil)
            let spot = try #require(model.track).coordinate(at: 6_000)
            model.adoptSupply(
                SupplyPlace(
                    id: 1, kind: .camping, name: "Camp", hours: nil, rank: 1,
                    latitude: spot.latitude, longitude: spot.longitude, distance: 6_000, offset: 0))
            #expect(model.supplyGap?.range == 0...6_000)
            #expect(model.supplyGap?.distances == [6_000])
        }

        @Test func closingInvalidatesPendingResults() throws {
            let model = try opened()
            let generation = model.loadCount
            model.closeFile()
            #expect(model.loadCount > generation)
        }

        @Test func staleTimeZonesCannotChangeAnotherFileOrAClosedFile() throws {
            let model = try opened()
            let generation = model.loadCount
            let other = Fixture.line().replacingOccurrences(of: "13.2", with: "11.5")
            model.open(url: try Fixture.file(other, name: "other.gpx"))
            let zone = try #require(TimeZone(identifier: "Pacific/Auckland"))
            model.acceptTimeZone(zone, key: "unused-test-key", generation: generation)
            #expect(model.timeZone.identifier == "Europe/Berlin")
            let current = model.loadCount
            model.closeFile()
            model.acceptTimeZone(zone, key: "unused-test-key", generation: current)
            #expect(model.timeZone.identifier == "Europe/Berlin")
        }

        @Test func savingUsesTheFilesZoneWithoutChangingTheGlobalZone() throws {
            let model = try opened()
            model.binding(2, \.cutoff, default: nil).wrappedValue = Date(timeIntervalSince1970: 1_800_000_000)
            let before = Format.timeZone
            defer { Format.timeZone = before }
            Format.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
            model.saveNow()
            let text = try String(contentsOf: #require(model.fileURL), encoding: .utf8)
            #expect(text.contains(#"cutoff="2027-01-15T09:00:00+01:00""#))
            #expect(Format.timeZone.identifier == "Pacific/Auckland")
        }

        private actor PendingRead {
            private var continuation: CheckedContinuation<GPXTrack, Error>?
            private var started: CheckedContinuation<Void, Never>?
            func read() async throws -> GPXTrack {
                try await withCheckedThrowingContinuation {
                    continuation = $0
                    started?.resume()
                    started = nil
                }
            }
            func waitUntilStarted() async {
                if continuation != nil { return }
                await withCheckedContinuation { started = $0 }
            }
            func complete(_ track: GPXTrack) {
                continuation?.resume(returning: track)
                continuation = nil
            }
        }

        @Test func aBackgroundReadCannotReopenAClosedFile() async throws {
            let model = try opened()
            let pending = PendingRead()
            model.readDocument = { _ in try await pending.read() }
            let file = try Fixture.file(Fixture.line(), name: "delayed.gpx")
            let task = try #require(model.openInBackground(url: file))
            await pending.waitUntilStarted()
            model.closeFile()
            await pending.complete(try GPXLoader.load(url: file))
            await task.value
            #expect(model.track == nil)
            #expect(model.fileURL == nil)
        }

        @Test func aBackgroundReadCannotReplaceANewerOpen() async throws {
            let model = try opened()
            let pending = PendingRead()
            model.readDocument = { _ in try await pending.read() }
            let old = try Fixture.file(Fixture.line(), name: "delayed.gpx")
            let task = try #require(model.openInBackground(url: old))
            await pending.waitUntilStarted()
            let new = try Fixture.file(
                Fixture.line().replacingOccurrences(of: "<name>Line</name>", with: "<name>New</name>"), name: "new.gpx")
            model.open(url: new)
            await pending.complete(try GPXLoader.load(url: old))
            await task.value
            #expect(model.trackName == "New")
            #expect(model.fileURL == new)
        }

        @Test func backgroundReadingStillOpensTheRequestedFile() async throws {
            let model = ViewerModel()
            let file = try Fixture.file(Fixture.line())
            let task = try #require(model.openInBackground(url: file))
            await task.value
            #expect(model.fileURL == file)
            #expect(model.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
        }

        @Test func editsDuringAnAutomaticSaveAreSavedByTheNextWrite() throws {
            let model = try opened()
            model.binding(1, \.name, default: "").wrappedValue = "First snapshot"
            model.saveInBackground()
            model.binding(1, \.name, default: "").wrappedValue = "Latest edit"
            model.saveNow()
            let file = try #require(model.fileURL)
            let back = try GPXLoader.load(url: file)
            #expect(back.waypoints[0].name == "Latest edit")
            #expect(!model.hasUnsavedChanges)
            #expect(try String(contentsOf: file, encoding: .utf8).contains("https://example.org/well"))
        }

        private func opened(_ text: String = Fixture.line()) throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(text))
            #expect(model.errorMessage == nil)
            _ = try #require(model.track)
            return model
        }

        /// The callout of a waypoint has room for a name of two lines: it is taller than that of a
        /// short name by a line, and no wider than a callout may be. The name was measured as
        /// one line and then wrapped, so that its second line ran out of the callout's ground.
        @Test func calloutOfALongName() throws {
            let model = try opened()
            var waypoint = try #require(model.waypoints.first)
            func size(_ name: String) -> NSSize {
                waypoint.name = name
                return NSHostingView(rootView: WaypointCallout(model: model, waypoint: waypoint)).fittingSize
            }
            let short = size("Refugio")
            let long = size("A name that is rather long, as a road book would have it: Refugio de montaña")
            // A line of the callout's font is some 16 points high.
            #expect(long.height >= short.height + 12)
            #expect(long.width <= 260)
            // A name that fits is one line, and the callout as narrow as its text.
            #expect(size("Refugio de montaña").height == short.height)
            #expect(short.width < 200)
        }

        @Test func calloutSizesMarkdownByItsVisibleLabel() throws {
            let model = try opened()
            var waypoint = try #require(model.waypoints.first)
            func size(_ note: String) -> NSSize {
                waypoint.note = note
                return NSHostingView(rootView: WaypointCallout(model: model, waypoint: waypoint)).fittingSize
            }
            #expect(
                size("**Refill** · [Map](https://www.openstreetmap.org/#map=16/54.2435/13.09)") == size("Refill · Map"))
        }

        @Test func onlyDeviceSelectionChangesTheProfile() throws {
            let model = try opened()
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            #expect(model.fileSettings.profile == .hammerheadKaroo)
            #expect(!model.showsCompanion)
            #expect(!model.hasUnsavedChanges)
            model.showCompanion(true)
            #expect(model.showsCompanion)
            #expect(model.fileSettings.profile == .hammerheadKaroo)
            #expect(!model.hasUnsavedChanges)
            #expect(defaults.persistentDomain(forName: suite)?[DeviceProfile.key] == nil)
            model.chooseDevice(.generic, defaults: defaults)
            #expect(model.showsCompanion)
            #expect(model.fileSettings.profile == .generic)
            #expect(defaults.persistentDomain(forName: suite)?[DeviceProfile.key] as? String == "generic")
            model.showCompanion(false)
            #expect(!model.showsCompanion)
            #expect(model.fileSettings.profile == .generic)
        }

        private func onDisk(_ model: ViewerModel) throws -> GPXTrack {
            try GPXLoader.load(url: try #require(model.fileURL))
        }

        private func text(_ model: ViewerModel) throws -> String {
            try String(contentsOf: try #require(model.fileURL), encoding: .utf8)
        }

        /// Another program writes the open file anew, without its waypoints, and the model
        /// looks at the file twice: a change is taken up once the file has stayed the same.
        private func changedOutside(_ model: ViewerModel) throws {
            let url = try #require(model.fileURL)
            try Data(Fixture.line(waypoints: "").utf8).write(to: url)
            try FileManager.default.setAttributes(
                [.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: url.path)
            model.checkFile()
            model.checkFile()
        }

        @Test func aFileChangedByAnotherProgramIsAskedAbout() throws {
            let model = try opened()
            var asked: [Bool] = []
            model.askReload = {
                asked.append($0)
                return true
            }
            try changedOutside(model)
            #expect(asked == [false])
            #expect(model.waypoints.isEmpty)
            #expect(!model.hasUnsavedChanges)
        }

        /// Who does not reload knows that the window no longer shows the file: it can be
        /// saved, and saving writes the waypoints of the window over those of the other program.
        @Test func aChangedFileThatIsNotReloadedCanBeSavedOver() throws {
            let model = try opened()
            var asked = 0
            model.askReload = { _ in
                asked += 1
                return false
            }
            try changedOutside(model)
            #expect(asked == 1)
            #expect(model.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(model.hasUnsavedChanges)
            // The same change is not asked about again.
            model.checkFile()
            model.checkFile()
            #expect(asked == 1)

            model.saveNow()
            #expect(!model.hasUnsavedChanges)
            #expect(try onDisk(model).waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            // What GPeeks wrote itself is no change from outside.
            model.checkFile()
            model.checkFile()
            #expect(asked == 1)
        }

        @Test func unsavedChangesAreAskedAboutBeforeAChangedFileIsReloaded() throws {
            let model = try opened()
            model.deleteWaypoint(model.waypoints[0].id)
            var asked: [Bool] = []
            model.askReload = {
                asked.append($0)
                return false
            }
            try changedOutside(model)
            #expect(asked == [true])
            #expect(model.waypoints.map(\.name) == ["CP1 Mountain Pass"])
            #expect(model.hasUnsavedChanges)
        }

        /// The setting: a changed file is reloaded without a question, as long as the window
        /// has nothing unsaved.
        @Test func withTheSettingAChangedFileIsReloadedWithoutAsking() throws {
            var pinned = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            pinned[ViewerModel.autoreloadKey] = true
            UserDefaults.standard.setVolatileDomain(pinned, forName: UserDefaults.argumentDomain)
            let model = try opened()
            var asked = 0
            model.askReload = { _ in
                asked += 1
                return false
            }
            try changedOutside(model)
            #expect(asked == 0)
            #expect(model.waypoints.isEmpty)
            #expect(!model.hasUnsavedChanges)
        }

        @Test func openingAFile() throws {
            let model = try opened()
            #expect(model.waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(model.climbs.count == 1)
            #expect(model.descents.count == 1)
            #expect(model.estimate != nil)
            #expect(model.timeZone.identifier == "Europe/Berlin")
            #expect(!model.hasUnsavedChanges)
            #expect(model.undoName == nil)
            #expect(model.redoName == nil)
            #expect(model.zoom == nil)
        }

        /// The share menu asks for the file while it keeps the main thread waiting, and gives
        /// up after a second and a half: twice, which was three seconds before the menu came.
        /// So the copy is written without that thread.
        @Test func theSharedFileIsWrittenWhileTheMainThreadWaits() throws {
            let model = try opened()
            let shared = try #require(model.shared)
            final class Result: @unchecked Sendable { var url: URL? }
            let result = Result()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                result.url = try? await SharedGPX.file(for: shared)
                done.signal()
            }
            #expect(done.wait(timeout: .now() + 1) == .success)
            let url = try #require(result.url)
            #expect(url.lastPathComponent == "in.gpx")
            #expect(try GPXLoader.load(url: url).waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
        }

        /// A cut-off in the shared file has the offset of the track's time zone, whatever zone
        /// was last written in: 15 January 2027, 8:00 UTC is 9:00 in Berlin.
        @Test func theSharedFileHasTheTimesOfItsOwnZone() async throws {
            let model = try opened()
            model.binding(2, \.cutoff, default: nil).wrappedValue = Date(timeIntervalSince1970: 1_800_000_000)
            let before = Format.timeZone
            defer { Format.timeZone = before }
            Format.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
            let url = try await SharedGPX.file(for: try #require(model.shared))
            #expect(try String(contentsOf: url, encoding: .utf8).contains(#"cutoff="2027-01-15T09:00:00+01:00""#))
            #expect(Format.timeZone.identifier == "Pacific/Auckland")
        }

        @Test func aFileThatCannotBeRead() throws {
            let model = ViewerModel()
            model.open(url: try Fixture.file("<gpx><trk>"))
            #expect(model.track == nil)
            #expect(model.errorMessage != nil)
        }

        @Test func addingAWaypointAndTakingItBack() throws {
            let model = try opened()
            let track = try #require(model.track)
            model.addWaypoint(at: track.coordinate(at: 4_000), kind: .water)
            #expect(model.waypoints.map(\.id) == [1, 3, 2])
            #expect(abs(try #require(model.waypoints[1].distance) - 4_000) < 60)
            #expect(model.waypoints[1].elevation != nil)
            #expect(model.editingWaypoint == 3)
            #expect(model.hasUnsavedChanges)
            #expect(model.undoName == "Add Waypoint")

            model.undo()
            #expect(model.waypoints.map(\.id) == [1, 2])
            #expect(model.editingWaypoint == nil)
            #expect(model.undoName == nil)
            #expect(model.redoName == "Add Waypoint")

            model.redo()
            #expect(model.waypoints.map(\.id) == [1, 3, 2])
            #expect(model.redoName == nil)
        }

        /// Undoing brings a deleted waypoint back, so its id is never given to another.
        @Test func theIdOfADeletedWaypointIsNotUsedAgain() throws {
            let model = try opened()
            let place = try #require(model.track).coordinate(at: 4_000)
            model.addWaypoint(at: place, kind: .water)
            model.deleteWaypoint(3)
            model.addWaypoint(at: place, kind: .food)
            #expect(model.waypoints.map(\.id) == [1, 4, 2])
            model.undo()
            model.undo()
            #expect(model.waypoints.map(\.id) == [1, 3, 2])
            #expect(model.waypoints[1].kind == .water)
        }

        /// The stop chosen in the menu of a row in the list, or typed into the editor: a length
        /// is a stop of that many seconds, "none" is no stop at all, and a choice is a step to undo.
        @Test func settingAndRemovingAStop() throws {
            let model = try opened()
            let id = model.waypoints[0].id
            #expect(model.waypoints[0].stop == nil)
            #expect(model.stop(id).wrappedValue == 0)

            model.stop(id).wrappedValue = 30 * 60
            #expect(model.waypoints[0].stop == 1_800)
            #expect(model.stop(id).wrappedValue == 1_800)
            #expect(model.undoName == "Change Waypoint")
            model.undo()
            #expect(model.waypoints[0].stop == nil)
            model.redo()
            #expect(model.waypoints[0].stop == 1_800)

            model.stop(id).wrappedValue = 0
            #expect(model.waypoints[0].stop == nil)
            #expect(model.stop(id).wrappedValue == 0)
        }

        /// The menu of a waypoint, the same on the map, in the profile, in the table of stages and
        /// in the list: what is about the waypoint itself, what is shown, and deleting. Only what
        /// does something is in it. Well (1, water, 2 km) and CP1 (2, checkpoint, 7 km).
        @Test func theEntriesOfAWaypointsMenu() throws {
            let model = try opened()
            let track = try #require(model.track)
            let own: [WaypointMenuEntry] = [.edit, .stop, .endsStage, .openInMaps]
            // Two of two kinds, both shown: of its kind there is no other.
            #expect(model.menu(for: 1) == [own, [.hide, .hideOthers], [.delete]])

            model.perform(.hideOthers, on: 1)
            #expect(model.waypoints.map(\.hidden) == [false, true])
            #expect(model.undoName == "Hide Waypoints")
            #expect(model.menu(for: 1) == [own, [.hide, .showAll], [.delete]])

            model.perform(.showAll, on: 1)
            model.perform(.hide, on: 1)
            #expect(model.waypoints.map(\.hidden) == [true, false])
            #expect(model.menu(for: 1) == [own, [.show, .hideOthers], [.delete]])
            model.perform(.show, on: 1)

            // A second water at 4 km (3): now there is more of its kind than itself.
            model.addWaypoint(at: track.coordinate(at: 4_000), kind: .water)
            #expect(model.waypoints.map(\.id) == [1, 3, 2])
            #expect(model.menu(for: 1) == [own, [.hide, .hideKind, .hideOthers], [.delete]])
            model.perform(.hideKind, on: 1)
            #expect(model.waypoints.map(\.hidden) == [true, true, false])
            #expect(model.menu(for: 2) == [own, [.hide, .showAll], [.delete]])
            #expect(model.menu(for: 3) == [own, [.show, .hideOthers, .showKind, .showAll], [.delete]])
            model.perform(.showKind, on: 3)
            #expect(model.waypoints.map(\.hidden) == [false, false, false])

            // The end of a stage, switched on for the water and off again: as it was.
            model.perform(.endsStage, on: 1)
            #expect(model.waypoints[0].endsStage)
            model.perform(.endsStage, on: 1)
            #expect(!model.waypoints[0].endsStage)
            #expect(model.waypoints[0].stageEnd == nil)

            model.perform(.delete, on: 3)
            #expect(model.waypoints.map(\.id) == [1, 2])
            model.undo()
            #expect(model.waypoints.map(\.id) == [1, 3, 2])
        }

        /// A waypoint 13 km beside the track has no stop and ends no stage: neither is offered.
        @Test func theMenuOfAWaypointOffTheTrack() throws {
            let model = try opened()
            model.addWaypoint(at: CLLocationCoordinate2D(latitude: 53.62, longitude: 13.4), kind: .water)
            let id = try #require(model.waypoints.last).id
            #expect(model.waypoints.last?.distance == nil)
            #expect(model.menu(for: id).first == [.edit, .openInMaps])
        }

        /// The map's menu is AppKit's, built from the same entries: its items, the stop's
        /// lengths with the one set checked, and what choosing an item does to the model.
        @Test func theWaypointMenuOnTheMap() throws {
            let model = try opened()
            model.stop(1).wrappedValue = 25 * 60
            let menu = try #require(model.waypointMenu(for: 1))
            #expect(
                menu.items.map { $0.isSeparatorItem ? "—" : $0.title } == [
                    "Edit", "Stop", "Ends a stage", "Open in Google Maps", "—", "Hide", "Hide All Others", "—",
                    "Delete",
                ])
            let stop = try #require(menu.items[1].submenu)
            // The usual 16 and the 25 min typed in, among them.
            #expect(stop.items.count == 17)
            #expect(
                stop.items.map(\.title).prefix(7) == [
                    "none", "5 min", "10 min", "15 min", "20 min", "25 min", "30 min",
                ])
            #expect(stop.items.filter { $0.state == .on }.map(\.title) == ["25 min"])
            #expect(menu.items[2].state == .off)

            stop.performActionForItem(at: 0)
            #expect(model.waypoints[0].stop == nil)
            menu.performActionForItem(at: 2)
            #expect(model.waypoints[0].endsStage)
            menu.performActionForItem(at: 5)
            #expect(model.waypoints[0].hidden)
            menu.performActionForItem(at: 8)
            #expect(model.waypoints.map(\.id) == [2])
            model.undo()
            #expect(model.waypoints.map(\.id) == [1, 2])
        }

        @Test func aNewChangeEndsRedo() throws {
            let model = try opened()
            model.deleteWaypoint(1)
            model.undo()
            #expect(model.redoName == "Delete Waypoint")
            model.deleteWaypoint(2)
            #expect(model.redoName == nil)
            #expect(model.waypoints.map(\.id) == [1])
        }

        @Test func movingAWaypointAlongTheTrack() throws {
            let model = try opened()
            let track = try #require(model.track)
            model.moveWaypoint(1, toDistance: 9_000)
            #expect(model.waypoints.map(\.id) == [2, 1])
            #expect(model.waypoints[1].distance == 9_000)
            // 2 km before the end, on the way down at 5 %: 350 m + 50 m.
            #expect(abs(try #require(model.waypoints[1].elevation) - 400) < 6)
            model.moveWaypoint(1, toDistance: 99_000)
            #expect(model.waypoints[1].distance == track.totalDistance)
            // Off the track by more than the settings allow: it has no place along it and comes last.
            model.moveWaypoint(2, to: CLLocationCoordinate2D(latitude: 53.65, longitude: 13.3))
            #expect(model.waypoints.map(\.id) == [1, 2])
            #expect(model.waypoints[1].distance == nil)
            #expect(model.waypoints[1].elevation == nil)
        }

        @Test func typingANameIsOneStep() throws {
            let model = try opened()
            let name = model.binding(1, \.name, default: "")
            // Taking the focus writes the value back unchanged: no change.
            name.wrappedValue = "Well"
            #expect(!model.hasUnsavedChanges)
            #expect(model.undoName == nil)
            let version = model.waypointVersion
            name.wrappedValue = "Q"
            name.wrappedValue = "Qu"
            name.wrappedValue = "Spring"
            #expect(model.waypointVersion == version + 3)
            #expect(model.undoName == "Rename Waypoint")
            // Another property is another step.
            model.binding(1, \.kind, default: .other).wrappedValue = .food
            #expect(model.undoName == "Change Waypoint")
            model.undo()
            #expect(model.waypoints[0].name == "Spring")
            #expect(model.waypoints[0].kind == .water)
            model.undo()
            #expect(model.waypoints[0].name == "Well")
            #expect(model.undoName == nil)
        }

        @Test func nothingIsWrittenUntilItIsSaved() throws {
            let model = try opened()
            let before = try text(model)
            model.binding(1, \.name, default: "").wrappedValue = "Spring"
            #expect(try text(model) == before)
            model.saveNow()
            #expect(try text(model) != before)
            #expect(!model.hasUnsavedChanges)
        }

        @Test func savingWritesWhatTheWindowShows() throws {
            let model = try opened()
            let track = try #require(model.track)
            model.binding(1, \.name, default: "").wrappedValue = "Spring"
            model.binding(2, \.cutoff, default: nil).wrappedValue = Date(timeIntervalSince1970: 1_800_000_000)
            model.binding(2, \.stop, default: nil).wrappedValue = 1_800
            model.addWaypoint(at: track.coordinate(at: 4_000), kind: .shop)
            model.saveNow()
            #expect(!model.hasUnsavedChanges)
            #expect(model.waypoints.map(\.source) == [0, 1, 2])
            let read = try onDisk(model)
            #expect(Fixture.told(read.waypoints) == Fixture.told(model.waypoints))
            #expect(read.waypoints.map(\.name) == ["Spring", "Shop", "CP1 Mountain Pass"])
            // What the other program wrote about the first one is still there.
            #expect(try text(model).contains("https://example.org/well"))
            // Saving again without a change writes the same file.
            let once = try text(model)
            model.binding(1, \.name, default: "").wrappedValue = "Spring 2"
            model.binding(1, \.name, default: "").wrappedValue = "Spring"
            model.saveNow()
            #expect(try text(model) == once)
        }

        /// After saving, each waypoint is the <wpt> the writer made of it, also in the states
        /// that undoing brings back: else a later save writes one twice, or over another.
        @Test func undoingAfterSaving() throws {
            let model = try opened()
            let original = Fixture.told(model.waypoints)
            model.addWaypoint(at: try #require(model.track).coordinate(at: 4_000), kind: .shop)
            model.saveNow()
            #expect(try onDisk(model).waypoints.count == 3)

            model.undo()
            model.saveNow()
            #expect(Fixture.told(try onDisk(model).waypoints) == original)
            #expect(try text(model).contains("https://example.org/well"))

            model.redo()
            model.saveNow()
            #expect(try onDisk(model).waypoints.map(\.name) == ["Well", "Shop", "CP1 Mountain Pass"])
            #expect(try text(model).contains("https://example.org/well"))

            model.deleteWaypoint(1)
            model.saveNow()
            model.undo()
            model.saveNow()
            let read = try onDisk(model).waypoints
            #expect(read.map(\.name) == ["Well", "Shop", "CP1 Mountain Pass"])
            #expect(Fixture.told(read) == Fixture.told(model.waypoints))
        }

        @Test func hidingAndShowingThroughAFile() throws {
            let model = try opened()
            model.setHidden(true) { $0.kind == .water }
            #expect(model.undoName == "Hide Waypoints")
            #expect(model.shownWaypoints.map(\.id) == [2])
            model.saveNow()
            #expect(try text(model).components(separatedBy: "<wpt ").count - 1 == 1)
            #expect(model.waypoints.map(\.source) == [nil, 0])
            #expect(try onDisk(model).waypoints.map(\.hidden) == [true, false])
            // Nothing to hide: no step.
            model.setHidden(true) { $0.kind == .water }
            #expect(model.undoName == "Hide Waypoints")
            #expect(!model.hasUnsavedChanges)

            model.undo()
            model.saveNow()
            #expect(try text(model).components(separatedBy: "<wpt ").count - 1 == 2)
            #expect(try onDisk(model).waypoints.map(\.hidden) == [false, false])
            #expect(try onDisk(model).waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
        }

        @Test func deletingAllIsOneStep() throws {
            let model = try opened()
            model.deleteAllWaypoints()
            #expect(model.waypoints.isEmpty)
            model.saveNow()
            #expect(try onDisk(model).waypoints.isEmpty)
            model.undo()
            #expect(model.waypoints.map(\.id) == [1, 2])
            model.saveNow()
            #expect(try onDisk(model).waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
        }

        /// Delete All Waypoints in the menu asks first. With no for an answer every waypoint
        /// stays, and there is nothing to undo or to save; with yes they all go in one step.
        /// Without a waypoint there is nothing to ask.
        @Test func deletingAllAsksFirst() throws {
            let model = try opened()
            var asked = 0
            model.askDeleteAll = {
                asked += 1
                return false
            }
            model.askToDeleteAllWaypoints()
            #expect(asked == 1)
            #expect(model.waypoints.map(\.id) == [1, 2])
            #expect(model.undoName == nil && !model.hasUnsavedChanges)

            model.askDeleteAll = {
                asked += 1
                return true
            }
            model.askToDeleteAllWaypoints()
            #expect(asked == 2)
            #expect(model.waypoints.isEmpty)
            #expect(model.undoName == "Delete All Waypoints")
            model.undo()
            #expect(model.waypoints.map(\.id) == [1, 2])

            model.deleteAllWaypoints()
            model.askToDeleteAllWaypoints()
            #expect(asked == 2)
        }

        /// The track of Fixture.line is named "Line".
        @Test func renamingTheTrack() throws {
            let model = try opened()
            #expect(model.trackName == "Line")
            #expect(!model.hasUnsavedChanges)

            // The panel starts with the name there is; its OK takes what was typed.
            model.askForName()
            #expect(model.renaming)
            #expect(model.nameDraft == "Line")
            model.nameDraft = "  Round the lakes "
            model.commitName()
            #expect(!model.renaming)
            #expect(model.trackName == "Round the lakes")
            #expect(model.undoName == "Rename Track")
            #expect(model.hasUnsavedChanges)
            #expect(model.routePlan?.title == "Round the lakes")
            // Nothing is written until it is saved.
            #expect(try onDisk(model).name == "Line")
            model.saveNow()
            #expect(try onDisk(model).name == "Round the lakes")
            #expect(try onDisk(model).waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(!model.hasUnsavedChanges)

            // Taken back after saving, the old name is a change to save again.
            model.undo()
            #expect(model.trackName == "Line")
            #expect(model.hasUnsavedChanges)
            model.saveNow()
            #expect(try onDisk(model).name == "Line")
            model.redo()
            #expect(model.trackName == "Round the lakes")
        }

        /// The notes on the route: typed, they are a change to save and one step to take back,
        /// however many letters; saved, they are in the file, and the waypoints as before.
        @Test func notesOnTheRoute() throws {
            let model = try opened()
            #expect(model.notes == "")
            #expect(!model.hasNotes)
            model.setNotes("F")
            model.setNotes("Ferry")
            model.setNotes("Ferry at 14:00\nbook ahead")
            #expect(model.hasNotes)
            #expect(model.undoName == "Edit Notes")
            #expect(model.hasUnsavedChanges)
            // Nothing is written until it is saved.
            #expect(try onDisk(model).notes == "")
            model.saveNow()
            #expect(try onDisk(model).notes == "Ferry at 14:00\nbook ahead")
            #expect(try onDisk(model).waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(!model.hasUnsavedChanges)
            // The same text again is no change.
            model.setNotes("Ferry at 14:00\nbook ahead")
            #expect(!model.hasUnsavedChanges)

            // Taken back after saving, no notes are a change to save again.
            model.undo()
            #expect(model.notes == "")
            #expect(model.undoName == nil)
            #expect(model.hasUnsavedChanges)
            model.saveNow()
            #expect(try onDisk(model).notes == "")
            #expect(try !text(model).contains("gpeeks:notes"))
            model.redo()
            #expect(model.notes == "Ferry at 14:00\nbook ahead")

            // Nothing but spaces and line breaks is no note.
            model.setNotes(" \n")
            #expect(!model.hasNotes)
            model.saveNow()
            #expect(try !text(model).contains("gpeeks:notes"))
        }

        /// A test has no one to answer: closing a file with unsaved changes asks nothing and
        /// lets them go, where the app would wait at its question. The file stays as it was.
        @Test func noQuestionIsAskedWhereNoOneAnswers() throws {
            let model = try opened()
            let url = try #require(model.fileURL)
            let before = try text(model)
            model.setNotes("Ferry at 14:00")
            #expect(model.hasUnsavedChanges)
            #expect(model.confirmDiscard())
            model.closeFile()
            #expect(model.track == nil)
            #expect(try String(contentsOf: url, encoding: .utf8) == before)
            // Nor about a file that another program has changed: the default answer leaves the window as it is.
            #expect(!ViewerModel().askReload(true))
        }

        /// The notes are those of the file that is open: a file brings its own, the next file
        /// has none of them, and none are left when it is closed.
        @Test func theNotesAreThoseOfTheFileThatIsOpen() throws {
            let own = #"<gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Ferry at 14:00</gpeeks:notes>"#
            let model = try opened(
                Fixture.line().replacingOccurrences(
                    of: "<metadata><name>Line</name></metadata>",
                    with: "<metadata><name>Line</name><extensions>" + own + "</extensions></metadata>"))
            #expect(model.notes == "Ferry at 14:00")
            #expect(!model.hasUnsavedChanges)
            #expect(model.undoName == nil)
            // Another change, saved, leaves them in the file.
            model.rename(to: "Round the lakes")
            model.saveNow()
            #expect(try onDisk(model).notes == "Ferry at 14:00")
            model.open(url: try Fixture.file(Fixture.line(), name: "other.gpx"))
            #expect(model.notes == "")
            model.setNotes("Other")
            model.saveNow()
            model.closeFile()
            #expect(model.notes == "")
        }

        /// No name, and the name it has, are no change.
        @Test func aNameThatIsNone() throws {
            let model = try opened()
            model.rename(to: "   ")
            model.rename(to: "Line")
            #expect(model.trackName == "Line")
            #expect(model.undoName == nil)
            #expect(!model.hasUnsavedChanges)
        }

        /// The file that is opened next has its own name, and no name is left when it is closed.
        @Test func theNameIsThatOfTheFileThatIsOpen() throws {
            let model = try opened()
            model.rename(to: "Round the lakes")
            model.saveNow()
            let other = Fixture.line().replacingOccurrences(of: "<name>Line</name>", with: "<name>Other</name>")
            model.open(url: try Fixture.file(other, name: "other.gpx"))
            #expect(model.trackName == "Other")
            #expect(model.undoName == nil)
            model.closeFile()
            #expect(model.trackName == "")
        }

        /// Fixture.line has a checkpoint 7 km along its 10 km, which ends a stage: the table
        /// has the start, the stage to the checkpoint and the one to the finish, in that order.
        @Test func theTableOfStagesBeginsAtTheStart() throws {
            let model = try opened()
            #expect(model.stageLines.map(\.id) == ["start", "s2", "s-1"])
            #expect(model.stageLines.first?.time == 0)
            // A stop at the well, 2 km along, which ends no stage: its two rows come after the
            // start and before the checkpoint.
            model.binding(1, \Waypoint.stop, default: nil).wrappedValue = 600
            #expect(model.stageLines.map(\.id) == ["start", "w1", "p1", "s2", "s-1"])
            // Without a waypoint that ends a stage there is no table, and no start in it.
            model.deleteAllWaypoints()
            #expect(model.stageLines.isEmpty)
        }

        @Test func settingsOfTheRoute() throws {
            let model = try opened()
            model.fileSettings.ride = TimeEstimateTests.rider
            let slow = try #require(model.estimate).movingTime
            model.fileSettings.ride.power = 250
            let fast = try #require(model.estimate).movingTime
            #expect(fast < slow)
            #expect(model.undoName == "Change Settings")
            #expect(model.hasUnsavedChanges)
            model.fileSettings.start = Date(timeIntervalSince1970: 1_800_000_000)
            #expect(model.startDate == Date(timeIntervalSince1970: 1_800_000_000))
            model.saveNow()
            #expect(try onDisk(model).settings == model.fileSettings)

            model.undo()
            // Changes to the settings that follow each other closely are one step.
            #expect(model.fileSettings.start == nil)
            #expect(model.startDate == nil)
            #expect(model.undoName == nil)
            model.saveNow()
            #expect(try onDisk(model).settings == model.fileSettings)
        }

        /// The sport is a setting of the route: it changes the estimate, is one step to undo and
        /// is saved, and going back to the bike finds the bike as it was.
        @Test func sportOfTheRoute() throws {
            let model = try opened()
            model.fileSettings.ride = TimeEstimateTests.rider
            let cycling = try #require(model.estimate).movingTime
            model.saveNow()

            model.fileSettings.sport = .hiking
            model.fileSettings.foot = TimeEstimateTests.hiker
            // 10 km with 400 m up at 5 km/h on the flat: 8016 s by hand (TimeEstimateTests).
            let walking = try #require(model.estimate).movingTime
            #expect(abs(walking - 8016.5) / 8016.5 < 0.03)
            #expect(walking > cycling)
            #expect(model.hasUnsavedChanges)
            model.saveNow()
            #expect(try onDisk(model).settings?.sport == .hiking)
            #expect(try onDisk(model).settings == model.fileSettings)
            #expect(try text(model).contains(#"sport="hiking" flatspeed="5""#))

            // Changes to the settings that follow each other closely are one step.
            model.undo()
            #expect(model.fileSettings.sport == .cycling)
            model.redo()
            #expect(model.fileSettings.sport == .hiking)
            #expect(try #require(model.estimate).movingTime == walking)

            model.fileSettings.sport = .cycling
            #expect(model.fileSettings.ride == TimeEstimateTests.rider)
            #expect(try #require(model.estimate).movingTime == cycling)
        }

        /// One setting says for climbs and descents alike whether each stretch has the colour of
        /// its own gradient or the whole of them the one of its average. The track: 1 km flat,
        /// 2 km up at 4 % and 2 km at 10 % (280 m in 4 km, 7 % on average), 1 km flat, 2 km down
        /// at 5 % and 2 km at 9 % (7 % on average again), 1 km flat.
        @Test func aWholeClimbOrDescentInTheColourOfItsAverage() throws {
            let points = (0...110).map { index -> String in
                let height: Int
                switch index {
                case ...10: height = 100
                case ...30: height = 100 + (index - 10) * 4
                case ...50: height = 180 + (index - 30) * 10
                case ...60: height = 380
                case ...80: height = 380 - (index - 60) * 5
                case ...100: height = 280 - (index - 80) * 9
                default: height = 100
                }
                return String(
                    format: "<trkpt lat=\"%.4f\" lon=\"13.2\"><ele>%d</ele></trkpt>\n", 53.6 + Double(index) * 0.0009,
                    height)
            }.joined()
            let model = try opened(
                """
                <?xml version="1.0" encoding="UTF-8"?>
                <gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
                <trk><name>Two gradients</name><trkseg>
                \(points)</trkseg></trk>
                </gpx>
                """)
            #expect(model.climbs.count == 1)
            #expect(model.descents.count == 1)
            /// Where the bands of the coloured parts begin, on the scale of a bike.
            func bands(detail: Bool) -> Set<Double> {
                Set(
                    model.gradeSpans(detail: detail, climbs: true, descents: true).map(\.band)
                        .filter { $0 != ViewerModel.neutralBand }.map { GradePalette.all[$0].threshold })
            }
            // By its average the climb is all yellow (from 5 %), the descent all blue (from −10 %).
            #expect(bands(detail: false) == [5, -10])
            // Each stretch by itself: mint (from 2 %) and salmon (from 8 %) up, azure (from −6 %)
            // and blue down; between two gradients the heights are smoothed through other bands.
            #expect(bands(detail: true).isSuperset(of: [2, 8, -6, -10]))
        }

        /// On foot other gradients count: the climbs are found with the minimums for a route on
        /// foot, have no category, and take their colour from the scale that runs to 40 %.
        @Test func climbsAndColoursOnFoot() throws {
            let model = try opened()
            // On a bike: 5 km up at 8 %, second category; 3 km down at 5 %, azure. The climb is
            // on the edge between two bands there (the stretches are a little over 100 m), so
            // only the scale it is of is looked at.
            #expect(model.climbs.count == 1)
            #expect(model.descents.count == 1)
            #expect(model.climbs[0].category == 2)
            let bike = model.gradeSpans(detail: true, climbs: true, descents: true)
            #expect(bike.count == 3)
            #expect(bike.first?.band == ViewerModel.neutralBand)
            #expect(bike.last?.band == 2)
            #expect(bike.allSatisfy { $0.band < GradePalette.bike.count })

            model.fileSettings.sport = .hiking
            // The climb is one on foot too, the descent at 5 % is none (the tests need 6 %).
            #expect(model.climbs.count == 1)
            #expect(model.descents.isEmpty)
            #expect(model.climbs[0].onFoot)
            #expect(model.climbs[0].category == nil)
            // 8 % are in the band from 5 to 10 % there: the sixth of the scale on foot.
            #expect(GradePalette.band(for: model.climbs[0]).label == "5")
            let foot = model.gradeSpans(detail: true, climbs: true, descents: true)
            #expect(
                foot.map(\.band) == [ViewerModel.neutralBand, GradePalette.bike.count + 5, ViewerModel.neutralBand])
            #expect(GradePalette.all[GradePalette.bike.count + 5].label == "5")

            // Running is on foot as well: nothing changes. Back on the bike all is as before.
            model.fileSettings.sport = .running
            #expect(model.climbs[0].onFoot)
            model.fileSettings.sport = .cycling
            #expect(model.descents.count == 1)
            #expect(model.climbs[0].category == 2)
        }

        /// The two scales: where a gradient falls on each.
        @Test func gradientScales() {
            func label(_ grade: Double, onFoot: Bool) -> String {
                GradePalette.all[GradePalette.bandIndex(forGrade: grade, onFoot: onFoot)].label
            }
            #expect(label(12, onFoot: false) == "11")
            #expect(label(12, onFoot: true) == "10")
            #expect(label(25, onFoot: false) == "20+")
            #expect(label(25, onFoot: true) == "20")
            #expect(label(45, onFoot: true) == "40+")
            // Down: steeper than 10 % is one blue on a bike, three on foot.
            #expect(label(-15, onFoot: false) == "−10")
            #expect(label(-35, onFoot: false) == "−10")
            #expect(label(-15, onFoot: true) == "−10")
            #expect(label(-25, onFoot: true) == "−20")
            #expect(label(-35, onFoot: true) == "−30")
            #expect(GradePalette.bike.count == GradePalette.foot.count)
            #expect(zip(GradePalette.bike, GradePalette.foot).allSatisfy { $0.color == $1.color })
        }

        @Test func aStopCountsFromItsWaypointOn() throws {
            let model = try opened()
            model.fileSettings.ride = TimeEstimateTests.rider
            let before = try #require(model.elapsed(at: 1_000))
            let place = try #require(model.waypoints[0].distance)
            let at = try #require(model.elapsed(at: place))
            let after = try #require(model.elapsed(at: 5_000))
            model.binding(1, \.stop, default: nil).wrappedValue = 1_800
            #expect(model.elapsed(at: 1_000) == before)
            #expect(model.elapsed(at: place) == at)
            #expect(abs(try #require(model.elapsed(at: 5_000)) - after - 1_800) < 1e-6)
            #expect(model.stopTime(before: 10_000) == 1_800)
            #expect(model.stopTime(from: 3_000, before: 10_000) == 0)
        }

        @Test func reserveBeforeACutoff() throws {
            let model = try opened()
            model.fileSettings.ride = TimeEstimateTests.rider
            #expect(model.clockTime(at: 7_000) == nil)
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            model.fileSettings.start = start
            let distance = try #require(model.waypoints[1].distance)
            let arrival = try #require(model.clockTime(at: distance))
            #expect(arrival > start)
            let cutoff = model.binding(2, \.cutoff, default: nil)
            #expect(model.cutoffReserve(for: model.waypoints[1]) == nil)
            cutoff.wrappedValue = arrival.addingTimeInterval(3_600)
            #expect(try #require(model.cutoffReserve(for: model.waypoints[1])).state == .ok)
            cutoff.wrappedValue = arrival.addingTimeInterval(300)
            #expect(try #require(model.cutoffReserve(for: model.waypoints[1])).state == .tight)
            cutoff.wrappedValue = arrival.addingTimeInterval(-60)
            let late = try #require(model.cutoffReserve(for: model.waypoints[1]))
            #expect(late.state == .late)
            #expect(abs(late.seconds + 60) < 1e-6)
            // A stop before it makes it later still.
            model.binding(1, \.stop, default: nil).wrappedValue = 600
            #expect(abs(try #require(model.cutoffReserve(for: model.waypoints[1])).seconds + 660) < 1e-6)
        }

        /// The finish's cut-off: what the estimate leaves before it is read as before a waypoint's,
        /// and needs a start time. Moving the start moves it by as much, in one step; setting a
        /// start where there was none moves nothing.
        @Test func theFinishCutOff() throws {
            let model = try opened()
            model.fileSettings.ride = TimeEstimateTests.rider
            let track = try #require(model.track)
            let elapsed = try #require(model.elapsed(at: track.totalDistance))
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            let cutoff = start.addingTimeInterval(elapsed + 3_600)
            model.fileSettings.cutoff = cutoff
            #expect(model.finishCutoff == cutoff)
            #expect(model.finishReserve == nil)

            model.moveStart(to: start)
            #expect(model.fileSettings.cutoff == cutoff)
            let ok = try #require(model.finishReserve)
            #expect(abs(ok.seconds - 3_600) < 1e-6)
            #expect(ok.state == .ok)
            // Under 15 minutes: tight; after the arrival: late.
            model.fileSettings.cutoff = start.addingTimeInterval(elapsed + 600)
            #expect(try #require(model.finishReserve).state == .tight)
            model.fileSettings.cutoff = start.addingTimeInterval(elapsed - 60)
            let late = try #require(model.finishReserve)
            #expect(late.state == .late)
            #expect(abs(late.seconds + 60) < 1e-6)
            // A stop on the way makes it later still.
            model.binding(1, \.stop, default: nil).wrappedValue = 600
            #expect(abs(try #require(model.finishReserve).seconds + 660) < 1e-6)

            // A day later: the cut-off too, and the reserve is the same.
            model.moveStart(to: start.addingTimeInterval(86_400))
            #expect(model.fileSettings.start == start.addingTimeInterval(86_400))
            #expect(model.finishCutoff == start.addingTimeInterval(86_400 + elapsed - 60))
            #expect(abs(try #require(model.finishReserve).seconds + 660) < 1e-6)
            model.undo()
            #expect(model.fileSettings.start == start)
            #expect(model.finishCutoff == start.addingTimeInterval(elapsed - 60))
        }

        /// Moving the start to another day moves every cut-off by as many days, at the same time
        /// of day: the finish's and the waypoints', a hidden one's too, in one step to undo.
        /// Another time on the same day moves none, nor does a start set where there was none.
        @Test func movingTheStartToAnotherDayMovesEveryCutOff() throws {
            let model = try opened()
            let start = model.calendar.date(
                bySettingHour: 6, minute: 0, second: 0, of: Date(timeIntervalSince1970: 1_800_000_000))!
            func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }
            model.binding(1, \.cutoff, default: nil).wrappedValue = at(2)
            model.binding(2, \.cutoff, default: nil).wrappedValue = at(5)
            model.fileSettings.cutoff = at(10)
            model.moveStart(to: start)
            #expect(model.waypoints.map(\.cutoff) == [at(2), at(5)])
            #expect(model.fileSettings.cutoff == at(10))
            model.setHidden(true) { $0.id == 2 }

            // The next day: everything a day later, and back in one step.
            model.moveStart(to: at(24))
            #expect(model.waypoints.map(\.cutoff) == [at(26), at(29)])
            #expect(model.fileSettings.cutoff == at(34))
            model.undo()
            #expect(model.fileSettings.start == start)
            #expect(model.waypoints.map(\.cutoff) == [at(2), at(5)])
            #expect(model.fileSettings.cutoff == at(10))

            // Ten minutes later, the same day (in January, no change of the clocks): nothing moves.
            model.moveStart(to: at(1.0 / 6))
            #expect(model.fileSettings.start == at(1.0 / 6))
            #expect(model.waypoints.map(\.cutoff) == [at(2), at(5)])
            #expect(model.fileSettings.cutoff == at(10))

            // The next day at 5:50: a day, not 23 h 40.
            model.moveStart(to: at(24 - 1.0 / 6))
            #expect(model.waypoints.map(\.cutoff) == [at(26), at(29)])
            #expect(model.fileSettings.cutoff == at(34))
        }

        /// A cut-off that cannot be is left as it is and said: a waypoint's before the start,
        /// after the finish closes, or earlier than that of a shown waypoint before it on the
        /// route; the finish's before the start or before a waypoint's. Without a start, nothing
        /// is before it. Well (1) is at 2 km, CP1 (2) at 7 km.
        @Test func cutOffsThatCannotBe() throws {
            let model = try opened()
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }
            func warnings() -> [String?] { model.waypoints.map(model.cutoffWarning(for:)) }
            model.fileSettings.start = start
            model.binding(1, \.cutoff, default: nil).wrappedValue = at(2)
            model.binding(2, \.cutoff, default: nil).wrappedValue = at(5)
            model.fileSettings.cutoff = at(10)
            #expect(warnings() == [nil, nil])
            #expect(model.finishCutoffWarning == nil)

            model.binding(2, \.cutoff, default: nil).wrappedValue = at(1)
            #expect(warnings() == [nil, "Earlier than the cut-off at Well before it"])
            model.setHidden(true) { $0.id == 1 }
            #expect(warnings() == [nil, nil])
            model.setHidden(false) { $0.id == 1 }
            model.binding(2, \.cutoff, default: nil).wrappedValue = at(5)

            model.binding(1, \.cutoff, default: nil).wrappedValue = at(-1)
            #expect(warnings() == ["Before the start", nil])
            model.binding(1, \.cutoff, default: nil).wrappedValue = at(2)

            model.fileSettings.cutoff = at(4)
            #expect(model.finishCutoffWarning == "Earlier than the cut-off at CP1 Mountain Pass")
            #expect(warnings() == [nil, "After the finish closes"])
            model.fileSettings.cutoff = at(-1)
            #expect(model.finishCutoffWarning == "Before the start")

            model.fileSettings.start = nil
            model.fileSettings.cutoff = at(10)
            model.binding(1, \.cutoff, default: nil).wrappedValue = at(-1)
            #expect(warnings() == [nil, nil])
            #expect(model.finishCutoffWarning == nil)
            // Nothing was changed to make it right.
            #expect(model.waypoints.map(\.cutoff) == [at(-1), at(5)])
        }

        /// A shown waypoint between counts, even where a hidden one before it has the same later
        /// cut-off: C (6 km) closes before B (4 km), whatever A (2 km, hidden) has.
        @Test func aHiddenWaypointHidesNoCutOffThatCannotBe() throws {
            let points = [("A", 53.618), ("B", 53.636), ("C", 53.654)].map { name, lat in
                "  <wpt lat=\"\(lat)\" lon=\"13.2\"><name>\(name)</name><sym>Generic</sym></wpt>\n"
            }.joined()
            let model = try opened(Fixture.line(waypoints: points))
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            model.fileSettings.start = start
            for (id, hours) in [(1, 4.0), (2, 4.0), (3, 3.0)] {
                model.binding(id, \.cutoff, default: nil).wrappedValue = start.addingTimeInterval(hours * 3600)
            }
            model.setHidden(true) { $0.id == 1 }
            #expect(model.waypoints.map(\.name) == ["A", "B", "C"])
            #expect(
                model.waypoints.map(model.cutoffWarning(for:)) == [nil, nil, "Earlier than the cut-off at B before it"])
        }

        @Test func zoomingIntoAPart() throws {
            let model = try opened()
            let track = try #require(model.track)
            model.setZoom(-500...5_000, section: "c1")
            #expect(model.zoom == 0...5_000)
            #expect(model.selectedSection == "c1")
            #expect(abs(try #require(model.sectionStats).distance - 5_000) < 1)
            // Too short to show, and the whole track, are no zoom.
            model.setZoom(1_000...1_020)
            #expect(model.zoom == nil)
            #expect(model.selectedSection == nil)
            model.setZoom(-10...track.totalDistance + 10)
            #expect(model.zoom == nil)
            let fits = model.fitCount
            model.setZoom(2_000...3_000)
            model.showWholeTrack()
            #expect(model.zoom == nil)
            #expect(model.fitCount == fits + 1)
        }

        /// What a picture of another part does: the model is at that part while it is read, and
        /// where the window was again after, with what was marked there. The map is not told
        /// to fit the track in anew.
        @Test func lookingAtAPartLeavesTheWindowWhereItWas() throws {
            let model = try opened()
            model.setZoom(1_000...5_000, section: "c1")
            let fits = model.fitCount
            let seen = model.looking(at: 6_000...9_000) {
                (model.zoom, model.sectionStats?.distance ?? 0)
            }
            #expect(seen.0 == 6_000...9_000)
            #expect(abs(seen.1 - 3_000) < 1)
            #expect(model.zoom == 1_000...5_000)
            #expect(model.selectedSection == "c1")
            #expect(abs(try #require(model.sectionStats).distance - 4_000) < 1)
            // The whole route seen from a part, and a part seen from the whole route.
            #expect(model.looking(at: nil) { model.zoom } == nil)
            #expect(model.zoom == 1_000...5_000)
            model.setZoom(nil)
            #expect(model.looking(at: -500...4_500) { model.zoom } == 0...4_500)
            #expect(model.zoom == nil)
            #expect(model.sectionStats == nil)
            #expect(model.fitCount == fits)
        }

        /// The line climbs from 2 to 7 km; its waypoints are at 2 and at 7 km.
        @Test func thePartsAZoomShows() throws {
            let model = try opened()
            #expect(model.part(-500...5_000) == 0...5_000)
            #expect(model.part(1_000...1_020) == nil)
            #expect(model.part(0...20_000) == nil)
            #expect(model.part(nil) == nil)
            // A climb of 5 km with 35 % of its length to either side: 0.25 to 8.75 km.
            let climb = try #require(model.climbs.first)
            let around = model.range(around: climb)
            #expect(abs(around.lowerBound - 250) < 100)
            #expect(abs(around.upperBound - 8_750) < 100)
            // A waypoint with 2.5 km to either side: −0.5 to 4.5 km around the one at 2 km.
            let first = try #require(model.waypoints.first)
            let beside = try #require(model.range(around: first))
            #expect(abs(beside.lowerBound + 500) < 100)
            #expect(abs(beside.upperBound - 4_500) < 100)
            // One that has no place on the track has no part to show.
            var lost = first
            lost.distance = nil
            #expect(model.range(around: lost) == nil)
        }

        @Test func replacingTheHeightsOfAFile() async throws {
            let model = try opened()
            #expect(model.climbs.count == 1)
            // 1 m up with every point: 100 m over the 10 km, which is no climb.
            model.heightSource = { places, _, _ in places.indices.map { 1000 + Double($0) } }
            model.replaceElevation()
            await model.elevationTask?.value
            let heights = (0...100).map { Optional(1000 + Double($0)) }
            let track = try #require(model.track)
            #expect(model.elevationState == .idle)
            #expect(track.points.map(\.elevation) == heights)
            #expect(abs(track.ascent - 100) <= 3)
            #expect(track.descent == 0)
            #expect(model.climbs.isEmpty)
            #expect(model.descents.isEmpty)
            #expect(model.estimate != nil)
            #expect(model.hasUnsavedChanges)
            // It is no step to undo, and the waypoints keep the heights the file gave them.
            #expect(model.undoName == nil)
            #expect(model.waypoints[0].elevation == 100)

            model.saveNow()
            #expect(model.errorMessage == nil)
            #expect(!model.hasUnsavedChanges)
            #expect(try onDisk(model).points.map(\.elevation) == heights)
            #expect(try text(model).components(separatedBy: "<trkpt").count - 1 == 101)
        }

        @Test func heightsThatCannotBeFetchedLeaveThoseOfTheFile() async throws {
            let model = try opened()
            model.heightSource = { _, _, _ in throw URLError(.timedOut) }
            model.replaceElevation()
            await model.elevationTask?.value
            #expect(model.elevationState == .idle)
            #expect(model.errorMessage != nil)
            #expect(try #require(model.track).maxElevation == 500)
            #expect(!model.hasUnsavedChanges)
        }

        @Test func heightsForAFileWithoutAny() async throws {
            let model = try opened(
                Fixture.line(waypoints: "").replacingOccurrences(
                    of: "<ele>[0-9]+</ele>", with: "", options: .regularExpression))
            #expect(model.estimate == nil)
            model.heightSource = { _, _, _ in throw URLError(.timedOut) }
            model.loadElevation()
            await model.elevationTask?.value
            guard case .failed = model.elevationState else {
                Issue.record("the panel is to say that it failed")
                return
            }
            #expect(model.errorMessage == nil)

            model.heightSource = { places, _, _ in places.indices.map { 1000 + Double($0) } }
            model.loadElevation()
            await model.elevationTask?.value
            #expect(model.elevationState == .idle)
            #expect(try #require(model.track).maxElevation == 1100)
            #expect(model.estimate != nil)
            model.saveNow()
            #expect(try onDisk(model).points.map(\.elevation) == (0...100).map { Optional(1000 + Double($0)) })
        }

        @Test func theFilesOpenedLately() {
            func url(_ number: Int) -> URL { URL(fileURLWithPath: "/routes/\(number).gpx") }
            var list: [URL] = []
            for number in 1...150 { list = ViewerModel.recents(list, opening: url(number)) }
            // The start window shows a hundred, the latest first; the menu the first twelve of them.
            #expect(list.count == 100)
            #expect(list.first == url(150))
            #expect(list.last == url(51))
            #expect(ViewerModel.recentMenuLimit == 12)
            // One that is opened again moves to the front and is there once.
            list = ViewerModel.recents(list, opening: url(60))
            #expect(list.count == 100)
            #expect(list.prefix(2) == [url(60), url(150)])
            #expect(list.filter { $0 == url(60) }.count == 1)
        }

        /// Clear Menu empties the list of the files opened lately, in every window and in the
        /// settings, so that a window opened afterwards has none either. Nothing else goes: the
        /// file that is open stays open, and it stays on disk.
        @Test func clearingTheFilesOpenedLately() throws {
            let defaults = UserDefaults.standard
            defaults.removeObject(forKey: "recentFiles")
            // Here the list is kept, as in the app; the other tests leave it alone.
            var pinned = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
            pinned["skipRecents"] = false
            defaults.setVolatileDomain(pinned, forName: UserDefaults.argumentDomain)
            defer {
                defaults.removeObject(forKey: "recentFiles")
                TestDefaults.pin()
            }
            let first = try opened()
            let second = try opened()
            let files = [try #require(second.fileURL), try #require(first.fileURL)]
            // Every window lists the same files, the latest first.
            #expect(first.recentFiles.map(\.path) == files.map(\.path))
            #expect(second.recentFiles.map(\.path) == files.map(\.path))

            ViewerModel.clearRecents()
            #expect(first.recentFiles.isEmpty)
            #expect(second.recentFiles.isEmpty)
            #expect(defaults.stringArray(forKey: "recentFiles") == [])
            #expect(ViewerModel().recentFiles.isEmpty)
            #expect(first.track != nil)
            #expect(first.fileURL?.path == files[1].path)
            #expect(files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        }

        @Test func aSummitOnAClimb() throws {
            let model = try opened()
            model.addSummit(of: try #require(model.climbs.first))
            let summit = try #require(model.waypoints.first { $0.kind == .summit })
            #expect(abs(try #require(summit.distance) - 7_000) < 120)
            #expect(summit.elevation == 500)
            #expect(summit.name == "Summit")
            #expect(model.waypointToName == summit.id)
        }

        /// A descent has its lowest point for a waypoint, with the symbol of a summit: the 3 km
        /// down at 5 % from 500 m end at 350 m, 10 km along the line. It is no summit, so it is
        /// not named one: "Valley", until the athlete types its name.
        @Test func aWaypointAtTheBottomOfADescent() throws {
            let model = try opened()
            model.addSummit(of: try #require(model.descents.first))
            let bottom = try #require(model.waypoints.first { $0.kind == .summit })
            #expect(abs(try #require(bottom.distance) - 10_000) < 120)
            #expect(bottom.elevation == 350)
            #expect(bottom.name == "Valley")
            #expect(model.waypointToName == bottom.id)
        }

        /// The menu of a climb or descent is the same wherever it opens: the top of a climb, the
        /// bottom of a descent. The map's is AppKit's, with the same entry, and choosing it puts
        /// the waypoint there.
        @Test func theMenuOfAClimbOrDescent() throws {
            let model = try opened()
            let climb = try #require(model.climbs.first)
            let descent = try #require(model.descents.first)
            #expect(model.menu(for: climb) == [.highestPoint])
            #expect(model.menu(for: descent) == [.lowestPoint])
            let up = try #require(model.climbMenu(for: climb.key))
            #expect(up.items.map(\.title) == ["Add Waypoint at Highest Point"])
            let down = try #require(model.climbMenu(for: descent.key))
            #expect(down.items.map(\.title) == ["Add Waypoint at Lowest Point"])
            // No menu for a climb there is not.
            #expect(model.climbMenu(for: "c9") == nil)

            down.performActionForItem(at: 0)
            #expect(model.waypoints.first { $0.kind == .summit }?.elevation == 350)
            up.performActionForItem(at: 0)
            #expect(model.waypoints.filter { $0.kind == .summit }.compactMap(\.elevation).sorted() == [350, 500])
        }

        /// The surface of the stretches as parts of one kind along the track, and what share of a
        /// part of the track each kind has: here asphalt for the first 40 stretches, gravel after.
        @Test func surfaceAlongTheTrack() async throws {
            let model = ViewerModel()
            model.surfaceOnDisk = { track in
                (0..<track.stretchCount).map { $0 < 40 ? .asphalt : .gravel }
            }
            model.open(url: try Fixture.file(Fixture.line()))
            await model.surfaceDiskTask?.value
            let track = try #require(model.track)
            let border = track.totalDistance * 40 / Double(track.stretchCount)
            #expect(model.surfaceSpans.map(\.kind) == [.asphalt, .gravel])
            #expect(model.surfaceSpans.map(\.range) == [0...border, border...track.totalDistance])
            #expect(model.surfaceKind(at: border - 10) == .asphalt)
            #expect(model.surfaceKind(at: border + 10) == .gravel)
            // Before the start and past the finish: the first and the last stretch.
            #expect(model.surfaceKind(at: -100) == .asphalt)
            #expect(model.surfaceKind(at: track.totalDistance + 100) == .gravel)
            // A third before the border, two thirds after it: largest share first.
            let shares = model.surfaceShares(in: (border - 1_000)...(border + 2_000))
            #expect(shares.map(\.kind) == [.gravel, .asphalt])
            #expect(abs(shares[0].share - 2.0 / 3) < 1e-9)
            #expect(abs(shares[1].share - 1.0 / 3) < 1e-9)
            #expect(model.surfaceShares(in: 0...(border - 500)).map(\.kind) == [.asphalt])
            #expect(model.surfaceShares(in: 20_000...30_000).isEmpty)
        }

        /// No surface found: no kind anywhere and no shares.
        @Test func noSurface() throws {
            let model = try opened()
            #expect(model.surfaceKind(at: 1_000) == nil)
            #expect(model.surfaceShares(in: 0...5_000).isEmpty)
        }

        /// What a place on the track is drawn in. The gradient lies on the surface: a climb or
        /// descent that is coloured has the colour of its gradient, the rest of the track that of
        /// its surface where that is shown, and with neither it is plain. The line climbs from 2
        /// to 7 km and goes down at 5 % from 7 to 10 km; the first 4 km are asphalt, the rest gravel.
        @Test func theGradientLiesOnTheSurface() async throws {
            let model = ViewerModel()
            model.surfaceOnDisk = { track in
                (0..<track.stretchCount).map { $0 < 40 ? .asphalt : .gravel }
            }
            model.open(url: try Fixture.file(Fixture.line()))
            await model.surfaceDiskTask?.value
            func fill(_ distance: Double, grade: Double, climbs: Bool, descents: Bool, surface: Bool)
                -> ViewerModel.Fill
            {
                model.fill(
                    at: distance, grade: grade, detail: true, climbs: climbs, descents: descents, surface: surface)
            }
            // Everything on: the surface on the flat, the gradient on the climb and the descent.
            #expect(fill(1_000, grade: 0, climbs: true, descents: true, surface: true) == .surface(.asphalt))
            #expect(fill(4_500, grade: 9, climbs: true, descents: true, surface: true) == .grade(7))
            // Azure, from −6 %: the third band of a bike.
            #expect(fill(8_500, grade: -5, climbs: true, descents: true, surface: true) == .grade(2))
            // A climb or descent that is not coloured shows the surface under it.
            #expect(fill(4_500, grade: 9, climbs: false, descents: true, surface: true) == .surface(.gravel))
            #expect(fill(8_500, grade: -5, climbs: true, descents: false, surface: true) == .surface(.gravel))
            // Without the surface, what is no coloured climb is plain.
            #expect(fill(1_000, grade: 0, climbs: true, descents: true, surface: false) == .plain)
            #expect(fill(8_500, grade: -5, climbs: true, descents: false, surface: false) == .plain)
            #expect(fill(4_500, grade: 9, climbs: true, descents: false, surface: false) == .grade(7))
            // All three off.
            #expect(fill(4_500, grade: 9, climbs: false, descents: false, surface: false) == .plain)

            // The surface asked for, and not known: plain as without it.
            let unknown = try opened()
            #expect(
                unknown.fill(at: 1_000, grade: 0, detail: true, climbs: true, descents: true, surface: true) == .plain)
        }

        /// The line climbs from 2 to 7 km and goes down from 7 to 10 km: only what is switched on
        /// is coloured.
        @Test func whatIsColoured() throws {
            let model = try opened()
            #expect(!model.isColoured(at: 1_000, climbs: true, descents: true))
            #expect(model.isColoured(at: 4_500, climbs: true, descents: false))
            #expect(!model.isColoured(at: 4_500, climbs: false, descents: true))
            #expect(model.isColoured(at: 8_500, climbs: false, descents: true))
            #expect(!model.isColoured(at: 8_500, climbs: true, descents: false))
        }

        /// A cut-off switched on starts an hour after the estimated arrival, rounded up to the
        /// half hour.
        @Test func theProposedCutOff() throws {
            let model = try opened()
            let start = Date(timeIntervalSince1970: 1_800_000_000)  // on the half hour
            model.fileSettings.start = start
            var atStart = try #require(model.waypoints.first)
            atStart.distance = 0
            #expect(model.proposedCutoff(for: atStart) == start.addingTimeInterval(3_600))
            let checkpoint = try #require(model.waypoints.first { $0.name == "CP1 Mountain Pass" })
            let distance = try #require(checkpoint.distance)
            let arrival = try #require(model.clockTime(at: distance))
            let proposed = model.proposedCutoff(for: checkpoint)
            #expect(proposed.timeIntervalSince1970.truncatingRemainder(dividingBy: 1_800) == 0)
            #expect(proposed.timeIntervalSince(arrival) >= 3_600)
            #expect(proposed.timeIntervalSince(arrival) < 3_600 + 1_800)
        }
    }
}
