import AppKit
import SwiftUI

/// What the start window shows of a recently opened file.
struct RecentSummary {
    let modified: Date
    let name: String
    let distance: Double
    let ascent: Double?
    let waypoints: Int
    let start: Date?
    /// The track from above, one line per segment, in a square of its own units (y down).
    let outline: [[CGPoint]]
    let outlineSize: CGSize
    /// Heights along the track, 0...1; empty without elevation data.
    let profile: [Double]

    init(track: GPXTrack, modified: Date) {
        self.modified = modified
        name = track.name
        distance = track.totalDistance
        ascent = track.hasElevation ? track.ascent : nil
        waypoints = track.waypoints.count
        start = track.settings?.start

        let all = track.segments.flatMap { $0 }
        let lats = all.map(\.latitude)
        let lons = all.map(\.longitude)
        let south = lats.min() ?? 0
        let north = lats.max() ?? 0
        let west = lons.min() ?? 0
        let squeeze = cos((south + north) / 2 * .pi / 180)
        let step = max(1, all.count / 500)
        var lines: [[CGPoint]] = []
        var width = 0.0
        for segment in track.segments where segment.count > 1 {
            var line: [CGPoint] = []
            for index in Swift.stride(from: 0, to: segment.count, by: step) + [segment.count - 1] {
                let x = (segment[index].longitude - west) * squeeze
                width = max(width, x)
                line.append(CGPoint(x: x, y: north - segment[index].latitude))
            }
            lines.append(line)
        }
        outline = lines
        outlineSize = CGSize(width: width, height: north - south)

        if let low = track.minElevation, let high = track.maxElevation, high > low {
            let count = 90
            profile = (0..<count).compactMap { i in
                let point = track.points[track.pointIndex(at: track.totalDistance * Double(i) / Double(count - 1))]
                return point.elevation.map { ($0 - low) / (high - low) }
            }
        } else {
            profile = []
        }
    }
}

/// Reads the recently opened files in the background, for the start window.
final class RecentStore: ObservableObject {
    static let shared = RecentStore()
    /// By path. A file is missing here until it has been read, and while it cannot be read.
    @Published private(set) var summaries: [String: RecentSummary] = [:]
    /// By path, the files that could not be read, with the time of the change they were tried
    /// at: a file is tried again once it has changed.
    @Published private(set) var unreadable: [String: Date] = [:]
    private var loading: Set<String> = []
    var isLoading: Bool { !loading.isEmpty }

    static func modified(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Reads the files that are new or have changed since they were read. Called again when
    /// the files may have changed: it also makes the window look for files that are gone.
    func load(_ urls: [URL]) {
        objectWillChange.send()
        for url in urls {
            guard let modified = Self.modified(url), summaries[url.path]?.modified != modified,
                unreadable[url.path] != modified, !loading.contains(url.path)
            else { continue }
            loading.insert(url.path)
            DispatchQueue.global(qos: .userInitiated).async {
                let summary = (try? GPXLoader.load(url: url)).map { RecentSummary(track: $0, modified: modified) }
                DispatchQueue.main.async {
                    self.loading.remove(url.path)
                    if let summary {
                        self.summaries[url.path] = summary
                        self.unreadable[url.path] = nil
                    } else {
                        // What was read of it before is no longer what the file holds.
                        self.summaries[url.path] = nil
                        self.unreadable[url.path] = modified
                    }
                }
            }
        }
    }
}

/// The window without a file: the recently opened files as cards.
struct Dashboard: View {
    @EnvironmentObject private var model: ViewerModel
    @ObservedObject private var store = RecentStore.shared
    @AppStorage("dashboardSort") private var sort = "date"

    private struct Entry: Identifiable {
        let url: URL
        let modified: Date
        var id: String { url.path }
        var fileName: String { url.deletingPathExtension().lastPathComponent }
    }

    private var entries: [Entry] {
        model.recentFiles.compactMap { url in RecentStore.modified(url).map { Entry(url: url, modified: $0) } }
    }

    /// Grouped by when they were last edited, as the Finder does; by name there is one group without a title.
    private var groups: [(title: String, entries: [Entry])] {
        if sort == "name" {
            return [
                (
                    "",
                    entries.sorted {
                        name($0).localizedStandardCompare(name($1)) == .orderedAscending
                    }
                )
            ]
        }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let limits: [(String, Date)] = [
            (L("Today"), today),
            (L("Yesterday"), calendar.date(byAdding: .day, value: -1, to: today) ?? today),
            (L("Previous 7 Days"), calendar.date(byAdding: .day, value: -7, to: today) ?? today),
            (L("Previous 30 Days"), calendar.date(byAdding: .day, value: -30, to: today) ?? today),
            (L("Earlier"), .distantPast),
        ]
        var rest = entries.sorted { $0.modified > $1.modified }
        var result: [(String, [Entry])] = []
        for (title, limit) in limits {
            let part = rest.filter { $0.modified >= limit }
            rest.removeAll { $0.modified >= limit }
            if !part.isEmpty { result.append((title, part)) }
        }
        return result
    }

    private func name(_ entry: Entry) -> String { store.summaries[entry.id]?.name ?? entry.fileName }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Text("Recently edited").font(.title2.weight(.semibold))
                    Spacer()
                    Picker("Sort by", selection: $sort) {
                        Text("Date").tag("date")
                        Text("Name").tag("name")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Button("Open GPX File…") { model.showOpenPanel() }
                }
                ForEach(groups, id: \.title) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        if !group.title.isEmpty {
                            Text(group.title).font(.headline)
                        }
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 240, maximum: 320), spacing: 16, alignment: .top)],
                            alignment: .leading, spacing: 16
                        ) {
                            ForEach(group.entries) { entry in card(entry) }
                        }
                    }
                }
                Text("Drop a GPX file here to open it.")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            .padding(24)
        }
        .background { ContourBackground() }
        .onAppear { store.load(model.recentFiles) }
        // Back from another program, which may have written, moved or deleted a file.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.load(model.recentFiles)
        }
        .onChange(of: model.recentFiles) { store.load(model.recentFiles) }
    }

    private func card(_ entry: Entry) -> some View {
        let summary = store.summaries[entry.id]
        return Button {
            model.openInBackground(url: entry.url)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                TrackPreview(summary: summary)
                    .frame(height: 130)
                    .background(Color.black.opacity(0.25))
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    Text(name(entry)).font(.headline).lineLimit(1)
                    if store.unreadable[entry.id] != nil {
                        Label("This file cannot be read.", systemImage: "exclamationmark.triangle.fill")
                    }
                    if let summary {
                        Text(
                            Format.km(summary.distance, digits: 0)
                                + (summary.ascent.map { " · ↑ " + Format.metres($0) } ?? ""))
                        if let start = summary.start {
                            Text(String(format: L("Start %@"), start.formatted(date: .abbreviated, time: .shortened)))
                        }
                        if summary.waypoints > 0 {
                            Text(String(format: L("%d waypoints"), summary.waypoints))
                        }
                    }
                    Text(String(format: L("Edited %@"), entry.modified.formatted(date: .abbreviated, time: .shortened)))
                        .font(.caption)
                        .padding(.top, 2)
                }
                .font(.callout)
                .monospacedDigit()
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.14)))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .help(entry.url.path)
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) }
            Button("Remove from List") { model.removeRecent(entry.url) }
        }
    }
}

/// The line of the track, and its elevation profile below it.
private struct TrackPreview: View {
    let summary: RecentSummary?

    var body: some View {
        Canvas { context, size in
            guard let summary else { return }
            let hasProfile = !summary.profile.isEmpty
            let profileHeight = hasProfile ? 26.0 : 0
            let box = CGRect(
                x: 14, y: 12, width: size.width - 28, height: size.height - 24 - profileHeight - (hasProfile ? 8 : 0))
            let w = max(summary.outlineSize.width, 1e-9)
            let h = max(summary.outlineSize.height, 1e-9)
            let scale = min(box.width / w, box.height / h)
            let dx = box.midX - w * scale / 2
            let dy = box.midY - h * scale / 2
            var line = Path()
            for segment in summary.outline {
                line.addLines(segment.map { CGPoint(x: dx + $0.x * scale, y: dy + $0.y * scale) })
            }
            context.stroke(
                line, with: .color(.white), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))

            guard hasProfile else { return }
            let base = size.height
            let step = size.width / Double(summary.profile.count - 1)
            var area = Path()
            area.move(to: CGPoint(x: 0, y: base))
            for (i, value) in summary.profile.enumerated() {
                area.addLine(to: CGPoint(x: Double(i) * step, y: base - 3 - value * (profileHeight - 3)))
            }
            area.addLine(to: CGPoint(x: size.width, y: base))
            area.closeSubpath()
            context.fill(area, with: .color(GradePalette.dashboardProfile))
        }
    }
}

/// Contour lines of a made-up landscape, behind the cards. Decoration only.
private struct ContourBackground: View {
    /// Height of the landscape at a place in the window, in points.
    private static func height(_ x: Double, _ y: Double) -> Double {
        sin(x / 190 + 1.3) * cos(y / 230 - 0.4)
            + 0.6 * sin((x + y) / 310 + 2.1)
            + 0.5 * cos((x - 1.7 * y) / 270)
            + 0.3 * sin(x / 97) * sin(y / 113 + 1)
    }

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let cell = 8.0
            let interval = 0.16
            let columns = Int(size.width / cell) + 2
            let rows = Int(size.height / cell) + 2
            var heights = [Double](repeating: 0, count: columns * rows)
            for row in 0..<rows {
                for column in 0..<columns {
                    heights[row * columns + column] = Self.height(Double(column) * cell, Double(row) * cell)
                }
            }
            var thin = Path()
            var thick = Path()
            // Marching squares: where a level crosses the edges of a cell, a short line joins the crossings.
            for row in 0..<(rows - 1) {
                for column in 0..<(columns - 1) {
                    let a = heights[row * columns + column]
                    let b = heights[row * columns + column + 1]
                    let c = heights[(row + 1) * columns + column + 1]
                    let e = heights[(row + 1) * columns + column]
                    let low = min(a, b, c, e)
                    let high = max(a, b, c, e)
                    let first = Int((low / interval).rounded(.up))
                    let last = Int((high / interval).rounded(.down))
                    guard first <= last else { continue }
                    let x = Double(column) * cell
                    let y = Double(row) * cell
                    for step in first...last {
                        let level = Double(step) * interval
                        var crossings: [CGPoint] = []
                        func cross(_ from: Double, _ to: Double, _ p: CGPoint, _ q: CGPoint) {
                            guard (from < level) != (to < level) else { return }
                            let t = (level - from) / (to - from)
                            crossings.append(CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t))
                        }
                        cross(a, b, CGPoint(x: x, y: y), CGPoint(x: x + cell, y: y))
                        cross(b, c, CGPoint(x: x + cell, y: y), CGPoint(x: x + cell, y: y + cell))
                        cross(e, c, CGPoint(x: x, y: y + cell), CGPoint(x: x + cell, y: y + cell))
                        cross(a, e, CGPoint(x: x, y: y), CGPoint(x: x, y: y + cell))
                        guard crossings.count >= 2 else { continue }
                        if step % 5 == 0 {
                            thick.move(to: crossings[0])
                            thick.addLine(to: crossings[1])
                            if crossings.count == 4 {
                                thick.move(to: crossings[2])
                                thick.addLine(to: crossings[3])
                            }
                        } else {
                            thin.move(to: crossings[0])
                            thin.addLine(to: crossings[1])
                            if crossings.count == 4 {
                                thin.move(to: crossings[2])
                                thin.addLine(to: crossings[3])
                            }
                        }
                    }
                }
            }
            context.stroke(thin, with: .color(.white.opacity(0.055)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            context.stroke(
                thick, with: .color(.white.opacity(0.11)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
        .background {
            // A faint glow from the upper left, so that the window is not one flat colour.
            GeometryReader { proxy in
                RadialGradient(
                    colors: [GradePalette.dashboardProfile.opacity(0.13), .clear],
                    center: UnitPoint(x: 0.25, y: 0.1), startRadius: 0,
                    endRadius: max(proxy.size.width, proxy.size.height) * 0.85)
            }
        }
        .allowsHitTesting(false)
    }
}
