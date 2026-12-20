import AppKit
import CoreLocation
import Foundation
import MapKit
import Testing

@testable import GPeeks

extension AllTests {
    /// The files in Fixtures, which are there for trying GPeeks by hand too: each is opened
    /// here, all the way to the map, and is what its description in Fixtures/README.md says.
    @MainActor @Suite struct FixtureFilesTests {
        /// What GPeeks is to make of a file.
        enum Expected {
            /// A track with that many points and waypoints, that many kilometres long.
            case track(points: Int, km: Double, waypoints: Int = 0, heights: Bool = true)
            case fails(GPXError)
        }

        nonisolated private static let line = Expected.track(points: 101, km: 10.0)
        /// The line with its two waypoints, as every file in files/ has it.
        nonisolated private static let written = Expected.track(points: 101, km: 10.0, waypoints: 2)

        /// Every file of the folder, by its path in it. The numbers are those of the file's
        /// description, not what GPeeks happens to read.
        nonisolated static let expected: [String: Expected] = [
            "tracks/line-10km.gpx": line,
            "tracks/no-elevation.gpx": .track(points: 101, km: 10.0, heights: false),
            "tracks/partial-elevation.gpx": line,
            "tracks/flat-20km.gpx": .track(points: 201, km: 20.0),
            "tracks/noisy-flat-20km.gpx": .track(points: 201, km: 20.0),
            "tracks/steep.gpx": .track(points: 61, km: 6.0),
            "tracks/mountains-120km.gpx": .track(points: 1201, km: 120.0),
            "tracks/same-climb-twice.gpx": .track(points: 151, km: 15.0),
            "tracks/two-segments.gpx": .track(points: 82, km: 8.0),
            "tracks/two-segments-apart.gpx": .track(points: 82, km: 8.0),
            "tracks/two-tracks.gpx": .track(points: 82, km: 8.0),
            // The route is the plan of the track: only the track counts.
            "tracks/track-and-route.gpx": line,
            "tracks/route.gpx": .track(points: 11, km: 10.0),
            "tracks/one-point.gpx": .track(points: 1, km: 0),
            "tracks/two-points.gpx": .track(points: 2, km: 15.0),
            "tracks/standing-still.gpx": .track(points: 50, km: 0),
            // 200 steps of 0.001 degrees of longitude at 16.8 degrees south, 106.4 m each.
            "tracks/antimeridian.gpx": .track(points: 201, km: 21.3),
            "tracks/southern-hemisphere.gpx": .track(points: 301, km: 30.0),
            "tracks/long-600km.gpx": .track(points: 6001, km: 600.0),
            "tracks/recorded-ride.gpx": line,
            "waypoints/all-kinds.gpx": .track(points: 101, km: 10.0, waypoints: 14),
            "waypoints/from-other-programs.gpx": .track(points: 101, km: 10.0, waypoints: 16),
            "waypoints/overlapping.gpx": .track(points: 101, km: 10.0, waypoints: 12),
            "waypoints/crowded.gpx": .track(points: 101, km: 10.0, waypoints: 80),
            "waypoints/many-500.gpx": .track(points: 1001, km: 100.0, waypoints: 500),
            "waypoints/off-track.gpx": .track(points: 101, km: 10.0, waypoints: 6),
            "waypoints/cutoffs-and-stops.gpx": .track(points: 2001, km: 200.0, waypoints: 6),
            "waypoints/stages.gpx": .track(points: 1001, km: 100.0, waypoints: 5),
            "waypoints/finish-cutoff.gpx": .track(points: 1001, km: 100.0, waypoints: 5),
            "waypoints/cutoffs-that-cannot-be.gpx": .track(points: 101, km: 10.0, waypoints: 3),
            "waypoints/cutoffs-plausible.gpx": .track(points: 101, km: 10.0, waypoints: 3),
            "waypoints/cutoffs-without-start.gpx": .track(points: 101, km: 10.0, waypoints: 3),
            "waypoints/finish-before-start.gpx": .track(points: 101, km: 10.0),
            "waypoints/cutoffs-last-year.gpx": .track(points: 101, km: 10.0, waypoints: 3),
            "waypoints/cutoffs-mixed-offsets.gpx": .track(points: 101, km: 10.0, waypoints: 3),
            "waypoints/cutoffs-unreadable.gpx": .track(points: 101, km: 10.0, waypoints: 3),
            "files/start-unreadable.gpx": .track(points: 101, km: 10.0),
            "files/daynight-without-start.gpx": .track(points: 101, km: 10.0),
            // The road of same-climb-twice.gpx; six waypoints and a hidden one.
            "waypoints/side-panel.gpx": .track(points: 151, km: 15.0, waypoints: 7),
            "waypoints/hidden.gpx": .track(points: 101, km: 10.0, waypoints: 6),
            "waypoints/names.gpx": .track(points: 101, km: 10.0, waypoints: 12),
            "waypoints/finish-at-the-top.gpx": .track(points: 101, km: 10.0, waypoints: 1),
            "waypoints/at-the-ends.gpx": .track(points: 101, km: 10.0, waypoints: 4),
            "waypoints/route-notes.gpx": .track(points: 101, km: 10.0, waypoints: 2),
            "waypoints/odd-values.gpx": .track(points: 101, km: 10.0, waypoints: 6),
            "files/latin1.gpx": written,
            "files/utf8-bom.gpx": written,
            "files/utf16.gpx": written,
            "files/crlf.gpx": written,
            "files/no-declaration.gpx": written,
            "files/misleading-declaration.gpx": written,
            "files/one-line.gpx": written,
            "files/gpx-1.0.gpx": written,
            "files/prefixed-namespace.gpx": written,
            "files/cdata.gpx": written,
            "files/comments.gpx": written,
            "files/xml-waypoint-boundaries.gpx": written,
            "files/xml-waypoint-fields.gpx": written,
            "files/xml-metadata-boundaries.gpx": written,
            "files/xml-route-names.gpx": written,
            "files/xml-height-boundaries.gpx": written,
            "files/settings.gpx": written,
            "files/settings-odd.gpx": written,
            "files/settings-hiking.gpx": written,
            "files/waypoints-after-track.gpx": written,
            "replace/planned.gpx": .track(points: 101, km: 10.0, waypoints: 4),
            "replace/moved-30m.gpx": line,
            "replace/shortened-5km.gpx": .track(points: 51, km: 5.0),
            "replace/no-elevation.gpx": .track(points: 101, km: 10.0, heights: false),
            "replace/with-waypoints.gpx": .track(points: 101, km: 10.0, waypoints: 3),
            "replace/other-gpeeks-file.gpx": .track(points: 101, km: 10.0, waypoints: 2),
            "broken/empty.gpx": .fails(.empty),
            "broken/not-xml.gpx": .fails(.brokenXML(line: 1)),
            "broken/html.gpx": .fails(.brokenXML(line: 2)),
            "broken/json.gpx": .fails(.brokenXML(line: 1)),
            "broken/binary.gpx": .fails(.brokenXML(line: 1)),
            // The first 3000 bytes of the file: 56 whole lines and a part of the next.
            "broken/truncated.gpx": .fails(.brokenXML(line: 57)),
            // </trk> where </trkseg> belongs: after 19 lines up to <trkseg> and the 101 points.
            "broken/mismatched-tags.gpx": .fails(.brokenXML(line: 121)),
            "broken/no-points.gpx": .fails(.noPoints),
            "broken/waypoints-only.gpx": .fails(.noPoints),
            "broken/empty-track.gpx": .fails(.noPoints),
            "broken/points-without-place.gpx": .fails(.noPoints),
            "broken/some-points-without-place.gpx": .track(points: 99, km: 10.0),
            // The first 40 points of the line, and the one waypoint that is somewhere.
            "broken/impossible-places.gpx": .track(points: 40, km: 3.9, waypoints: 1),
            "broken/not-a-number.gpx": .track(points: 40, km: 3.9, waypoints: 1),
            "broken/huge-numbers.gpx": line,
        ]

        /// What Documentation/known-issues.md lists: these are not read as they should be.
        static let knownIssues: Set<String> = ["files/prefixed-namespace.gpx"]

        static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Fixtures")

        static func url(_ path: String) -> URL { folder.appendingPathComponent(path) }

        init() {
            TestDefaults.pin()
            _ = NSApplication.shared
        }

        private func load(_ path: String) throws -> GPXTrack { try GPXLoader.load(url: Self.url(path)) }

        /// A file added to the folder says here what GPeeks is to make of it.
        @Test func everyFileIsExpected() throws {
            let files = try #require(FileManager.default.enumerator(at: Self.folder, includingPropertiesForKeys: nil))
                .compactMap { $0 as? URL }.filter { $0.pathExtension == "gpx" }
                .map { $0.path.dropFirst(Self.folder.path.count + 1).description }
                .filter { !$0.hasPrefix("large/") }  // just fixture-large, for trying by hand
            #expect(Set(files) == Set(Self.expected.keys))
        }

        @Test(arguments: expected.keys.sorted())
        func isReadAsDescribed(_ path: String) throws {
            try withKnownIssue(isIntermittent: false) {
                switch try #require(Self.expected[path]) {
                case .fails(let error):
                    #expect(throws: error) { try load(path) }
                case .track(let points, let km, let waypoints, let heights):
                    let track = try load(path)
                    #expect(track.points.count == points)
                    #expect(abs(track.totalDistance / 1000 - km) <= max(0.02, km * 0.005))
                    #expect(track.waypoints.count == waypoints)
                    #expect(track.hasElevation == heights)
                    // Nothing that is no number, and no place that is none.
                    #expect(track.points.allSatisfy { CLLocationCoordinate2DIsValid($0.coordinate) })
                    #expect(track.waypoints.allSatisfy { CLLocationCoordinate2DIsValid($0.coordinate) })
                    #expect(track.points.allSatisfy { $0.elevation?.isFinite ?? true })
                    #expect(track.waypoints.allSatisfy { $0.elevation?.isFinite ?? true })
                    #expect(track.ascent.isFinite && track.descent.isFinite)
                    #expect(track.stretches.allSatisfy { $0.grade.isFinite })
                }
            } when: {
                Self.knownIssues.contains(path)
            }
        }

        /// Opened as the app opens it, all the way to the map, and saved: without a crash,
        /// and with the message the file deserves.
        @Test(arguments: expected.keys.sorted())
        func opensInAWindow(_ path: String) throws {
            // A copy: saving writes into the file.
            let copy = try Fixture.folder().appendingPathComponent("in.gpx")
            try FileManager.default.copyItem(at: Self.url(path), to: copy)
            let model = ViewerModel()
            model.open(url: copy)
            if case .fails(let error) = try #require(Self.expected[path]) {
                #expect(model.track == nil)
                #expect(model.errorMessage == error.localizedDescription)
                return
            }
            guard !Self.knownIssues.contains(path) else { return }
            #expect(model.errorMessage == nil)
            let track = try #require(model.track)
            #expect(model.estimate?.movingTime.isFinite ?? true)
            #expect(model.climbs.allSatisfy { $0.gain.isFinite && $0.length > 0 })

            // On a map in no window, with everything on that can be.
            let container = MapContainer()
            container.frame = NSRect(x: 0, y: 0, width: 900, height: 600)
            container.layoutSubtreeIfNeeded()
            let state = TrackMapView.Coordinator()
            container.map.delegate = state
            TrackMapView(
                track: track, loadCount: 1, kind: .standard, timeZone: model.timeZone, colorByGrade: true,
                gradeSpans: model.gradeSpans(detail: true, climbs: true, descents: true),
                surfaceSpans: [], climbs: model.climbs + model.descents, waypoints: model.shownWaypoints,
                waypointVersion: 1, activeWaypoint: nil, hoveredWaypoint: nil, showKmMarkers: true, zoom: nil,
                hoverIndex: 0, lineWidth: 3.5, darkMode: true,
                highlight: track.totalDistance > 0 ? track.fullRange : nil,
                onHoverClimb: { _ in }, onHoverWaypoint: { _, _ in }, onSelectClimb: { _ in }, onZoomClimb: { _ in },
                onZoomWaypoint: { _ in }, onSelectWaypoint: { _ in }, onAddWaypoint: { _, _ in },
                onMoveWaypoint: { _, _ in }
            ).update(container, state: state)
            #expect(container.map.overlays.count >= 2)

            // A change, saved: the file is read back as the window has it.
            model.addWaypoint(at: track.coordinate(at: track.totalDistance / 2), kind: .water)
            model.saveNow()
            let back = try GPXLoader.load(url: copy)
            #expect(back.points.count == track.points.count)
            #expect(back.name == track.name)
            #expect(model.errorMessage == nil)
            #expect(!model.hasUnsavedChanges)
            #expect(Fixture.told(back.waypoints) == Fixture.told(model.waypoints))
        }

        // MARK: What single files are there for

        @Test func kindsGuessedForOtherPrograms() throws {
            let kinds = try load("waypoints/from-other-programs.gpx").waypoints.map(\.kind)
            #expect(
                kinds == [
                    .checkpoint, .water, .summit, .other, .shop, .lodging, .danger, .checkpoint, .toilet, .fuel,
                    .ferry, .other, .lodging, .food, .transport, .other,
                ])
        }

        @Test func everyKindIsRead() throws {
            let kinds = try load("waypoints/all-kinds.gpx").waypoints.map(\.kind)
            #expect(Set(kinds) == Set(WaypointKind.allCases))
            #expect(kinds.count == WaypointKind.allCases.count)
        }

        /// With 250 m as the limit, which the tests pin: 50 m and 200 m away are on the track.
        @Test func offTheTrack() throws {
            let waypoints = try load("waypoints/off-track.gpx").waypoints
            #expect(waypoints.map { $0.distance != nil } == [true, true, false, false, false, false])
            #expect(waypoints.prefix(2).map(\.name) == ["50 m off", "200 m off"])
        }

        @Test func hiddenWaypoints() throws {
            let waypoints = try load("waypoints/hidden.gpx").waypoints
            #expect(waypoints.filter(\.hidden).map(\.name) == ["Hidden 1", "Hidden 2", "Hidden 3"])
            #expect(waypoints.filter(\.hidden).allSatisfy { $0.source == nil && $0.note == "Out of sight" })
            #expect(waypoints.filter { !$0.hidden }.map(\.source) == [0, 1, 2])
        }

        @Test func names() throws {
            let names = try load("waypoints/names.gpx").waypoints.map(\.name)
            #expect(
                names == [
                    "Waypoint 1", "Waypoint 2", "A", "Ä Ö Ü ß é ñ ø", "Bakery <Müller> & Sons \"on the corner\"",
                    "🚰 Water 💧", "مقهى", "東京駅", "Hut $1 \\0 100 %", "Line one\nLine two",
                    String(repeating: "x", count: 300),
                    "A name that is rather long, as a road book would have it: Refugio de montaña Collado de las Nieves (2.130 m)",
                ])
        }

        @Test func valuesThatMakeNoSense() throws {
            let waypoints = try load("waypoints/odd-values.gpx").waypoints
            // An unknown kind is guessed from <sym> like that of any other program.
            #expect(waypoints.map(\.kind) == [.water, .food, .food, .checkpoint, .water, .other])
            #expect(waypoints.allSatisfy { $0.stop == nil })
            #expect(waypoints.allSatisfy { $0.cutoff == nil })
            #expect(waypoints[4].elevation == nil)
            #expect(waypoints[5].name == "Waypoint 6")
        }

        @Test func stagesSetByHand() throws {
            let waypoints = try load("waypoints/stages.gpx").waypoints
            #expect(waypoints.map(\.stageEnd) == [true, nil, false, nil, nil])
            #expect(waypoints.map(\.endsStage) == [true, true, false, false, true])
        }

        /// The finish closes at 16:00, ten hours after the start at 6:00. The estimate is a little
        /// under ten hours with the hotel's five, so the reserve is less than a tenth of it: tight.
        @Test func theFinishCutOffInAFile() throws {
            let model = ViewerModel()
            model.open(url: Self.url("waypoints/finish-cutoff.gpx"))
            #expect(model.finishCutoff == GPXWriter.date(from: "2027-07-23T16:00:00+02:00"))
            let track = try #require(model.track)
            let elapsed = try #require(model.elapsed(at: track.totalDistance))
            let reserve = try #require(model.finishReserve)
            #expect(abs(reserve.seconds - (36_000 - elapsed)) < 1e-3)
            #expect(reserve.seconds > 0 && reserve.seconds < elapsed / 10)
            #expect(reserve.state == .tight)
        }

        /// Each cut-off that cannot be is said, and none is changed.
        @Test func cutOffsThatCannotBeInAFile() throws {
            let url = Self.url("waypoints/cutoffs-that-cannot-be.gpx")
            let model = ViewerModel()
            model.open(url: url)
            #expect(
                model.waypoints.map(model.cutoffWarning(for:)) == [
                    "Before the start", "After the finish closes",
                    "Earlier than the cut-off at CP2 after the finish before it",
                ])
            #expect(model.finishCutoffWarning == "Earlier than the cut-off at CP2 after the finish")
            #expect(model.waypoints.map(\.cutoff) == (try GPXLoader.load(url: url)).waypoints.map(\.cutoff))
        }

        /// What a file's start and cut-offs are taken for, and what is said of them: nothing is
        /// changed, a time that cannot be read counts as none, and each is said with its text.
        struct Times: Sendable {
            var start: String?
            var finish: String?
            var waypoints: [String?]
            var startWarning: String? = nil
            var finishWarning: String? = nil
            var waypointWarnings: [String?] = [nil, nil, nil]
            var dayNight = true
        }

        static let plausible = ["2027-07-23T07:00:00+02:00", "2027-07-23T08:00:00+02:00", "2027-07-23T09:00:00+02:00"]
        static let times: [String: Times] = [
            "waypoints/cutoffs-plausible.gpx": Times(
                start: "2027-07-23T06:00:00+02:00", finish: "2027-07-24T06:00:00+02:00", waypoints: plausible),
            "waypoints/cutoffs-without-start.gpx": Times(
                start: nil, finish: "2027-07-24T06:00:00+02:00", waypoints: plausible, dayNight: false),
            "waypoints/finish-before-start.gpx": Times(
                start: "2027-07-23T06:00:00+02:00", finish: "2027-07-22T16:00:00+02:00", waypoints: [],
                finishWarning: "Before the start", waypointWarnings: []),
            "waypoints/cutoffs-last-year.gpx": Times(
                start: "2027-07-23T06:00:00+02:00", finish: "2026-07-24T06:00:00+02:00",
                waypoints: plausible.map { $0.replacingOccurrences(of: "2027", with: "2026") },
                finishWarning: "Before the start", waypointWarnings: Array(repeating: "Before the start", count: 3)),
            // The same moments as cutoffs-plausible.gpx, written with other offsets.
            "waypoints/cutoffs-mixed-offsets.gpx": Times(
                start: "2027-07-23T06:00:00+02:00", finish: "2027-07-24T06:00:00+02:00", waypoints: plausible),
            "waypoints/cutoffs-unreadable.gpx": Times(
                start: "2027-07-23T06:00:00+02:00", finish: nil, waypoints: [nil, nil, "2027-07-23T09:00:00+02:00"],
                finishWarning: "Cannot be read in the file: Sat noon",
                waypointWarnings: [
                    "Cannot be read in the file: tomorrow morning", "No time zone in the file: 2027-07-23T08:00:00",
                    nil,
                ]),
            "files/start-unreadable.gpx": Times(
                start: nil, finish: "2027-07-23T16:00:00+02:00", waypoints: [],
                startWarning: "Cannot be read in the file: next Saturday at 6 am", waypointWarnings: [],
                dayNight: false),
            "files/daynight-without-start.gpx": Times(
                start: nil, finish: nil, waypoints: [], waypointWarnings: [], dayNight: false),
        ]

        @Test(arguments: times.keys.sorted())
        func timesInAFile(_ path: String) throws {
            let expected = try #require(Self.times[path])
            let model = ViewerModel()
            model.open(url: Self.url(path))
            func date(_ text: String?) -> Date? { text.flatMap(GPXWriter.date(from:)) }
            #expect(model.fileSettings.start == date(expected.start))
            #expect(model.fileSettings.dayNight == expected.dayNight)
            #expect(model.finishCutoff == date(expected.finish))
            #expect(model.waypoints.map(\.cutoff) == expected.waypoints.map(date))
            #expect(model.startWarning == expected.startWarning)
            #expect(model.finishCutoffWarning == expected.finishWarning)
            #expect(model.waypoints.map(model.cutoffWarning(for:)) == expected.waypointWarnings)
            // Without a start, no reserve anywhere.
            if expected.start == nil {
                #expect(model.finishReserve == nil)
                #expect(model.waypoints.allSatisfy { model.cutoffReserve(for: $0) == nil })
            }
        }

        /// A cut-off set in place of one that could not be read is no longer said to be unreadable.
        @Test func aCutOffSetInPlaceOfAnUnreadableOne() throws {
            // A copy: timesInAFile has the file open at the same time, and a file is open in one window only.
            let copy = try Fixture.folder().appendingPathComponent("cutoffs-unreadable.gpx")
            try FileManager.default.copyItem(at: Self.url("waypoints/cutoffs-unreadable.gpx"), to: copy)
            let model = ViewerModel()
            model.open(url: copy)
            let start = try #require(model.fileSettings.start)
            model.binding(1, \.cutoff, default: nil).wrappedValue = start.addingTimeInterval(3_600)
            model.fileSettings.cutoff = start.addingTimeInterval(36_000)
            #expect(model.cutoffWarning(for: model.waypoints[0]) == nil)
            #expect(model.finishCutoffWarning == nil)
        }

        /// The notes as make.py has them: four lines, an empty one after the second, with signs
        /// of XML in the second and of Markdown in the last three. The settings stand beside them.
        @Test func notesInAFile() throws {
            let track = try load("waypoints/route-notes.gpx")
            #expect(
                track.notes
                    == "Ferry at Altefähr: the last one leaves at 18:30, cash only.\n"
                    + "Tyres 40 mm at 2.5 bar & <no> mudguards\n\n- lights charged\n- spare tube\n# not a heading")
            #expect(track.settings?.start == GPXWriter.date(from: "2027-07-23T06:00:00+02:00"))
            // No other file has any.
            #expect(try load("files/settings.gpx").notes == "")
        }

        @Test func settingsInAFile() throws {
            let settings = try #require(try load("files/settings.gpx").settings)
            #expect(settings.start == GPXWriter.date(from: "2027-07-23T06:00:00+02:00"))
            #expect(settings.dayNight)
            #expect(
                settings.ride
                    == RideSettings(
                        power: 210, mass: 78.5, bike: .road, maxSpeed: 60, pauseMinutes: 10, fatigue: 2.5, offset: -1.5)
            )

            let hiking = try #require(try load("files/settings-hiking.gpx").settings)
            #expect(hiking.sport == .hiking)
            #expect(
                hiking.hiking == FootSettings(pace: 4.5, climbRate: 350, pauseMinutes: 10, fatigue: 1.5, offset: -0.2))
            #expect(hiking.start == GPXWriter.date(from: "2027-07-23T06:00:00+02:00"))
            #expect(settings.sport == .cycling)

            // What cannot be falls back to what a file without settings starts from.
            let odd = try #require(try load("files/settings-odd.gpx").settings)
            #expect(odd.start == nil)
            #expect(!odd.dayNight)
            #expect(odd.ride == FileSettings.defaults.ride)
        }

        @Test func namesInOtherEncodings() throws {
            for path in [
                "files/latin1.gpx", "files/utf16.gpx", "files/utf8-bom.gpx", "files/crlf.gpx",
                "files/misleading-declaration.gpx",
            ] {
                let track = try load(path)
                #expect(track.name == "Umlauts äöü")
                #expect(track.waypoints.map(\.name) == ["Café Müller", "Mountain Pass"])
            }
            #expect(try load("files/cdata.gpx").waypoints.map(\.name) == ["Café <Müller> & Co", "Mountain Pass"])
            #expect(try load("files/comments.gpx").waypoints.map(\.name) == ["Café Müller", "Mountain Pass"])
        }

        @Test func heightsThatAreNone() throws {
            // A million metres, the sea floor and 1e300 are no heights: the line's own remain.
            let huge = try load("broken/huge-numbers.gpx")
            #expect(huge.minElevation == 100)
            #expect(huge.maxElevation == 500)
            #expect(huge.points.filter { $0.elevation == nil }.count == 3)
            let none = try load("broken/not-a-number.gpx")
            #expect(none.points.filter { $0.elevation == nil }.count == 2)
            #expect(none.waypoints[0].elevation == nil)
        }

        @Test func heightsOfATrack() throws {
            #expect(try load("tracks/flat-20km.gpx").ascent == 0)
            // Jumps of up to 2 m either way are noise, not climbing.
            #expect(try load("tracks/noisy-flat-20km.gpx").ascent < 20)
            let partial = try load("tracks/partial-elevation.gpx")
            #expect(abs(partial.ascent - 400) < 10)
            #expect(partial.stretches.allSatisfy { abs($0.grade) < 9 })
            // 25 % up and down, 15 % and 30 % up: nothing steeper is made of it.
            let steep = try load("tracks/steep.gpx")
            #expect(abs(try #require(steep.stretches.map(\.grade).max()) - 30) < 1)
            #expect(abs(try #require(steep.stretches.map(\.grade).min()) + 25) < 1)
            #expect(abs(steep.ascent - 700) < 5)
        }

        @Test func theSameClimbTwice() throws {
            let model = ViewerModel()
            model.open(url: Self.url("tracks/same-climb-twice.gpx"))
            #expect(model.climbs.count == 2)
            #expect(model.climbs.map(\.sameAs) == [nil, 1])
            #expect(model.climbs.first?.groupLabel == "1·2")
            #expect(model.descents.count == 1)
        }

        /// The gap between two segments is not covered.
        @Test func segments() throws {
            let track = try load("tracks/two-segments.gpx")
            #expect(track.segments.map(\.count) == [41, 41])
            #expect(try load("tracks/two-tracks.gpx").segments.map(\.count) == [41, 41])
            #expect(try load("tracks/two-segments-apart.gpx").segments.map(\.count) == [41, 41])
            #expect(try load("tracks/track-and-route.gpx").segments.map(\.count) == [101])
            #expect(try load("tracks/route.gpx").segments.map(\.count) == [11])
        }

        /// A coloured part of the track (surface, gradient) that runs over the gap between two
        /// segments is drawn as two lines, one up to the end of the first segment and one from
        /// the start of the second: nothing is drawn across the gap.
        @Test func colouredPartsStopAtTheGapBetweenSegments() throws {
            let track = try load("tracks/two-segments.gpx")
            let first = track.segments[0]
            let second = track.segments[1]
            // Points every 100 m; the first segment ends at its 41st point, at 4 km, and the
            // second begins at the same distance: the gap counts nothing.
            let gap = track.points[40].distance
            #expect(track.points[41].distance == gap)
            let whole = track.lines(in: track.fullRange)
            #expect(whole.count == 2)
            #expect(whole.map(\.count) == [41, 41])
            #expect(whole.first?.last.map { Self.same($0, first[40]) } == true)
            #expect(whole.last?.first.map { Self.same($0, second[0]) } == true)
            // 50 m on each side of the gap: the last 50 m of the first segment and the first
            // 50 m of the second, each from or to a point halfway between two track points.
            let across = track.lines(in: (gap - 50)...(gap + 50))
            #expect(across.map(\.count) == [2, 2])
            #expect(across.first?.last.map { Self.same($0, first[40]) } == true)
            #expect(across.last?.first.map { Self.same($0, second[0]) } == true)
            // A part within one segment is one line.
            // A part within one segment is one line: its two ends and the 9 points between.
            #expect(track.lines(in: track.points[10].distance...track.points[20].distance).map(\.count) == [11])
            // A part that only touches the end of a segment has nothing of it to draw: the
            // second segment's first point, 4 points and the end at the fifth.
            #expect(track.lines(in: gap...track.points[46].distance).map(\.count) == [6])
        }

        /// The gap between two segments is one gap, a curve from the end of the first to the
        /// start of the second; a track of one segment has none.
        @Test func theGapBetweenTwoSegments() throws {
            let track = try load("tracks/two-segments-apart.gpx")
            #expect(track.gaps.count == 1)
            let gap = try #require(track.gaps.first)
            #expect(gap.count > 2)
            #expect(gap.first.map { Self.same($0, track.segments[0][40]) } == true)
            #expect(gap.last.map { Self.same($0, track.segments[1][0]) } == true)
            // Both segments run due north, the second 2 km further north and 3 km east. The curve
            // leaves the first going north and comes into the second going north: on its first
            // and its last step it goes more than five times as far north as east.
            func step(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> (north: Double, east: Double) {
                (
                    (b.latitude - a.latitude) * 111_195,
                    (b.longitude - a.longitude) * 111_195 * cos(a.latitude * .pi / 180)
                )
            }
            let first = step(gap[0], gap[1])
            let last = step(gap[gap.count - 2], gap[gap.count - 1])
            #expect(first.north > 0 && abs(first.east) < first.north / 5)
            #expect(last.north > 0 && abs(last.east) < last.north / 5)
            #expect(try load("tracks/line-10km.gpx").gaps.isEmpty)
        }

        private static func same(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Bool {
            abs(a.latitude - b.latitude) < 1e-9 && abs(a.longitude - b.longitude) < 1e-9
        }

        /// Each kind of entry of the side list is in it once.
        @Test func everyEntryOfTheSidePanel() throws {
            let model = ViewerModel()
            model.open(url: Self.url("waypoints/side-panel.gpx"))
            // 5 km at 7 %: 35 000, the second category; the second time up is the first again.
            #expect(model.climbs.map(\.sameAs) == [nil, 1])
            #expect(model.climbs.map(\.category) == [2, 2])
            #expect(model.descents.count == 1)
            func named(_ name: String) throws -> Waypoint { try #require(model.waypoints.first { $0.name == name }) }
            #expect(try named("Spring").stop == 600)
            #expect(try named("Spring").note == "Tap behind the chapel")
            // Of kind other, with a symbol of another program and without one.
            #expect(try named("Bench").kind == .other)
            #expect(try named("Bench").symbol == "Mystery")
            #expect(try named("Old oak").kind == .other)
            #expect(try named("Old oak").symbol == nil)
            // 2 km east of the road, beyond the 250 m that count as on the track.
            #expect(try named("Farm shop").distance == nil)
            #expect(try named("Hidden spring").hidden)
            // Noon is hours after any arrival at the pass; ten minutes after the start nobody is at the top.
            #expect(model.cutoffReserve(for: try named("Pass"))?.state == .ok)
            #expect(model.cutoffReserve(for: try named("Top"))?.state == .late)
        }

        @Test func cutoffsEasyTightAndMissed() throws {
            let model = ViewerModel()
            model.open(url: Self.url("waypoints/cutoffs-and-stops.gpx"))
            // The second is reached about 11:10, a quarter of an hour before its cut-off: less
            // than a tenth of the five hours on the road until there.
            let states = model.waypoints.filter { $0.kind == .checkpoint }.map { model.cutoffReserve(for: $0)?.state }
            #expect(states == [.ok, .tight, .late, .ok])
            #expect(model.timeZone.identifier == "Europe/Berlin")
            // The lunch and the night in the hotel are in every later time.
            #expect(model.stopTime(before: 200_000) == (45 + 480) * 60)
            #expect(model.darkSpans.contains { $0.isNight })
        }
    }
}
