import AppKit
import SwiftUI

/// What the app does when it starts, when files are opened from outside, and when it quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(ViewerModel.openFromOutside)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // GPeeks is always dark, whatever the system is set to.
        NSApp.appearance = NSAppearance(named: .darkAqua)
        #if TESTHOOKS
            let driven = TestHooks.start()
        #else
            let driven = false
        #endif
        // An instance that a test drives stays behind what the user is working in.
        if !driven { NSApp.activate(ignoringOtherApps: true) }
        AgentAccess.follow()
        TileCache.shared.prune()
        if !driven { AppUpdates.shared.check(.automatic) }
        // No panel that asks for a file: the empty window offers to open one, and lists the
        // files opened last.
        // For test runs: -replaceWith <file> replaces the track once the first file is open.
        if let path = UserDefaults.standard.string(forKey: "replaceWith") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                ViewerModel.all.first?.replaceTrack(with: URL(fileURLWithPath: path))
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Each window with unsaved changes asks for itself.
        for model in ViewerModel.all where model.hasUnsavedChanges {
            model.window?.makeKeyAndOrderFront(nil)
            if !model.confirmDiscard() { return .terminateCancel }
        }
        return .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Tells which window a view is in, once it is in one.
private struct WindowFinder: NSViewRepresentable {
    let found: (NSWindow) -> Void

    final class Probe: NSView {
        var found: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { found?(window) }
        }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.found = found
        return probe
    }

    func updateNSView(_ probe: Probe, context: Context) { probe.found = found }
}

/// What a window shows: each window has a model of its own, and so a file of its own.
struct WindowRoot: View {
    @StateObject private var model = ViewerModel()
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ContentView()
            .environmentObject(model)
            // The menus show what holds for the window in front.
            .focusedSceneObject(model)
            .background(WindowFinder { model.attach(to: $0) })
            .onAppear { ViewerModel.newWindow = { openWindow(id: "main") } }
    }
}

/// The menu entries that concern a file. What they show (names, whether they can be chosen)
/// follows the window in front as SwiftUI reports it; what they do goes to the window that is
/// in front when they are chosen (ViewerModel.front).
struct FileCommands: Commands {
    @FocusedObject private var focused: ViewerModel?
    @Environment(\.openWindow) private var openWindow
    @AppStorage(ElevationPanel.showKey) private var showProfilePanel = true
    @AppStorage(SidePanel.showKey) private var showSidePanel = true
    @AppStorage(ContentView.showDisplayKey) private var showDisplayPanel = true
    @AppStorage(MapKind.key) private var mapKind = MapKind.defaultKind
    @AppStorage(SupplySettings.showKey) private var showSupply = false

    /// The keys of the numbered entries of the View menu. The plain digits switch the three
    /// panels, in the order of the menu: a panel is shown and hidden more often than the map
    /// is changed. The maps use ⌥ because ⇧⌘3 to ⇧⌘5 take pictures of the screen.
    static let displayPanelShortcut = KeyboardShortcut("1")
    static let sidePanelShortcut = KeyboardShortcut("2")
    static let profilePanelShortcut = KeyboardShortcut("3")

    static func shortcut(for map: MapKind) -> KeyboardShortcut {
        // Keep the shortcuts independent of menu order so a new map never shifts the others.
        let key: KeyEquivalent =
            switch map {
            case .dark: "1"
            case .satellite: "2"
            case .hybrid: "3"
            case .osm: "4"
            case .cyclosm: "5"
            case .light: "6"
            }
        return KeyboardShortcut(key, modifiers: [.command, .option])
    }

    /// The latest of the files opened lately: the start window shows them all.
    private var recentFiles: [URL] {
        Array(
            ViewerModel.present((focused ?? ViewerModel.all.first)?.recentFiles ?? [])
                .prefix(ViewerModel.recentMenuLimit))
    }

    private var canEdit: Bool { focused?.track != nil && focused?.readOnly == false }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About GPeeks") { Credits.showAbout() }
            Button("Check for Updates…") { AppUpdates.shared.check(.manual) }
        }
        CommandGroup(replacing: .help) {
            Button("GPeeks Documentation") { NSWorkspace.shared.open(Services.documentation) }
                .keyboardShortcut("?")
            Divider()
            Button("GPeeks Website") { NSWorkspace.shared.open(Services.website) }
            Button("Download Page") { NSWorkspace.shared.open(Services.releases) }
        }
        CommandGroup(replacing: .newItem) {
            Button("New Window") { openWindow(id: "main") }
                .keyboardShortcut("n")
            Button("Open…") { ViewerModel.front?.showOpenPanel() }
                .keyboardShortcut("o")
            Menu("Open Recent") {
                ForEach(recentFiles, id: \.self) { url in
                    Button(url.lastPathComponent) { ViewerModel.front?.openInBackground(url: url) }
                }
                Divider()
                // Only with the start window in front, which shows the list and so what goes:
                // over a route that is open nothing would be seen to happen.
                Button("Clear Menu") { ViewerModel.clearRecents() }
                    .disabled(focused?.track != nil)
            }
            .disabled(recentFiles.isEmpty)
            Divider()
            Button("Replace Track…") { ViewerModel.front?.showReplacePanel() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(!canEdit)
        }
        CommandGroup(replacing: .undoRedo) {
            // Without a window of ours in front they go to the text being typed; see undoOrRedo.
            Button(ViewerModel.undoTitle(focused?.undoName, redo: false)) { ViewerModel.undoOrRedo(redo: false) }
                .keyboardShortcut("z")
                .disabled(focused != nil && focused?.undoName == nil)
            Button(ViewerModel.undoTitle(focused?.redoName, redo: true)) { ViewerModel.undoOrRedo(redo: true) }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(focused != nil && focused?.redoName == nil)
        }
        CommandGroup(after: .pasteboard) {
            Button("Copy Route Plan") { ViewerModel.front?.copyRoutePlan() }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(focused?.track == nil)
            Divider()
            // Asks first, though it is one step to undo: it takes them all at once.
            Button("Delete All Waypoints…") { ViewerModel.front?.askToDeleteAllWaypoints() }
                .disabled(!canEdit || focused?.waypoints.isEmpty != false)
            // Asks first: it is no step to undo.
            Button("Replace Elevation Data…") { ViewerModel.front?.askToReplaceElevation() }
                .disabled(!canEdit)
            Button("Remove Surface Data") { ViewerModel.front?.removeSurface() }
                .disabled(!canEdit || focused?.canRemoveSurface != true)
            // No question and no step to undo: doing it again turns the track back.
            Button("Reverse Track") { ViewerModel.front?.reverseTrack() }
                .disabled(!canEdit)
        }
        CommandGroup(before: .toolbar) {
            Button("Show Whole Track") { ViewerModel.front?.showWholeTrack() }
                .keyboardShortcut("0")
                .disabled(focused?.track == nil)
            Divider()
            ForEach(MapKind.allCases) { kind in
                Toggle(kind.title, isOn: Binding(get: { mapKind == kind }, set: { _ in mapKind = kind }))
                    .keyboardShortcut(Self.shortcut(for: kind))
            }
            Divider()
            // With the tick while they are on; kinds and distance are chosen in the toolbar's panel.
            Toggle("Suggest Supply Points", isOn: $showSupply)
                .keyboardShortcut("v", modifiers: [.command, .option])
                .disabled(focused?.track == nil)
            Divider()
            // The parts of the window, where the Mac has them: in the View menu, beside the
            // toolbar's own entry, each named for what choosing it does. ⌘1 to ⌘3.
            Button(showDisplayPanel ? "Hide Display Panel" : "Show Display Panel") { showDisplayPanel.toggle() }
                .keyboardShortcut(Self.displayPanelShortcut)
            Button(showSidePanel ? "Hide Side Panel" : "Show Side Panel") { showSidePanel.toggle() }
                .keyboardShortcut(Self.sidePanelShortcut)
            Button(showProfilePanel ? "Hide Profile and Stages" : "Show Profile and Stages") {
                showProfilePanel.toggle()
            }
            .keyboardShortcut(Self.profilePanelShortcut)
            Divider()
        }
        CommandGroup(replacing: .saveItem) {
            Button("Close Window") { ViewerModel.closeFrontWindow() }
                .keyboardShortcut("w")
            // Back to the list of files, in the same window.
            Button("Close File") { ViewerModel.front?.closeFile() }
                .keyboardShortcut("w", modifiers: [.command, .shift])
                .disabled(focused?.track == nil)
            Divider()
            Button("Save") { ViewerModel.front?.save() }
                .keyboardShortcut("s")
                .disabled(!canEdit || focused?.canSave != true)
            Button("Save As…") { ViewerModel.front?.save(choosingFile: true) }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!canEdit)
            // The name of the track, which the toolbar shows: not that of the file.
            Button("Rename…") { ViewerModel.front?.askForName() }
                .disabled(!canEdit)
            Divider()
            Button("Show in Finder") {
                if let url = ViewerModel.front?.fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            .disabled(focused?.track == nil || focused?.fileURL == nil)
            Divider()
            Button("Export for Device…") { ViewerModel.front?.showDeviceTable() }
                .disabled(focused?.track == nil)
            Divider()
            // The route plan as text. Export for Device shares the route files.
            Button("New Note with Route Plan") { ViewerModel.front?.makeNoteOfRoutePlan() }
                .disabled(focused?.track == nil)
            Button("Share Route Plan…") { ViewerModel.front?.shareRoutePlan() }
                .disabled(focused?.track == nil)
            Button("Save Route Plan as Markdown…") { ViewerModel.front?.saveRoutePlan() }
                .disabled(focused?.track == nil)
            Divider()
            // The map or the profile as a picture, at the size an assistant gets it, of the part
            // the window is zoomed to.
            Menu("Save Picture") {
                Button("Map…") { ViewerModel.front?.savePicture(of: .map) }
                Button("Profile…") { ViewerModel.front?.savePicture(of: .profile) }
                    .disabled(focused?.track?.hasElevation != true)
            }
            .disabled(focused?.track == nil)
        }
    }
}

struct GPeeksApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup(Text(verbatim: "GPeeks"), id: "main") {
            WindowRoot()
        }
        .defaultSize(width: 1100, height: 800)
        // Without the window's title in the toolbar: the name of the file is an item of the
        // toolbar instead (see WindowToolbar), so that others can stand beside it.
        .windowToolbarStyle(.unified(showsTitle: false))
        // Files from outside are handed out by ViewerModel.openFromOutside, not by SwiftUI,
        // which would open a window for each.
        .handlesExternalEvents(matching: [])
        .commands {
            ToolbarCommands()
            FileCommands()
        }

        Settings {
            SettingsView()
        }
    }
}

// Inside GPeeks.app/Contents/PlugIns/QuickLook.appex this binary is the Quick Look extension and
// not the app: Tools/build.sh puts a copy of it there.
if QuickLookPreview.isExtension { QuickLookPreview.runExtension() }

// `GPeeks --stats file.gpx` prints what the parser found, without opening a window.
let arguments = CommandLine.arguments
if let flag = arguments.firstIndex(of: "--benchmark-file"), arguments.count > flag + 1 {
    do { try FileBenchmark.run(URL(fileURLWithPath: arguments[flag + 1])) } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
} else if let flag = arguments.firstIndex(of: "--poi-test"), arguments.count > flag + 2 {
    // `GPeeks --poi-test in.gpx out.gpx` adds one waypoint of every kind, spread along the
    // track: a file for trying out what a GPS device makes of them.
    do {
        let source = URL(fileURLWithPath: arguments[flag + 1])
        let t = try GPXLoader.load(url: source)
        var waypoints = t.waypoints
        let kinds = WaypointKind.allCases
        for (index, kind) in kinds.enumerated() {
            let distance = t.totalDistance * Double(index + 1) / Double(kinds.count + 1)
            waypoints.append(
                Waypoint(
                    id: 1000 + index, name: kind.title, kind: kind, symbol: nil,
                    coordinate: t.coordinate(at: distance), distance: distance,
                    cutoff: kind == .checkpoint ? Date(timeIntervalSince1970: 1_800_000_000) : nil,
                    stop: kind == .lodging ? 4 * 3600 : nil))
        }
        waypoints.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
        try GPXWriter.write(waypoints, source: source, to: URL(fileURLWithPath: arguments[flag + 2]))
        print("wrote \(waypoints.count) waypoints")
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
} else if let flag = arguments.firstIndex(of: "--edit-test"), arguments.count > flag + 2 {
    // `GPeeks --edit-test in.gpx out.gpx` changes the file's first waypoint as the editor and
    // a drag would (name, cut-off, stop, place) and writes the file: a check that the rest of
    // what the file says about the waypoint is kept.
    do {
        let source = URL(fileURLWithPath: arguments[flag + 1])
        var waypoints = try GPXLoader.load(url: source).waypoints
        guard !waypoints.isEmpty else {
            print("no waypoints")
            exit(1)
        }
        waypoints[0].name += " (edited)"
        waypoints[0].cutoff = Date(timeIntervalSince1970: 1_800_000_000)
        waypoints[0].stop = 1800
        waypoints[0].coordinate.latitude += 0.001
        waypoints[0].elevation = 1234.5
        // The last one is hidden: it leaves the <wpt> elements for GPeeks' own in <metadata>.
        waypoints[waypoints.count - 1].hidden = true
        let target = URL(fileURLWithPath: arguments[flag + 2])
        try GPXWriter.write(waypoints, source: source, to: target)
        print("wrote \(waypoints.count) waypoints")
        let back = try GPXLoader.load(url: target).waypoints
        func told(_ list: [Waypoint]) -> [String] {
            list.map {
                "\($0.name)|\($0.kind.rawValue)|\($0.hidden)|\($0.note ?? "")|\($0.cutoff?.timeIntervalSince1970 ?? 0)|\($0.stop ?? 0)|\(String(format: "%.6f %.6f %.1f", $0.coordinate.latitude, $0.coordinate.longitude, $0.elevation ?? -1))|\(String(describing: $0.stageEnd))"
            }.sorted()
        }
        print(
            told(back) == told(waypoints)
                ? "same waypoints read back, \(back.filter(\.hidden).count) hidden"
                : "DIFFERENT:\n\(told(waypoints))\n\(told(back))")
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
} else if let flag = arguments.firstIndex(of: "--settings-test"), arguments.count > flag + 2 {
    // `GPeeks --settings-test in.gpx out.gpx` writes the file with fixed settings in its
    // <metadata> and prints what reading it back gives: a check of FileSettings in the file.
    do {
        let source = URL(fileURLWithPath: arguments[flag + 1])
        let target = URL(fileURLWithPath: arguments[flag + 2])
        let settings = FileSettings(
            start: Date(timeIntervalSince1970: 1_800_000_000), dayNight: true,
            ride: RideSettings(power: 180, mass: 82.5, bike: .road, maxSpeed: 50, pauseMinutes: 5, fatigue: 1.5))
        try GPXWriter.write(try GPXLoader.load(url: source).waypoints, settings: settings, source: source, to: target)
        let back = try GPXLoader.load(url: target)
        print(back.settings == settings ? "same settings read back" : "DIFFERENT: \(String(describing: back.settings))")
        print("\(back.waypoints.count) waypoints, \(back.points.count) track points")
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
} else if let flag = arguments.firstIndex(of: "--elevation-test"), arguments.count > flag + 2 {
    // `GPeeks --elevation-test in.gpx out.gpx` fetches heights for a file, in place of any it has, writes
    // them into a copy and prints what reading that back gives.
    do {
        let source = URL(fileURLWithPath: arguments[flag + 1])
        let target = URL(fileURLWithPath: arguments[flag + 2])
        let t = try GPXLoader.load(url: source)
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            do {
                let heights = try await ElevationLoader.load(
                    t.points.map(\.coordinate), distances: t.points.map(\.distance)
                ) { _ in }
                try GPXWriter.write(t.waypoints, elevations: heights, source: source, to: target)
                let back = try GPXLoader.load(url: target)
                print(
                    "points=\(back.points.count) with height=\(back.points.filter { $0.elevation != nil }.count)",
                    String(format: "up=%.0f down=%.0f", back.ascent, back.descent),
                    "ele=\(back.minElevation.map { String(Int($0)) } ?? "-")..\(back.maxElevation.map { String(Int($0)) } ?? "-")"
                )
            } catch {
                print("error: \(error.localizedDescription)")
            }
            done.signal()
        }
        done.wait()
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
} else if let flag = arguments.firstIndex(of: "--surface"), arguments.count > flag + 1 {
    // Print the saved shares, or match the route against map data if needed.
    @Sendable func printShares(_ kinds: [SurfaceKind]) {
        for kind in SurfaceKind.allCases {
            let n = kinds.filter { $0 == kind }.count
            print(String(format: "%5.1f %%  ", Double(n) / Double(max(1, kinds.count)) * 100) + "\(kind)")
        }
    }
    do {
        let t = try GPXLoader.load(url: URL(fileURLWithPath: arguments[flag + 1]))
        if !t.savedSurface.isEmpty {
            printShares(t.savedSurface)
            exit(0)
        }
        let samples = SurfaceLoader.samples(for: t)
        print("stretches=\(t.stretchCount) samples=\(samples.count)")
        let done = DispatchSemaphore(value: 0)
        let count = t.stretchCount
        Task.detached {
            do {
                let started = Date()
                let places = stride(from: 0, to: samples.count, by: 30).map {
                    (latitude: samples[$0].latitude, longitude: samples[$0].longitude)
                }
                let extracts = try await OSMExtracts.covering(places)
                print("extracts:", extracts.map { "\($0.name) [\($0.id)] \($0.isDownloaded ? "on disk" : "missing")" })
                for extract in extracts where !extract.isDownloaded {
                    print("downloading \(extract.url) size=\(await OSMExtracts.downloadSize(of: extract) ?? 0)")
                    try await OSMExtracts.download(extract) { _, _ in }
                }
                print(String(format: "ready after %.1f s", Date().timeIntervalSince(started)))
                let reading = Date()
                let kinds = try await SurfaceLoader.load(
                    samples: samples, stretchCount: count, files: extracts.map(\.file)
                ) { _ in }
                print(String(format: "read in %.1f s", Date().timeIntervalSince(reading)))
                SurfaceLoader.store(kinds, for: t)
                printShares(kinds)
            } catch {
                print("error: \(error.localizedDescription)")
            }
            done.signal()
        }
        done.wait()
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
} else if let flag = arguments.firstIndex(of: "--hours"), arguments.count > flag + 1 {
    // `GPeeks --hours "Mo-Fr 08:00-18:00; Sa 09:00-13:00"` prints how GPeeks reads opening
    // hours: for each day of a week the hours at which the place is open.
    if let hours = OpeningHours(arguments[flag + 1]) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        // 4 January 2027 is a Monday.
        let monday = calendar.date(from: DateComponents(year: 2027, month: 1, day: 4))!
        for (day, name) in ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"].enumerated() {
            let row = (0..<48).map {
                hours.isOpen(
                    at: monday.addingTimeInterval(Double(day) * 86400 + Double($0) * 1800 + 60), in: calendar.timeZone)
                    ? "#" : "."
            }
            print(name, row.joined())
        }
    } else {
        print("not read")
    }
} else if let flag = arguments.firstIndex(of: "--supply"), arguments.count > flag + 1 {
    // `GPeeks --supply file.gpx` reads the places for supply along the track from the map
    // data on disk and prints how many of each kind, and those the panel's defaults choose.
    do {
        let t = try GPXLoader.load(url: URL(fileURLWithPath: arguments[flag + 1]))
        let points: [SupplyLoader.TrackPlace] = t.points.map {
            ($0.coordinate.latitude, $0.coordinate.longitude, $0.distance)
        }
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            do {
                let places = stride(from: 0, to: points.count, by: max(1, points.count / 600)).map {
                    (latitude: points[$0].latitude, longitude: points[$0].longitude)
                }
                let extracts = try await OSMExtracts.covering(places)
                print("extracts:", extracts.map { "\($0.name) \($0.isDownloaded ? "on disk" : "missing")" })
                let started = Date()
                let found = try await SupplyLoader.load(
                    points: points, files: extracts.filter(\.isDownloaded).map(\.file)
                ) { _ in }
                print(
                    String(
                        format: "read in %.1f s: %d places within %.0f m", Date().timeIntervalSince(started),
                        found.count, SupplyLoader.baseReach))
                for kind in SupplyLoader.kinds {
                    let all = SupplyLoader.chosen(from: found, kinds: [kind], reach: SupplyLoader.baseReach)
                    print(
                        "  \(kind.rawValue): \(all.count), with opening hours \(all.filter { $0.hours != nil }.count), named \(all.filter { !$0.name.isEmpty }.count)"
                    )
                }
                let withHours = found.compactMap(\.hours)
                print("opening hours read: \(withHours.filter { OpeningHours($0) != nil }.count) of \(withHours.count)")
                for text in Set(withHours.filter { OpeningHours($0) == nil }).prefix(15) {
                    print("  not read: \(text)")
                }
                let chosen = SupplyLoader.chosen(
                    from: found, kinds: Set(SupplyLoader.defaultKinds), reach: SupplyLoader.defaultReach)
                print("chosen with the defaults: \(chosen.count)")
                for place in chosen.prefix(40) {
                    print(
                        String(
                            format: "  km %6.1f  %4.0f m  %@  %@  %@", place.distance / 1000, place.offset,
                            place.kind.rawValue + " \(place.rank)", place.title, place.hours ?? "-"))
                }
            } catch {
                print("error: \(error.localizedDescription)")
            }
            done.signal()
        }
        done.wait()
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
} else if let flag = arguments.firstIndex(of: "--stats"), arguments.count > flag + 1 {
    do {
        let t = try GPXLoader.load(url: URL(fileURLWithPath: arguments[flag + 1]))
        print(
            "name=\(t.name) segments=\(t.segments.count) points=\(t.points.count)",
            String(format: "km=%.2f up=%.0f down=%.0f", t.totalDistance / 1000, t.ascent, t.descent),
            "ele=\(t.minElevation.map { String(Int($0)) } ?? "-")..\(t.maxElevation.map { String(Int($0)) } ?? "-")")
        let onFoot = (t.settings ?? .defaults).sport.onFoot
        let limits = ClimbSettings.current(onFoot: onFoot)
        let climbs = GPXLoader.detectClimbs(
            t.stretches, minGain: limits.minGain, minGrade: limits.minGrade, onFoot: onFoot)
        let estimate = TimeEstimate(track: t, settings: (t.settings ?? .defaults).pace)
        let descents = GPXLoader.detectClimbs(
            t.stretches, minGain: limits.minGain, minGrade: limits.minGrade, descents: true)
        print(
            "climbs=\(climbs.count) descents=\(descents.count) waypoints=\(t.waypoints.count) sport=\((t.settings ?? .defaults).sport.rawValue) moving=\(estimate.map { Format.duration($0.movingTime) } ?? "-")"
        )
        // With the surface, where it was found before: what rougher ground adds.
        if let surface = t.savedSurface.isEmpty ? SurfaceLoader.cached(for: t) : t.savedSurface,
            let rough = TimeEstimate(track: t, settings: (t.settings ?? .defaults).pace, surface: surface)
        {
            let shares = SurfaceKind.allCases.map { kind in
                "\(kind) \(Int((Double(surface.filter { $0 == kind }.count) / Double(max(1, surface.count)) * 100).rounded())) %"
            }
            print("moving with surface=\(Format.duration(rough.movingTime)) (\(shares.joined(separator: ", ")))")
        }
        for w in t.waypoints.prefix(8) {
            print(
                "  wpt \(w.name) km=\(w.distance.map { Format.km($0) } ?? "off") sym=\(w.symbol ?? "-") kind=\(w.kind.rawValue) cutoff=\(w.cutoff.map { Format.clock($0) } ?? "-") source=\(w.source.map(String.init) ?? "-")"
            )
        }
        for d in descents.prefix(4) {
            print(
                "  descent \(d.id): km \(Format.km(d.startDistance)) \(Format.gain(d.gain)) avg \(Format.percent(d.averageGrade))"
            )
        }
        for c in climbs {
            print(
                "  \(c.id): km \(Format.km(c.startDistance)) +\(Format.km(c.length)) \(Format.gain(c.gain)) avg \(Format.percent(c.averageGrade)) max \(Format.percent(c.maxGrade))"
            )
        }
    } catch {
        print("error: \(error.localizedDescription)")
        exit(1)
    }
} else if arguments.contains("--mcp") {
    // `GPeeks --mcp` is what an assistant starts to use GPeeks' tools: it speaks the Model
    // Context Protocol on standard input and output and hands each call to the running app.
    MCPServer.runStdio()
} else {
    GPeeksApp.main()
}
