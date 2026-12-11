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

        /// A copy of the file: GPeeks opens a file only once, and other tests' models keep theirs open.
        private func opened(_ path: String) throws -> ViewerModel {
            let text = try String(contentsOf: FixtureFilesTests.url(path), encoding: .utf8)
            let model = ViewerModel()
            model.open(url: try Fixture.file(text))
            _ = try #require(model.track)
            return model
        }

        /// Lays the view out once, at the size the panel has in a window.
        private func draw(_ model: ViewerModel, tab: SidePanel.Tab, filter: SidePanel.Filter = .climbs) throws {
            store.set(tab.rawValue, forKey: SidePanel.tabKey)
            store.set(filter.rawValue, forKey: SidePanel.filterKey)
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
            try draw(model, tab: .climbs, filter: .climbs)
            try draw(model, tab: .climbs, filter: .descents)
            try draw(model, tab: .waypoints)
        }

        /// No heights: the note instead of climbs; no waypoints: the note how to add one.
        @Test func emptyLists() throws {
            let model = try opened("tracks/no-elevation.gpx")
            #expect(model.climbs.isEmpty && model.waypoints.isEmpty)
            try draw(model, tab: .climbs)
            try draw(model, tab: .waypoints)
        }

        /// The editor of a waypoint with a stop and a note, and of one with a cut-off, whose
        /// date and time take a row more.
        @Test func editor() throws {
            let model = try opened("waypoints/side-panel.gpx")
            func height(_ name: String) throws -> CGFloat {
                let waypoint = try #require(model.waypoints.first { $0.name == name })
                let size = NSHostingView(rootView: WaypointEditor(model: model, id: waypoint.id)).fittingSize
                #expect(size.width == 340)
                return size.height
            }
            let spring = try height("Spring")
            #expect(try height("Pass") > spring + 10)
        }
    }
}
