import AppKit
import SwiftUI
import Testing

@testable import GPeeks

extension AllTests {
    /// The side list drawn in a view without a window, from the file that has every kind of
    /// entry it shows: each tab, with and without a start time, and the waypoint editor. A
    /// view that stops or hangs while it builds itself fails here; what a click does is tried
    /// in GPeeksTest.app.
    @MainActor @Suite struct SidePanelTests {
        /// The settings of the panel's own, apart from the app's and from those of other tests.
        private let store: UserDefaults

        init() throws {
            TestDefaults.pin()
            _ = NSApplication.shared
            store = try #require(UserDefaults(suiteName: "gpeeks-tests-side-panel"))
            store.removePersistentDomain(forName: "gpeeks-tests-side-panel")
        }

        /// The lengths the menu of a row offers for its stop: none and the usual ones from 5 min
        /// to 8 h, and a length typed into the editor that is none of them in its place among them,
        /// so that the menu shows it as chosen.
        @Test func stopMenuChoices() {
            let usual = [0, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 300, 360, 420, 480].map { Double($0) * 60 }
            #expect(StopField.choices == usual)
            #expect(StopField.choices(with: 0) == usual)
            #expect(StopField.choices(with: 1_800) == usual)
            #expect(
                StopField.choices(with: 25 * 60)
                    == [0, 5, 10, 15, 20, 25, 30, 45, 60, 90, 120, 180, 240, 300, 360, 420, 480].map { Double($0) * 60 }
            )
            #expect(StopField.choices(with: 600 * 60).last == 36_000)
        }

        /// A copy of the file: GPeeks opens a file only once, and other tests' models keep theirs open.
        private func opened(_ path: String) throws -> ViewerModel {
            let text = try String(contentsOf: FixtureFilesTests.url(path), encoding: .utf8)
            let model = ViewerModel()
            model.open(url: try Fixture.file(text))
            _ = try #require(model.track)
            return model
        }

        /// Lays the view out once, at the size the panel has in a window: with the lower part
        /// of a list (the descents, the waypoints off the track) folded away, as it is until it
        /// is wanted, or folded out.
        private func draw(_ model: ViewerModel, tab: SidePanel.Tab, unfolded: Bool = false) throws {
            store.set(tab.rawValue, forKey: SidePanel.tabKey)
            store.set(unfolded, forKey: SidePanel.descentsOpenKey)
            store.set(unfolded, forKey: SidePanel.offTrackOpenKey)
            let panel = SidePanel(track: try #require(model.track))
                .environmentObject(model)
                .defaultAppStorage(store)
            let host = NSHostingView(rootView: panel)
            host.frame = NSRect(x: 0, y: 0, width: 300, height: 800)
            host.layoutSubtreeIfNeeded()
        }

        @Test(arguments: [true, false])
        func everyTab(withStart: Bool) throws {
            let model = try opened("waypoints/side-panel.gpx")
            // Without a start time a waypoint has the time after the start instead of a time of day.
            if !withStart { model.fileSettings.start = nil }
            #expect((model.startDate != nil) == withStart)
            // The file has a descent below its climbs and a waypoint off the track below the others.
            #expect(!model.descents.isEmpty && !model.waypointsOffTrack.isEmpty)
            for unfolded in [false, true] {
                try draw(model, tab: .climbs, unfolded: unfolded)
                try draw(model, tab: .waypoints, unfolded: unfolded)
            }
        }

        /// No heights: the note instead of climbs; no waypoints: the note how to add one.
        @Test func emptyLists() throws {
            let model = try opened("tracks/no-elevation.gpx")
            #expect(model.climbs.isEmpty && model.waypoints.isEmpty)
            try draw(model, tab: .climbs)
            try draw(model, tab: .waypoints)
            // No climb above the threshold, and a descent below the note that says so: the line
            // turned round is 3 km up at 5 % and 5 km down at 8 %, and on foot both need 6 %.
            let down = ViewerModel()
            down.open(url: try Fixture.file(Fixture.line()))
            down.fileSettings.sport = .hiking
            down.reverseTrack()
            #expect(down.climbs.isEmpty && down.descents.count == 1)
            for unfolded in [false, true] { try draw(down, tab: .climbs, unfolded: unfolded) }
        }

        /// What the rows of the list say, in English and in kilometres. The times come from the
        /// estimate, which has tests of its own; what is checked here is what each row is made of.
        @Test func whatTheRowsSay() throws {
            let before = Format.locale
            defer { Format.locale = before }
            Format.locale = Locale(identifier: "en_GB")
            let model = try opened("waypoints/side-panel.gpx")
            let estimate = try #require(model.estimate)
            func at(_ metres: Double) throws -> Date { try #require(model.clockTime(at: metres)) }
            func named(_ name: String) throws -> Waypoint { try #require(model.waypoints.first { $0.name == name }) }

            // 5 km up at 7 % from 200 to 550 m, down the same road and up it again: 35 000 is the second category.
            #expect(model.climbs.count == 2)
            for climb in model.climbs {
                let minutes = Format.duration(estimate.movingTime(in: climb.range))
                #expect(model.listDetails(of: climb) == "5.0 km · max 7.0 % · \(minutes) · Cat. 2")
            }
            #expect(
                model.listPlace(of: model.climbs[0]) == "from km 0.0 · \(model.clock(try at(0))) · 200 → 550 m")
            #expect(
                model.listPlace(of: model.climbs[1])
                    == "from km 10.0 · \(model.clock(try at(model.climbs[1].startDistance))) · 200 → 550 m · same as 1")
            // A descent has no category.
            let descent = try #require(model.descents.first)
            #expect(
                model.listDetails(of: descent)
                    == "5.0 km · max 7.0 % · \(Format.duration(estimate.movingTime(in: descent.range)))")
            #expect(
                model.listPlace(of: descent)
                    == "from km 5.0 · \(model.clock(try at(descent.startDistance))) · 550 → 200 m")

            // Where, when and what kind; of kind other the symbol another program gave, if any.
            let spring = try named("Spring")
            let springAt = try at(try #require(spring.distance))
            #expect(model.listPlace(of: spring) == "km 1.5 · \(model.clock(springAt)) · Water")
            #expect(model.listPlace(of: try named("Bench")).hasSuffix(" · Mystery"))
            #expect(model.listPlace(of: try named("Old oak")) == "km 4.0 · \(model.clock(try at(4003.0)))")
            #expect(model.listPlace(of: try named("Farm shop")) == "off the track")
            // The stop of ten minutes, and the athlete moves on ten minutes after the arrival.
            #expect(
                model.listStop(of: spring) == "Stop 10 min · on at \(model.clock(springAt.addingTimeInterval(600)))")
            #expect(model.listStop(of: try named("Bench")) == nil)
            // The buffer before a cut-off and the time by which one is missed: cut-off less arrival.
            let pass = try named("Pass")
            let passCutoff = try #require(pass.cutoff)
            let buffer = passCutoff.timeIntervalSince(try at(try #require(pass.distance)))
            #expect(buffer > 4 * 3600)
            #expect(
                model.listCutoff(of: pass)
                    == "Cut-off \(model.clock(passCutoff)) · \(Format.duration(buffer)) buffer")
            let top = try named("Top")
            let topCutoff = try #require(top.cutoff)
            let late = try at(try #require(top.distance)).timeIntervalSince(topCutoff)
            #expect(late > 0)
            #expect(model.listCutoff(of: top) == "Cut-off \(model.clock(topCutoff)) · \(Format.duration(late)) late")
            #expect(model.listCutoff(of: spring) == nil)

            // Without a start time: the time after the start instead of a time of day, no buffer
            // and no time to go on.
            model.fileSettings.start = nil
            let springDistance = try #require(spring.distance)
            let elapsed = try #require(model.elapsed(at: springDistance))
            #expect(model.listPlace(of: spring) == "km 1.5 · after \(Format.duration(elapsed)) · Water")
            #expect(model.listStop(of: spring) == "Stop 10 min")
            #expect(model.listCutoff(of: pass) == "Cut-off \(model.clock(passCutoff))")
            #expect(model.listPlace(of: model.climbs[1]) == "from km 10.0 · 200 → 550 m · same as 1")
        }

        /// The first and the last row of the list of waypoints: the start with its day, time and
        /// zone; the finish with the length of the track, the arrival and its cut-off, as a
        /// waypoint's. Their editors and a waypoint's are never open together.
        @Test func theRowsOfStartAndFinish() throws {
            let before = Format.locale
            defer { Format.locale = before }
            Format.locale = Locale(identifier: "en_GB")
            let model = try opened("waypoints/side-panel.gpx")
            let start = try #require(model.fileSettings.start)
            let track = try #require(model.track)
            let arrival = try #require(model.clockTime(at: track.totalDistance))
            // 23 July 2027, 06:00 at +02:00: the 23rd in any zone from −4 to +18 hours.
            #expect(
                model.listStart
                    == "Fri 23 Jul at \(model.time(start)) · \(Format.offset(of: model.timeZone, at: start))")
            #expect(model.listFinishPlace == "km 15.0 · \(model.clock(arrival))")
            #expect(model.listFinishCutoff == nil)
            model.fileSettings.cutoff = arrival.addingTimeInterval(3_600)
            #expect(
                model.listFinishCutoff
                    == "Finish time \(model.clock(arrival.addingTimeInterval(3_600))) · 1:00 h buffer"
            )
            model.fileSettings.cutoff = arrival.addingTimeInterval(-1_800)
            #expect(
                model.listFinishCutoff == "Finish time \(model.clock(arrival.addingTimeInterval(-1_800))) · 0:30 h late"
            )

            // Without a start: no time of day, the time after the start, the cut-off alone.
            model.removeStart()
            #expect(model.fileSettings.start == nil && !model.fileSettings.dayNight)
            #expect(model.listStart == nil)
            let elapsed = try #require(model.elapsed(at: track.totalDistance))
            #expect(model.listFinishPlace == "km 15.0 · after \(Format.duration(elapsed))")
            #expect(model.listFinishCutoff == "Finish time \(model.clock(arrival.addingTimeInterval(-1_800)))")
            // Set again: tomorrow at six, with day and night; a start that is there stays.
            model.setStart()
            let tomorrow = try #require(model.calendar.date(byAdding: .day, value: 1, to: Date()))
            let six = try #require(model.calendar.date(bySettingHour: 6, minute: 0, second: 0, of: tomorrow))
            #expect(model.fileSettings.start == six && model.fileSettings.dayNight)
            model.fileSettings.start = start
            model.setStart()
            #expect(model.fileSettings.start == start)
            // The finish's time, set as the start's is, by a button in its editor and in the menu
            // of its row: the one proposed, an hour after the arrival on the half hour. One that
            // is there stays; removing it takes it away.
            model.fileSettings.cutoff = nil
            let proposed = model.proposedFinishCutoff
            model.setFinishCutoff()
            #expect(model.fileSettings.cutoff == proposed)
            model.fileSettings.cutoff = proposed.addingTimeInterval(7_200)
            model.setFinishCutoff()
            #expect(model.fileSettings.cutoff == proposed.addingTimeInterval(7_200))
            model.removeFinishCutoff()
            #expect(model.fileSettings.cutoff == nil)

            model.editingWaypoint = 1
            model.editingEnd = .finish
            #expect(model.editingWaypoint == nil)
            model.editingWaypoint = 1
            #expect(model.editingEnd == nil)
            try draw(model, tab: .waypoints)
        }

        /// The list in two parts, the waypoints off the track last, and the number of the stage
        /// a waypoint ends. Pass at km 4.8 and Top at km 5.0 are checkpoints and end stages 1 and
        /// 2; stage 3 ends at the finish. Spring and Farm shop are of kinds that end none.
        @Test func stagesAndOffTrack() throws {
            let model = try opened("waypoints/side-panel.gpx")
            func named(_ name: String) throws -> Waypoint { try #require(model.waypoints.first { $0.name == name }) }
            #expect(model.waypointsOffTrack.map(\.name) == ["Farm shop"])
            #expect(
                model.waypointsOnTrack.map(\.name) == ["Spring", "Hidden spring", "Bench", "Old oak", "Pass", "Top"])
            #expect(model.stageNumbers == [try named("Pass").id: 1, try named("Top").id: 2])
            // Hidden, Pass ends no stage: Top ends the first.
            model.setHidden(true) { $0.name == "Pass" }
            #expect(model.stageNumbers == [try named("Top").id: 1])
            try draw(model, tab: .waypoints)
        }

        /// The tab for the route as a whole, the first of the three: what the estimate assumes
        /// for each sport, and the notes below it, none yet and some of several lines. A track
        /// without heights has no estimate, and the notes alone.
        @Test func theRouteAsAWhole() throws {
            #expect(SidePanel.Tab.allCases == [.route, .climbs, .waypoints])
            let model = try opened("waypoints/side-panel.gpx")
            for sport in Sport.allCases {
                model.fileSettings.sport = sport
                try draw(model, tab: .route)
            }
            model.setNotes("Ferry at 14:00\nbook ahead\n\n- lights")
            try draw(model, tab: .route)
            let flat = try opened("tracks/no-elevation.gpx")
            flat.setNotes("Ferry at 14:00")
            try draw(flat, tab: .route)
        }

        /// The descents below the climbs and the waypoints off the track below the others are
        /// folded away until one of them is clicked on the map or above the profile, or the
        /// editor of such a waypoint opens: then its part of the list folds out, also while the
        /// side panel is closed, so that what is set off is there to see when it opens. A climb
        /// and a waypoint on the track fold nothing out.
        @Test func aClickFoldsOutThePartOfTheListItIsIn() throws {
            let defaults = UserDefaults.standard
            let keys = [SidePanel.descentsOpenKey, SidePanel.offTrackOpenKey, SidePanel.tabKey, SidePanel.showKey]
            keys.forEach(defaults.removeObject)
            defer { keys.forEach(defaults.removeObject) }
            let model = try opened("waypoints/side-panel.gpx")
            func named(_ name: String) throws -> Waypoint { try #require(model.waypoints.first { $0.name == name }) }

            model.clicked(climb: try #require(model.climbs.first))
            #expect(!defaults.bool(forKey: SidePanel.descentsOpenKey))
            model.clicked(climb: try #require(model.descents.first))
            #expect(defaults.bool(forKey: SidePanel.descentsOpenKey))
            #expect(model.listReveal?.key == "d1")

            model.mark(waypoint: try named("Spring").id)
            #expect(!defaults.bool(forKey: SidePanel.offTrackOpenKey))
            model.mark(waypoint: try named("Farm shop").id)
            #expect(defaults.bool(forKey: SidePanel.offTrackOpenKey))
            #expect(defaults.string(forKey: SidePanel.tabKey) == SidePanel.Tab.waypoints.rawValue)

            // The editor of a waypoint off the track, which opens beside its row.
            defaults.removeObject(forKey: SidePanel.offTrackOpenKey)
            model.editingWaypoint = try named("Spring").id
            #expect(!defaults.bool(forKey: SidePanel.offTrackOpenKey))
            model.editingWaypoint = try named("Farm shop").id
            #expect(defaults.bool(forKey: SidePanel.offTrackOpenKey))
            model.editingWaypoint = nil

            // With the side panel closed its tab stays as it is, and the part still folds out.
            keys.forEach(defaults.removeObject)
            defaults.set(false, forKey: SidePanel.showKey)
            model.clicked(climb: try #require(model.descents.first))
            model.mark(waypoint: try named("Farm shop").id)
            #expect(defaults.string(forKey: SidePanel.tabKey) == nil)
            #expect(defaults.bool(forKey: SidePanel.descentsOpenKey))
            #expect(defaults.bool(forKey: SidePanel.offTrackOpenKey))
        }

        /// A click on the map shows its entry in the list; a waypoint's key is "w" and its id.
        @Test func whichWaypointAnEntryIs() {
            #expect(ViewerModel.ListReveal(key: "w12", count: 1, at: .now).waypointID == 12)
            #expect(ViewerModel.ListReveal(key: "c3", count: 1, at: .now).waypointID == nil)
            #expect(ViewerModel.ListReveal(key: "d3", count: 1, at: .now).waypointID == nil)
        }

        /// The editor of a waypoint with a stop and a note, without a cut-off and with one. The
        /// cut-off is set by a button, as the times of start and finish are, and its date and
        /// time stand where the button stood: the editor does not grow by a row, which with the
        /// room between two rows is more than 25 points. It did, while a switch stood above them.
        @Test func editor() throws {
            let model = try opened("waypoints/side-panel.gpx")
            let spring = try #require(model.waypoints.first { $0.name == "Spring" })
            func height() -> CGFloat {
                let size = NSHostingView(rootView: WaypointEditor(model: model, id: spring.id)).fittingSize
                #expect(size.width == 340)
                return size.height
            }
            #expect(spring.cutoff == nil)
            let without = height()
            model.binding(spring.id, \.cutoff, default: nil).wrappedValue = model.proposedCutoff(for: spring)
            #expect(model.waypoints.first { $0.id == spring.id }?.cutoff != nil)
            #expect(abs(height() - without) < 10)
        }
    }
}
