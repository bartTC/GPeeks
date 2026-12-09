import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The start window: what it shows of the files opened lately, also when a file is gone
    /// or was spoilt since it was read.
    @MainActor @Suite struct DashboardTests {
        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        /// Has the store read what is new, and waits until it is done.
        private func load(_ store: RecentStore, _ urls: [URL]) async throws {
            store.load(urls)
            for _ in 0..<1000 where store.isLoading { try await Task.sleep(nanoseconds: 2_000_000) }
            #expect(!store.isLoading)
        }

        /// Writes the file anew, as another program would, at a later time than before.
        private func rewrite(_ url: URL, _ text: String, minutesLater: Double) throws {
            try Data(text.utf8).write(to: url)
            try FileManager.default.setAttributes(
                [.modificationDate: Date().addingTimeInterval(minutesLater * 60)], ofItemAtPath: url.path)
        }

        @Test func aCardSaysWhatTheFileHolds() async throws {
            let url = try Fixture.file(Fixture.line())
            let store = RecentStore()
            try await load(store, [url])
            let summary = try #require(store.summaries[url.path])
            #expect(summary.name == "Line")
            #expect(abs(summary.distance - 10_008) < 10)
            #expect(summary.ascent == 400)
            #expect(summary.waypoints == 2)
            #expect(summary.profile.count == 90)
            #expect(store.unreadable.isEmpty)
        }

        /// Another program writes half a file over a good one: the card must not go on
        /// showing the route that is no longer there.
        @Test func aFileThatWasSpoiltIsNoLongerShownAsItWas() async throws {
            let url = try Fixture.file(Fixture.line())
            let store = RecentStore()
            try await load(store, [url])
            #expect(store.summaries[url.path] != nil)

            try rewrite(url, "<gpx><trk>", minutesLater: 1)
            try await load(store, [url])
            #expect(store.summaries[url.path] == nil)
            #expect(store.unreadable[url.path] != nil)

            // And once it is whole again, the card is back.
            try rewrite(url, Fixture.line(waypoints: ""), minutesLater: 2)
            try await load(store, [url])
            #expect(store.summaries[url.path]?.waypoints == 0)
            #expect(store.unreadable[url.path] == nil)
        }

        @Test func aFileThatNeverCouldBeReadIsMarked() async throws {
            let url = try Fixture.file("not a GPX file")
            let store = RecentStore()
            try await load(store, [url])
            #expect(store.summaries[url.path] == nil)
            #expect(store.unreadable[url.path] != nil)
        }

        @Test func aChangedFileIsReadAgain() async throws {
            let url = try Fixture.file(Fixture.line())
            let store = RecentStore()
            try await load(store, [url])
            try rewrite(url, Fixture.line(waypoints: ""), minutesLater: 1)
            try await load(store, [url])
            #expect(store.summaries[url.path]?.waypoints == 0)
        }

        /// A file that is gone has no card and is not in the menu, and nothing is said about
        /// it. It stays in the list: a drive that is not connected may be back.
        @Test func aFileThatIsGoneIsNotShown() async throws {
            let here = try Fixture.file(Fixture.line())
            let gone = try Fixture.file(Fixture.line(), name: "gone.gpx")
            let store = RecentStore()
            try await load(store, [here, gone])
            try FileManager.default.removeItem(at: gone)
            try await load(store, [here, gone])
            #expect(ViewerModel.present([gone, here]) == [here])
            #expect(store.unreadable[gone.path] == nil)
            #expect(store.summaries[here.path] != nil)
        }

        /// The card was still there when the file went: opening it says so and opens nothing.
        @Test func openingAFileThatIsGoneSaysSo() throws {
            let gone = try Fixture.file(Fixture.line())
            try FileManager.default.removeItem(at: gone)
            let model = ViewerModel()
            model.open(url: gone)
            #expect(model.track == nil)
            #expect(model.errorMessage != nil)
        }
    }
}
