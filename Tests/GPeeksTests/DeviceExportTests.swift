import AppKit
import CoreLocation
import Foundation
import SwiftUI
import Testing

@testable import GPeeks

extension AllTests {
    /// Export for Device: what the window says is written for the device, the copy it exports,
    /// and the route as Companion shows it.
    @MainActor @Suite struct DeviceExportTests {
        private let berlin = TimeZone(identifier: "Europe/Berlin")!

        init() {
            TestDefaults.pin()
            // The model asks the application for its windows.
            _ = NSApplication.shared
        }

        private func opened(_ text: String = Fixture.line(), name: String = "in.gpx") throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(text, name: name))
            #expect(model.errorMessage == nil)
            _ = try #require(model.track)
            return model
        }

        /// The line with its two waypoints: Well, water at 2 km with a stop of 15 minutes, and
        /// CP1 Mountain Pass, a checkpoint at 7 km.
        private func plan() throws -> (track: GPXTrack, waypoints: [Waypoint]) {
            let track = try GPXLoader.load(url: try Fixture.file(Fixture.line()))
            var waypoints = track.waypoints
            #expect(waypoints.map(\.name) == ["Well", "CP1 Mountain Pass"])
            waypoints[0].stop = 900
            waypoints[1].kind = .checkpoint
            return (track, waypoints)
        }

        private func rows(
            _ waypoints: [Waypoint], on track: GPXTrack, _ profile: DeviceProfile, _ export: WaypointExport = .shown,
            start: Date? = nil
        ) -> [Int: DeviceRow] {
            DeviceRow.rows(
                for: waypoints, on: track.points, profile: profile, export: export, zone: berlin, start: start)
        }

        @Test func genericExportFitsCompanionAtTheDefaultWindowWidth() throws {
            let model = try opened()
            model.fileSettings.profile = .generic
            model.showCompanion(true)
            let host = NSHostingView(rootView: DeviceTable().environmentObject(model))
            #expect(host.fittingSize.width <= 860)
        }

        @Test func garminWarnsOnlyForNotesOnExportedWaypoints() throws {
            var (track, points) = try plan()
            let id = points[0].id
            func warnings(_ profile: DeviceProfile, _ export: WaypointExport = .shown) -> [DeviceRow.Notice]? {
                rows(points, on: track, profile, export)[id]?.notices
            }
            points[0].note = "Refill here"
            #expect(warnings(.garminEdge1050) == [.noCoursePointNote])
            #expect(rows(points, on: track, .garminEdge1050)[id]?.description == nil)
            #expect(rows(points, on: track, .generic)[id]?.description == "Refill here")
            #expect(warnings(.hammerheadKaroo) == [])
            #expect(warnings(.generic) == [])
            points[0].hidden = true
            #expect(warnings(.garminEdge1050) == [])
            #expect(warnings(.garminEdge1050, .all) == [.noCoursePointNote])
            points[0].hidden = false
            points[0].note = " \n "
            #expect(warnings(.garminEdge1050) == [])
        }

        @Test func karooPreviewCutsTheCombinedDescriptionAtTheLastVisibleLine() throws {
            var (track, points) = try plan()
            let id = points[0].id
            func preview() -> String? {
                rows(points, on: track, .hammerheadKaroo)[id]?.description
            }
            points[0].note = "Door on left\nBell 2\nUpstairs"
            #expect(preview() == "Stop 15 min\nDoor on left\nBell 2…")
            points[0].note = "Door on left\n\nUpstairs"
            #expect(preview() == "Stop 15 min\nDoor on left\n…")
            points[0].note = "1234567890123456789012345\nBell 2"
            #expect(preview() == "Stop 15 min\n1234567890123456789012345\nBell 2")
            points[0].note = "12345678901234567890123456\nBell 2"
            #expect(preview() == "Stop 15 min\n12345678901234567890123456…")
            points[0].note = String(repeating: "a", count: 49) + "🚵🏽‍♀️!"
            #expect(preview() == "Stop 15 min\n" + String(repeating: "a", count: 49) + "🚵🏽‍♀️…")
        }

        @Test func changedTypeFollowsTheCategoryShownOnTheDevice() throws {
            var (track, points) = try plan()
            let id = points[0].id
            for kind in [WaypointKind.ferry, .parking, .fuel, .shop, .camping, .water] {
                points[0].kind = kind
                #expect(rows(points, on: track, .garminEdge1050)[id]?.typeChanged == (kind != .water))
                #expect(
                    rows(points, on: track, .hammerheadKaroo)[id]?.typeChanged == (kind != .water && kind != .parking))
                #expect(rows(points, on: track, .generic)[id]?.typeChanged == false)
            }
        }

        @Test func karooPinAllowsOneNameLineAndThreeDescriptionLines() throws {
            var (track, waypoints) = try plan()
            let id = waypoints[0].id
            func warnings() -> [DeviceRow.Notice]? {
                rows(waypoints, on: track, .hammerheadKaroo)[id]?.notices
            }
            waypoints[0].stop = nil
            waypoints[0].name = "First"
            waypoints[0].note = "One\nTwo\nThree"
            #expect(warnings() == [])
            waypoints[0].name = "First\nSecond"
            #expect(warnings() == [.nameLineBreak])
            waypoints[0].note = "One\n\nTwo\nThree"
            #expect(warnings() == [.nameLineBreak, .descriptionMayBeCut(lines: 3, charactersPerLine: 25)])
            #expect(rows(waypoints, on: track, .generic)[id]?.notices == [])
            waypoints[0].hidden = true
            #expect(warnings() == [])
            waypoints[0].hidden = false
            waypoints[0].name = String(repeating: "W", count: 50)
            waypoints[0].note = String(repeating: "W", count: 75)
            #expect(warnings() == [])
            waypoints[0].name = String(repeating: "i", count: 51)
            waypoints[0].note = String(repeating: "i", count: 76)
            #expect(
                warnings() == [.nameMayBeCut(characters: 50), .descriptionMayBeCut(lines: 3, charactersPerLine: 25)])
            waypoints[0].name = "Well"
            waypoints[0].note = String(repeating: "i", count: 25) + "\nTwo\nThree"
            #expect(warnings() == [])
            waypoints[0].note = String(repeating: "i", count: 26) + "\nTwo\nThree"
            #expect(warnings() == [.descriptionMayBeCut(lines: 3, charactersPerLine: 25)])
            waypoints[0].stop = 900
            waypoints[0].note = "One\nTwo"
            #expect(warnings() == [])
            waypoints[0].note = "One\nTwo\nThree"
            #expect(warnings() == [.descriptionMayBeCut(lines: 3, charactersPerLine: 25)])
            waypoints[0].cutoff = Date(timeIntervalSince1970: 1_816_336_800)
            waypoints[0].note = "One\nTwo"
            #expect(warnings() == [.descriptionMayBeCut(lines: 3, charactersPerLine: 25)])
            waypoints[0].note = "One"
            #expect(warnings() == [])
        }

        @Test func pinWarningsFollowTheSelectedProfilesLimits() throws {
            var (track, waypoints) = try plan()
            let profile = DeviceProfile(
                id: "compact", title: "Compact", shortName: "Compact", isDevice: true,
                gpxTypes: DeviceProfile.generic.gpxTypes, timers: .ownFieldsOnly,
                notices: [.pinText(nameCharacters: 10, descriptionLines: 2, charactersPerLine: 10)])
            waypoints[0].name = "Wide words here"
            waypoints[0].note = String(repeating: "i", count: 21)
            let id = waypoints[0].id
            let row = try #require(rows(waypoints, on: track, profile)[id])
            #expect(
                row.notices == [.nameMayBeCut(characters: 10), .descriptionMayBeCut(lines: 2, charactersPerLine: 10)])
            #expect(row.name == "Wide words…")
            #expect(row.description == String(repeating: "i", count: 20) + "…")
        }

        @Test func newKarooPinKeepsTimesBeforeTheNoteAcrossSaves() throws {
            let previous = Format.locale
            Format.locale = Locale(identifier: "en_GB")
            defer { Format.locale = previous }
            let source = try Fixture.file(Fixture.line())
            var waypoints = try GPXLoader.load(url: source).waypoints
            var point = waypoints[0]
            point.source = nil
            point.id = 99
            point.name = "Café by the harbour with a view of the old pier"
            point.cutoff = Date(timeIntervalSince1970: 1_816_423_200)
            point.stop = 900
            point.note = "Tea & cake\nAt the pier"
            waypoints.append(point)
            let settings = FileSettings(start: nil, dayNight: false, profile: .hammerheadKaroo, export: .shown)
            let target = source.deletingLastPathComponent().appendingPathComponent("karoo.gpx")
            try GPXWriter.write(waypoints, settings: settings, source: source, to: target, in: berlin)
            let text = try String(contentsOf: target, encoding: .utf8)
            #expect(text.contains("<name>\(point.name)</name>"))
            #expect(text.contains("<desc>by Sat 12:00 · Stop 15 min\nTea &amp; cake\nAt the pier</desc>"))
            #expect(text.contains(#"desc="Tea &amp; cake&#10;At the pier""#))
            let back = try GPXLoader.load(url: target).waypoints
            #expect(back.first { $0.name == point.name }?.note == point.note)
            let again = target.deletingLastPathComponent().appendingPathComponent("again.gpx")
            try GPXWriter.write(back, settings: settings, source: target, to: again, in: berlin)
            let saved = try String(contentsOf: again, encoding: .utf8)
            #expect(saved.contains("<desc>by Sat 12:00 · Stop 15 min\nTea &amp; cake\nAt the pier</desc>"))
        }

        @Test(arguments: [
            (false, false, nil as String?, nil as String?),
            (false, false, "Well", "Well"),
            (false, true, nil, "Stop 15 min"),
            (false, true, "Well", "Stop 15 min\nWell"),
            (true, false, nil, "by Sat 12:00"),
            (true, false, "Well", "by Sat 12:00\nWell"),
            (true, true, nil, "by Sat 12:00 · Stop 15 min"),
            (true, true, "Well", "by Sat 12:00 · Stop 15 min\nWell"),
        ])
        func karooExportImportExport(cutoff: Bool, stop: Bool, note: String?, description: String?) throws {
            let previous = Format.locale
            Format.locale = Locale(identifier: "en_GB")
            defer { Format.locale = previous }
            let source = try Fixture.file(Fixture.line())
            var points = try GPXLoader.load(url: source).waypoints
            points[0].note = note
            points[0].stop = stop ? 900 : nil
            points[0].cutoff = cutoff ? Date(timeIntervalSince1970: 1_816_423_200) : nil
            let settings = FileSettings(start: nil, dayNight: false, profile: .hammerheadKaroo, export: .shown)
            var input = source
            for name in ["first.gpx", "second.gpx"] {
                let target = try Fixture.file("", name: name)
                try GPXWriter.write(points, settings: settings, source: input, to: target, in: berlin)
                let text = try String(contentsOf: target, encoding: .utf8)
                let pin = try #require(text.components(separatedBy: "<wpt ").dropFirst().first)
                #expect(pin.contains(" desc=\"\(note ?? "")\""))
                if let description {
                    #expect(pin.contains("<desc>\(description)</desc>"))
                } else {
                    #expect(!pin.contains("<desc>"))
                }
                points = try GPXLoader.load(url: target).waypoints
                #expect(points[0].note == note)
                #expect(points[0].stop == (stop ? 900 : nil))
                #expect(points[0].cutoff?.timeIntervalSince1970 == (cutoff ? 1_816_423_200 : nil))
                input = target
            }
        }

        @Test func importedNotesBecomeOriginalNotesForEveryProfile() throws {
            let source = FixtureFilesTests.url("waypoints/karoo-descriptions.gpx")
            let waypoints = try GPXLoader.load(url: source).waypoints
            for profile in DeviceProfile.all {
                let settings = FileSettings(start: nil, dayNight: false, profile: profile, export: .shown)
                let target = try Fixture.file("", name: profile.id + ".gpx")
                try GPXWriter.write(waypoints, settings: settings, source: source, to: target, in: berlin)
                let text = try String(contentsOf: target, encoding: .utf8)
                #expect(text.contains(#" desc="""#))
                #expect(!text.contains("Text edited on the device"))
                #expect(text.contains(#" desc="Stop 10 min""#))
                #expect(text.contains("<desc>  Gate \"A\"\nBack door  </desc>"))
                #expect(!text.contains("Shortened text"))
                #expect(try GPXLoader.load(url: target).waypoints.map(\.note) == waypoints.map(\.note))
            }
        }

        @Test func aRowSaysWhatIsChangedForTheDevice() throws {
            let (track, waypoints) = try plan()
            let karoo = rows(waypoints, on: track, .hammerheadKaroo)
            let well = try #require(karoo[waypoints[0].id])
            let pass = try #require(karoo[waypoints[1].id])
            #expect(well.exported)
            #expect(well.type == "Water")
            #expect(!well.typeChanged)
            #expect(well.timingText == "Stop 15 min")
            #expect(pass.type == "Generic")
            #expect(pass.typeChanged)
            #expect(pass.timingText == nil)

            let generic = rows(waypoints, on: track, .generic)
            let plainPass = try #require(generic[waypoints[1].id])
            #expect(plainPass.type == "Control")
            #expect(!plainPass.typeChanged)
            #expect(generic[waypoints[0].id]?.timingText == nil)
        }

        /// What a row says is written is what the file gets, for every profile.
        @Test func theRowsAgreeWithTheFile() throws {
            let (track, waypoints) = try plan()
            let source = try Fixture.file(Fixture.line())
            for profile in DeviceProfile.all {
                let settings = FileSettings(start: nil, dayNight: false, profile: profile, export: .shown)
                let target = source.deletingLastPathComponent().appendingPathComponent(profile.id + ".gpx")
                try GPXWriter.write(waypoints, settings: settings, source: source, to: target, in: berlin)
                let text = try String(contentsOf: target, encoding: .utf8)
                let rows = rows(waypoints, on: track, profile)
                for waypoint in waypoints {
                    let row = try #require(rows[waypoint.id])
                    #expect(text.contains("<name>\(waypoint.name)</name>"), "\(profile.id)")
                    if let times = row.timingText {
                        #expect(text.contains("<desc>\(times)\nBehind the church</desc>"))
                    }
                    #expect(text.contains("<sym>\(row.type)</sym>\n    <type>\(row.type)</type>"), "\(profile.id)")
                }
            }
        }

        @Test func aHiddenWaypointIsExportedOnlyWhereTheFileSaysSo() throws {
            var (track, waypoints) = try plan()
            waypoints[0].hidden = true
            let left = try #require(rows(waypoints, on: track, .hammerheadKaroo, .shown)[waypoints[0].id])
            #expect(!left.exported)
            #expect(left.timingText == nil)
            #expect(left.notices.isEmpty)
            let taken = try #require(rows(waypoints, on: track, .hammerheadKaroo, .all)[waypoints[0].id])
            #expect(taken.exported)
            #expect(taken.timingText == "Stop 15 min")
        }

        /// The Hammerhead Dashboard showed one marker for two waypoints at the same coordinates.
        @Test func waypointsAtOnePlaceShareAMarkerOnTheKaroo() throws {
            var (track, waypoints) = try plan()
            var again = waypoints[0]
            again.id = 99
            again.name = "Well, way back"
            waypoints.append(again)
            let karoo = rows(waypoints, on: track, .hammerheadKaroo)
            #expect(karoo[waypoints[0].id]?.notices == [.oneMarker(with: "Well, way back")])
            #expect(karoo[99]?.notices == [.oneMarker(with: "Well")])
            #expect(karoo[waypoints[1].id]?.notices == [])
            #expect(rows(waypoints, on: track, .generic).values.allSatisfy { $0.notices.isEmpty })

            // A hidden waypoint that is not written leaves the marker to the other one.
            waypoints[2].hidden = true
            #expect(rows(waypoints, on: track, .hammerheadKaroo, .shown)[waypoints[0].id]?.notices == [])
            #expect(rows(waypoints, on: track, .hammerheadKaroo, .all)[waypoints[0].id]?.notices.count == 1)
        }

        /// The line runs due north along 13.2° E with a point every 100 m. At 53.63° N a
        /// thousandth of a degree of longitude is 111 195 m × cos 53.63° / 1000 = 65.9 m.
        @Test func besideTheTrackIsMeasuredToItsLine() throws {
            func waypoint(_ name: String, _ latitude: String, _ longitude: String) -> String {
                "  <wpt lat=\"\(latitude)\" lon=\"\(longitude)\"><name>\(name)</name><sym>Water</sym></wpt>\n"
            }
            let text = Fixture.line(
                waypoints: waypoint("Between two points", "53.63015", "13.2")
                    + waypoint("33 m beside", "53.63", "13.2005")
                    + waypoint("38 m beside", "53.63", "13.200576")
                    + waypoint("42 m beside", "53.63", "13.200637")
                    + waypoint("66 m beside", "53.63", "13.201")
                    + waypoint("3 km away", "53.63", "13.25"))
            let track = try GPXLoader.load(url: try Fixture.file(text))
            func row(_ name: String, _ profile: DeviceProfile = .hammerheadKaroo) throws -> DeviceRow {
                let waypoint = try #require(track.waypoints.first { $0.name == name })
                return try #require(rows(track.waypoints, on: track, profile)[waypoint.id])
            }
            // 50 m from the track point on either side, and on the track all the same.
            let between = try #require(try row("Between two points").beside)
            #expect(between < 0.5)
            #expect(try row("Between two points").notices == [])
            let near = try #require(try row("33 m beside").beside)
            #expect(abs(near - 33) < 0.5)
            #expect(try row("33 m beside").notices == [])
            let far = try #require(try row("66 m beside").beside)
            #expect(abs(far - 66) < 0.5)
            #expect(try row("66 m beside").notices == [])
            // Beyond the pinned limit of 250 m it has no place along the track. It is 0.05° of
            // longitude from it, 3297 m, and the track point nearest to it is the 33rd, 3303 m
            // from the start.
            let away = try row("3 km away")
            #expect(abs(try #require(away.beside) - 3297) < 5)
            #expect(abs(try #require(away.nearest) - 3303) < 2)
            #expect(try row("66 m beside").nearest == nil)
            #expect(try row("3 km away").notices == [])
            #expect(try row("66 m beside", .generic).notices == [])

            // In Garmin Connect a waypoint 39 m beside the track arrived and one 40 m beside it
            // was missing. A name of more than 15 characters is cut there.
            let edge = DeviceProfile.garminEdge1050
            #expect(try row("Between two points", edge).notices == [.nameCut("Between two poi")])
            #expect(try row("33 m beside", edge).notices == [])
            #expect(try row("38 m beside", edge).notices == [])
            #expect(try row("42 m beside", edge).notices == [.notShown])
            #expect(try row("66 m beside", edge).notices == [.notShown])
            #expect(try row("3 km away", edge).notices == [.notShown])
            #expect(try row("3 km away", edge).course != nil)
        }

        /// For the Edge the GPX file has the plan as it is, and the FIT course beside it has
        /// the stop as a rest timer and the cut-off as a countdown from the planned start: at
        /// 11:30 after a start at 06:00, five and a half hours.
        @Test func aCourseRowSaysWhatBecomesOfStopAndCutoff() throws {
            var (track, waypoints) = try plan()
            let start = Date(timeIntervalSince1970: 1_816_315_200)
            waypoints[1].cutoff = start.addingTimeInterval(19_800)
            var ferry = waypoints[0]
            ferry.id = 97
            ferry.kind = .ferry
            ferry.stop = nil
            var away = waypoints[0]
            away.id = 98
            away.distance = nil
            var hidden = waypoints[0]
            hidden.id = 99
            hidden.hidden = true
            waypoints += [ferry, away, hidden]
            let edge = DeviceProfile.garminEdge1050

            let planned = rows(waypoints, on: track, edge, start: start)
            let well = try #require(planned[waypoints[0].id])
            #expect(well.timingText == nil)
            #expect(well.type == "Water")
            #expect(well.course == DeviceRow.Course(type: .water, standIn: false, cutoff: nil, rest: 900))
            #expect(
                planned[waypoints[1].id]?.course
                    == DeviceRow.Course(type: .checkpoint, standIn: false, cutoff: .countdown(19_800), rest: nil))
            #expect(planned[97]?.course == DeviceRow.Course(type: .transport, standIn: true, cutoff: nil, rest: nil))
            // Without a place along the track it is a course point like any other.
            #expect(planned[98]?.course == DeviceRow.Course(type: .water, standIn: false, cutoff: nil, rest: 900))
            #expect(planned[99]?.course == nil)

            let open = rows(waypoints, on: track, edge)
            #expect(
                open[waypoints[1].id]?.course
                    == DeviceRow.Course(type: .checkpoint, standIn: false, cutoff: .noStart, rest: nil))
            let late = rows(waypoints, on: track, edge, start: start.addingTimeInterval(20_000))
            #expect(
                late[waypoints[1].id]?.course
                    == DeviceRow.Course(type: .checkpoint, standIn: false, cutoff: .beforeStart, rest: nil))
            #expect(rows(waypoints, on: track, .hammerheadKaroo, start: start).values.allSatisfy { $0.course == nil })
            #expect(rows(waypoints, on: track, .generic, start: start).values.allSatisfy { $0.course == nil })
        }

        /// Garmin Connect kept the first 15 characters of a name: of "CP1 Mountain Pass", 17
        /// characters long, "CP1 Mountain Pa".
        @Test func garminConnectCutsALongName() throws {
            let (track, waypoints) = try plan()
            let edge = rows(waypoints, on: track, .garminEdge1050)
            #expect(edge[waypoints[0].id]?.notices == [.noCoursePointNote])
            #expect(edge[waypoints[1].id]?.notices == [.nameCut("CP1 Mountain Pa")])
            #expect(edge[waypoints[1].id]?.name == "CP1 Mountain Pa")
            #expect(rows(waypoints, on: track, .hammerheadKaroo)[waypoints[1].id]?.notices == [])
        }

        /// Garmin Connect put a waypoint at the second pass of a place at the first pass. The
        /// track goes a kilometre north and comes back the same way, a point every 100 m: the
        /// place 300 m out is passed again after 1700 m.
        @Test func garminConnectMovesALaterVisitToTheFirst() throws {
            let points = (0...20).map { index -> TrackPoint in
                let north = Double(index <= 10 ? index : 20 - index) * 0.0009
                return TrackPoint(
                    coordinate: CLLocationCoordinate2D(latitude: 53.6 + north, longitude: 13.2), elevation: nil,
                    distance: Double(index) * 100)
            }
            var back = try plan().waypoints[0]
            back.note = nil
            back.coordinate = points[17].coordinate
            back.distance = 1700
            var out = back
            out.id = 99
            out.distance = 300
            func notices(_ profile: DeviceProfile) -> [Int: [DeviceRow.Notice]] {
                DeviceRow.rows(for: [out, back], on: points, profile: profile, export: .shown, zone: berlin)
                    .mapValues(\.notices)
            }
            let edge = notices(.garminEdge1050)
            #expect(edge[out.id] == [])
            guard case .movedToFirstVisit(let first)? = edge[back.id]?.first else {
                Issue.record("no notice for the later visit")
                return
            }
            #expect(abs(first - 300) < 0.5)
            #expect(edge[back.id]?.count == 1)
            // The Karoo showed one marker for the two; where it puts a stop was not tried.
            #expect(notices(.hammerheadKaroo)[back.id] == [.oneMarker(with: "Well")])
            // A waypoint on a line that is passed once stands at its first pass.
            let (track, waypoints) = try plan()
            #expect(DeviceRow.firstVisit(of: waypoints[1], on: track.points) == nil)
        }

        /// An export for the Edge is two files of one name: the GPX file with the plan as it
        /// is, and the FIT course. For a device that takes GPX there is no course.
        @Test func anExportForTheEdgeIsAGPXFileAndAFITCourseOfOneName() throws {
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = try opened(name: "Alps.gpx")
            let folder = try #require(model.fileURL).deletingLastPathComponent()
            #expect(model.course() == nil)
            try model.export(to: folder.appendingPathComponent("Karoo.gpx"))
            #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("Karoo.fit").path))

            model.chooseDevice(.garminEdge1050, defaults: defaults)
            #expect(model.exportNames == ["Alps Edge.gpx", "Alps Edge.fit"])
            #expect(model.exportName == "Alps Edge.gpx")
            try model.export(to: folder.appendingPathComponent("Out.gpx"))
            let text = try String(contentsOf: folder.appendingPathComponent("Out.gpx"), encoding: .utf8)
            #expect(text.contains(#"profile="garmin_edge_1050""#))
            #expect(text.contains("<name>Well</name>"))
            #expect(text.contains("<sym>Water</sym>"))
            // The line has 101 points, and its two waypoints are 2 km and 7 km from the start.
            let course = try FITFile(try Data(contentsOf: folder.appendingPathComponent("Out.fit")))
            #expect(course.all(20).count == 101)
            #expect(course.all(32).map { $0.text(6) } == ["Well", "CP1 Mountain Pass"])
            #expect(course.all(31).first?.text(5) == "Line")
            let distances = course.all(32).compactMap { $0.number(4) }
            #expect(distances.count == 2)
            #expect(abs(Double(distances[0]) - 200_160) < 300)
            #expect(abs(Double(distances[1]) - 700_560) < 300)

            let shared = model.sharedForDevice
            #expect(shared.map(\.name) == ["Alps Edge.gpx", "Alps Edge.fit"])
            #expect(
                try shared.map { try $0.written().lastPathComponent } == ["Alps Edge.gpx", "Alps Edge.fit"])
            _ = try FITFile(try Data(contentsOf: try #require(shared.last).written()))

            // A hidden waypoint stays out of the course as it stays out of the GPX file.
            let well = try #require(model.waypoints.first { $0.name == "Well" })
            model.setHidden(true) { $0.id == well.id }
            #expect(try FITFile(try #require(model.course())).all(32).map { $0.text(6) } == ["CP1 Mountain Pass"])
        }

        /// The times of the records are those of the estimate from the planned start, and the
        /// cut-off at the finish counts from it: eight hours after a start at 06:00.
        @Test func theCourseOfARouteRunsFromItsPlannedStart() throws {
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = try opened()
            model.chooseDevice(.garminEdge1050, defaults: defaults)
            let start = Date(timeIntervalSince1970: 1_816_315_200)
            #expect(model.courseNotes.isEmpty)
            model.fileSettings.cutoff = start.addingTimeInterval(28_800)
            // A cut-off without a start is said to be left out.
            #expect(model.courseNotes.count == 1)
            #expect(try FITFile(try #require(model.course())).all(31).first?.fields[9] == nil)

            model.fileSettings.start = start
            let course = try FITFile(try #require(model.course()))
            #expect(course.all(31).first?.number(9) == 28_800_000)
            let stamps = course.all(20).compactMap { $0.number(253) }
            #expect(stamps.first == 1_185_249_600)
            #expect(zip(stamps, stamps.dropFirst()).allSatisfy { $0 < $1 })
            // The last record is reached when the estimate says the finish is.
            let length = try #require(model.track).totalDistance
            let finish = try #require(model.times?.elapsed(at: length))
            let last = try #require(stamps.last)
            #expect(abs(Double(last) - 1_185_249_600 - finish) < 1)
            #expect(model.courseNotes.count == 1)
            model.chooseDevice(.hammerheadKaroo, defaults: defaults)
            #expect(model.courseNotes.isEmpty)
        }

        /// Whatever device a file is written for, it opens as the same plan.
        @Test func everyProfileOpensAsTheSamePlan() throws {
            var (_, waypoints) = try plan()
            waypoints[0].note = "Behind the church"
            waypoints[1].cutoff = Date(timeIntervalSince1970: 1_816_336_800)
            waypoints[1].stageEnd = false
            var hidden = waypoints[0]
            hidden.id = 99
            hidden.source = nil
            hidden.name = "Spare tube"
            hidden.kind = .shop
            hidden.hidden = true
            waypoints.append(hidden)
            let source = try Fixture.file(Fixture.line())
            let plan = Fixture.told(waypoints)
            for profile in DeviceProfile.all {
                for export in [WaypointExport.shown, .all] {
                    let settings = FileSettings(start: nil, dayNight: false, profile: profile, export: export)
                    let target = source.deletingLastPathComponent()
                        .appendingPathComponent("\(profile.id)-\(export.rawValue).gpx")
                    try GPXWriter.write(waypoints, settings: settings, source: source, to: target, in: berlin)
                    #expect(Fixture.told(try GPXLoader.load(url: target).waypoints) == plan, "\(profile.id) \(export)")
                }
            }
        }

        /// An export is the file a save would write, and leaves the open file as it is: on
        /// disk, and with its changes still unsaved.
        @Test func anExportIsWhatASaveWouldWriteAndLeavesTheFileAlone() throws {
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = try opened()
            let file = try #require(model.fileURL)
            let before = try Data(contentsOf: file)
            model.chooseDevice(.generic, defaults: defaults)
            let well = try #require(model.waypoints.first { $0.name == "Well" })
            model.setHidden(true) { $0.id == well.id }
            #expect(model.hasUnsavedChanges)

            let copy = file.deletingLastPathComponent().appendingPathComponent("copy.gpx")
            try model.export(to: copy)
            #expect(model.fileURL == file)
            #expect(model.hasUnsavedChanges)
            #expect(try Data(contentsOf: file) == before)
            let exported = try String(contentsOf: copy, encoding: .utf8)
            #expect(exported.contains(#"profile="generic""#))
            #expect(exported.contains("<gpeeks:hidden "))
            #expect(!exported.contains("<name>Well</name>"))

            model.saveNow()
            #expect(!model.hasUnsavedChanges)
            #expect(try Data(contentsOf: copy) == Data(contentsOf: file))
        }

        @Test func anExportNeverReplacesAnOpenFile() throws {
            let model = try opened()
            let file = try #require(model.fileURL)
            let before = try Data(contentsOf: file)
            #expect(throws: ViewerModel.ExportOverOpenFile.self) { try model.export(to: file) }
            #expect(try Data(contentsOf: file) == before)

            let other = try opened()
            let otherFile = try #require(other.fileURL)
            #expect(throws: ViewerModel.ExportOverOpenFile.self) { try model.export(to: otherFile) }
            #expect(try Data(contentsOf: otherFile) == before)
        }

        /// The copy is named after the file and the device, here and where it is shared.
        @Test func theCopyIsNamedAfterTheDevice() throws {
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = try opened(name: "Alps.gpx")
            #expect(model.exportName == "Alps Karoo.gpx")
            model.chooseDevice(.generic, defaults: defaults)
            #expect(model.exportName == "Alps Generic.gpx")
            #expect(model.sharedForDevice.count == 1)
            let shared = try #require(model.sharedForDevice.first).written()
            #expect(shared.lastPathComponent == "Alps Generic.gpx")
            #expect(try String(contentsOf: shared, encoding: .utf8).contains(#"profile="generic""#))
            #expect(ViewerModel().exportName == nil)
        }

        /// A point of the line every 0.0009° of latitude is 100.08 m: Well is 2001 m from the
        /// start, CP1 7005 m, the finish 10 007 m. Companion shows the finish on top.
        @Test func theTimelineRunsFromTheFinishDownToTheStart() throws {
            var (track, waypoints) = try plan()
            var hidden = waypoints[0]
            hidden.id = 98
            hidden.name = "Hidden"
            hidden.hidden = true
            var away = waypoints[0]
            away.id = 99
            away.name = "Off the track"
            away.distance = nil
            waypoints += [hidden, away]
            let rows = TimelineRow.rows(of: waypoints, length: track.totalDistance, finishCutoff: nil)
            #expect(rows.map(\.place) == [.finish, .waypoint, .waypoint, .start])
            #expect(rows.map { $0.waypoint?.name } == [nil, "CP1 Mountain Pass", "Well", nil])
            #expect(abs(rows[0].leg - 3002) < 3)
            #expect(abs(rows[1].leg - 5004) < 3)
            #expect(abs(rows[2].leg - 2001) < 3)
            #expect(rows[3].leg == 0)
            #expect(abs(rows.reduce(0) { $0 + $1.leg } - track.totalDistance) < 0.001)
            #expect(Set(rows.map(\.id)).count == 4)
        }

        /// Companion shows the planned start at the start and the planned arrival at the finish.
        @Test func theTimelineHasThePlannedStartAndArrival() throws {
            let (track, waypoints) = try plan()
            let start = Date(timeIntervalSince1970: 1_816_315_200)
            let arrival = start.addingTimeInterval(3_600)
            let rows = TimelineRow.rows(
                of: waypoints, length: track.totalDistance, finishCutoff: nil, start: start, arrival: arrival)
            #expect(rows.map(\.planned) == [arrival, nil, nil, start])
            let open = TimelineRow.rows(of: waypoints, length: track.totalDistance, finishCutoff: nil)
            #expect(open.allSatisfy { $0.planned == nil })

            // The model gives the start of the file and the arrival of its estimate.
            let model = try opened()
            #expect(model.timeline.allSatisfy { $0.planned == nil })
            model.fileSettings.start = start
            #expect(model.timeline.last?.planned == start)
            let length = try #require(model.track).totalDistance
            let riding = try #require(model.times?.elapsed(at: length))
            #expect(model.timeline.first?.planned == start.addingTimeInterval(riding))
        }

        /// A waypoint at the very end of the track is the finish itself, as in Companion: with
        /// its name, and with the cut-off of the route before its own.
        @Test func aWaypointAtTheEndOfTheTrackIsTheFinish() throws {
            var (track, waypoints) = try plan()
            let own = Date(timeIntervalSince1970: 1_816_336_800)
            let ofRoute = Date(timeIntervalSince1970: 1_816_340_400)
            var hotel = waypoints[1]
            hotel.id = 99
            hotel.name = "Hotel"
            hotel.distance = track.totalDistance
            hotel.cutoff = own
            waypoints.append(hotel)
            var rows = TimelineRow.rows(of: waypoints, length: track.totalDistance, finishCutoff: ofRoute)
            #expect(rows.map(\.place) == [.finish, .waypoint, .waypoint, .start])
            #expect(rows[0].waypoint?.name == "Hotel")
            #expect(rows[0].cutoff == ofRoute)
            #expect(abs(rows[0].leg - 3002) < 3)
            rows = TimelineRow.rows(of: waypoints, length: track.totalDistance, finishCutoff: nil)
            #expect(rows[0].cutoff == own)
        }

        @Test func exportSelectionFollowsTheWaypointAcrossDevices() throws {
            let model = try opened()
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let well = try #require(model.waypoints.first { $0.name == "Well" })
            model.showCompanion(true)
            model.selectExportRow(.waypoint(well.id))
            #expect(model.activeWaypoint == well.id)
            #expect(model.editingWaypoint == nil)
            #expect(!model.hasUnsavedChanges)
            model.showCompanion(false)
            model.chooseDevice(.garminEdge1050, defaults: defaults)
            #expect(!model.showsCompanion)
            model.showCompanion(true)
            #expect(model.activeExportRow == .waypoint(well.id))
            #expect(model.timeline.compactMap(\.waypoint).map(\.name) == ["CP1 Mountain Pass", "Well"])
            #expect(model.deviceRows[well.id]?.course?.type == .water)
        }

        @Test func hoverInExportLeavesTheSelectionInPlace() throws {
            let model = try opened()
            let well = try #require(model.waypoints.first { $0.name == "Well" })
            let pass = try #require(model.waypoints.first { $0.name == "CP1 Mountain Pass" })
            model.setNotes("Bring a bottle")
            model.selectExportRow(.waypoint(well.id))
            model.exportHover.update(.waypoint(pass.id), inside: true)
            #expect(model.exportHover.row == .waypoint(pass.id))
            #expect(model.activeExportRow == .waypoint(well.id))
            model.exportHover.update(.notes, inside: true)
            model.exportHover.update(.waypoint(pass.id), inside: false)
            #expect(model.exportHover.row == .notes)
            model.exportHover.update(.notes, inside: false)
            #expect(model.exportHover.row == nil)
            model.selectExportRow(.notes)
            #expect(model.activeExportRow == .notes)
            #expect(model.activeWaypoint == nil)
            model.mark(waypoint: pass.id)
            #expect(model.activeExportRow == .waypoint(pass.id))
            model.selectExportRow(.notes)
            model.setNotes("")
            #expect(model.activeExportRow == nil)
        }

        /// The window reads both from the model, for the device and the hidden waypoints of the file.
        @Test func theModelGivesTheRowsOfItsFile() throws {
            let model = try opened()
            #expect(model.timeline.map(\.place) == [.finish, .waypoint, .waypoint, .start])
            let well = try #require(model.waypoints.first { $0.name == "Well" })
            #expect(model.deviceRows[well.id]?.exported == true)
            model.setHidden(true) { $0.id == well.id }
            #expect(model.deviceRows[well.id]?.exported == false)
            #expect(model.timeline.map(\.place) == [.finish, .waypoint, .start])
            #expect(ViewerModel().timeline.isEmpty)
        }
    }
}
