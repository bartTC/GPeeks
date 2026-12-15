import AppKit
import MapKit
import SwiftUI

/// A picture of what GPeeks shows of a route, which an assistant asks for with `take_picture` to
/// put into a report: the map as the window has it, or the panel with the elevation profile.
/// The picture is written as a PNG file, and a smaller one goes back with the answer.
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
    /// The size of the picture of the profile, in points; it has two pixels to the point.
    static let profileSize = CGSize(width: 1000, height: 300)
    /// The longer side of the picture that goes back with the answer, in pixels at most.
    static let previewSide = 1024

    /// Where the pictures are written: among the temporary files, which the system clears by itself.
    nonisolated static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("GPeeks Pictures", isDirectory: true)
    }

    // MARK: The map

    /// The map of the route's window, where there is one to take a picture of. Asked before the
    /// window is zoomed, so that a picture that cannot be taken changes nothing.
    static func container(of model: ViewerModel) throws -> MapContainer {
        guard let window = model.window, let container = MapContainer.find(in: window.contentView) else {
            throw MCPTools.Problem(text: "The route has no window with a map in GPeeks to take a picture of.")
        }
        // MapKit draws neither map nor track while nothing of the window can be seen.
        guard window.occlusionState.contains(.visible) else {
            throw MCPTools.Problem(
                text: "GPeeks' window cannot be seen: it is minimised, on another desktop or wholly behind other "
                    + "windows, and the map is not drawn there. The user has to bring it where it can be seen.")
        }
        return container
    }

    /// The map as it is once it has come to rest. The zoom an assistant asked for reaches the map
    /// with the next update of the window; then the map moves, loads and draws, so it is asked
    /// until nothing has changed for a moment.
    static func map(in container: MapContainer) async throws -> NSBitmapImageRep {
        let began = Date()
        var before: MKMapRect?
        var quiet: Date?
        while true {
            try await Task.sleep(nanoseconds: 100_000_000)
            let now = container.map.visibleMapRect
            let still = !container.isDrawing && before.map { MKMapRectEqualToRect($0, now) } == true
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
        let kind = UserDefaults.standard.string(forKey: MapKind.key).flatMap(MapKind.init(rawValue:)) ?? .standard
        guard let picture = container.picture(credit: kind.credit) else {
            throw MCPTools.Problem(text: "GPeeks could not take a picture of the map.")
        }
        return picture
    }

    // MARK: The profile

    /// The figures and the profile of the panel below the map, drawn anew at a size of its own:
    /// that needs no window, and is the same whether the panel is open, shows the stages in the
    /// profile's place, or how high the user has dragged it. What it colours and marks is what
    /// the window does.
    static func profile(of model: ViewerModel, track: GPXTrack) throws -> NSBitmapImageRep {
        guard track.hasElevation else {
            throw MCPTools.Problem(text: "The route has no heights, so there is no profile to take a picture of.")
        }
        let defaults = UserDefaults.standard
        func on(_ key: String, unless set: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? set }
        let coloured = on(ViewerModel.colorClimbsKey, unless: true) || on(ViewerModel.colorDescentsKey, unless: false)
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let panel = ElevationPanel(
            track: track, colorByGrade: coloured, showClimbs: on(ViewerModel.showClimbsKey, unless: true),
            showDescents: on(ViewerModel.showDescentsKey, unless: false),
            showWaypoints: on(ViewerModel.showWaypointsKey, unless: true), forPicture: true
        )
        .environmentObject(model)
        .frame(width: profileSize.width, height: profileSize.height)
        .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: panel)
        renderer.scale = 2
        guard let image = renderer.cgImage else {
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
