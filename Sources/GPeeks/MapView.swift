import MapKit
import SwiftUI

/// A raster tile server that replaces Apple's map content.
struct TileSource {
    /// One of the templates in Services.
    let urlTemplate: String
    let maximumZ: Int
    let attribution: String
    /// Folder name of this source in the on-disk tile cache.
    let cacheName: String

    /// The zoom level of the tiles to draw at a scale MapKit asks for: the one whose tiles are
    /// 256 points wide there, so that the letters of the map are as large as its makers drew
    /// them. MapKit counts the scale in pixels: on a screen with two pixels to a point it is
    /// twice the points per map point, and tiles taken by it alone would be a level finer and
    /// half as large, with letters too small to read.
    static func level(zoomScale: Double, pixelsPerPoint: Double, maximum: Int) -> Int {
        max(0, min(maximum, Int((log2(zoomScale / max(1, pixelsPerPoint)) + 20).rounded())))
    }
}

enum MapKind: String, CaseIterable, Identifiable {
    case dark, light, satellite, hybrid, osm, cyclosm

    static let key = "mapKind"
    static let defaultKind = MapKind.dark

    init?(rawValue: String) {
        // Earlier releases saved the dark Apple map as "standard", also used by MCP clients.
        let name = rawValue == "standard" ? "dark" : rawValue
        guard let kind = Self.allCases.first(where: { $0.rawValue == name }) else { return nil }
        self = kind
    }

    static func selected(in defaults: UserDefaults = .standard) -> MapKind {
        defaults.string(forKey: key).flatMap(MapKind.init(rawValue:)) ?? defaultKind
    }

    var title: String {
        switch self {
        case .dark: return L("Apple Maps Dark")
        case .light: return L("Apple Maps Light")
        case .satellite: return L("Satellite")
        case .hybrid: return L("Hybrid")
        case .osm: return "OpenStreetMap"
        case .cyclosm: return "CyclOSM"
        }
    }

    var id: String { rawValue }

    /// Whose map it is, as a picture of it says in its corner.
    var credit: String { tileSource?.attribution ?? "Apple Maps" }

    var tileSource: TileSource? {
        switch self {
        case .osm:
            return TileSource(
                urlTemplate: Services.osmTiles,
                maximumZ: 19,
                attribution: L("© OpenStreetMap contributors"),
                cacheName: "osm")
        case .cyclosm:
            return TileSource(
                urlTemplate: Services.cyclosmTiles,
                maximumZ: 19,
                attribution: L("© OpenStreetMap contributors · Map style: CyclOSM"),
                cacheName: "cyclosm")
        case .dark, .light, .satellite, .hybrid:
            return nil
        }
    }
}

/// Builds tile URLs for a TileSource. Drawing and loading are done by TileRenderer.
private final class TileOverlay: MKTileOverlay {
    private let template: String
    /// This source's folder in the tile cache.
    let cacheDirectory: URL

    init(source: TileSource) {
        template = source.urlTemplate
        cacheDirectory = TileCache.shared.directory.appendingPathComponent(source.cacheName, isDirectory: true)
        super.init(urlTemplate: nil)
        canReplaceMapContent = true
        maximumZ = source.maximumZ
    }

    override func url(forTilePath path: MKTileOverlayPath) -> URL {
        Services.tile(template, z: path.z, x: path.x, y: path.y)!
    }
}

/// Draws raster tiles without the blank flash of MKTileOverlayRenderer: while a tile is still
/// loading, the area shows a scaled-up piece of an already loaded lower-zoom tile (or, when
/// zooming out, the loaded higher-zoom tiles), and is redrawn once the real tile has arrived.
private final class TileRenderer: MKOverlayRenderer {
    private struct Tile: Hashable {
        let z: Int, x: Int, y: Int
        var key: NSString { "\(z)/\(x)/\(y)" as NSString }
    }

    /// Identifying User-Agent, as the OSM tile usage policy asks. Caching is done in files (see
    /// load), because URLCache only keeps what the server's headers allow and gives no control.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = ["User-Agent": Services.userAgent]
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        config.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: config)
    }()

    private static let worldSize = MKMapSize.world.width  // 256 * 2^20 map points
    private static let placeholder = CGColor(red: 0.93, green: 0.92, blue: 0.90, alpha: 1)
    /// Tiles on disk older than this are fetched again; the map data changes slowly.
    private static let maxAge: TimeInterval = 30 * 24 * 3600
    private static let diskQueue = DispatchQueue(label: "tiles.disk", qos: .userInitiated, attributes: .concurrent)

    private let tiles: TileOverlay
    private let images = NSCache<NSString, CGImage>()
    private struct Request {
        let mapRect: MKMapRect
        /// A lower-zoom tile fetched as stand-in for its surroundings.
        let coarse: Bool
        let file: URL
        /// Tile from disk that is past maxAge; shown if the download fails.
        let outdated: CGImage?
    }

    private static let maxActive = 12
    private static let maxAttempts = 3

    // All of these are guarded by lock.
    private let lock = NSLock()
    private var checking: Set<Tile> = []  // disk lookup running
    private var queued: [Tile: Request] = [:]  // waiting for a download slot
    private var active: [Tile: (task: URLSessionDataTask, request: Request)] = [:]
    private var failures: [Tile: (date: Date, count: Int)] = [:]
    private var focus = MKMapRect.world
    private var latestZ = 0
    private var droppedSinceSettle = false

    /// Whether a tile is still looked for on disk, waits for its download or is being downloaded.
    var busy: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !checking.isEmpty || !queued.isEmpty || !active.isEmpty
    }

    /// The zoom level of the tiles that were last drawn.
    var level: Int {
        lock.lock()
        defer { lock.unlock() }
        return latestZ
    }

    init(tiles: TileOverlay) {
        self.tiles = tiles
        super.init(overlay: tiles)
        images.countLimit = 600
    }

    // Always draw: an unloaded tile is covered by a stand-in instead of being left blank.
    override func canDraw(_ mapRect: MKMapRect, zoomScale: MKZoomScale) -> Bool { true }

    // MapKit calls this from several background threads at once.
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        let z = TileSource.level(
            zoomScale: Double(zoomScale), pixelsPerPoint: Double(contentScaleFactor), maximum: tiles.maximumZ)
        let size = Self.worldSize / Double(1 << z)
        let last = (1 << z) - 1
        let xs = max(0, Int(floor(mapRect.minX / size)))...min(last, Int(floor((mapRect.maxX - 1e-6) / size)))
        let ys = max(0, Int(floor(mapRect.minY / size)))...min(last, Int(floor((mapRect.maxY - 1e-6) / size)))
        guard xs.lowerBound <= xs.upperBound, ys.lowerBound <= ys.upperBound else { return }

        lock.lock()
        latestZ = z
        lock.unlock()

        context.interpolationQuality = .high
        for x in xs {
            for y in ys {
                let tile = Tile(z: z, x: x, y: y)
                let mapRect = MKMapRect(x: Double(x) * size, y: Double(y) * size, width: size, height: size)
                let rect = self.rect(for: mapRect)
                if let image = images.object(forKey: tile.key) {
                    draw(image, in: rect, context: context)
                } else {
                    drawStandIn(for: tile, in: rect, context: context)
                    request(tile, mapRect: mapRect, coarse: false)
                    // Coarse tiles of the surroundings are few and make sure there is a stand-in
                    // for whatever comes into view next.
                    for dz in [2, 4] where dz <= z {
                        let ancestor = Tile(z: z - dz, x: x >> dz, y: y >> dz)
                        if images.object(forKey: ancestor.key) == nil {
                            let side = size * Double(1 << dz)
                            request(
                                ancestor,
                                mapRect: MKMapRect(
                                    x: Double(ancestor.x) * side, y: Double(ancestor.y) * side,
                                    width: side, height: side),
                                coarse: true)
                        }
                    }
                }
            }
        }
    }

    private func drawStandIn(for tile: Tile, in rect: CGRect, context: CGContext) {
        // Zooming in: the nearest loaded ancestor contains this tile's area at lower resolution.
        for dz in 1...8 where dz <= tile.z {
            let ancestor = Tile(z: tile.z - dz, x: tile.x >> dz, y: tile.y >> dz)
            guard let image = images.object(forKey: ancestor.key) else { continue }
            let side = Double(image.width) / Double(1 << dz)
            let crop = CGRect(
                x: Double(tile.x - (ancestor.x << dz)) * side,
                y: Double(tile.y - (ancestor.y << dz)) * side,
                width: side, height: side)
            if let piece = image.cropping(to: crop) {
                draw(piece, in: rect, context: context)
                return
            }
        }
        // Zooming out: the four children cover this tile at higher resolution.
        context.setFillColor(Self.placeholder)
        context.fill(rect)
        for dx in 0...1 {
            for dy in 0...1 {
                let child = Tile(z: tile.z + 1, x: tile.x * 2 + dx, y: tile.y * 2 + dy)
                guard let image = images.object(forKey: child.key) else { continue }
                let quarter = CGRect(
                    x: rect.minX + CGFloat(dx) * rect.width / 2,
                    y: rect.minY + CGFloat(dy) * rect.height / 2,
                    width: rect.width / 2, height: rect.height / 2)
                draw(image, in: quarter, context: context)
            }
        }
    }

    /// The renderer's coordinate system has y pointing down; CGImages draw with y pointing up.
    private func draw(_ image: CGImage, in rect: CGRect, context: CGContext) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }

    // MARK: Loading
    //
    // Some tile servers (CyclOSM) render tiles on demand and take seconds per tile. Requests are
    // therefore queued here, limited in number, ordered by how much they matter right now, and
    // dropped once the map has moved on, so that outdated requests cannot hold up visible tiles.

    /// Called while the visible region changes. Gives up on tiles that are no longer in view.
    func focusChanged(to visible: MKMapRect) {
        // MapKit draws slightly beyond the view; do not drop what it has just asked for.
        let rect = visible.insetBy(dx: -visible.width * 0.15, dy: -visible.height * 0.15)
        var cancelled: [URLSessionDataTask] = []
        lock.lock()
        focus = rect
        for (tile, request) in queued where !request.coarse && !request.mapRect.intersects(rect) {
            queued[tile] = nil
            droppedSinceSettle = true
        }
        for (tile, entry) in active where !entry.request.coarse && !entry.request.mapRect.intersects(rect) {
            cancelled.append(entry.task)
            _ = tile
        }
        lock.unlock()
        cancelled.forEach { $0.cancel() }
        if !cancelled.isEmpty { pump() }
    }

    /// Called when scrolling or zooming has ended.
    func settled() {
        lock.lock()
        for (tile, request) in queued where !request.coarse && tile.z != latestZ {
            queued[tile] = nil
        }
        let redraw = droppedSinceSettle
        droppedSinceSettle = false
        let rect = focus
        lock.unlock()
        // Dropped tiles may be in view again; drawing asks for whatever is still missing.
        if redraw { setNeedsDisplay(rect) }
        pump()
    }

    private func request(_ tile: Tile, mapRect: MKMapRect, coarse: Bool) {
        lock.lock()
        var start = queued[tile] == nil && active[tile] == nil && !checking.contains(tile)
        if start, let failure = failures[tile] {
            start = Date().timeIntervalSince(failure.date) > (failure.count >= Self.maxAttempts ? 60 : 4)
        }
        if start { checking.insert(tile) }
        lock.unlock()
        guard start else { return }

        let file = tiles.cacheDirectory.appendingPathComponent("\(tile.z)/\(tile.x)/\(tile.y).png")
        Self.diskQueue.async { [weak self] in
            guard let self else { return }
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            let stale = modified.map { Date().timeIntervalSince($0) > Self.maxAge } ?? true
            let cached = modified == nil ? nil : (try? Data(contentsOf: file)).flatMap(Self.decode)
            if let cached, !stale {
                TileCache.shared.noteRead(file)
                self.images.setObject(cached, forKey: tile.key)
                self.lock.lock()
                self.checking.remove(tile)
                self.lock.unlock()
                self.redraw(mapRect)
                return
            }
            self.lock.lock()
            self.checking.remove(tile)
            self.queued[tile] = Request(mapRect: mapRect, coarse: coarse, file: file, outdated: cached)
            self.lock.unlock()
            self.pump()
        }
    }

    /// Starts queued downloads while there are free slots: coarse stand-in tiles first, then
    /// tiles of the zoom level on screen, nearest to the centre of the view first.
    private func pump() {
        var started: [URLSessionDataTask] = []
        lock.lock()
        let centre = MKMapPoint(x: focus.midX, y: focus.midY)
        while active.count < Self.maxActive, !queued.isEmpty {
            func cost(_ tile: Tile, _ request: Request) -> Double {
                if request.coarse { return -1 }
                let dx = request.mapRect.midX - centre.x
                let dy = request.mapRect.midY - centre.y
                return (tile.z == latestZ ? 0 : 1e30) + dx * dx + dy * dy
            }
            guard let (tile, request) = queued.min(by: { cost($0.key, $0.value) < cost($1.key, $1.value) }) else {
                break
            }
            queued[tile] = nil
            let url = tiles.url(forTilePath: MKTileOverlayPath(x: tile.x, y: tile.y, z: tile.z, contentScaleFactor: 1))
            let task = Self.session.dataTask(with: url) { [weak self] data, response, error in
                self?.finished(tile, request: request, data: data, response: response, error: error)
            }
            active[tile] = (task, request)
            started.append(task)
        }
        lock.unlock()
        started.forEach { $0.resume() }
    }

    private func finished(_ tile: Tile, request: Request, data: Data?, response: URLResponse?, error: Error?) {
        let cancelled = (error as? URLError)?.code == .cancelled
        var image: CGImage?
        if let data, (response as? HTTPURLResponse)?.statusCode == 200, let decoded = Self.decode(data) {
            image = decoded
            try? FileManager.default.createDirectory(
                at: request.file.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try? data.write(to: request.file, options: .atomic)
            TileCache.shared.noteStored()
        }

        lock.lock()
        active[tile] = nil
        var attempts = 0
        if image != nil {
            failures[tile] = nil
        } else if cancelled {
            droppedSinceSettle = true
        } else {
            attempts = (failures[tile]?.count ?? 0) + 1
            failures[tile] = (Date(), attempts)
        }
        lock.unlock()

        // Offline or server error: an outdated tile from disk is better than none.
        if let shown = image ?? (cancelled ? nil : request.outdated) {
            images.setObject(shown, forKey: tile.key)
            redraw(request.mapRect)
        } else if !cancelled, attempts < Self.maxAttempts {
            // Drawing again asks for the tile again, if it is still on screen by then.
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.setNeedsDisplay(request.mapRect)
            }
        }
        pump()
    }

    private func redraw(_ mapRect: MKMapRect) {
        DispatchQueue.main.async { self.setNeedsDisplay(mapRect) }
    }

    private static func decode(_ data: Data) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
}

/// A climb's label on the map, attached to the middle of the climb.
/// A point with a label on a leader line.
private class LabelAnnotation: MKPointAnnotation {
    /// On which side of its point on the track the label sits; set by layoutClimbLabels.
    var right = true
    var up = true
    /// No free place at the current zoom: a more important label is in the way.
    var crowdedOut = false
    /// The image that was last drawn for this label and what it showed, so that it is only
    /// drawn again when it changes.
    var drawnImage: NSImage?
    var drawn = -1
    var size: NSSize?
}

/// The start or the finish of the track. Their labels are always shown; where the two would
/// overlap, the start's label stands for both.
private final class EndAnnotation: LabelAnnotation {
    let isStart: Bool
    var merged = false
    /// When the finish closes, as a time of day or, without a start time, the limit; shown by
    /// the finish's label, or by the start's where it stands for both.
    var cutoff: String?

    init(isStart: Bool, coordinate: CLLocationCoordinate2D) {
        self.isStart = isStart
        super.init()
        self.coordinate = coordinate
    }
}

private final class ClimbAnnotation: LabelAnnotation {
    let climb: Climb

    /// How hard the climb is, for deciding whose label is shown when there is not room for
    /// all: height gain times average gradient, so both long and steep count.
    var strength: Double { climb.gain * climb.averageGrade }

    init(climb: Climb, coordinate: CLLocationCoordinate2D) {
        self.climb = climb
        super.init()
        self.coordinate = coordinate
    }
}

/// A waypoint on the map: its symbol on its colour in a rounded pill, followed by the cut-off
/// time and the planned stop if it has them, and at its end the number of the stage it ends,
/// white on dark as in no other place. A pointer and a line straight down end in a dot
/// on the place. Unlike a climb's label the line is vertical and the box is round. The line
/// is of the given length: longer for a marker that stands above another one.
private func waypointPill(
    symbol: String, symbolColor: NSColor, text: NSAttributedString?, color: NSColor, stage: Int? = nil,
    active: Bool = false, stem: CGFloat
) -> NSImage {
    let textSize = text?.size() ?? .zero
    let height = WaypointAnnotation.pillHeight
    let number = stage.map {
        NSAttributedString(
            string: "\($0)",
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold), .foregroundColor: NSColor.white,
            ])
    }
    // As wide as the symbol's disc, wider for a number of two digits.
    let badgeWidth = number.map { max(20, $0.size().width + 10) } ?? 0
    var width = 3.5 + 20 + (text == nil ? 0 : 5 + textSize.width)
    width += number != nil ? 5 + badgeWidth + 3.5 : text == nil ? 3.5 : 10
    let size = NSSize(width: width, height: height + stem)
    return NSImage(size: size, flipped: false) { _ in
        let middle = size.width / 2
        // The waypoint being edited has a heavy frame, in the colour the frame has anyway.
        let edge: CGFloat = active ? 2 : 0.75
        let body = NSRect(x: edge, y: stem, width: size.width - 2 * edge, height: height - 2 * edge)

        let line = NSBezierPath()
        line.move(to: NSPoint(x: middle, y: stem))
        line.line(to: NSPoint(x: middle, y: 3))
        NSColor.white.setStroke()
        line.lineWidth = 3.5
        line.stroke()
        NSColor.black.setStroke()
        line.lineWidth = 1.5
        line.stroke()
        let dot = NSBezierPath(ovalIn: NSRect(x: middle - 2.5, y: 0.5, width: 5, height: 5))
        NSColor.white.setFill()
        dot.fill()
        dot.lineWidth = 1
        dot.stroke()

        let pointer = NSBezierPath()
        pointer.move(to: NSPoint(x: middle - 5, y: stem + 1))
        pointer.line(to: NSPoint(x: middle, y: stem - 6))
        pointer.line(to: NSPoint(x: middle + 5, y: stem + 1))
        pointer.close()
        color.setFill()
        pointer.fill()

        let frame = NSBezierPath(roundedRect: body, xRadius: body.height / 2, yRadius: body.height / 2)
        NSColor(white: 1, alpha: 0.97).setFill()
        frame.fill()
        color.setStroke()
        frame.lineWidth = active ? 4 : 1.5
        frame.stroke()

        let disc = NSRect(x: body.minX + (body.height - 20) / 2, y: body.midY - 10, width: 20, height: 20)
        symbolColor.setFill()
        NSBezierPath(ovalIn: disc).fill()
        let look = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(look) {
            glyph.draw(
                in: NSRect(
                    x: disc.midX - glyph.size.width / 2, y: disc.midY - glyph.size.height / 2,
                    width: glyph.size.width, height: glyph.size.height))
        }
        text?.draw(at: NSPoint(x: disc.maxX + 5, y: body.midY - textSize.height / 2))
        if let number {
            let badge = NSRect(
                x: body.maxX - (body.height - 20) / 2 - badgeWidth, y: body.midY - 10, width: badgeWidth, height: 20)
            NSColor(white: 0.15, alpha: 1).setFill()
            NSBezierPath(roundedRect: badge, xRadius: 10, yRadius: 10).fill()
            let numberSize = number.size()
            number.draw(at: NSPoint(x: badge.midX - numberSize.width / 2, y: badge.midY - numberSize.height / 2))
        }
        return true
    }
}

/// What sets off a part of the track on the map: the climb or the stage under the mouse.
enum SideLine {
    /// The casing adds 3 points to the track, leaving 4.5 points for a band on either side.
    static let extraWidth: CGFloat = 12

    /// The colour of what the mouse points at, on the map and in the profile.
    static let signal = NSColor(red: 1, green: 0.1, blue: 0.7, alpha: 1)

    struct Line {
        let points: [MKMapPoint]
        let color: NSColor
    }
}

private final class WaypointAnnotation: MKPointAnnotation {
    let id: Int
    let kind: WaypointKind
    /// The cut-off time and the planned stop, if the waypoint has them; they follow its symbol.
    let note: NSAttributedString?
    let noteColor: NSColor
    /// The number of the stage it ends, as in the table of stages; nil if it ends none.
    let stage: Int?
    /// All that the marker shows and where: a marker whose signature stays the same is left on the map.
    let signature: String
    static let pillHeight: CGFloat = 27
    /// The length of the line of a marker that stands alone, and what a step up adds to it:
    /// the height of a pill and a little room.
    static let stem: CGFloat = 36
    static let step: CGFloat = pillHeight + 3
    /// How many steps a marker can stand above the lowest: more would take it too far from its place.
    static let highest = 2
    /// How many steps up the marker stands, to be clear of the markers beside it. Set by
    /// layoutWaypointMarkers.
    var level = 0
    var stem: CGFloat { Self.stem + CGFloat(level) * Self.step }
    /// The pictures drawn so far, by level and look.
    private var pills: [Int: NSImage] = [:]
    var pill: NSImage { picture(active: false) }
    var activePill: NSImage { picture(active: true) }
    private func picture(active: Bool) -> NSImage {
        let key = level * 2 + (active ? 1 : 0)
        if let image = pills[key] { return image }
        let image = waypointPill(
            symbol: kind.systemImage, symbolColor: kind.nsColor, text: note, color: noteColor, stage: stage,
            active: active, stem: stem)
        pills[key] = image
        return image
    }

    init(_ waypoint: Waypoint, zone: TimeZone, stage: Int? = nil) {
        id = waypoint.id
        kind = waypoint.kind
        self.stage = stage
        let stop = waypoint.stop.flatMap { $0 > 0 ? "⏸ " + Format.stop($0) : nil }
        let cutoff = waypoint.cutoff.map { "⚑ " + Format.clock($0, in: zone) }
        let color: NSColor = stop != nil ? .systemBlue : waypoint.kind.nsColor
        noteColor = color
        let parts = [cutoff, stop].compactMap { $0 }
        if parts.isEmpty {
            note = nil
        } else {
            let text = NSMutableAttributedString(
                string: parts.joined(separator: "  "),
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: NSColor.black,
                ])
            for glyph in ["⏸", "⚑"] {
                let range = (text.string as NSString).range(of: glyph)
                if range.location != NSNotFound {
                    text.addAttribute(
                        .foregroundColor, value: glyph == "⚑" ? NSColor.darkGray : NSColor.systemBlue, range: range)
                }
            }
            note = text
        }
        signature =
            "\(waypoint.id)|\(waypoint.kind.rawValue)|\(parts.joined(separator: "|"))|\(stage ?? 0)|\(waypoint.coordinate.latitude),\(waypoint.coordinate.longitude)|\(waypoint.name)"
        super.init()
        coordinate = waypoint.coordinate
        title = waypoint.name
    }
}

/// A suggested place for supply: a flag like a climb's, but always to the left of its place,
/// where a climb's goes to the right first. Its
/// callout says what it is and has the button that makes a waypoint of it.
private final class SupplyAnnotation: MKPointAnnotation {
    let place: SupplyPlace

    init(_ place: SupplyPlace, zone: TimeZone) {
        self.place = place
        super.init()
        coordinate = place.coordinate
        title = place.title
        var facts = place.name.isEmpty ? [] : [place.kind.title]
        facts.append(Format.position(place.distance))
        if place.offset >= 50 {
            facts.append(String(format: L("%@ off the track"), Format.metres((place.offset / 10).rounded() * 10)))
        }
        placeText = facts.joined(separator: " · ")
        if let arrival = place.arrival {
            let time = Format.weekday(arrival, in: zone) + " " + Format.clock(arrival, in: zone)
            switch place.open {
            case true?: arrivalText = String(format: L("open on arrival %@"), time)
            case false?: arrivalText = String(format: L("closed on arrival %@"), time)
            case nil: arrivalText = String(format: L("arrival %@"), time)
            }
        }
    }

    /// Kind, position along the track and distance from it.
    private var placeText = ""
    private var arrivalText: String?

    /// What the callout shows below the name, a line each: where the place is, its opening
    /// hours rule by rule, whether it is open on arrival, and the two buttons.
    func details(adopt: NSButton, maps: NSButton) -> NSStackView {
        func label(_ text: String, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.font = .systemFont(ofSize: 12, weight: weight)
            field.textColor = color
            field.isSelectable = false
            field.preferredMaxLayoutWidth = 260
            return field
        }
        let symbol = NSImageView(
            image: NSImage(systemSymbolName: place.kind.systemImage, accessibilityDescription: nil) ?? NSImage())
        symbol.contentTintColor = place.open == false ? NSColor(white: 0.45, alpha: 1) : place.kind.nsColor
        symbol.symbolConfiguration = .init(pointSize: 12, weight: .semibold)
        let header = NSStackView(views: [symbol, label(place.title, weight: .bold)])
        header.orientation = .horizontal
        header.spacing = 5
        var rows: [NSView] = [header, label(placeText)]
        if let hours = place.hours {
            let rules = hours.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter {
                !$0.isEmpty
            }
            rows.append(label(rules.joined(separator: "\n"), weight: .semibold))
        } else {
            rows.append(label(L("No opening hours")))
        }
        if let arrivalText {
            let color: NSColor =
                place.open == true
                ? NSColor(red: 0.05, green: 0.5, blue: 0.15, alpha: 1)
                : place.open == false ? NSColor(red: 0.7, green: 0.1, blue: 0.1, alpha: 1) : .labelColor
            rows.append(label(arrivalText, weight: .semibold, color: color))
        }
        let buttons = NSStackView(views: [adopt, maps])
        buttons.orientation = .horizontal
        buttons.spacing = 8
        rows.append(buttons)
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 5
        stack.setCustomSpacing(9, after: rows[rows.count - 2])
        // The card is white on every map and in dark mode too.
        stack.appearance = NSAppearance(named: .aqua)
        return stack
    }

    /// The place in Google Maps: a search for its name around it, or the spot itself where
    /// it has no name.
    var mapsURL: URL? { GoogleMaps.url(latitude: place.latitude, longitude: place.longitude, name: place.name) }

    /// The flag's badge and text: the kind's symbol on its colour, then the name. A place
    /// that is closed when the athlete gets there has a grey badge and its name in red.
    var flag: (number: NSAttributedString, text: NSAttributedString, color: NSColor) {
        let closed = place.open == false
        let number: NSAttributedString
        let configuration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold).applying(
            .init(paletteColors: [.white]))
        if let symbol = NSImage(systemSymbolName: place.kind.systemImage, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        {
            let attachment = NSTextAttachment()
            attachment.image = symbol
            number = NSAttributedString(attachment: attachment)
        } else {
            number = NSAttributedString(string: "•", attributes: [.foregroundColor: NSColor.white])
        }
        var name = place.title
        if name.count > 24 { name = name.prefix(23).trimmingCharacters(in: .whitespaces) + "…" }
        let text = NSAttributedString(
            string: name,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: closed ? NSColor(red: 0.7, green: 0.1, blue: 0.1, alpha: 1) : NSColor.black,
            ])
        return (number, text, closed ? NSColor(white: 0.45, alpha: 1) : place.kind.nsColor)
    }
}

/// The flag of a suggestion. Clicked, the flag itself grows into a card with all there is
/// to say about the place and the two buttons; it is a flag again when it or something else
/// is clicked. MapKit's own selection is not used for it: that comes after a pause and moves
/// the view about.
private final class SupplyFlagView: MKAnnotationView {
    /// Draws the flag, or with a size the empty card of that size.
    var draw: ((NSAttributedString, NSAttributedString, NSColor, NSSize?) -> NSImage)?
    var makeButtons: (() -> (NSButton, NSButton))?
    private var card: NSView?
    private static let inset: CGFloat = 9

    private(set) var expanded = false

    func show(expanded: Bool) {
        guard let supply = annotation as? SupplyAnnotation, let draw else { return }
        self.expanded = expanded
        // At once: the flag is not to slide to its new size and place.
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer {
            CATransaction.commit()
            NSAnimationContext.endGrouping()
        }
        // The open card lies on everything else.
        zPriority = expanded ? .max : MKAnnotationViewZPriority(rawValue: Float(supply.place.rank))
        card?.removeFromSuperview()
        card = nil
        let flag = supply.flag
        if expanded, let (adopt, maps) = makeButtons?() {
            let stack = supply.details(adopt: adopt, maps: maps)
            let fitting = stack.fittingSize
            image = draw(
                flag.number, flag.text, flag.color,
                NSSize(width: fitting.width + 2 * Self.inset, height: fitting.height + 2 * Self.inset))
            // The card is the image's upper left part, above the leader line. Placed by its
            // frame: constraints to this view, whose frame MapKit sets, do not come to rest.
            let height = image?.size.height ?? fitting.height
            stack.translatesAutoresizingMaskIntoConstraints = true
            stack.autoresizingMask = []
            stack.frame = NSRect(
                x: Self.inset, y: isFlipped ? Self.inset : height - Self.inset - fitting.height,
                width: fitting.width, height: fitting.height)
            addSubview(stack)
            card = stack
        } else {
            image = draw(flag.number, flag.text, flag.color, nil)
        }
        // The corner of the image where the leader line starts sits on the place.
        if let size = image?.size { centerOffset = CGPoint(x: -(size.width / 2 - 3), y: -(size.height / 2 - 3)) }
    }
}

/// A button in a suggestion's card: to make a waypoint of the place, or to open it in Google Maps.
private final class AdoptButton: NSButton {
    var place: SupplyPlace?
    var url: URL?

    /// The mouse is not followed here: on the map a view gets it only after MapKit has waited
    /// for a second click, most of a second. The flag's own click, which does not wait,
    /// presses the button instead (Coordinator.clickedSupply).
    override func mouseDown(with event: NSEvent) {}

    /// The buttons below a view, at any depth.
    static func all(in view: NSView) -> [AdoptButton] {
        view.subviews.flatMap { ($0 as? AdoptButton).map { [$0] } ?? all(in: $0) }
    }
}

private final class KmAnnotation: MKPointAnnotation {
    let km: Int

    init(km: Int, coordinate: CLLocationCoordinate2D) {
        self.km = km
        super.init()
        self.coordinate = coordinate
    }
}

private final class DotAnnotation: MKPointAnnotation {
    enum Kind { case start, end, hover }
    let kind: Kind

    init(kind: Kind, coordinate: CLLocationCoordinate2D) {
        self.kind = kind
        super.init()
        self.coordinate = coordinate
        switch kind {
        case .start: title = L("Start")
        case .end: title = L("Finish")
        case .hover: break
        }
    }
}

/// Holds the map view, optionally larger than what is visible. MapKit renders overlays only for
/// the map view's own area and a little late, so while scrolling, the leading edge shows up
/// unrendered (black). With a margin, that edge lies outside the visible part.
final class MapContainer: NSView {
    let map = LaidOutMap()

    /// A map view that says when it has laid itself out: only then has MapKit set the part of
    /// the world that goes with a new size, and a zoom set earlier is undone.
    final class LaidOutMap: MKMapView {
        var laidOut: (() -> Void)?

        override func layout() {
            super.layout()
            laidOut?()
        }
    }

    /// How far the map view extends beyond the visible area on every side.
    var margin: CGFloat = 0 {
        didSet {
            guard margin != oldValue else { return }
            // Keeps the map's own controls (compass, zoom, scale) inside the visible part.
            map.additionalSafeAreaInsets = NSEdgeInsets(top: margin, left: margin, bottom: margin, right: margin)
            needsLayout = true
        }
    }

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        map.showsCompass = true
        map.showsScale = true
        map.showsZoomControls = true
        addSubview(map)
        map.laidOut = { [unowned self] in sizeChecked() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Whether the map keeps to whole zoom levels where its zoom is set for it: at a change of
    /// size, and where a track is fitted in. A map of tiles has pictures of whole levels only,
    /// and between two of them they are drawn larger or smaller than they are, and blurred.
    var wholeLevels = false

    /// The map points per point of the nearest whole zoom level that shows no less than scale
    /// does: a power of two, since a tile is 256 points wide and the world is 256 · 2²⁰ map
    /// points. A scale that is a whole level but for what is lost in working it out stays there.
    static func wholeLevel(showing scale: Double) -> Double {
        pow(2, (log2(scale) - 0.001).rounded(.up))
    }

    /// Zooms out to the next whole zoom level, where the map keeps to them and is between two:
    /// after something else than the track or the size has set what it shows, such as another
    /// kind of map.
    func toWholeLevel() {
        guard wholeLevels, let now = view, now.scale > 0, let camera = map.camera.copy() as? MKMapCamera else {
            return
        }
        let whole = Self.wholeLevel(showing: now.scale)
        guard abs(whole - now.scale) > now.scale * 1e-4 else { return }
        camera.centerCoordinateDistance *= whole / now.scale
        map.camera = camera
    }

    /// The zoom level of what can be seen, as a server of tiles counts it: a whole number where
    /// a tile is drawn as large as it is.
    var level: Double? { view.map { 20 - log2($0.scale) } }

    private var pendingFit: MKMapRect?
    /// Room to keep free at the left when the track is fitted in: the width of the panel that
    /// floats over the map there, while it is open.
    var leftInset: CGFloat = 0

    /// Zooms so that rect fills the visible part. Before the first layout the view has no size
    /// and MapKit cannot compute a zoom level, so the request is kept until there is one.
    func fit(_ rect: MKMapRect) {
        guard bounds.width > 0, bounds.height > 0 else {
            pendingFit = rect
            return
        }
        // The safe area insets set for the margin are already taken into account by MapKit.
        // More room at the top: a waypoint's pin stands 63 points above its place on the track.
        // A map rect is seen from straight above and with north at the top: the tilt and the
        // turn the user has given the map are put back, about the same centre and from as far.
        let pitch = map.camera.pitch
        let heading = map.camera.heading
        map.setVisibleMapRect(
            rect, edgePadding: NSEdgeInsets(top: 85, left: 50 + leftInset, bottom: 50, right: 50),
            animated: false)
        if pitch != 0 || heading != 0, let camera = map.camera.copy() as? MKMapCamera {
            camera.pitch = pitch
            camera.heading = heading
            map.camera = camera
        }
        toWholeLevel()
        fitted = view
    }

    /// The middle and scale the last fitting gave the map: while the map is there, the user has
    /// not moved it.
    private var fitted: (center: MKMapPoint, scale: Double)?

    /// The part of the world that can be seen, where the user has moved or zoomed the map by
    /// hand; nil while the map shows what was last fitted in, the track or a part of it. A
    /// change of the window's size is no move: it is counted from what the user last chose.
    var movedTo: MKMapRect? {
        guard let shown, let now = view, now.scale > 0 else { return nil }
        if let fitted, abs(shown.scale - fitted.scale) < fitted.scale * 1e-3,
            hypot(shown.center.x - fitted.center.x, shown.center.y - fitted.center.y) < fitted.scale
        {
            return nil
        }
        let wide = Double(bounds.width) * now.scale
        let high = Double(bounds.height) * now.scale
        return MKMapRect(x: now.center.x - wide / 2, y: now.center.y - high / 2, width: wide, height: high)
    }

    /// Zooms so that rect fills the visible part to its edges, as far as its shape allows: what
    /// another map shows, for a picture of it.
    func show(_ rect: MKMapRect) {
        map.setVisibleMapRect(rect, edgePadding: NSEdgeInsets(), animated: false)
    }

    /// The map of the window the view is in, if it has one.
    static func find(in view: NSView) -> MapContainer? {
        if let container = view as? MapContainer { return container }
        return view.subviews.lazy.compactMap(find).first
    }

    /// What the map showed when the user last moved or zoomed it, or a track was fitted in: its
    /// middle, its map points per point, and the size of the visible part then. Made larger or
    /// smaller, the map shows this part again, as large as fits.
    private var shown: (center: MKMapPoint, scale: Double, size: CGSize)?
    /// The middle and scale the last change of size gave the map: when the map reports it, it is
    /// not something the user chose.
    private var resized: (center: MKMapPoint, scale: Double)?
    /// The size of the visible part the last time the map was laid out.
    private var size = CGSize.zero
    /// While keepShown sets the camera: MapKit may report the change at once.
    private var keeping = false

    /// The middle of what can be seen of the map, and its map points per point. The map is asked
    /// where places of the container are in the world: a map of tiles reaches beyond the
    /// container by the margin on every side, and what MapKit calls its visible part is what is
    /// inside the margin, not all of the map view, so the size of the map view says nothing.
    private var view: (center: MKMapPoint, scale: Double)? {
        guard bounds.width > 0, map.bounds.width > 0 else { return nil }
        func place(_ x: CGFloat) -> MKMapPoint {
            MKMapPoint(map.convert(CGPoint(x: x, y: bounds.midY), toCoordinateFrom: self))
        }
        // Half the width around the middle: on a tilted map the scale there, and less of the
        // world than all of the width where the map shows much of it.
        let left = place(bounds.midX - bounds.width / 4)
        let right = place(bounds.midX + bounds.width / 4)
        var across = right.x - left.x
        // Over the 180th meridian the map points start again.
        if abs(across) > MKMapSize.world.width / 2 {
            across -= across.sign == .minus ? -MKMapSize.world.width : MKMapSize.world.width
        }
        return (place(bounds.midX), hypot(across, right.y - left.y) / Double(bounds.width / 2))
    }

    override func layout() {
        super.layout()
        map.frame = bounds.insetBy(dx: -margin, dy: -margin)
        if let rect = pendingFit, bounds.width > 0, bounds.height > 0 {
            pendingFit = nil
            fit(rect)
        }
    }

    /// Called by the map's delegate when the part it shows has changed and come to rest. What
    /// the user moved or zoomed to, or what was fitted in, is what the map keeps from then on;
    /// not what a change of size did, which is reported while the size is not yet the one
    /// laid out, or is what keepShown set.
    func regionChanged() {
        guard !keeping, bounds.size == size, size.width > 0, size.height > 0, let now = view, now.scale > 0 else {
            return
        }
        if let done = resized, abs(done.scale - now.scale) < done.scale * 1e-3,
            done.center.distance(to: now.center) < now.scale * 0.5
        {
            return
        }
        resized = nil
        shown = (now.center, now.scale, size)
    }

    /// After the map has laid itself out: whether the visible part has another size than the
    /// last time.
    private func sizeChecked() {
        guard bounds.width > 0, bounds.height > 0, bounds.size != size else { return }
        let old = size
        size = bounds.size
        if old.width > 0, old.height > 0 {
            keepShown(at: old)
        } else if let now = view, now.scale > 0 {
            // The first size: what the map shows now, the track fitted in, is what it keeps.
            shown = (now.center, now.scale, size)
        }
    }
    /// Zooms so that the part of the world the map showed before its size changed fills the
    /// new size as far as it fits: a window made larger shows the track larger, not more of the
    /// land around it. Counted from what the user last chose, so that the map comes back to it
    /// when the size does, however many sizes lay in between.
    private func keepShown(at old: CGSize) {
        guard let now = view, now.scale > 0, let camera = map.camera.copy() as? MKMapCamera else { return }
        // What MapKit made of the new size is not what the user chose; with a margin it is
        // neither the old scale nor the old part.
        guard let shown else { return }
        var scale = shown.scale * max(shown.size.width / size.width, shown.size.height / size.height)
        if wholeLevels { scale = Self.wholeLevel(showing: scale) }
        // The camera keeps the tilt and the turn the user gave the map; its distance is in
        // proportion to the scale.
        camera.centerCoordinate = shown.center.coordinate
        camera.centerCoordinateDistance *= scale / now.scale
        keeping = true
        map.camera = camera
        keeping = false
        resized = view
    }
}

extension MapContainer {
    /// Whether the map still has something to load or to draw.
    var isDrawing: Bool { (map.delegate as? TrackMapView.Coordinator)?.isDrawing ?? false }

    /// How often MapKit has drawn its map to the end.
    var renderings: Int { (map.delegate as? TrackMapView.Coordinator)?.renderings ?? 0 }

    /// Puts the markers of the kilometres and the labels where the part the map shows now wants
    /// them, as the map does by itself when it has come to rest: a map that is in no window on
    /// the screen is not always told so.
    func settle() { (map.delegate as? TrackMapView.Coordinator)?.settle(on: map) }

    /// A picture of the part of the map that can be seen, with the pixels of the screen it is on,
    /// and in its corner whose map it is. The map view draws the map and the track into it; what
    /// stands on the map as a view of its own (flags, markers, dots) it leaves out, so each of
    /// these is drawn where it is, the lower ones first. The map's controls are not in it.
    func picture(credit: String) -> NSBitmapImageRep? {
        let visible = map.convert(bounds, from: self)
        guard visible.width >= 1, visible.height >= 1,
            let picture = map.bitmapImageRepForCachingDisplay(in: visible)
        else { return nil }
        map.cacheDisplay(in: visible, to: picture)
        guard let context = NSGraphicsContext(bitmapImageRep: picture) else { return picture }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        defer { NSGraphicsContext.restoreGraphicsState() }

        // The picture has its origin at the bottom left, the map at the top left.
        func placed(_ frame: NSRect) -> NSRect {
            var rect = frame.offsetBy(dx: -visible.minX, dy: -visible.minY)
            if map.isFlipped { rect.origin.y = visible.height - rect.maxY }
            return rect
        }
        let views = map.annotations.compactMap { map.view(for: $0) }.filter { !$0.isHidden && $0.alphaValue > 0 }
        let order = views.first?.superview?.subviews ?? []
        func rank(_ view: NSView) -> Int { order.firstIndex { $0 === view } ?? 0 }
        for view in views.sorted(by: { rank($0) < rank($1) }) {
            let frame = view.convert(view.bounds, to: map)
            guard frame.intersects(visible), frame.width >= 1, frame.height >= 1,
                let part = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { continue }
            // Such a bitmap comes as it is in memory: what the view does not draw on has to be clear.
            if let data = part.bitmapData { memset(data, 0, part.bytesPerRow * part.pixelsHigh) }
            view.cacheDisplay(in: view.bounds, to: part)
            part.draw(
                in: placed(frame), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
        }

        // The window says whose map it is beside the map; a picture that goes elsewhere says it itself.
        let text = NSAttributedString(
            string: credit, attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.white])
        let size = text.size()
        let box = NSRect(x: visible.width - size.width - 14, y: 6, width: size.width + 8, height: size.height + 4)
        NSColor.black.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        text.draw(at: NSPoint(x: box.minX + 4, y: box.minY + 2))
        return picture
    }
}

struct TrackMapView: NSViewRepresentable {
    /// Extra map rendered off screen on every side for tile maps, in points (two tiles).
    private static let tileMargin: CGFloat = 512

    let track: GPXTrack
    /// Changes when a new file was loaded; the map then zooms to the whole track.
    let loadCount: Int
    /// Changes when the map is to go back to the part of the track that is shown.
    var fitCount = 0
    let kind: MapKind
    /// Whether Apple's maps have their relief and can be tilted. A Quick Look preview shows them
    /// flat, without the control for tilting.
    var relief = true
    /// Kilometres or miles for the markers along the track, metres or feet on the climbs' labels.
    var units = Units.metric
    /// The time zone of the track: the cut-offs on the waypoints' markers are times of day there.
    var timeZone = TimeZone.current
    /// Whether the climbs and descents on the track line have the colours of their gradient.
    let colorByGrade: Bool
    /// The track in parts of one gradient colour each; used when colorByGrade is set.
    let gradeSpans: [ViewerModel.GradeSpan]
    /// The surface along the track; when not empty, the line shows it, and the gradient lies on it.
    let surfaceSpans: [SurfaceSpan]
    var darkSpans: [DarkSpan] = []
    var nightShade = ElevationPanel.defaultNightShade
    /// The climbs and descents to label on the map; empty to show none.
    let climbs: [Climb]
    /// The waypoints to show on the map; empty to show none.
    let waypoints: [Waypoint]
    /// Changes whenever the waypoints do.
    let waypointVersion: Int
    /// The number of the stage each waypoint ends, by its id (ViewerModel.stageNumbers).
    var stageNumbers: [Int: Int] = [:]
    /// When the finish closes, for its label; nil without a time limit.
    var finishCutoff: String?
    /// Id of the waypoint that is being edited; its marker is drawn as the active one.
    let activeWaypoint: Int?
    /// Id of the waypoint under the mouse in the list or the profile; its marker is drawn as active too.
    let hoveredWaypoint: Int?
    let showKmMarkers: Bool
    /// The part of the track to show, in metres from the start; nil for all of it.
    let zoom: ClosedRange<Double>?
    let hoverIndex: Int?
    /// Width of the track's line in points.
    let lineWidth: CGFloat
    /// The part of the track to set off: the climb or descent whose label is under the mouse.
    let highlight: ClosedRange<Double>?
    /// Called with the climb's or descent's key when the mouse comes over its label, and
    /// with nil when it leaves.
    let onHoverClimb: (String?) -> Void
    /// The mouse came onto a waypoint's marker (with the marker's frame in this view, from
    /// its top left) or left it (nil).
    let onHoverWaypoint: (Int, CGRect?) -> Void
    /// Called with the climb's or descent's key when its label is clicked.
    let onSelectClimb: (String) -> Void
    /// Called with the key or the id when a climb's label or a waypoint is double-clicked.
    let onZoomClimb: (String) -> Void
    let onZoomWaypoint: (Int) -> Void
    /// Called with the waypoint's id when its marker is clicked.
    let onSelectWaypoint: (Int) -> Void
    /// Called when the user picked a kind of waypoint from the map's context menu.
    let onAddWaypoint: (CLLocationCoordinate2D, WaypointKind) -> Void
    /// Called when a waypoint's marker was dragged to a new place.
    let onMoveWaypoint: (Int, CLLocationCoordinate2D) -> Void
    /// The menu of a right click on a waypoint's symbol: that of WaypointMenu.
    var waypointMenu: (Int) -> NSMenu? = { _ in nil }
    /// The menu of a right click on the flag of a climb or descent, by its key: that of ClimbMenu.
    var climbMenu: (String) -> NSMenu? = { _ in nil }
    /// The width of the panel that floats over the map at the left, 0 while it is closed.
    var panelInset: CGFloat = 0
    /// Suggested places for supply, see SupplyPlace.
    var supply: [SupplyPlace] = []
    var onAdoptSupply: (SupplyPlace) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MapContainer {
        let container = MapContainer()
        let map = container.map
        map.delegate = context.coordinator
        let click = NSClickGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.secondaryClick(_:)))
        click.buttonMask = 0x2
        map.addGestureRecognizer(click)
        // A double click on a label zooms to what it stands for. It sits on the map, not on the
        // label: the map's own double click, which zooms in a step, would win over one there.
        let twice = NSClickGestureRecognizer(
            target: context.coordinator, action: #selector(Coordinator.doubleClick(_:)))
        twice.numberOfClicksRequired = 2
        twice.delaysPrimaryMouseButtonEvents = false
        twice.delegate = context.coordinator
        map.addGestureRecognizer(twice)
        context.coordinator.labelDoubleClick = twice
        context.coordinator.watchCompass(of: map)
        return container
    }

    func updateNSView(_ container: MapContainer, context: Context) {
        // Only the map of a window keeps to whole levels: a picture of the route has its own
        // map, which shows what it is asked to.
        let tiles = kind.tileSource != nil
        let switched = container.wholeLevels != tiles
        container.wholeLevels = tiles
        update(container, state: context.coordinator)
        // After the update, which lays out the margin of a map of tiles.
        if switched { container.toWholeLevel() }
    }

    /// Brings the map up to date with what this view says, changing only what differs from what
    /// is on it (state). Apart from updateNSView, the tests call it: with a map that is in no window.
    func update(_ container: MapContainer, state: Coordinator) {
        let map = container.map
        // Only for the next fitting: opening or closing the panel does not move the map.
        container.leftInset = panelInset
        if state.kind != kind || state.relief != relief {
            state.kind = kind
            state.relief = relief
            apply(kind, to: map, state: state)
            // Apple's own maps keep their logo and legal link visible, so no margin there.
            container.margin = kind.tileSource == nil ? 0 : Self.tileMargin
            container.layoutSubtreeIfNeeded()
        }
        let newTrack = state.loadCount != loadCount
        if newTrack {
            state.loadCount = loadCount
            showTrack(in: container, state: state)
        }
        let surfaceKey =
            surfaceSpans.count * 100_003
            + Int(
                surfaceSpans.reduce(0) { $0 + $1.range.lowerBound * Double($1.kind.rawValue + 1) }.truncatingRemainder(
                    dividingBy: 1e9))
        let gradeKey =
            colorByGrade
            ? gradeSpans.reduce(gradeSpans.count) { ($0 &* 31 &+ $1.band &+ Int($1.range.upperBound)) % 1_000_000_007 }
            : 0
        let colors = TrackColors.entry(for: kind)
        let widthChanged = state.lineWidth != lineWidth
        state.lineWidth = lineWidth
        if newTrack || widthChanged || state.colors != colors || state.colorByGrade != colorByGrade
            || state.surfaceKey != surfaceKey || state.gradeKey != gradeKey
        {
            state.colors = colors
            state.gradeKey = gradeKey
            state.surfaceKey = surfaceKey
            state.colorByGrade = colorByGrade
            drawTrack(on: map, state: state, colors: colors)
        }
        state.track = track
        state.onSelectClimb = onSelectClimb
        state.onZoomClimb = onZoomClimb
        state.onHoverClimb = onHoverClimb
        state.onHoverWaypoint = onHoverWaypoint
        state.onZoomWaypoint = onZoomWaypoint
        state.onSelectWaypoint = onSelectWaypoint
        state.onAddWaypoint = onAddWaypoint
        state.onMoveWaypoint = onMoveWaypoint
        state.waypointMenu = waypointMenu
        state.climbMenu = climbMenu
        state.onAdoptSupply = onAdoptSupply
        if newTrack || state.supplyKey != supply {
            state.supplyKey = supply
            // Only what has gone is taken off and only what is new is put on: the flags that
            // stay are not drawn again, which would make all of them flicker.
            var kept: [Int64: SupplyAnnotation] = [:]
            if !newTrack {
                for annotation in state.supplyAnnotations { kept[annotation.place.id] = annotation }
            }
            var added: [SupplyAnnotation] = []
            state.supplyAnnotations = supply.map { place in
                if let same = kept[place.id], same.place == place {
                    kept[place.id] = nil
                    return same
                }
                let annotation = SupplyAnnotation(place, zone: timeZone)
                added.append(annotation)
                return annotation
            }
            if !newTrack { map.removeAnnotations(Array(kept.values)) }
            map.addAnnotations(added)
        }

        // A climb taken several times gets one label, at its first time.
        let climbs = climbs.filter { $0.sameAs == nil }
        // The labels carry the height gained, in metres or feet.
        let climbKey =
            climbs.flatMap { [$0.startDistance, $0.endDistance, Double($0.groupLabel?.count ?? 0)] } + [
                units == .metric ? 0.0 : 1.0,
                // The colour of a label's badge is from the scale of the sport.
                climbs.first?.onFoot == true ? 1.0 : 0.0,
            ]
        if newTrack || state.climbKey != climbKey {
            state.climbKey = climbKey
            map.removeAnnotations(state.climbAnnotations)
            // A label that goes while the mouse is over it never says that the mouse left.
            if highlight != nil { DispatchQueue.main.async { onHoverClimb(nil) } }
            state.climbAnnotations = climbs.map {
                ClimbAnnotation(climb: $0, coordinate: track.coordinate(at: ($0.startDistance + $0.endDistance) / 2))
            }
            map.addAnnotations(state.climbAnnotations)
            state.layoutClimbLabels(on: map)
        }
        let waypointKey = waypoints.isEmpty ? -1 : waypointVersion
        if state.activeWaypoint != activeWaypoint || state.hoveredWaypoint != hoveredWaypoint {
            // Only the markers that change are redrawn: touching all of them flickers.
            let changed = [state.activeWaypoint, activeWaypoint, state.hoveredWaypoint, hoveredWaypoint]
            state.activeWaypoint = activeWaypoint
            state.hoveredWaypoint = hoveredWaypoint
            for annotation in state.waypointAnnotations where changed.contains(annotation.id) {
                if let view = map.view(for: annotation) { state.style(view, for: annotation) }
            }
        }
        if newTrack || state.waypointKey != waypointKey {
            state.waypointKey = waypointKey
            // Only the markers that changed are taken off and put on: replacing all of them flickers.
            var old = Dictionary(
                state.waypointAnnotations.map { ($0.signature, $0) }, uniquingKeysWith: { first, _ in first })
            var all: [WaypointAnnotation] = []
            var added: [WaypointAnnotation] = []
            for annotation in waypoints.map({ WaypointAnnotation($0, zone: timeZone, stage: stageNumbers[$0.id]) }) {
                if let same = old.removeValue(forKey: annotation.signature) {
                    all.append(same)
                } else {
                    all.append(annotation)
                    added.append(annotation)
                }
            }
            let gone = state.waypointAnnotations.filter { annotation in !all.contains { $0 === annotation } }
            state.waypointAnnotations = all
            if !gone.isEmpty || !added.isEmpty {
                map.removeAnnotations(gone)
                map.addAnnotations(added)
                state.layoutClimbLabels(on: map)
            }
        }
        // Turning the track around moves everything placed by distance from the start.
        let turned = !newTrack && state.ends != Self.ends(of: track)
        if newTrack || turned || widthChanged || state.darkSpans != darkSpans || state.nightShade != nightShade {
            updateDarkBands(on: map, state: state, reset: newTrack || turned)
        }
        if turned { putEnds(on: container.map, state: state) }
        if newTrack || turned || state.finishCutoff != finishCutoff {
            state.finishCutoff = finishCutoff
            // The same labels, drawn again with the new text.
            for end in state.endAnnotations {
                end.cutoff = finishCutoff
                end.drawn = -1
            }
            state.layoutClimbLabels(on: map)
        }
        if newTrack || turned || state.showKm != showKmMarkers || state.units != units {
            state.showKm = showKmMarkers
            state.units = units
            state.kmInterval = nil
            state.updateKmMarkers(on: map)
        }
        if !newTrack, state.zoom != zoom || state.fitCount != fitCount {
            let coordinates = zoom.map(track.coordinates(in:)) ?? track.points.map(\.coordinate)
            let rect = coordinates.reduce(MKMapRect.null) {
                $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 0, height: 0)))
            }
            if !rect.isNull { container.fit(rect) }
        }
        state.zoom = zoom
        state.fitCount = fitCount
        updateHover(on: map, state: state)
        if newTrack || widthChanged || state.highlight != highlight {
            state.highlight = highlight
            // A band under the track, in a colour that stands out.
            state.highlightLines =
                highlight.map { highlight in
                    track.lines(in: highlight).map {
                        SideLine.Line(points: $0.map(MKMapPoint.init), color: SideLine.signal)
                    }
                } ?? []
            state.layoutSideLines(on: map)
        }
    }

    private func apply(_ kind: MapKind, to map: MKMapView, state: Coordinator) {
        if let old = state.tileOverlay {
            map.removeOverlay(old)
            state.tileOverlay = nil
        }
        switch kind {
        case .dark: map.appearance = NSAppearance(named: .darkAqua)
        case .light: map.appearance = NSAppearance(named: .aqua)
        default: map.appearance = nil
        }
        let elevation: MKMapConfiguration.ElevationStyle = relief ? .realistic : .flat
        switch kind {
        case .dark, .light:
            if !(map.preferredConfiguration is MKStandardMapConfiguration)
                || map.preferredConfiguration.elevationStyle != elevation
            {
                map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: elevation)
            }
        case .satellite: map.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: elevation)
        // With the relief, MapKit lays the track onto the ground as a picture and stretches that
        // with the zoom, so that the line is broad and blurred when zoomed out. Both satellite
        // pictures have this fault and keep their relief all the same: flat, the plain one does
        // not zoom at all, and the hybrid one cannot be tilted (its control is there and dead).
        case .hybrid: map.preferredConfiguration = MKHybridMapConfiguration(elevationStyle: elevation)
        case .osm, .cyclosm: map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat)
        }
        // Tilting, with MapKit's own control for it, where the map has a relief to look at:
        // on Apple's maps, unless they are drawn flat.
        let tilts = relief && kind.tileSource == nil
        map.showsPitchControl = tilts
        map.isPitchEnabled = tilts
        if !tilts, map.camera.pitch != 0, let camera = map.camera.copy() as? MKMapCamera {
            camera.pitch = 0
            map.camera = camera
        }
        if let source = kind.tileSource {
            let overlay = TileOverlay(source: source)
            map.insertOverlay(overlay, at: 0, level: .aboveLabels)
            state.tileOverlay = overlay
            // Tile servers have no imagery beyond their maximum zoom; stop before the map goes blank.
            map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 500)
        } else {
            map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 0)
        }
    }

    /// Start and finish markers and the zoom for a newly loaded track.
    private func showTrack(in container: MapContainer, state: Coordinator) {
        let map = container.map
        map.removeAnnotations(map.annotations)
        state.hover = nil
        state.climbAnnotations = []
        state.waypointAnnotations = []
        state.kmAnnotations = []
        state.endAnnotations = []
        state.endDots = []
        putEnds(on: map, state: state)
        let bounds = track.segments.reduce(MKMapRect.null) {
            $0.union(MKPolyline(coordinates: $1, count: $1.count).boundingMapRect)
        }
        if !bounds.isNull { container.fit(bounds) }
    }

    /// The flags and dots of start and finish. A track turned round has them the other way.
    private func putEnds(on map: MKMapView, state: Coordinator) {
        map.removeAnnotations(state.endAnnotations + state.endDots)
        state.endAnnotations = []
        state.endDots = []
        state.ends = Self.ends(of: track)
        guard let first = track.points.first, let last = track.points.last else { return }
        state.endAnnotations = [
            EndAnnotation(isStart: true, coordinate: first.coordinate),
            EndAnnotation(isStart: false, coordinate: last.coordinate),
        ]
        state.endDots = [
            DotAnnotation(kind: .end, coordinate: last.coordinate),
            DotAnnotation(kind: .start, coordinate: first.coordinate),
        ]
        map.addAnnotations(state.endAnnotations)
        map.addAnnotations(state.endDots)
    }

    private static func ends(of track: GPXTrack) -> [Double] {
        [track.points.first, track.points.last].flatMap {
            [$0?.coordinate.latitude ?? .nan, $0?.coordinate.longitude ?? .nan]
        }
    }

    /// A part of the track as lines that reach exactly to the part's ends, so that
    /// neighbouring parts join; one for each segment, none across a gap between them.
    private func lines(for range: ClosedRange<Double>) -> [MKPolyline] {
        track.lines(in: range).map { MKPolyline(coordinates: $0, count: $0.count) }
    }

    /// A stop can move one night without changing the earlier ones. Keep each span on the map
    /// until its distance or the track itself changes.
    private func updateDarkBands(on map: MKMapView, state: Coordinator, reset: Bool) {
        state.darkSpans = darkSpans
        state.nightShade = nightShade
        let keep = reset ? [] : Set(darkSpans)
        for (span, band) in state.darkBands where !keep.contains(span) {
            map.removeOverlay(band)
            state.lineStyles[ObjectIdentifier(band)] = nil
            state.darkBands[span] = nil
        }
        guard let above = state.sideOverlays.first ?? state.polylines.first else { return }
        let width = lineWidth + SideLine.extraWidth
        for span in darkSpans {
            let color = NSColor(span.color(nightShade: nightShade))
            if let band = state.darkBands[span] {
                let id = ObjectIdentifier(band)
                guard state.lineStyles[id]?.width != width || state.lineStyles[id]?.color != color else { continue }
                state.lineStyles[id] = (color, width)
                if let renderer = map.renderer(for: band) as? MKMultiPolylineRenderer {
                    renderer.strokeColor = color
                    renderer.lineWidth = width
                    renderer.setNeedsDisplay()
                }
            } else {
                let pieces = lines(for: span.range)
                guard !pieces.isEmpty else { continue }
                let band = MKMultiPolyline(pieces)
                state.darkBands[span] = band
                state.lineStyles[ObjectIdentifier(band)] = (color, width)
                map.insertOverlay(band, below: above)
            }
        }
    }

    /// The track line itself: in the colours of its surface, with the gradient of the climbs and
    /// descents on it, in either of the two alone, or plain red.
    private func drawTrack(on map: MKMapView, state: Coordinator, colors: TrackColors.Entry) {
        map.removeOverlays(state.polylines)
        for line in state.polylines { state.lineStyles[ObjectIdentifier(line)] = nil }

        // A dark casing under the whole track keeps light colours readable on any map.
        let casing = MKMultiPolyline(track.segments.map { MKPolyline(coordinates: $0, count: $0.count) })
        state.lineStyles[ObjectIdentifier(casing)] = (NSColor.black.withAlphaComponent(0.55), lineWidth + 3)
        state.polylines = [casing]
        let graded = colorByGrade && !gradeSpans.isEmpty
        if !surfaceSpans.isEmpty {
            // One overlay per surface, asphalt first, so that what differs from it lies on top.
            let byKind = Dictionary(grouping: surfaceSpans) { $0.kind }
            for surface in byKind.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
                let overlay = MKMultiPolyline(byKind[surface]!.flatMap { lines(for: $0.range) })
                state.lineStyles[ObjectIdentifier(overlay)] = (NSColor(surface.color), lineWidth)
                state.polylines.append(overlay)
            }
        } else if !graded {
            let line = MKMultiPolyline(track.segments.map { MKPolyline(coordinates: $0, count: $0.count) })
            state.lineStyles[ObjectIdentifier(line)] = (
                NSColor(Color(hex: colors.plain)), lineWidth
            )
            state.polylines.append(line)
        }
        if graded {
            // One overlay per gradient band, descents first, so climbs lie on top. They lie on
            // the surface too: there, what is no climb or descent is not drawn over in the
            // neutral colour, so that the surface shows between them.
            let byBand = Dictionary(grouping: gradeSpans) { $0.band }
            for band in byBand.keys.sorted() where surfaceSpans.isEmpty || GradePalette.all.indices.contains(band) {
                let overlay = MKMultiPolyline(byBand[band]!.flatMap { lines(for: $0.range) })
                state.lineStyles[ObjectIdentifier(overlay)] = (
                    GradePalette.all.indices.contains(band)
                        ? NSColor(GradePalette.all[band].color)
                        : NSColor(Color(hex: colors.flat)), lineWidth
                )
                state.polylines.append(overlay)
            }
        }
        // The gaps between segments, dashed in the plain colour of the track: the route goes on
        // there, but the file has no way for it.
        state.gapLines = nil
        let gaps = track.gaps
        if !gaps.isEmpty {
            let overlay = MKMultiPolyline(gaps.map { MKPolyline(coordinates: $0, count: $0.count) })
            state.lineStyles[ObjectIdentifier(overlay)] = (
                NSColor(Color(hex: colors.plain)), max(2, lineWidth * 0.6)
            )
            state.gapLines = overlay
            state.polylines.append(overlay)
        }
        map.addOverlays(state.polylines, level: .aboveLabels)
    }

    private func updateHover(on map: MKMapView, state: Coordinator) {
        guard let index = hoverIndex, track.points.indices.contains(index) else {
            if let hover = state.hover {
                map.removeAnnotation(hover)
                state.hover = nil
            }
            return
        }
        let coordinate = track.points[index].coordinate
        if let hover = state.hover {
            hover.coordinate = coordinate
        } else {
            let hover = DotAnnotation(kind: .hover, coordinate: coordinate)
            state.hover = hover
            map.addAnnotation(hover)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate, NSGestureRecognizerDelegate {
        var kind: MapKind?
        var relief: Bool?
        var loadCount = -1
        var colorByGrade: Bool?
        var surfaceKey = 0
        var gradeKey = 0
        var track: GPXTrack?
        var zoom: ClosedRange<Double>?
        var fitCount = 0
        var onSelectClimb: ((String) -> Void)?
        var onZoomClimb: ((String) -> Void)?
        var onHoverClimb: ((String?) -> Void)?
        var onHoverWaypoint: ((Int, CGRect?) -> Void)?
        /// The waypoint whose marker the mouse is on.
        private var markerUnderMouse: Int?
        var lineWidth: CGFloat = 0
        var colors: TrackColors.Entry?
        var highlight: ClosedRange<Double>?
        var onZoomWaypoint: ((Int) -> Void)?
        var climbKey: [Double] = []
        fileprivate var climbAnnotations: [ClimbAnnotation] = []
        var waypointKey = -1
        var onSelectWaypoint: ((Int) -> Void)?
        var onAddWaypoint: ((CLLocationCoordinate2D, WaypointKind) -> Void)?
        var onMoveWaypoint: ((Int, CLLocationCoordinate2D) -> Void)?
        var waypointMenu: ((Int) -> NSMenu?)?
        var climbMenu: ((String) -> NSMenu?)?
        private var menuCoordinate: CLLocationCoordinate2D?

        /// The place on the track if the coordinate is within 25 points of the line on screen,
        /// else the coordinate itself.
        private func snapped(_ place: CLLocationCoordinate2D, on map: MKMapView) -> CLLocationCoordinate2D {
            guard let track, let hit = GPXLoader.nearest(to: place, in: track.points) else { return place }
            let onTrack = track.points[hit.index].coordinate
            let here = map.convert(place, toPointTo: map)
            let there = map.convert(onTrack, toPointTo: map)
            return hypot(there.x - here.x, there.y - here.y) <= 25 ? onTrack : place
        }

        /// The drag that moves the marker of the waypoint that is being edited. A recognizer of
        /// our own: it begins with the first movement of the mouse, where MapKit's dragging
        /// wants the marker selected and held first.
        private final class WaypointDrag: NSPanGestureRecognizer {}

        /// Where the waypoint was when the drag began, and where on the marker the mouse took it.
        private var dragStart: (coordinate: CLLocationCoordinate2D, offset: CGPoint)?

        private func addDrag(to view: MKAnnotationView) {
            let drag = WaypointDrag(target: self, action: #selector(draggedWaypoint(_:)))
            drag.delegate = self
            // Keeps the mouse from the map below, which would be moved along.
            drag.delaysPrimaryMouseButtonEvents = true
            view.addGestureRecognizer(drag)
        }

        @objc private func draggedWaypoint(_ drag: NSPanGestureRecognizer) {
            guard let view = drag.view as? MKAnnotationView, let waypoint = view.annotation as? WaypointAnnotation
            else { return }
            var above = view.superview
            while let candidate = above, !(candidate is MKMapView) { above = candidate.superview }
            guard let map = above as? MKMapView else { return }
            let location = drag.location(in: map)
            switch drag.state {
            case .began:
                let place = map.convert(waypoint.coordinate, toPointTo: map)
                dragStart = (waypoint.coordinate, CGPoint(x: location.x - place.x, y: location.y - place.y))
            case .changed:
                guard let start = dragStart else { return }
                waypoint.coordinate = map.convert(
                    CGPoint(x: location.x - start.offset.x, y: location.y - start.offset.y), toCoordinateFrom: map)
            case .ended:
                guard dragStart != nil else { return }
                dragStart = nil
                onMoveWaypoint?(waypoint.id, snapped(waypoint.coordinate, on: map))
            case .cancelled, .failed:
                if let start = dragStart { waypoint.coordinate = start.coordinate }
                dragStart = nil
            default:
                break
            }
        }
        fileprivate var waypointAnnotations: [WaypointAnnotation] = []
        var activeWaypoint: Int?
        var hoveredWaypoint: Int?

        /// The marker's picture: the active look for the waypoint that is being edited.
        fileprivate func style(_ view: MKAnnotationView, for waypoint: WaypointAnnotation) {
            let image =
                waypoint.id == activeWaypoint || waypoint.id == hoveredWaypoint ? waypoint.activePill : waypoint.pill
            if view.image !== image { view.image = image }
            // The dot at the end of the line lies on the place.
            let offset = CGPoint(x: 0, y: -image.size.height / 2 + 3)
            if view.centerOffset != offset { view.centerOffset = offset }
            // In front of plain markers nearby, which would cut through its text. A marker that
            // stands higher is behind the lower ones, which its line passes.
            let priority = Float(600 - waypoint.level)
            if view.zPriority.rawValue != priority { view.zPriority = .init(rawValue: priority) }
        }

        /// Lifts a waypoint's marker above those its pill would lie on: each takes the lowest of
        /// three heights that is free, in the order of the track. One that finds none stays at the
        /// bottom, on the others. The heights depend on the zoom alone, so moving the map changes none.
        func layoutWaypointMarkers(on map: MKMapView) {
            var taken: [CGRect] = []
            for marker in waypointAnnotations {
                let point = map.convert(marker.coordinate, toPointTo: map)
                let width = marker.pill.size.width
                func body(_ level: Int) -> CGRect {
                    let stem = WaypointAnnotation.stem + CGFloat(level) * WaypointAnnotation.step
                    let height = WaypointAnnotation.pillHeight
                    return CGRect(
                        x: point.x - width / 2, y: map.isFlipped ? point.y - stem - height : point.y + stem,
                        width: width, height: height)
                }
                let level =
                    (0...WaypointAnnotation.highest).first { level in
                        !taken.contains { $0.intersects(body(level)) }
                    } ?? 0
                taken.append(body(level))
                guard marker.level != level else { continue }
                marker.level = level
                if let view = map.view(for: marker) { style(view, for: marker) }
            }
        }
        var showKm = false
        var units = Units.metric
        /// Kilometres, or miles, between two markers at the current zoom; nil when none are shown.
        var kmInterval: Int?
        fileprivate var kmAnnotations: [KmAnnotation] = []
        /// Start, then finish.
        fileprivate var endAnnotations: [EndAnnotation] = []
        fileprivate var endDots: [DotAnnotation] = []
        /// Where start and finish are: the same track turned round has them swapped.
        var ends: [Double] = []
        var finishCutoff: String?

        /// Puts a marker every few kilometres or miles, as many as fit without crowding at this zoom.
        func updateKmMarkers(on map: MKMapView) {
            guard showKm, let track, map.bounds.width > 0 else {
                map.removeAnnotations(kmAnnotations)
                kmAnnotations = []
                kmInterval = nil
                return
            }
            let metresPerPoint =
                MKMetersPerMapPointAtLatitude(map.centerCoordinate.latitude)
                * map.visibleMapRect.width / Double(map.bounds.width)
            let unit = units.distance
            let interval =
                [1, 2, 5, 10, 20, 50, 100, 200, 500].first { Double($0) * unit / metresPerPoint >= 80 } ?? 1000
            guard interval != kmInterval else { return }
            kmInterval = interval
            map.removeAnnotations(kmAnnotations)
            kmAnnotations = stride(from: interval, to: Int(track.totalDistance / unit) + 1, by: interval)
                .filter { Double($0) * unit < track.totalDistance }
                .map { KmAnnotation(km: $0, coordinate: track.coordinate(at: Double($0) * unit)) }
            map.addAnnotations(kmAnnotations)
        }

        /// Decides which climb labels are shown and on which side of the track. The hardest
        /// climb is placed first and every further one takes the first of four positions that
        /// is free, so a harder climb never loses its label to an easier one. MapKit's own
        /// collision handling gives no such guarantee.
        func layoutClimbLabels(on map: MKMapView) {
            layoutWaypointMarkers(on: map)
            var taken: [CGRect] = []
            /// Finds the label a place that is still free, trying the four sides of its point.
            func place(_ annotation: LabelAnnotation, size: NSSize, lead: CGFloat = Self.calloutLead) -> Bool {
                let point = map.convert(annotation.coordinate, toPointTo: map)
                let box = CGSize(width: size.width - lead - 1, height: size.height - lead - 1)
                for (right, up) in [(true, true), (false, true), (true, false), (false, false)] {
                    let x = right ? point.x + lead - 3 : point.x - lead + 3 - box.width
                    // "Up" on screen is towards smaller y in a flipped view.
                    let above = up != map.isFlipped
                    let y = above ? point.y + lead - 3 : point.y - lead + 3 - box.height
                    let rect = CGRect(x: x, y: y, width: box.width, height: box.height)
                    if !taken.contains(where: { $0.insetBy(dx: -4, dy: -4).intersects(rect) }) {
                        taken.append(rect)
                        annotation.right = right
                        annotation.up = up
                        return true
                    }
                }
                return false
            }

            // Start and finish first: they are always shown. Too close together on screen for
            // two labels, they share one.
            if endAnnotations.count == 2 {
                let start = endAnnotations[0]
                let end = endAnnotations[1]
                let a = map.convert(start.coordinate, toPointTo: map)
                let b = map.convert(end.coordinate, toPointTo: map)
                start.merged = false
                var separate = hypot(a.x - b.x, a.y - b.y) >= 30
                if separate {
                    _ = place(start, size: Self.calloutSize(for: start))
                    separate = place(end, size: Self.calloutSize(for: end))
                }
                if !separate {
                    taken.removeAll()
                    start.merged = true
                    _ = place(start, size: Self.calloutSize(for: start))
                }
                end.crowdedOut = !separate
                for annotation in endAnnotations {
                    if let view = map.view(for: annotation) { Self.apply(annotation, to: view) }
                }
            }

            // Labels keep clear of the waypoint markers, which stand above their points.
            for marker in waypointAnnotations {
                let point = map.convert(marker.coordinate, toPointTo: map)
                let size = marker.pill.size
                taken.append(
                    CGRect(
                        x: point.x - size.width / 2, y: map.isFlipped ? point.y - size.height : point.y,
                        width: size.width, height: size.height))
            }

            for annotation in climbAnnotations.sorted(by: { $0.strength > $1.strength }) {
                // Measuring the text takes time, and the size never changes.
                let size = annotation.size ?? Self.calloutSize(for: annotation.climb)
                annotation.size = size
                annotation.crowdedOut = !place(annotation, size: size)
                if let view = map.view(for: annotation) { Self.apply(annotation, to: view) }
            }
        }

        private static func apply(_ annotation: LabelAnnotation, to view: MKAnnotationView) {
            // The map calls for this with every step of a pan or zoom. Drawing the label is
            // only needed when it changed sides; drawing all of them each time makes the map stutter.
            let drawn =
                (annotation.right ? 1 : 0) + (annotation.up ? 2 : 0)
                + ((annotation as? EndAnnotation)?.merged == true ? 4 : 0)
            if annotation.drawn == drawn, let image = annotation.drawnImage, view.image === image {
                if view.isHidden != annotation.crowdedOut { view.isHidden = annotation.crowdedOut }
                return
            }
            annotation.drawn = drawn
            let image: NSImage
            if let climb = annotation as? ClimbAnnotation {
                image = callout(for: climb.climb, right: annotation.right, up: annotation.up)
            } else if let end = annotation as? EndAnnotation {
                let (number, text, color) = endTexts(for: end)
                image = callout(number: number, text: text, color: color, right: annotation.right, up: annotation.up)
            } else {
                return
            }
            view.image = image
            annotation.drawnImage = image
            // The corner of the image where the leader line starts sits on the track.
            let dx = image.size.width / 2 - 3
            let dy = image.size.height / 2 - 3
            view.centerOffset = CGPoint(x: annotation.right ? dx : -dx, y: annotation.up ? -dy : dy)
            view.isHidden = annotation.crowdedOut
        }

        /// Right click on the map: a menu of the kinds of waypoint to put there. On a waypoint's
        /// symbol, or on the flag of a climb or descent: the menu it has everywhere, see
        /// WaypointMenu and ClimbMenu.
        @objc func secondaryClick(_ recognizer: NSClickGestureRecognizer) {
            guard let map = recognizer.view as? MKMapView, track != nil else { return }
            let point = recognizer.location(in: map)
            func isHit(_ annotation: MKAnnotation) -> Bool {
                guard let view = map.view(for: annotation), !view.isHidden else { return false }
                return view.convert(view.bounds, to: map).contains(point)
            }
            if let hit = waypointAnnotations.first(where: isHit) {
                waypointMenu?(hit.id)?.popUp(positioning: nil, at: point, in: map)
                return
            }
            if let hit = climbAnnotations.first(where: isHit) {
                climbMenu?(hit.climb.key)?.popUp(positioning: nil, at: point, in: map)
                return
            }
            // Close to the line, the waypoint goes onto the track itself.
            menuCoordinate = snapped(map.convert(point, toCoordinateFrom: map), on: map)
            let menu = NSMenu(title: L("Waypoint"))
            let heading = NSMenuItem(title: L("Add Waypoint"), action: nil, keyEquivalent: "")
            heading.isEnabled = false
            menu.addItem(heading)
            for kind in WaypointKind.allCases {
                let item = NSMenuItem(title: kind.title, action: #selector(addWaypoint(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = kind.rawValue
                item.image = NSImage(systemSymbolName: kind.systemImage, accessibilityDescription: nil)
                menu.addItem(item)
            }
            menu.popUp(positioning: nil, at: point, in: map)
        }

        @objc private func addWaypoint(_ item: NSMenuItem) {
            guard let place = menuCoordinate,
                let kind = (item.representedObject as? String).flatMap(WaypointKind.init(rawValue:))
            else { return }
            onAddWaypoint?(place, kind)
        }

        /// A click selects, a double click zooms. MapKit reports a selection only after a
        /// pause, in which it waits for a second click; these clicks are reported at once.
        private func addClicks(to view: MKAnnotationView) {
            let click = LabelClick(target: self, action: #selector(clickedLabel(_:)))
            click.delaysPrimaryMouseButtonEvents = false
            view.addGestureRecognizer(click)
            // The mouse over a climb's label sets its part of the track off.
            let hover = HoverTracker(frame: view.bounds)
            hover.autoresizingMask = [.width, .height]
            hover.changed = { [weak self, weak view] inside in
                if let waypoint = view?.annotation as? WaypointAnnotation {
                    self?.hover(waypoint, in: view, inside: inside)
                    return
                }
                guard let climb = view?.annotation as? ClimbAnnotation else { return }
                self?.onHoverClimb?(inside ? climb.climb.key : nil)
            }
            view.addSubview(hover)
        }

        /// The mouse over a waypoint's marker sets the waypoint off everywhere and shows its
        /// callout beside the marker: told with the marker's frame in the container.
        private func hover(_ waypoint: WaypointAnnotation, in view: MKAnnotationView?, inside: Bool) {
            var container: NSView? = view
            while let current = container, !(current is MapContainer) { container = current.superview }
            guard inside, let view, let container else {
                if markerUnderMouse == waypoint.id { markerUnderMouse = nil }
                onHoverWaypoint?(waypoint.id, nil)
                return
            }
            // Where markers lie on each other, every one of them is told of the mouse: it is on
            // the one in front, which is the one a click would go to.
            if let window = view.window,
                let map = sequence(first: view as NSView, next: \.superview).first(where: { $0 is MKMapView }),
                let hit = map.hitTest(
                    (map.superview ?? map).convert(window.mouseLocationOutsideOfEventStream, from: nil)),
                let front = sequence(first: hit, next: \.superview).first(where: { $0 is MKAnnotationView }),
                front !== view, (front as? MKAnnotationView)?.annotation is WaypointAnnotation
            {
                return
            }
            var frame = view.convert(view.bounds, to: container)
            if !container.isFlipped { frame.origin.y = container.bounds.height - frame.maxY }
            markerUnderMouse = waypoint.id
            onHoverWaypoint?(waypoint.id, frame)
        }

        /// The map moved: the marker is no longer where the callout was put. The next movement
        /// of the mouse over a marker shows it again.
        private func markerMoved() {
            guard let id = markerUnderMouse else { return }
            markerUnderMouse = nil
            // Not within a view update, in which the map may be moved.
            DispatchQueue.main.async { [weak self] in self?.onHoverWaypoint?(id, nil) }
        }

        /// Tells when the mouse comes over a label and leaves it; clicks pass through.
        private final class HoverTracker: NSView {
            var changed: ((Bool) -> Void)?
            private var area: NSTrackingArea?

            override func updateTrackingAreas() {
                super.updateTrackingAreas()
                if let area { removeTrackingArea(area) }
                let area = NSTrackingArea(
                    rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow], owner: self)
                addTrackingArea(area)
                self.area = area
            }

            override func hitTest(_ point: NSPoint) -> NSView? { nil }
            override func mouseEntered(with event: NSEvent) { changed?(true) }
            // After scrolling took the highlight away, a movement over the label brings it back.
            override func mouseMoved(with event: NSEvent) { changed?(true) }
            override func mouseExited(with event: NSEvent) { changed?(false) }
        }

        /// The single click on a label, told apart from MapKit's own recognizers.
        private final class LabelClick: NSClickGestureRecognizer {}

        /// The label that was clicked last and when, so that MapKit's late report of the same
        /// click is not acted on again.
        private var lastClick: (annotation: MKAnnotation, at: Date)?

        private func handledAlready(_ annotation: MKAnnotation) -> Bool {
            guard let last = lastClick else { return false }
            return last.annotation === annotation && last.at.timeIntervalSinceNow > -1
        }

        @objc private func clickedLabel(_ click: NSClickGestureRecognizer) {
            guard let annotation = (click.view as? MKAnnotationView)?.annotation else { return }
            lastClick = (annotation, Date())
            if let waypoint = annotation as? WaypointAnnotation {
                onSelectWaypoint?(waypoint.id)
            } else if let climb = annotation as? ClimbAnnotation {
                onSelectClimb?(climb.climb.key)
            }
        }

        weak var labelDoubleClick: NSGestureRecognizer?

        /// The waypoint or climb label at a place in the map view.
        private func label(at point: NSPoint, on map: MKMapView) -> MKAnnotation? {
            let labels: [MKAnnotation] = waypointAnnotations + climbAnnotations
            return labels.first { annotation in
                guard let view = map.view(for: annotation), !view.isHidden else { return false }
                return view.convert(view.bounds, to: map).contains(point)
            }
        }

        private var compassMonitor: Any?

        /// A click on the compass turns the map to the north, which is MapKit's own doing. Here it
        /// also takes the tilt away: the one click sets the map straight again. The compass keeps
        /// its clicks to itself, so they are watched for on their way to it. MapKit says nothing
        /// about its controls, and the compass is known by the name of its class; should that
        /// change, a click on it only turns the map, as it does without this.
        func watchCompass(of map: MKMapView) {
            guard compassMonitor == nil else { return }
            compassMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak map] event in
                guard let map, event.window === map.window, event.clickCount == 1, map.camera.pitch != 0 else {
                    return event
                }
                var view = map.window?.contentView?.hitTest(event.locationInWindow)
                while let here = view, here !== map {
                    if String(describing: type(of: here)).contains("Compass") {
                        if let camera = map.camera.copy() as? MKMapCamera {
                            camera.pitch = 0
                            camera.heading = 0
                            map.setCamera(camera, animated: true)
                        }
                        break
                    }
                    view = here.superview
                }
                return event
            }
        }

        @objc func doubleClick(_ click: NSClickGestureRecognizer) {
            guard let map = click.view as? MKMapView, let annotation = label(at: click.location(in: map), on: map)
            else { return }
            if let waypoint = annotation as? WaypointAnnotation {
                onZoomWaypoint?(waypoint.id)
            } else if let climb = annotation as? ClimbAnnotation {
                onZoomClimb?(climb.climb.key)
            }
        }

        /// The double click begins only on a label; elsewhere it fails and the map's own goes ahead.
        func gestureRecognizerShouldBegin(_ recognizer: NSGestureRecognizer) -> Bool {
            // Only the waypoint that is being edited can be moved: no other one by accident.
            if recognizer is WaypointDrag {
                guard let waypoint = (recognizer.view as? MKAnnotationView)?.annotation as? WaypointAnnotation else {
                    return false
                }
                return waypoint.id == activeWaypoint
            }
            guard recognizer === labelDoubleClick, let map = recognizer.view as? MKMapView else { return true }
            return label(at: recognizer.location(in: map), on: map) != nil
        }

        /// The map's own recognizers wait for the double click on a label to fail. The single
        /// click on a label does not: it acts at once, and a double click then selects and zooms.
        func gestureRecognizer(_ recognizer: NSGestureRecognizer, shouldBeRequiredToFailBy other: NSGestureRecognizer)
            -> Bool
        {
            // Nor does the map move while a marker is dragged.
            (recognizer === labelDoubleClick || recognizer is WaypointDrag) && !(other is LabelClick)
        }

        fileprivate var supplyAnnotations: [SupplyAnnotation] = []
        var supplyKey: [SupplyPlace]?
        var onAdoptSupply: ((SupplyPlace) -> Void)?

        @objc fileprivate func adoptSupply(_ sender: AdoptButton) {
            if let place = sender.place { onAdoptSupply?(place) }
        }

        private weak var openSupply: SupplyFlagView?

        /// A click on a suggestion's flag opens its card, one on the open card closes it.
        @objc private func clickedSupply(_ click: NSClickGestureRecognizer) {
            guard let view = click.view as? SupplyFlagView else { return }
            // A click on one of the card's buttons presses it, at once.
            let point = click.location(in: view)
            if let button = AdoptButton.all(in: view).first(where: { $0.convert($0.bounds, to: view).contains(point) })
            {
                button.performClick(nil)
                return
            }
            let open = !view.expanded
            if openSupply !== view { openSupply?.show(expanded: false) }
            view.show(expanded: open)
            openSupply = open ? view : nil
            watchClicks(open)
        }

        /// Watches the mouse while a card is open: pressing it anywhere outside the card closes
        /// the card at once. A recognizer on the map would hear of the click only after the
        /// map's own ones have made up their mind, which takes seconds.
        private var supplyMonitor: Any?

        private func watchClicks(_ on: Bool) {
            if let supplyMonitor, !on {
                NSEvent.removeMonitor(supplyMonitor)
                self.supplyMonitor = nil
            } else if on, supplyMonitor == nil {
                supplyMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                    guard let self else { return event }
                    guard let view = self.openSupply, view.window != nil else {
                        self.watchClicks(false)
                        return event
                    }
                    // Another flag closes this one itself, when it opens.
                    let hit =
                        event.window === view.window ? view.window?.contentView?.hitTest(event.locationInWindow) : nil
                    var above = hit
                    while let here = above, !(here is SupplyFlagView) { above = here.superview }
                    if above == nil {
                        view.show(expanded: false)
                        self.openSupply = nil
                        self.watchClicks(false)
                    }
                    return event
                }
            }
        }

        deinit {
            if let supplyMonitor { NSEvent.removeMonitor(supplyMonitor) }
            if let compassMonitor { NSEvent.removeMonitor(compassMonitor) }
        }

        @objc fileprivate func openSupplyInMaps(_ sender: AdoptButton) {
            if let url = sender.url { NSWorkspace.shared.open(url) }
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let waypoint = view.annotation as? WaypointAnnotation {
                if !handledAlready(waypoint) { onSelectWaypoint?(waypoint.id) }
                // A marker that stays selected takes no second click, so the editor could not
                // be opened again once it was closed.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak mapView, weak view] in
                    guard let mapView, view != nil else { return }
                    mapView.deselectAnnotation(waypoint, animated: false)
                }
                return
            }
            guard let climb = view.annotation as? ClimbAnnotation else { return }
            mapView.deselectAnnotation(climb, animated: false)
            if !handledAlready(climb) { onSelectClimb?(climb.climb.key) }
        }
        fileprivate var tileOverlay: TileOverlay?
        fileprivate weak var tileRenderer: TileRenderer?
        var polylines: [MKMultiPolyline] = []
        /// The dashed lines across the gaps between segments, one of the polylines.
        var gapLines: MKMultiPolyline?
        var highlightLines: [SideLine.Line] = []
        fileprivate var sideOverlays: [MKMultiPolyline] = []
        var darkSpans: [DarkSpan] = []
        var darkBands: [DarkSpan: MKMultiPolyline] = [:]
        var nightShade = ElevationPanel.defaultNightShade

        /// Sets the highlighted part of the track off by a wide band under the track, which shows
        /// on both sides of it.
        func layoutSideLines(on map: MKMapView) {
            let lines = highlightLines
            guard !lines.isEmpty || !sideOverlays.isEmpty else { return }
            map.removeOverlays(sideOverlays)
            sideOverlays.forEach { lineStyles[ObjectIdentifier($0)] = nil }
            sideOverlays = []
            guard !lines.isEmpty else { return }
            let band = MKMultiPolyline(lines.map { MKPolyline(points: $0.points, count: $0.points.count) })
            lineStyles[ObjectIdentifier(band)] = (lines[0].color, lineWidth + SideLine.extraWidth)
            sideOverlays.append(band)
            if let track = polylines.first {
                map.insertOverlay(band, below: track)
            } else {
                map.addOverlay(band, level: .aboveLabels)
            }
        }
        var lineStyles: [ObjectIdentifier: (color: NSColor, width: CGFloat)] = [:]
        fileprivate var hover: DotAnnotation?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? TileOverlay {
                let renderer = TileRenderer(tiles: tiles)
                renderer.focusChanged(to: mapView.visibleMapRect)
                tileRenderer = renderer
                return renderer
            }
            if let lines = overlay as? MKMultiPolyline {
                let renderer = MKMultiPolylineRenderer(multiPolyline: lines)
                let style = lineStyles[ObjectIdentifier(lines)]
                renderer.strokeColor = style?.color ?? .systemRed
                renderer.lineWidth = style?.width ?? 3.5
                // Round ends would darken the join between twilight and night twice.
                renderer.lineCap = darkBands.values.contains { $0 === lines } ? .butt : .round
                renderer.lineJoin = .round
                if lines === gapLines {
                    renderer.lineCap = .butt
                    renderer.lineDashPattern = [
                        NSNumber(value: renderer.lineWidth * 2), NSNumber(value: renderer.lineWidth * 2),
                    ]
                }
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        /// While MapKit draws its own map: between the two calls below.
        private var rendering = false
        /// Whether the map still has something to load or to draw, MapKit's own map or the tiles.
        var isDrawing: Bool { rendering || tileRenderer?.busy == true }

        /// The zoom level of the tiles on the map, where it is one of tiles.
        var tileLevel: Int? { tileRenderer?.level }

        func mapViewWillStartRenderingMap(_ mapView: MKMapView) { rendering = true }

        /// How often MapKit has drawn its map to the end, with nothing left to load.
        private(set) var renderings = 0

        func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {
            rendering = false
            if fullyRendered { renderings += 1 }
        }

        /// What the end of a move does to what stands on the map.
        func settle(on map: MKMapView) {
            updateKmMarkers(on: map)
            layoutClimbLabels(on: map)
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            markerMoved()
            layoutClimbLabels(on: mapView)
            tileRenderer?.focusChanged(to: mapView.visibleMapRect)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            (mapView.superview as? MapContainer)?.regionChanged()
            tileRenderer?.focusChanged(to: mapView.visibleMapRect)
            tileRenderer?.settled()
            settle(on: mapView)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let climb = annotation as? ClimbAnnotation {
                let view = MKAnnotationView(annotation: climb, reuseIdentifier: nil)
                // Which labels are shown is decided in layoutClimbLabels, not by MapKit.
                view.displayPriority = .required
                Self.apply(climb, to: view)
                addClicks(to: view)
                return view
            }
            if let end = annotation as? EndAnnotation {
                let view = MKAnnotationView(annotation: end, reuseIdentifier: nil)
                view.displayPriority = .required
                view.isEnabled = false
                Self.apply(end, to: view)
                return view
            }
            if let waypoint = annotation as? WaypointAnnotation {
                let view = MKAnnotationView(annotation: waypoint, reuseIdentifier: nil)
                style(view, for: waypoint)
                addClicks(to: view)
                addDrag(to: view)
                view.displayPriority = .required
                return view
            }
            if let supply = annotation as? SupplyAnnotation {
                let view = SupplyFlagView(annotation: supply, reuseIdentifier: nil)
                // Every one is shown, the bigger places on top, and all of them below the waypoints.
                view.displayPriority = .required
                view.isEnabled = false
                let click = LabelClick(target: self, action: #selector(clickedSupply(_:)))
                click.delaysPrimaryMouseButtonEvents = false
                view.addGestureRecognizer(click)
                view.draw = { number, text, color, card in
                    Self.callout(
                        number: number, text: text, color: color, right: false, up: true, dashed: true, card: card)
                }
                view.makeButtons = { [weak self] in
                    let adopt = AdoptButton(
                        title: L("Add as waypoint"), target: self, action: #selector(Coordinator.adoptSupply(_:)))
                    adopt.place = supply.place
                    let maps = AdoptButton(
                        title: "Google Maps", target: self, action: #selector(Coordinator.openSupplyInMaps(_:)))
                    maps.url = supply.mapsURL
                    for button in [adopt, maps] {
                        button.bezelStyle = .rounded
                        button.controlSize = .small
                    }
                    return (adopt, maps)
                }
                view.show(expanded: false)
                return view
            }
            if let marker = annotation as? KmAnnotation {
                let view = MKAnnotationView(annotation: marker, reuseIdentifier: nil)
                view.image = Self.kmLabel(marker.km)
                view.displayPriority = .defaultLow
                view.collisionMode = .rectangle
                view.isEnabled = false
                return view
            }
            guard let dot = annotation as? DotAnnotation else { return nil }
            let view = MKAnnotationView(annotation: dot, reuseIdentifier: nil)
            switch dot.kind {
            case .start: view.image = Self.dot(.systemGreen, diameter: 13)
            case .end: view.image = Self.dot(.black, diameter: 13)
            case .hover: view.image = Self.dot(.systemBlue, diameter: 15)
            }
            view.canShowCallout = dot.kind != .hover
            view.displayPriority = .required
            view.zPriority = dot.kind == .hover ? .max : .defaultUnselected
            return view
        }

        /// How far a label's box is from its point on the track, horizontally and vertically.
        private static let calloutLead: CGFloat = 16

        private static func calloutTexts(for climb: Climb) -> (
            number: NSAttributedString, text: NSAttributedString, band: GradePalette.Band?
        ) {
            let band: GradePalette.Band? = GradePalette.band(for: climb)
            let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
            let number = NSAttributedString(
                string: climb.groupLabel ?? climb.label,
                attributes: [
                    .font: font, .foregroundColor: band?.darkBackground == false ? NSColor.black : NSColor.white,
                ])
            let text = NSAttributedString(
                string: Format.gain(abs(climb.gain)) + " · " + Format.percent(abs(climb.averageGrade)),
                attributes: [.font: font, .foregroundColor: NSColor.black])
            return (number, text, band)
        }

        /// Badge and text of the start's or the finish's label.
        private static func endTexts(for end: EndAnnotation) -> (
            number: NSAttributedString, text: NSAttributedString, color: NSColor
        ) {
            let font = NSFont.systemFont(ofSize: 11, weight: .semibold)
            let number = NSAttributedString(
                string: end.isStart ? "▶" : "⚑",
                attributes: [
                    .font: NSFont.systemFont(ofSize: end.isStart ? 9 : 12, weight: .semibold),
                    .foregroundColor: NSColor.white,
                ])
            var title = end.merged ? L("Start/Finish") : (end.isStart ? L("Start") : L("Finish"))
            if let cutoff = end.cutoff, !end.isStart || end.merged { title += "  ⚑ " + cutoff }
            let text = NSAttributedString(string: title, attributes: [.font: font, .foregroundColor: NSColor.black])
            return (number, text, end.isStart ? NSColor(red: 0.1, green: 0.55, blue: 0.23, alpha: 1) : .black)
        }

        private static func calloutSize(for end: EndAnnotation) -> NSSize {
            let (number, text, _) = endTexts(for: end)
            return calloutSize(number: number, text: text)
        }

        private static func calloutSize(for climb: Climb) -> NSSize {
            let (number, text, _) = calloutTexts(for: climb)
            return calloutSize(number: number, text: text)
        }

        private static func calloutSize(
            number: NSAttributedString, text: NSAttributedString, lead: CGFloat = calloutLead
        ) -> NSSize {
            let badgeWidth = max(18, number.size().width + 8)
            return NSSize(width: lead + badgeWidth + 5 + text.size().width + 7 + 1, height: lead + 20 + 1)
        }

        /// A climb's label: a leader line from the track to a box with the climb's number (on
        /// the colour of its average gradient), height gain and average gradient. The box sits
        /// to the right or left of and above or below the point on the track.
        private static func callout(for climb: Climb, right: Bool, up: Bool) -> NSImage {
            let (number, text, band) = calloutTexts(for: climb)
            return callout(
                number: number, text: text, color: band.map { NSColor($0.color) } ?? .gray, right: right, up: up)
        }

        /// A label on a leader line: a badge on a colour, then a text.
        private static func callout(
            number: NSAttributedString, text: NSAttributedString, color: NSColor,
            right: Bool, up: Bool, lead: CGFloat = calloutLead, dashed: Bool = false,
            card: NSSize? = nil
        ) -> NSImage {
            let numberSize = number.size()
            let textSize = text.size()
            let badgeWidth = max(18, numberSize.width + 8)
            // With a card the box is that big and empty: views are laid over it (SupplyFlagView).
            let size =
                card.map { NSSize(width: lead + $0.width + 1, height: lead + $0.height + 1) }
                ?? calloutSize(number: number, text: text, lead: lead)
            let box = NSRect(
                x: right ? lead : 0, y: up ? lead : 0,
                width: size.width - lead - 1, height: size.height - lead - 1)

            return NSImage(size: size, flipped: false) { _ in
                let anchor = NSPoint(x: right ? 3 : size.width - 3, y: up ? 3 : size.height - 3)
                let leader = NSBezierPath()
                leader.move(to: anchor)
                leader.line(to: NSPoint(x: right ? box.minX + 4 : box.maxX - 4, y: up ? box.minY + 2 : box.maxY - 2))
                NSColor.white.setStroke()
                leader.lineWidth = 3.5
                leader.stroke()
                NSColor.black.setStroke()
                leader.lineWidth = 1.5
                leader.stroke()

                let dot = NSBezierPath(ovalIn: NSRect(x: anchor.x - 2.5, y: anchor.y - 2.5, width: 5, height: 5))
                NSColor.white.setFill()
                dot.fill()
                dot.lineWidth = 1
                dot.stroke()

                let frame = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
                NSColor(white: 0.98, alpha: card == nil ? 0.96 : 1).setFill()
                frame.fill()
                // A dashed frame for what is only suggested.
                NSColor.black.withAlphaComponent(dashed ? 0.8 : 0.55).setStroke()
                frame.lineWidth = 1
                if dashed { frame.setLineDash([3, 2.5], count: 2, phase: 0) }
                frame.stroke()
                if card != nil { return true }

                let badge = NSRect(x: box.minX + 2, y: box.minY + 2, width: badgeWidth - 2, height: box.height - 4)
                color.setFill()
                NSBezierPath(roundedRect: badge, xRadius: 3.5, yRadius: 3.5).fill()
                number.draw(at: NSPoint(x: badge.midX - numberSize.width / 2, y: badge.midY - numberSize.height / 2))
                text.draw(at: NSPoint(x: box.minX + badgeWidth + 5, y: box.midY - textSize.height / 2))
                return true
            }
        }

        private static func kmLabel(_ km: Int) -> NSImage {
            let text = NSAttributedString(
                string: "\(km)",
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
                    .foregroundColor: NSColor.black,
                ])
            let textSize = text.size()
            let size = NSSize(width: max(18, textSize.width + 8), height: 15)
            return NSImage(size: size, flipped: false) { rect in
                let pill = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
                NSColor(white: 1, alpha: 0.92).setFill()
                pill.fill()
                NSColor.black.withAlphaComponent(0.6).setStroke()
                pill.lineWidth = 1
                pill.stroke()
                text.draw(at: NSPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2))
                return true
            }
        }

        private static func dot(_ color: NSColor, diameter: CGFloat) -> NSImage {
            NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { rect in
                let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 1.5, dy: 1.5))
                color.setFill()
                circle.fill()
                NSColor.white.setStroke()
                circle.lineWidth = 2.5
                circle.stroke()
                return true
            }
        }
    }
}
