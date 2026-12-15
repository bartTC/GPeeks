import AppKit
import MapKit
import SwiftUI

/// A picture of a route as GPeeks draws it, which an assistant asks for with `take_picture` to
/// put into a report: the map or the elevation profile, each drawn anew at a size of its own,
/// so that the picture is the same whatever the window of the route is like, and the window
/// stays as it is. The picture is written as a PNG file, and a smaller one goes back with the answer.
@MainActor
enum RoutePicture {
    /// What a picture is of.
    enum Subject: String, CaseIterable {
        case map, profile
    }

    /// How long the map is waited for, in seconds: `GPeeks --mcp` waits 30 for the answer.
    static let patience: TimeInterval = 15
    /// How long the map has to stay as it is before it counts as drawn: a tile that has come
    /// is drawn a moment later, and nothing says when.
    static let rest: TimeInterval = 0.6
    /// The size of the picture of the map, in points, whatever the window of the route is like.
    /// It has the pixels of the main screen: two to the point on a Retina display.
    nonisolated static let mapSize = CGSize(width: 1200, height: 800)
    /// The size of the picture of the profile, in points; it has two pixels to the point.
    static let profileSize = CGSize(width: 1000, height: 300)
    /// The longer side of the picture that goes back with the answer, in pixels at most.
    static let previewSide = 1024

    /// Where the pictures are written: among the temporary files, which the system clears by itself.
    nonisolated static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("GPeeks Pictures", isDirectory: true)
    }

    // MARK: The map

    /// A map of its own for one picture, at the size every picture of the map has. It is in a
    /// window that never comes onto the screen: MapKit loads and draws a map there all the
    /// same, and the window gives it the pixels of the main screen. So the picture is as large
    /// whatever the window of the route is like, hidden, small or on a small screen, and
    /// nothing in that window moves.
    @MainActor struct Stage {
        let container = MapContainer()
        fileprivate let state = TrackMapView.Coordinator()
        fileprivate let window: NSWindow

        init(size: CGSize = RoutePicture.mapSize) {
            container.map.delegate = state
            window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            window.contentView = container
            container.frame = NSRect(origin: .zero, size: size)
            container.layoutSubtreeIfNeeded()
        }

        /// Puts the route on the map and has it show the part, or all of it.
        func show(_ model: ViewerModel, _ track: GPXTrack, part: ClosedRange<Double>?, active: Int?) {
            // A track that is new to a map is shown whole; a part is zoomed to from there.
            RoutePicture.scene(of: model, track: track, zoom: nil, active: active).update(container, state: state)
            guard let part else { return }
            RoutePicture.scene(of: model, track: track, zoom: part, active: active).update(container, state: state)
        }
    }

    /// The map with the route on it, showing the part or all of it, once it has loaded and
    /// drawn. Nothing says when a map is done, so it is asked: MapKit has to have drawn its map
    /// to the end once, and nothing may have changed for a moment after.
    static func map(
        of model: ViewerModel, track: GPXTrack, part: ClosedRange<Double>?, active: Int?
    ) async throws -> NSBitmapImageRep {
        let stage = Stage()
        stage.show(model, track, part: part, active: active)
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
    /// the mouse.
    static func scene(
        of model: ViewerModel, track: GPXTrack, zoom: ClosedRange<Double>?, active: Int?
    ) -> TrackMapView {
        let defaults = UserDefaults.standard
        let kind = defaults.string(forKey: MapKind.key).flatMap(MapKind.init(rawValue:)) ?? .standard
        let climbs = DisplaySetting.climbColours.isOn()
        let descents = DisplaySetting.descentColours.isOn()
        let byGrade = track.hasElevation && (climbs || descents)
        let width = defaults.object(forKey: ViewerModel.lineWidthKey) as? Double ?? ViewerModel.defaultLineWidth
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return TrackMapView(
            track: track, loadCount: model.loadCount, kind: kind, units: model.units, timeZone: model.timeZone,
            colorByGrade: byGrade,
            gradeSpans: byGrade
                ? model.gradeSpans(detail: !DisplaySetting.averageGradient.isOn(), climbs: climbs, descents: descents)
                : [],
            surfaceSpans: DisplaySetting.surface.isOn() ? model.surfaceSpans : [],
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
        of model: ViewerModel, track: GPXTrack, part: ClosedRange<Double>? = nil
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
        .frame(width: profileSize.width, height: profileSize.height)
        .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: panel)
        renderer.scale = 2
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
        return "\(route)-\(subject.rawValue)-\(shown).png"
    }

    /// Writes the picture as PNG into the folder and gives where it is.
    static func write(_ picture: NSBitmapImageRep, named name: String, to folder: URL = folder) throws -> URL {
        guard let data = picture.representation(using: .png, properties: [:]) else {
            throw MCPTools.Problem(text: "GPeeks could not make a PNG of the picture.")
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw MCPTools.Problem(text: "GPeeks could not write the picture: \(error.localizedDescription)")
        }
    }

    // MARK: The picture that goes back with the answer

    /// The size of a picture made small enough to go back with an answer: its longer side is
    /// `previewSide` pixels at most, and a picture that is smaller stays as it is.
    static func previewSize(wide: Int, high: Int) -> (wide: Int, high: Int) {
        let longer = max(wide, high)
        guard longer > previewSide else { return (wide, high) }
        let factor = Double(previewSide) / Double(longer)
        return (max(1, Int((Double(wide) * factor).rounded())), max(1, Int((Double(high) * factor).rounded())))
    }

    /// The picture as JPEG at that size: a tenth of the PNG, which an answer cannot carry.
    static func preview(of picture: NSBitmapImageRep) -> Data? {
        let size = previewSize(wide: picture.pixelsWide, high: picture.pixelsHigh)
        guard
            let small = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: size.wide, pixelsHigh: size.high, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: small)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        picture.draw(
            in: NSRect(x: 0, y: 0, width: size.wide, height: size.high), from: .zero, operation: .copy, fraction: 1,
            respectFlipped: false, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        return small.representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }
}
