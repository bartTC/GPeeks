import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The device a file is written for: kept in the file, chosen as a change to it, and what
    /// decides the types and names that saving writes.
    @MainActor @Suite struct DeviceProfileTests {
        init() {
            TestDefaults.pin()
            // The model asks the application for its windows.
            _ = NSApplication.shared
        }

        /// Runs with other settings of the app than the pinned ones, and pins them again.
        private func withDefaults(_ change: (inout [String: Any]) -> Void, _ body: () throws -> Void) rethrows {
            var pinned = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            change(&pinned)
            UserDefaults.standard.setVolatileDomain(pinned, forName: UserDefaults.argumentDomain)
            defer { TestDefaults.pin() }
            try body()
        }

        private func opened(_ text: String = Fixture.line()) throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(text))
            #expect(model.errorMessage == nil)
            _ = try #require(model.track)
            return model
        }

        private func text(_ model: ViewerModel) throws -> String {
            try String(contentsOf: try #require(model.fileURL), encoding: .utf8)
        }

        /// Settings of the app that no test shares with the app or with another test.
        private func ownDefaults() throws -> (UserDefaults, String) {
            let suite = UUID().uuidString
            return (try #require(UserDefaults(suiteName: suite)), suite)
        }

        @Test func everyKindHasATypeInEveryProfile() {
            for profile in DeviceProfile.all {
                for kind in WaypointKind.allCases { #expect(profile.gpxTypes[kind] != nil, "\(profile.id) \(kind)") }
            }
            #expect(DeviceProfile.all.map(\.id) == ["generic", "hammerhead_karoo", "garmin_edge_1050"])
            #expect(WaypointKind.shop.gpxName(for: .generic) == "Convenience Store")
            #expect(WaypointKind.shop.gpxName(for: .hammerheadKaroo) == "Food")
            #expect(WaypointKind.ferry.gpxName(for: .generic) == "Ferry")
            #expect(WaypointKind.ferry.gpxName(for: .hammerheadKaroo) == "Generic")
            #expect(WaypointKind.camping.gpxName(for: .generic) == "Campground")
            #expect(WaypointKind.camping.gpxName(for: .hammerheadKaroo) == "Camping")
        }

        @Test(arguments: ["Shelter", "Turnaround"])
        func newKindsSurviveDeviceNamesAndHiddenStops(_ name: String) throws {
            let input = Fixture.waypoints.replacingOccurrences(of: "<sym>Water</sym>", with: "<type>\(name)</type>")
            let source = try Fixture.file(Fixture.line(waypoints: input))
            var points = try GPXLoader.load(url: source).waypoints
            let kind = points[0].kind
            #expect(kind.rawValue == name.lowercased())
            #expect(!points[0].endsStage)
            #expect(kind.gpxName(for: .generic) == name)
            #expect(kind.gpxName(for: .hammerheadKaroo) == "Generic")
            let settings = FileSettings(start: nil, dayNight: false, profile: .hammerheadKaroo, export: .shown)
            for hidden in [false, true] {
                points[0].hidden = hidden
                let saved = try Fixture.saved(points, settings: settings, from: source)
                let back = try GPXLoader.load(url: saved)
                #expect(back.requirements == GPXRequirements(reader: 1, writer: 3))
                let well = try #require(back.waypoints.first { $0.name == "Well" })
                #expect(well.kind.rawValue == name.lowercased())
                #expect(well.hidden == hidden)
            }
        }

        @Test func explicitLodgingOutranksForeignShelterAndTurnNames() throws {
            let input = Fixture.waypoints
                .replacingOccurrences(of: "<sym>Water</sym>", with: "<sym>Shelter</sym>")
                .replacingOccurrences(of: "<sym>Checkpoint</sym>", with: "<sym>U-Turn</sym>")
                .replacingOccurrences(
                    of: "<extensions>",
                    with: #"<extensions><gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" kind="lodging"/>"#)
            let points = try GPXLoader.load(url: Fixture.file(Fixture.line(waypoints: input))).waypoints
            #expect(points.map(\.kind) == [.lodging, .turnaround])
        }

        @Test func theFileKeepsItsProfile() throws {
            let source = try Fixture.file(Fixture.line())
            let waypoints = try GPXLoader.load(url: source).waypoints
            let generic = FileSettings(start: nil, dayNight: false, profile: .generic, export: .all)
            let saved = try Fixture.saved(waypoints, settings: generic, from: source)
            #expect(
                try String(contentsOf: saved, encoding: .utf8).contains(#"profile="generic" includehidden="true"/>"#))
            let read = try #require(try GPXLoader.load(url: saved).settings)
            #expect(read.profile == .generic)
            #expect(read.export == .all)

            let karoo = FileSettings(start: nil, dayNight: false, profile: .hammerheadKaroo, export: .shown)
            let other = try Fixture.saved(waypoints, settings: karoo, from: saved)
            let text = try String(contentsOf: other, encoding: .utf8)
            #expect(text.contains(#"profile="hammerhead_karoo"/>"#))
            #expect(!text.contains("includehidden"))
            let again = try #require(try GPXLoader.load(url: other).settings)
            #expect(again.profile == .hammerheadKaroo)
            #expect(again.export == .shown)
        }

        /// A file that names no profile starts from the one used last, and from the Karoo where
        /// none was ever chosen. The names of the former setting of the app are still read.
        @Test func aFileWithoutAProfileStartsFromTheOneUsedLast() {
            #expect(FileSettings(attributes: ["sport": "cycling"]).profile == .hammerheadKaroo)
            #expect(FileSettings(attributes: ["sport": "cycling"]).export == .shown)
            withDefaults {
                $0[DeviceProfile.key] = "generic"
                $0[WaypointExport.key] = "all"
            } _: {
                #expect(FileSettings(attributes: ["sport": "cycling"]).profile == .generic)
                #expect(FileSettings(attributes: ["sport": "cycling"]).export == .all)
                #expect(FileSettings.defaults.profile == .generic)
                // What the file says counts, whatever was used last.
                let named = FileSettings(attributes: ["profile": "hammerhead_karoo"])
                #expect(named.profile == .hammerheadKaroo)
                #expect(named.export == .shown)
            }
            withDefaults {
                $0[DeviceProfile.key] = nil
                $0["waypointTarget"] = "plain"
            } _: {
                #expect(DeviceProfile.lastUsed == .generic)
            }
            withDefaults {
                $0[DeviceProfile.key] = nil
                $0["waypointTarget"] = "karoo"
            } _: {
                #expect(DeviceProfile.lastUsed == .hammerheadKaroo)
            }
            withDefaults {
                $0[DeviceProfile.key] = nil
            } _: {
                #expect(DeviceProfile.lastUsed == .hammerheadKaroo)
            }
        }

        @Test func aProfileOfALaterVersionIsWrittenWithPlainNames() {
            let settings = FileSettings(attributes: ["profile": "device_of_2031", "includehidden": "true"])
            #expect(settings.profile == .generic)
            #expect(settings.export == .all)
        }

        /// Each save applies the rules of its profile to the plan, not to what another profile
        /// wrote: by way of the Karoo, a file comes out as if it had never been written for it.
        @Test func rewritesNeverBuildOnEachOther() throws {
            let source = try Fixture.file(Fixture.line())
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].stop = 900
            waypoints[1].kind = .checkpoint
            let folder = source.deletingLastPathComponent()
            func saved(_ waypoints: [Waypoint], _ profile: DeviceProfile, from: URL, as name: String) throws -> String {
                let target = folder.appendingPathComponent(name)
                let settings = FileSettings(start: nil, dayNight: false, profile: profile, export: .shown)
                try GPXWriter.write(waypoints, settings: settings, source: from, to: target)
                return try String(contentsOf: target, encoding: .utf8)
            }
            let karoo = try saved(waypoints, .hammerheadKaroo, from: source, as: "karoo.gpx")
            #expect(karoo.contains("<name>Well</name>"))
            #expect(karoo.contains("<desc>Stop 15 min\nBehind the church</desc>"))
            #expect(karoo.contains(#"desc="Behind the church""#))
            #expect(!karoo.contains("label="))
            #expect(karoo.contains("<sym>Generic</sym>\n    <type>Generic</type>"))

            let reopened = try GPXLoader.load(url: folder.appendingPathComponent("karoo.gpx")).waypoints
            #expect(reopened.map(\.name) == ["Well", "CP1 Mountain Pass"])
            #expect(reopened[0].stop == 900)
            #expect(reopened[1].kind == .checkpoint)
            let afterKaroo = try saved(
                reopened, .generic, from: folder.appendingPathComponent("karoo.gpx"), as: "after-karoo.gpx")
            #expect(afterKaroo.contains("<name>Well</name>"))
            #expect(afterKaroo.contains("<sym>Control</sym>\n    <type>Control</type>"))
            #expect(!afterKaroo.contains("label="))

            let direct = try saved(waypoints, .generic, from: source, as: "direct.gpx")
            #expect(afterKaroo == direct)
        }

        /// A caller that gives no settings leaves those of the file, and so its device.
        @Test func writingWithoutSettingsKeepsTheDeviceOfTheFile() throws {
            let source = try Fixture.file(Fixture.line())
            var waypoints = try GPXLoader.load(url: source).waypoints
            waypoints[0].stop = 900
            waypoints[1].kind = .checkpoint
            let generic = FileSettings(start: nil, dayNight: false, profile: .generic, export: .shown)
            let saved = try Fixture.saved(waypoints, settings: generic, from: source)
            let target = saved.deletingLastPathComponent().appendingPathComponent("again.gpx")
            try GPXWriter.write(try GPXLoader.load(url: saved).waypoints, source: saved, to: target)
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(text.contains(#"profile="generic""#))
            #expect(text.contains("<sym>Control</sym>"))
            #expect(text.contains("<name>Well</name>"))
        }

        /// Choosing a device is a change to the file: it can be undone, and saving writes the
        /// file for the device and says so in it. A window opened later reads it from there.
        @Test func choosingADeviceIsAChangeToTheFile() throws {
            let (defaults, suite) = try ownDefaults()
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = try opened()
            #expect(model.fileSettings.profile == .hammerheadKaroo)
            #expect(!model.hasUnsavedChanges)
            model.chooseDevice(.generic, defaults: defaults)
            #expect(model.fileSettings.profile == .generic)
            #expect(model.hasUnsavedChanges)
            #expect(defaults.persistentDomain(forName: suite)?[DeviceProfile.key] as? String == "generic")
            model.undo()
            #expect(model.fileSettings.profile == .hammerheadKaroo)
            model.redo()
            #expect(model.fileSettings.profile == .generic)
            model.saveNow()
            let written = try text(model)
            #expect(written.contains(#"profile="generic""#))
            #expect(written.contains("<sym>Water</sym>"))
            #expect(!written.contains("<sym>Generic</sym>"))

            // The Karoo was used last, as pinned, and the file still says what it is written for.
            let file = try #require(model.fileURL)
            model.closeFile()
            let other = ViewerModel()
            other.open(url: file)
            _ = try #require(other.track)
            #expect(other.fileSettings.profile == .generic)
            #expect(!other.hasUnsavedChanges)
        }

        /// Opening a file writes nothing, also where every change is saved by itself and the
        /// file has other types than its device takes.
        @Test func openingWritesNothing() throws {
            try withDefaults {
                $0[ViewerModel.autosaveKey] = true
            } _: {
                let file = try Fixture.file(Fixture.line())
                let before = try Data(contentsOf: file)
                let model = ViewerModel()
                model.open(url: file)
                _ = try #require(model.track)
                #expect(model.autosaveOn)
                #expect(!model.hasUnsavedChanges)
                model.saveNow()
                #expect(try Data(contentsOf: file) == before)
            }
        }

        /// Whether the hidden waypoints are written for the device belongs to the file too.
        @Test func hiddenWaypointsFollowTheFile() throws {
            let (defaults, suite) = try ownDefaults()
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = try opened()
            let well = try #require(model.waypoints.first { $0.name == "Well" })
            model.setHidden(true) { $0.id == well.id }
            model.saveNow()
            var written = try text(model)
            #expect(written.contains("<gpeeks:hidden "))
            #expect(!written.contains("<name>Well</name>"))

            model.includeHidden(true, defaults: defaults)
            #expect(model.fileSettings.export == .all)
            #expect(model.hasUnsavedChanges)
            #expect(defaults.persistentDomain(forName: suite)?[WaypointExport.key] as? String == "all")
            model.saveNow()
            written = try text(model)
            #expect(!written.contains("<gpeeks:hidden "))
            #expect(written.contains("<name>Well</name>"))
            #expect(written.contains(#"hidden="true""#))
            #expect(written.contains(#"includehidden="true""#))
            model.undo()
            #expect(model.fileSettings.export == .shown)
        }
    }
}
