import AppKit
import MapKit
import SwiftUI
import UniformTypeIdentifiers

/// A picture of a route as GPeeks draws it, which an assistant asks for with `take_picture` to
/// put into a report and the athlete saves from the File menu: the map or the elevation
/// profile, each drawn anew at a size of its own,
/// so that the picture is the same whatever the window of the route is like, and the window
/// stays as it is. The picture is written to a file, the map as JPEG and the profile as PNG, and
/// the same file goes back with the answer: GPeeks makes it no smaller for whoever asks.
@MainActor
enum RoutePicture {
    /// What a picture is of.
    enum Subject: String, CaseIterable {
        case map, profile

        // The kind of file a picture is. The map is a JPEG: as PNG a map is between one and
        // eight megabytes, more than the programs of assistants take in an answer, as JPEG
        // between half a megabyte and two, and on a map the difference is not seen. The profile is a PNG: it
        // is a tenth of a megabyte as it is, and its letters and lines stay sharp.

        /// The ending of the name of its file.
        nonisolated var ending: String { self == .map ? "jpg" : "png" }
        /// What the protocol calls its kind.
        nonisolated var mimeType: String { self == .map ? "image/jpeg" : "image/png" }
        /// Its kind for a save dialog.
        nonisolated var contentType: UTType { self == .map ? .jpeg : .png }
    }

    /// How long the map is waited for, in seconds: `GPeeks --mcp` waits 30 for the answer.
    static let patience: TimeInterval = 15
    /// How long the map has to stay as it is before it counts as drawn: a tile that has come
    /// is drawn a moment later, and nothing says when.
    static let rest: TimeInterval = 0.6
    // The size of every picture is set here and nowhere else: these three say it, the tool's
    // description and the documentation name the pixels that follow from them, and
    // RoutePictureTests holds that a picture comes out with exactly these.

    /// The size of the picture of the map, in points, whatever the window of the route is like.
    nonisolated static let mapSize = CGSize(width: 1200, height: 800)
    /// The size of the picture of the profile, in points.
    nonisolated static let profileSize = CGSize(width: 1000, height: 300)
    /// The pixels a picture has to the point, whatever screen the Mac has.
    nonisolated static let scale: CGFloat = 2
    /// The quality of the JPEG of a map, of 1.
    nonisolated static let mapQuality = 0.9

    /// The pixels of a picture of that size in points: 2400 by 1600 for the map, 2000 by 600 for
    /// the profile.
    nonisolated static func pixels(_ size: CGSize) -> (wide: Int, high: Int) {
        (Int((size.width * scale).rounded()), Int((size.height * scale).rounded()))
    }

    /// Where the pictures are written: among the temporary files, which the system clears by itself.
    nonisolated static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("GPeeks Pictures", isDirectory: true)
    }

    // MARK: The map

    /// A map of its own for one picture, at the size every picture of the map has. It is in a
    /// window that never comes onto the screen: MapKit loads and draws a map there all the
    /// same, and the window says how many pixels a point has. So the picture is as large
    /// whatever the window of the route is like, hidden, small or on a small screen, and
    /// nothing in that window moves.
    @MainActor struct Stage {
        let container = MapContainer()
        fileprivate let state = TrackMapView.Coordinator()
        fileprivate let window: NSWindow

        /// A window that says itself how many pixels a point has, whatever screen the Mac has:
        /// what is in it is drawn for that many, and a picture of it has them.
        private final class Window: NSWindow {
            var scale: CGFloat = RoutePicture.scale
            override var backingScaleFactor: CGFloat { scale }
        }

        init(size: CGSize = RoutePicture.mapSize, scale: CGFloat = RoutePicture.scale) {
            container.map.delegate = state
            let window = Window(
                contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
            window.scale = scale
            self.window = window
            window.isReleasedWhenClosed = false
            window.contentView = container
            container.frame = NSRect(origin: .zero, size: size)
            container.layoutSubtreeIfNeeded()
        }

        /// Puts the route on the map and has it show the part, or all of it; or that part of
        /// the world, where one is given: what the user has moved the map of the window to.
        func show(
            _ model: ViewerModel, _ track: GPXTrack, part: ClosedRange<Double>?, active: Int?, world: MKMapRect? = nil
        ) {
            // A track that is new to a map is shown whole; a part is zoomed to from there.
            RoutePicture.scene(of: model, track: track, zoom: nil, active: active).update(container, state: state)
            if let part {
                RoutePicture.scene(of: model, track: track, zoom: part, active: active).update(container, state: state)
            }
            if let world { container.show(world) }
        }
    }

    /// The map with the route on it, showing the part or all of it, once it has loaded and
    /// drawn. Nothing says when a map is done, so it is asked: MapKit has to have drawn its map
    /// to the end once, and nothing may have changed for a moment after.
    static func map(
        of model: ViewerModel, track: GPXTrack, part: ClosedRange<Double>?, active: Int?, world: MKMapRect? = nil
    ) async throws -> NSBitmapImageRep {
        let stage = Stage()
        stage.show(model, track, part: part, active: active, world: world)
        let container = stage.container
        let began = Date()
        var before: MKMapRect?
        var quiet: Date?
        while true {
            try await Task.sleep(nanoseconds: 100_000_000)
            let now = container.map.visibleMapRect
            let still =
                container.renderings > 0 && !container.isDrawing && before.map { MKMapRectEqualToRect($0, now) } == true
            before = now
            if !still {
                quiet = nil
            } else if let quiet {
                if Date().timeIntervalSince(quiet) >= rest { break }
            } else {
                quiet = Date()
            }
            guard Date().timeIntervalSince(began) < patience else {
                throw MCPTools.Problem(
                    text: String(
                        format: "The map was not drawn within %.0f seconds: it may still be loading. Ask again.",
                        patience))
            }
        }
        // The markers of the kilometres and the labels for the part the map has come to: those
        // that are new get their views with the next turn, and are then thinned out.
        container.settle()
        try await Task.sleep(nanoseconds: 300_000_000)
        container.settle()
        try await Task.sleep(nanoseconds: 100_000_000)
        let kind = UserDefaults.standard.string(forKey: MapKind.key).flatMap(MapKind.init(rawValue:)) ?? .standard
        guard let picture = container.picture(credit: kind.credit) else {
            throw MCPTools.Problem(text: "GPeeks could not take a picture of the map.")
        }
        return picture
    }

    /// The map as the window draws it, with the settings of the display panel, for a map of its
    /// own: the part to show is given, not the one the window is at, and nothing on it answers
    /// the mouse. The kind of map is the one chosen in the app unless one is given.
    static func scene(
        of model: ViewerModel, track: GPXTrack, zoom: ClosedRange<Double>?, active: Int?, kind: MapKind? = nil,
        relief: Bool = true
    ) -> TrackMapView {
        let defaults = UserDefaults.standard
        let kind = kind ?? defaults.string(forKey: MapKind.key).flatMap(MapKind.init(rawValue:)) ?? .standard
        let climbs = DisplaySetting.climbColours.isOn()
        let descents = DisplaySetting.descentColours.isOn()
        let byGrade = track.hasElevation && (climbs || descents)
        let width = defaults.object(forKey: ViewerModel.lineWidthKey) as? Double ?? ViewerModel.defaultLineWidth
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return TrackMapView(
            track: track, loadCount: model.mapRevision, kind: kind, relief: relief, units: model.units,
            timeZone: model.timeZone,
            colorByGrade: byGrade,
            gradeSpans: byGrade
                ? model.gradeSpans(detail: !DisplaySetting.averageGradient.isOn(), climbs: climbs, descents: descents)
                : [],
            surfaceSpans: model.showsSurface ? model.surfaceSpans : [],
            darkSpans: model.shownDarkSpans,
            nightShade: defaults.object(forKey: ElevationPanel.nightShadeKey) as? Double
                ?? ElevationPanel.defaultNightShade,
            climbs: (DisplaySetting.climbs.isOn() ? model.climbs : [])
                + (DisplaySetting.descents.isOn() ? model.descents : []),
            waypoints: DisplaySetting.waypoints.isOn() ? model.shownWaypoints : [],
            waypointVersion: model.waypointVersion, stageNumbers: model.stageNumbers,
            finishCutoff: model.finishCutoff.map(model.clock), activeWaypoint: active, hoveredWaypoint: nil,
            showKmMarkers: DisplaySetting.kmMarkers.isOn(), zoom: zoom, hoverIndex: nil, lineWidth: width,
            darkMode: dark, highlight: nil, onHoverClimb: { _ in }, onHoverWaypoint: { _, _ in },
            onSelectClimb: { _ in }, onZoomClimb: { _ in }, onZoomWaypoint: { _ in }, onSelectWaypoint: { _ in },
            onAddWaypoint: { _, _ in }, onMoveWaypoint: { _, _ in })
    }

    // MARK: The profile

    /// The figures and the profile of the panel below the map for a part of the route or all of
    /// it, drawn anew at a size of its own: that needs no window, and is the same whether the
    /// panel is open, shows the stages in the profile's place, or how high the user has dragged
    /// it. What it colours and marks is what the window does.
    static func profile(
        of model: ViewerModel, track: GPXTrack, part: ClosedRange<Double>? = nil, size: CGSize = profileSize
    ) throws -> NSBitmapImageRep {
        guard track.hasElevation else {
            throw MCPTools.Problem(text: "The route has no heights, so there is no profile to take a picture of.")
        }
        let coloured = DisplaySetting.climbColours.isOn() || DisplaySetting.descentColours.isOn()
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let panel = ElevationPanel(
            track: track, colorByGrade: coloured, showClimbs: DisplaySetting.climbs.isOn(),
            showDescents: DisplaySetting.descents.isOn(), showWaypoints: DisplaySetting.waypoints.isOn(),
            forPicture: true
        )
        .environmentObject(model)
        .frame(width: size.width, height: size.height)
        .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: panel)
        renderer.scale = scale
        // The panel reads the part from the model, which is at it only while this is drawn.
        guard let image = model.looking(at: part, { renderer.cgImage }) else {
            throw MCPTools.Problem(text: "GPeeks could not draw the profile.")
        }
        return NSBitmapImageRep(cgImage: image)
    }

    // MARK: The file

    /// The name of the file of a picture: that of the route's file, what the picture is of, and
    /// the part it shows in kilometres. The same picture asked for again takes the place of the one before.
    static func name(of file: URL?, subject: Subject, part: ClosedRange<Double>?) -> String {
        let route = file?.deletingPathExtension().lastPathComponent ?? "route"
        let shown = part.map { String(format: "km-%.1f-%.1f", $0.lowerBound / 1000, $0.upperBound / 1000) } ?? "whole"
        return "\(route)-\(subject.rawValue)-\(shown).\(subject.ending)"
    }

    /// The picture as it is written to its file and goes back with an answer: a map as JPEG,
    /// a profile as PNG.
    static func data(of picture: NSBitmapImageRep, subject: Subject) throws -> Data {
        let made =
            subject == .map
            ? picture.representation(using: .jpeg, properties: [.compressionFactor: mapQuality])
            : picture.representation(using: .png, properties: [:])
        guard let made else { throw MCPTools.Problem(text: "GPeeks could not make a file of the picture.") }
        return made
    }

    /// Writes a picture into the folder and gives where it is.
    static func write(_ data: Data, named name: String, to folder: URL = folder) throws -> URL {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw MCPTools.Problem(text: "GPeeks could not write the picture: \(error.localizedDescription)")
        }
    }
}

// MARK: - From the menu

extension ViewerModel {
    /// From the menu: the map as a JPEG file or the profile as a PNG, where the user chooses, beside the
    /// GPX file unless they choose another place. It is the picture an assistant gets, at the
    /// same size and drawn as the display panel says, of what the window shows: the part it is
    /// zoomed to or the whole route, and for the map what the user has moved or zoomed it to
    /// by hand. The place is asked for first: the map then takes a moment to load.
    func savePicture(of subject: RoutePicture.Subject) {
        guard track != nil, let source = fileURL else { return }
        let panel = NSSavePanel()
        panel.title = L("Save Picture")
        panel.allowedContentTypes = [subject.contentType]
        panel.directoryURL = source.deletingLastPathComponent()
        panel.nameFieldStringValue = pictureName(of: subject)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await writePicture(of: subject, to: url) }
    }

    /// The name such a picture is given unless the user writes another: that of the route's
    /// file, what the picture is of, and the part the window is zoomed to. A map moved by hand
    /// shows no part that has a name.
    func pictureName(of subject: RoutePicture.Subject) -> String {
        if subject == .map, mapMovedTo != nil {
            return (fileURL?.deletingPathExtension().lastPathComponent ?? "route") + "-map." + subject.ending
        }
        return RoutePicture.name(of: fileURL, subject: subject, part: zoom)
    }

    /// The part of the world the map of the window shows, where the user has moved or zoomed
    /// it by hand; nil while it shows what the window is zoomed to, and without a window.
    var mapMovedTo: MKMapRect? {
        window?.contentView.flatMap(MapContainer.find)?.movedTo
    }

    /// Draws the picture of what the window shows and writes it to the file. What goes wrong is
    /// told in the window.
    func writePicture(of subject: RoutePicture.Subject, to url: URL) async {
        guard let track else { return }
        let made: Data
        do {
            let picture: NSBitmapImageRep
            switch subject {
            case .map:
                picture = try await RoutePicture.map(
                    of: self, track: track, part: zoom, active: activeWaypoint, world: mapMovedTo)
            case .profile: picture = try RoutePicture.profile(of: self, track: track, part: zoom)
            }
            made = try RoutePicture.data(of: picture, subject: subject)
        } catch {
            // The words of such a problem are for an assistant; the map that did not load in
            // time is the one that happens.
            errorMessage =
                subject == .map
                ? L("The map did not load in time for the picture. Try again.") : L("The picture could not be made.")
            return
        }
        do {
            try made.write(to: url, options: .atomic)
        } catch {
            errorMessage = String(format: L("Saving failed: %@"), error.localizedDescription)
        }
    }
}
