import Foundation
import Testing

@testable import GPeeks

extension UpdateCheck {
    fileprivate func decision(_ data: Data, for request: UpdateRequest) throws -> Decision? {
        try decision(JSONDecoder().decode(AppRelease.self, from: data), for: request)
    }
}

extension AllTests {
    @MainActor @Suite struct UpdateTests {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let suite = "GPeeks.UpdateTests." + UUID().uuidString
        var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

        func feed(_ version: String = "1.10", os: String = "14.0", reader: Int = 2, writer: Int = 2) -> Data {
            Data(
                #"{"version":"\#(version)","published":"2026-12-25","minimumMacOS":"\#(os)","reader":\#(reader),"writer":\#(writer)}"#
                    .utf8)
        }

        func checker() -> UpdateCheck {
            UpdateCheck(defaults: defaults, installed: "1.9", system: "14.1.0")
        }

        @Test func versionComparisonAndValidation() throws {
            let check = checker()
            #expect(try check.decision(feed(), for: .manual) == .available)
            #expect(try check.decision(feed("1.9.1"), for: .manual) == .available)
            for version in ["1.9.0", "1.9", "1.8.11"] {
                #expect(try check.decision(feed(version), for: .manual) == .current)
                #expect(try check.decision(feed(version), for: .automatic) == nil)
            }
            #expect(try check.decision(feed(os: "14.1"), for: .manual) == .available)
            #expect(try check.decision(feed(os: "14.1.1"), for: .manual) == .systemTooOld)
            #expect(try check.decision(feed(os: "15.0"), for: .automatic) == nil)
            for data in [Data("null".utf8), feed("1..1"), feed("1.10-beta"), feed(reader: 0), feed(os: "bad")] {
                #expect(throws: Error.self) { try check.decision(data, for: .manual) }
            }
        }

        @Test func aNewReleaseMustMeetTheActualFileRequirements() throws {
            let check = checker()
            let open = UpdateRequest.file(GPXRequirements(reader: 3, writer: 4))
            let edit = UpdateRequest.file(GPXRequirements(reader: 1, writer: 3))
            #expect(try check.decision(feed(), for: open) == .unsupported)
            #expect(try check.decision(feed(), for: edit) == .unsupported)
            #expect(try check.decision(feed(reader: 3), for: open) == .readOnly)
            #expect(try check.decision(feed(reader: 3, writer: 4), for: open) == .available)
            #expect(try check.decision(feed(writer: 3), for: edit) == .available)
            #expect(try check.decision(feed("1.9"), for: edit) == .unsupported)
        }

        @Test func dailyLaunchCheckAndSkipAreLocal() throws {
            defer { defaults.removePersistentDomain(forName: suite) }
            let check = checker()
            #expect(check.shouldCheck(at: now))
            check.recordCheck(at: now)
            #expect(!checker().shouldCheck(at: now.addingTimeInterval(86399)))
            #expect(checker().shouldCheck(at: now.addingTimeInterval(86400)))
            defaults.set(false, forKey: UpdateCheck.automaticKey)
            #expect(!checker().shouldCheck(at: now.addingTimeInterval(86400)))
            check.skip("1.10")
            #expect(try checker().decision(feed(), for: .automatic) == nil)
            #expect(try checker().decision(feed(), for: .manual) == .available)
            #expect(try checker().decision(feed(), for: .file(.init(reader: 2, writer: 2))) == .available)
            #expect(try checker().decision(feed("1.11"), for: .automatic) == .available)
        }

        @Test func laterAfterSkippingRestoresTheNextReminder() throws {
            defer { defaults.removePersistentDomain(forName: suite) }
            let check = checker()
            check.skip("1.10")
            #expect(try check.decision(feed(), for: .manual) == .available)
            check.remindLater(at: now)
            #expect(!checker().shouldCheck(at: now.addingTimeInterval(60)))
            #expect(checker().shouldCheck(at: now.addingTimeInterval(86400)))
            #expect(try checker().decision(feed(), for: .automatic) == .available)
        }

        @Test func onlyProjectHTTPSAddressesAreAccepted() {
            #expect(Services.updates.absoluteString == "https://gpeeks.app/go/updates")
            #expect(Services.releaseNotes.absoluteString == "https://gpeeks.app/go/changelog")
            #expect(UpdateSource.allowed(URL(string: "https://gpeeks.app/updates.json")))
            for url in ["http://gpeeks.app/a", "https://other.example/a", "https://gpeeks.app:8080/a", "file:///a"] {
                #expect(!UpdateSource.allowed(URL(string: url)))
            }
        }

        @Test func offlineLaunchIsSilentAndManualFailureIsExplicit() async throws {
            defer { defaults.removePersistentDomain(forName: suite) }
            let check = checker()
            var calls = 0
            let offline: (URL) async throws -> Data = { _ in
                calls += 1
                throw URLError(.notConnectedToInternet)
            }
            #expect(try await check.lookup(.automatic, at: now, load: offline) == nil)
            #expect(try await check.lookup(.automatic, at: now, load: offline) == nil)
            #expect(calls == 1)
            await #expect(throws: URLError.self) {
                try await check.lookup(.manual, at: now, load: offline)
            }
            #expect(calls == 2)
            defaults.set(false, forKey: UpdateCheck.automaticKey)
            #expect(try await check.lookup(.automatic, at: now.addingTimeInterval(90000), load: offline) == nil)
            #expect(calls == 2)
        }

        @Test func missingNotesStillOfferTheUpdateAndSkippedReleasesDoNotFetchNotes() async throws {
            defer { defaults.removePersistentDomain(forName: suite) }
            let check = checker()
            var calls: [URL] = []
            let load: (URL) async throws -> Data = { url in
                calls.append(url)
                if url == Services.updates { return feed() }
                throw URLError(.timedOut)
            }
            check.skip("1.10")
            #expect(try await check.lookup(.automatic, at: now, load: load) == nil)
            #expect(calls == [Services.updates])
            let result = try await check.lookup(.file(.init(reader: 2, writer: 2)), at: now, load: load)
            #expect(result?.decision == .available)
            #expect(result?.notes == nil)
            #expect(calls == [Services.updates, Services.updates, Services.releaseNotes])
        }

        @Test func fileAlertsCarryTheLevelsThroughTheModel() throws {
            TestDefaults.pin()
            let model = ViewerModel()
            let source = FixtureFilesTests.url("compatibility/future.gpx")
            let xml = try String(contentsOf: source, encoding: .utf8).replacingOccurrences(
                of: #"minReader="2""#, with: #"minReader="7""#)
            model.open(url: try Fixture.file(xml))
            #expect(model.updateRequirements == GPXRequirements(reader: 7, writer: 2))
            model.errorMessage = nil
            #expect(model.updateRequirements == nil)
            var seen: GPXRequirements?
            model.askReadOnly = {
                seen = $0
                return false
            }
            model.open(url: FixtureFilesTests.url("compatibility/read-only.gpx"))
            #expect(seen == GPXRequirements(reader: 1, writer: 2))
        }
    }
}
