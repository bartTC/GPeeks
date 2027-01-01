import AppKit
import CoreLocation
import SwiftUI
import UniformTypeIdentifiers

/// How far a long piece of work on the map data is, for a progress bar: a text and a share
/// from 0 to 1. An object of its own, so that a step forward redraws the bar alone.
final class SurfaceProgress: ObservableObject {
    @Published var text = ""
    @Published var value = 0.0
}

/// Whether the estimate reaches a cut-off: in time, only just, or not.
enum CutoffState {
    case ok, tight, late

    /// Dark enough to read as text on white, light enough on black; the system green and
    /// yellow are too light for text on white.
    var color: Color {
        func dynamic(_ dark: NSColor, _ light: NSColor) -> Color {
            Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light })
        }
        switch self {
        case .ok: return dynamic(.systemGreen, NSColor(red: 0.05, green: 0.45, blue: 0.15, alpha: 1))
        case .tight: return dynamic(.systemYellow, NSColor(red: 0.62, green: 0.42, blue: 0, alpha: 1))
        case .late: return Color.red
        }
    }
}

/// The state of one window: its file, the track read from it, the waypoints and what the
/// views show of them. The views read it and call it; it does the work.
@MainActor
final class ViewerModel: ObservableObject {
    /// The models of the open windows: each window has one, and with it a file of its own.
    private(set) static var all: [ViewerModel] = []
    /// Files asked for from outside before there was a window to take them.
    static var pending: [URL] = []
    /// Opens another window; set by the windows as they appear.
    static var newWindow: (() -> Void)?

    /// The model of the window in front, which the menus act on.
    static var front: ViewerModel? {
        for window in [NSApp.keyWindow, NSApp.mainWindow] {
            if let window, let model = all.first(where: { $0.window === window }) { return model }
        }
        return all.first
    }

    /// The window that has a file open, if any does: no file is open in two windows, where
    /// each would overwrite what the other saved.
    static func holder(of url: URL, except: ViewerModel? = nil) -> ViewerModel? {
        let path = url.standardizedFileURL.path
        return all.first { $0 !== except && $0.track != nil && $0.fileURL?.standardizedFileURL.path == path }
    }

    /// A file from outside, from the Finder or dropped on the Dock: its window comes to the
    /// front if it is open already; else it goes to a window without a file, else to a new one.
    static func openFromOutside(_ url: URL) {
        if let model = holder(of: url) {
            model.window?.makeKeyAndOrderFront(nil)
        } else if let empty = ([front].compactMap { $0 } + all).first(where: { $0.track == nil }) {
            empty.window?.makeKeyAndOrderFront(nil)
            empty.openInBackground(url: url)
        } else {
            // The new window's model takes it, see init.
            pending.append(url)
            newWindow?()
        }
    }

    /// ⌘W: the window in front, after asking about unsaved changes if it is one of ours.
    static func closeFrontWindow() {
        if let key = NSApp.keyWindow, let model = all.first(where: { $0.window === key }) {
            model.closeWindow()
        } else {
            NSApp.keyWindow?.performClose(nil)
        }
    }

    private(set) weak var window: NSWindow?
    /// The toolbar of that window, which reads this model as the views do.
    private var toolbar: WindowToolbar?
    private var closeObserver: NSObjectProtocol?
    private var scrollMonitor: Any?

    /// The red button calls this object instead of closing the window at once.
    private final class Closer: NSObject {
        weak var model: ViewerModel?
        @MainActor @objc func close() { model?.closeWindow() }
    }
    private let closer = Closer()

    /// Called once the window of this model's views is known.
    func attach(to window: NSWindow) {
        guard self.window !== window else { return }
        self.window = window
        let toolbar = WindowToolbar(model: self)
        toolbar.install(in: window)
        self.toolbar = toolbar
        closer.model = self
        // Closing asks about unsaved changes first; SwiftUI offers no place for that.
        let button = window.standardWindowButton(.closeButton)
        button?.target = closer
        button?.action = #selector(Closer.close)
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.windowClosed() }
        }
    }

    func closeWindow() {
        window?.makeKeyAndOrderFront(nil)
        guard confirmDiscard() else { return }
        window?.close()
    }

    /// Ends a model that has no window to close: what it has running stops, as it does when a
    /// window closes.
    func retire() { windowClosed() }

    private func windowClosed() {
        invalidateFileWork()
        Self.all.removeAll { $0 === self }
        closeDeviceWindow()
        watcher?.invalidate()
        watcher = nil
        autosave?.cancel()
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        closeObserver = nil
        settingsObserver = nil
        scrollMonitor = nil
    }

    /// One boundary for all work belonging to the current file, including cached geocoding.
    private func invalidateFileWork() {
        finishBackgroundSave()
        loadCount += 1
        mapRevision += 1
        readGeneration += 1
        openTask?.cancel()
        openTask = nil
        reloadTask?.cancel()
        reloadTask = nil
        geocoder.cancelGeocode()
        autosave?.cancel()
        autosave = nil
        surfaceTask?.cancel()
        surfaceTask = nil
        surfaceDiskTask?.cancel()
        surfaceDiskTask = nil
        surfaceDiskTried = false
        supplyTask?.cancel()
        supplyTask = nil
        resetElevation()
    }

    /// Back to the window without a file, with the list of the files opened last.
    func closeFile() {
        guard track != nil else {
            invalidateFileWork()
            return
        }
        guard confirmDiscard() else { return }
        closeDeviceWindow()
        invalidateFileWork()
        setSurface([])
        surfaceState = .idle
        resetSupply()
        track = nil
        trackName = ""
        savedName = ""
        renaming = false
        waypoints = []
        waypointVersion += 1
        fileURL = nil
        saveURL = nil
        hasUnsavedChanges = false
        autosaveFailed = false
        editingWaypoint = nil
        editingEnd = nil
        markedRow = nil
        hoverIndex = nil
        hoveredClimb = nil
        hoveredStage = nil
        zoom = nil
        selectedSection = nil
        dragSelection = nil
        visibleGrades = []
        sectionStats = nil
        estimate = nil
        climbs = []
        descents = []
        savedSettings = .defaults
        fileSettings = .defaults
        notes = ""
        savedNotes = ""
        startDate = nil
        darkSpans = []
        sunEvents = []
        knownStamp = nil
        pendingStamp = nil
        resetElevation()
        resetHistory()
    }

    private var openTask: Task<Void, Never>?
    private var reloadTask: Task<Void, Never>?
    private var readGeneration = 0
    private var documentRevision = 0
    private var pendingSave: DocumentSaveJob?
    private var saveSequence = 0
    /// Substituted by tests to hold a read while the user changes files.
    var readDocument: @Sendable (URL) async throws -> GPXTrack = { try await DocumentReader.load($0) }

    nonisolated private static let recentKey = "recentFiles"

    @Published var track: GPXTrack?
    var readOnly: Bool { track?.readOnly == true }
    var documentTitle: String {
        guard track != nil else { return "GPeeks" }
        return readOnly ? trackName + " — " + L("Read Only") : trackName
    }

    /// The plan is readable, but writing any part of it could discard newer data.
    var askReadOnly: (GPXRequirements) -> Bool = { required in
        if UserDefaults.standard.bool(forKey: ViewerModel.unattendedKey) { return true }
        let alert = NSAlert()
        alert.messageText = L("Open this route as read-only?")
        alert.informativeText = GPXError.newerWriter(required).localizedDescription
        alert.addButton(withTitle: L("Open Read-Only"))
        alert.addButton(withTitle: L("Cancel")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L("Check for Updates…"))
        let choice = alert.runModal()
        if choice == .alertThirdButtonReturn { AppUpdates.shared.check(.file(required)) }
        return choice == .alertFirstButtonReturn
    }

    @Published private var failure: (message: String, requirements: GPXRequirements?)?
    var errorMessage: String? {
        get { failure?.message }
        set { failure = newValue.map { ($0, nil) } }
    }
    var updateRequirements: GPXRequirements? { failure?.requirements }

    private func reportFileError(_ error: Error, saving: Bool = false) {
        let issue = error as? GPXError
        let message =
            saving ? String(format: L("Saving failed: %@"), error.localizedDescription) : error.localizedDescription
        failure = (message, issue?.updateRequirements)
    }

    /// Something to tell that is no error, under a heading of its own. The window shows it;
    /// the model does not, so that it does not wait for an answer where there is no window.
    struct Notice: Equatable {
        let title: String
        let text: String
    }
    @Published var notice: Notice?
    /// Index into track.points of the point under the mouse in the elevation profile.
    @Published var hoverIndex: Int?
    /// Work tied to a file remains valid when only the heights change.
    private(set) var loadCount = 0
    /// The map also redraws the track when it gets new heights.
    @Published private(set) var mapRevision = 0

    /// The part of the track shown in the elevation profile and on the map, in metres from the
    /// start; nil for the whole track.
    @Published private(set) var zoom: ClosedRange<Double>?
    /// The elevation profile's stretches for the current zoom.
    @Published private(set) var visibleGrades: [GradeSegment] = []
    /// Figures for the zoomed part; nil when the whole track is shown.
    @Published private(set) var sectionStats: SectionStats?
    /// The range being dragged out in the elevation profile, in metres.
    @Published var dragSelection: ClosedRange<Double>?
    /// Kilometres and metres, or miles and feet; published so that everything showing a number
    /// is drawn anew when the setting changes.
    @Published private(set) var units = Units.current
    /// Whether the profile has a second row of labels above it: set by the profile itself, when
    /// a cut-off or stop has to move up out of the way of a waypoint's symbol.
    @Published var profileLabelLift = false
    /// Climb.key of the climb or descent the zoom was set to, if any.
    @Published private(set) var selectedSection: String?
    @Published private(set) var estimate: TimeEstimate?
    /// The climbs and descents of the track under the current ClimbSettings, in route order.
    @Published private(set) var climbs: [Climb] = []
    @Published private(set) var descents: [Climb] = []
    /// The planned start, if the user has set one. Makes times of day and daylight available.
    @Published private(set) var startDate: Date?
    /// The parts of the track covered at dusk, dawn or night; empty without a start time.
    @Published private(set) var darkSpans: [DarkSpan] = []
    var shownDarkSpans: [DarkSpan] { fileSettings.dayNight ? darkSpans : [] }
    /// Every sunset and sunrise between start and finish, in order; empty without a start time.
    @Published private(set) var sunEvents: [SunEvent] = []
    /// Most recently opened first.
    @Published private(set) var recentFiles: [URL] = []

    /// The file's waypoints and those added here, in route order; off the track last.
    @Published private(set) var waypoints: [Waypoint] = []
    /// The time zone at the start of the track; until it is known, the Mac's.
    @Published private(set) var timeZone = TimeZone.current

    /// Times of day as they are at the track, see Format.
    func clock(_ date: Date) -> String { Format.clock(date, in: timeZone) }
    func time(_ date: Date) -> String { Format.time(date, in: timeZone) }
    func weekday(_ date: Date) -> String { Format.weekday(date, in: timeZone) }
    var calendar: Calendar { Format.calendar(in: timeZone) }
    private let geocoder = CLGeocoder()

    /// Changes with every change to the waypoints, so the map can redraw them.
    @Published private(set) var waypointVersion = 0
    @Published private(set) var hasUnsavedChanges = false
    /// The name of the track as the window shows it: the file's, or the one it was given here.
    /// Empty while no file is open.
    @Published private(set) var trackName = ""
    /// The name as the file has it: another one is a change to save.
    private var savedName = ""
    /// Whether the panel that asks for the track's name is open, and the text typed into it.
    @Published var renaming = false
    @Published var nameDraft = ""

    /// Opens the panel that asks for the track's name, with the name it has.
    func askForName() {
        guard !readOnly, track != nil else { return }
        nameDraft = trackName
        renaming = true
    }

    /// The panel's OK and its return key.
    func commitName() {
        rename(to: nameDraft)
        renaming = false
    }

    /// Gives the track another name. One of nothing but spaces is no name: the track keeps its own.
    func rename(to text: String) {
        guard !readOnly else { return }
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard track != nil, !name.isEmpty, name != trackName else { return }
        trackName = name
        record(L("Rename Track"))
        fileChanged()
    }

    /// The notes on the route as a whole: free text of the athlete's about the tour, shown
    /// in the side panel and in the route plan, and kept in the file in an element of GPeeks'
    /// own, which no device reads. Empty for none.
    @Published private(set) var notes = "" {
        didSet {
            if markedRow == .notes, !hasNotes { markedRow = nil }
        }
    }
    /// The notes as the file has them: other ones are a change to save.
    private var savedNotes = ""
    /// Whether there are notes: a text of nothing but spaces and line breaks is none.
    var hasNotes: Bool { !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Takes the text of the notes, as it is typed or as an assistant gives it.
    func setNotes(_ text: String) {
        guard !readOnly, track != nil, text != notes else { return }
        notes = text
        // The letters typed one after the other are one step to take back.
        record(L("Edit Notes"), key: "notes")
        fileChanged()
    }

    /// Id of the waypoint shown in the editor of the side panel.
    @Published var editingWaypoint: Int? {
        didSet {
            if editingWaypoint != nil, markedRow != nil { markedRow = nil }
            if editingWaypoint != nil, editingEnd != nil { editingEnd = nil }
            // The editor opens beside its row, so a folded row comes out first.
            if let editingWaypoint { unfoldOffTrack(for: editingWaypoint) }
        }
    }
    /// The start and the finish of the route, the first and the last row of the list of
    /// waypoints, where their times are set.
    enum RouteEnd { case start, finish }
    /// Which of start and finish has its editor open in the side panel. One editor at a time:
    /// opening it closes a waypoint's.
    @Published var editingEnd: RouteEnd? {
        didSet {
            if editingEnd != nil, editingWaypoint != nil { editingWaypoint = nil }
        }
    }
    /// The export panes can also mark the ride notes. Only a waypoint has a marker
    /// on the map and a matching stage and side panel entry.
    @Published private var markedRow: ExportRow?
    var markedWaypoint: Int? {
        if case .waypoint(let id) = markedRow { return id }
        return nil
    }
    /// The waypoint that is set off: the one being edited, or else the marked one.
    var activeWaypoint: Int? { editingWaypoint ?? markedWaypoint }
    /// The window that chooses the device of the file, tells what is written for it and
    /// exports a copy (DeviceTable). A panel: it does not become the main window, so the menus
    /// go on acting on the file's window.
    private(set) var deviceWindow: NSPanel?
    let exportHover = ExportHover()
    @Published private(set) var showsCompanion = false
    var activeExportRow: ExportRow? { editingWaypoint.map(ExportRow.waypoint) ?? markedRow }

    func selectExportRow(_ row: ExportRow) {
        switch row {
        case .waypoint(let id): mark(waypoint: id)
        case .notes:
            editingWaypoint = nil
            editingEnd = nil
            markedRow = .notes
        }
    }

    func showCompanion(_ shown: Bool) {
        if showsCompanion != shown { showsCompanion = shown }
    }

    /// Chooses the device the file is written for: a change to the file like any other, which
    /// can be undone and is saved.
    func chooseDevice(_ profile: DeviceProfile, defaults: UserDefaults = .standard) {
        guard profile != fileSettings.profile else { return }
        fileSettings.profile = profile
        if fileSettings.profile == profile { profile.storeLastUsed(in: defaults) }
    }

    /// What is written of each waypoint for the device of the file, by the waypoint's id.
    var deviceRows: [Int: DeviceRow] {
        DeviceRow.rows(
            for: waypoints, on: track?.points ?? [], profile: fileSettings.profile, export: fileSettings.export,
            zone: timeZone, start: startDate)
    }

    /// What is to be said of the cut-offs in the FIT course as a whole; nothing for a device
    /// without one.
    var courseNotes: [String] {
        let profile = fileSettings.profile
        guard profile.fitTypes != nil else { return [] }
        let finish = FITCourse.cutoff(fileSettings.cutoff, from: startDate)
        var notes: [String] = []
        switch finish {
        case nil, .countdown: break
        case .noStart: notes.append(L("No cut-off at the finish, the route has no start time."))
        case .beforeStart: notes.append(L("No cut-off at the finish, it is before the start."))
        case .tooLate: notes.append(L("No cut-off at the finish, it is too long after the start."))
        }
        let counted =
            FITCourse.points(of: waypoints, on: track?.points ?? [], types: [:], export: fileSettings.export)
            .map { FITCourse.cutoff($0.cutoff, from: startDate) } + [finish]
        let counts = counted.contains { if case .countdown = $0 { true } else { false } }
        if counts, let startDate {
            notes.append(
                String(
                    format: L(
                        "On the %@ a cut-off is a countdown that begins when you start, not a time of day. Start at %@ as planned and it ends on time. Start 20 minutes late and it ends 20 minutes late."
                    ), profile.shortName, clock(startDate)))
        }
        return notes
    }

    /// The FIT course of the route, for a device that takes one; nil for any other.
    func course(now: Date = Date()) -> Data? {
        guard let types = fileSettings.profile.fitTypes, let track else { return nil }
        let times = self.times
        // Without heights there is no estimate: the speed on the flat then puts the records in
        // their order.
        let steady = max(0.5, fileSettings.pace.flatSpeed)
        return FITCourse.file(
            name: trackName, sport: fileSettings.sport, track: track.points,
            elapsed: { times?.elapsed(at: $0) ?? $0 / steady }, start: startDate, now: now,
            finishCutoff: fileSettings.cutoff,
            points: FITCourse.points(of: waypoints, on: track.points, types: types, export: fileSettings.export))
    }

    /// The route as Companion's timeline shows it, from the finish down to the start.
    var timeline: [TimelineRow] {
        guard let track else { return [] }
        return TimelineRow.rows(
            of: waypoints, length: track.totalDistance, finishCutoff: fileSettings.cutoff, start: startDate,
            arrival: clockTime(at: track.totalDistance))
    }

    /// The name of a copy for the device: the file's own with the device behind it, so that
    /// the copy cannot be taken for the plan.
    var exportName: String? { exportNames.first }

    /// The names of all files of an export: the GPX file, and the FIT course of the same name
    /// for a device that takes one.
    var exportNames: [String] {
        guard let file = saveURL ?? fileURL else { return [] }
        let name = file.deletingPathExtension().lastPathComponent + " " + fileSettings.profile.shortName
        return fileSettings.profile.fileExtensions.map { name + "." + $0 }
    }

    /// An export aimed at the open file, or at one open in another window.
    struct ExportOverOpenFile: Error {}

    /// Writes a copy of the file as saving would write it now, unsaved changes included, and
    /// leaves the open file as it is: where it is, what is unsaved in it, and which of its
    /// waypoints each one here came from. For a device that takes a FIT course, the course goes
    /// beside the copy under the same name.
    func export(to target: URL) throws {
        guard !readOnly, track != nil, let source = fileURL else { return }
        finishBackgroundSave()
        let taken = [source, saveURL].compactMap { $0?.standardizedFileURL }
        if taken.contains(target.standardizedFileURL) || Self.holder(of: target, except: self) != nil {
            throw ExportOverOpenFile()
        }
        try GPXWriter.write(
            waypoints, settings: fileSettings, notes: notes, elevations: loadedElevations,
            name: trackName == savedName ? nil : trackName, reversed: reversedSinceSave, source: source, to: target,
            in: timeZone, surface: surfaceForSave)
        if let course = course() {
            try course.write(to: target.deletingPathExtension().appendingPathExtension("fit"), options: .atomic)
        }
    }

    /// Asks where the copy for the device is to go, and writes it.
    func exportForDevice() {
        guard !readOnly, track != nil, let source = fileURL, let name = exportName else { return }
        let panel = NSSavePanel()
        panel.title = L("Export for Device")
        panel.prompt = L("Export")
        panel.allowedContentTypes = [UTType(filenameExtension: "gpx") ?? .xml]
        panel.directoryURL = source.deletingLastPathComponent()
        panel.nameFieldStringValue = name
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try export(to: url)
        } catch is ExportOverOpenFile {
            errorMessage = L("An export cannot replace an open route. Choose another name.")
        } catch {
            reportFileError(error, saving: true)
        }
    }

    /// What the share button of that window hands on: the same files, under the same names.
    var sharedForDevice: [SharedExport] {
        guard var shared, let name = exportName else { return [] }
        shared.name = name
        var files = [SharedExport.gpx(shared)]
        if let course = course(), let name = exportNames.last { files.append(.course(course, name: name)) }
        return files
    }

    /// Whether the hidden waypoints are written for the device too.
    func includeHidden(_ include: Bool, defaults: UserDefaults = .standard) {
        let export: WaypointExport = include ? .all : .shown
        guard export != fileSettings.export else { return }
        fileSettings.export = export
        if fileSettings.export == export { export.storeLastUsed(in: defaults) }
    }

    /// Opens that window, or brings it to the front.
    func showDeviceTable() {
        guard track != nil else { return }
        if let deviceWindow {
            deviceWindow.makeKeyAndOrderFront(nil)
            return
        }
        // High enough for the waypoints there are, within reason.
        let height = min(720, max(520, CGFloat(waypoints.count) * 46 + 250))
        let width = 860 + (showsCompanion ? DeviceTable.previewWidth : 0)
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = false
        panel.title = L("Export for Device")
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .right
        let button = NSHostingView(rootView: CompanionToggle().environmentObject(self))
        button.setFrameSize(button.fittingSize)
        accessory.view = button
        panel.addTitlebarAccessoryViewController(accessory)
        panel.contentView = NSHostingView(rootView: DeviceTable().environmentObject(self))
        // Over the middle of the file's window.
        if let frame = window?.frame {
            var rect = panel.frame
            rect.origin = NSPoint(x: frame.midX - rect.width / 2, y: frame.midY - rect.height / 2)
            panel.setFrame(panel.constrainFrameRect(rect, to: window?.screen), display: false)
        } else {
            panel.center()
        }
        deviceWindow = panel
        panel.makeKeyAndOrderFront(nil)
    }

    private func closeDeviceWindow() {
        deviceWindow?.close()
        deviceWindow = nil
    }
    /// Where the mouse can be on a waypoint.
    enum HoverPlace { case map, profile, list, stages }
    /// Id of the waypoint the mouse is on, wherever that is: its marker on the map, its symbol
    /// above the profile, its row in the side panel's list or in the table of stages. It is
    /// set off in all of them. Set by hover(waypoint:from:inside:).
    @Published private(set) var hoveredWaypoint: Int?
    /// Where the mouse is on it. The callout is shown there, and only on the map and above
    /// the profile: the list and the table say it all themselves.
    private(set) var hoveredWaypointPlace = HoverPlace.list
    /// On the map, the marker's frame in the map's view, from its top left: the callout is put beside it.
    private(set) var hoveredMarkerFrame = CGRect.zero

    /// The mouse came onto a waypoint or left it. On the map, frame is that of its marker.
    /// The side panel's list does not scroll to it: the callout says it all, and a list that
    /// moves beside the mouse only takes the eye away.
    func hover(waypoint id: Int, from place: HoverPlace, inside: Bool, frame: CGRect = .zero) {
        guard inside else {
            if hoveredWaypoint == id { clearHoveredWaypoint() }
            return
        }
        // While a list or the map scrolls, its rows and markers only pass under the mouse.
        if scrolling { return }
        guard hoveredWaypoint != id || hoveredWaypointPlace != place || hoveredMarkerFrame != frame else { return }
        hoveredWaypointPlace = place
        hoveredMarkerFrame = frame
        hoveredWaypoint = id
    }

    func clearHoveredWaypoint() {
        if hoveredWaypoint != nil { hoveredWaypoint = nil }
    }
    /// The waypoint whose symbol in the list is under the mouse: it shows the eye that hides it.
    @Published var hoveredWaypointIcon: Int?
    /// When the last scroll or zoom event came. While a list or the map scrolls, its rows and markers
    /// pass under the mouse; setting each of them off in turn would redraw map and profile for every
    /// one and make scrolling crawl.
    private var lastScroll = Date.distantPast
    var scrolling: Bool { Date().timeIntervalSince(lastScroll) < 0.3 }
    /// The waypoints that are drawn: all but the hidden ones.
    var shownWaypoints: [Waypoint] { waypoints.filter { !$0.hidden } }
    /// Key of the climb or descent whose label, number or row is under the mouse; its part
    /// of the track is set off on the map and in the profile.
    @Published var hoveredClimb: String?

    /// The stage under the mouse in the table of stages; set off on the map like a climb.
    @Published var hoveredStage: ClosedRange<Double>?

    var hoveredClimbRange: ClosedRange<Double>? {
        if let hoveredStage { return hoveredStage }
        guard let key = hoveredClimb else { return nil }
        return (climbs + descents).first { $0.key == key }?.range
    }

    func hover(climb key: String, inside: Bool) {
        if inside, scrolling { return }
        if inside {
            if hoveredClimb != key { hoveredClimb = key }
        } else if hoveredClimb == key {
            hoveredClimb = nil
        }
    }

    /// A request to the side panel's list to bring an entry into view: the key of a climb or
    /// descent, or "w" and the id of a waypoint. Made by clicks on the map and the profile,
    /// not by clicks in the list itself, which would make the list jump.
    struct ListReveal: Equatable {
        let key: String
        let count: Int
        let at: Date

        /// The waypoint it is about, if it is about one: their keys are "w" and the id.
        var waypointID: Int? { key.hasPrefix("w") ? Int(key.dropFirst()) : nil }
    }
    @Published private(set) var listReveal: ListReveal?

    func revealInList(_ key: String) {
        listReveal = ListReveal(key: key, count: (listReveal?.count ?? 0) + 1, at: Date())
    }
    /// Settings of the gradient colours: whether climbs are coloured at all, and whether they
    /// have flags; the same for descents; and a whole climb or descent in the one colour of its
    /// average instead of every stretch in its own.
    nonisolated static let showClimbsKey = "showClimbPins"
    nonisolated static let showWaypointsKey = "showWaypoints"
    nonisolated static let colorClimbsKey = "showClimbColors"
    nonisolated static let averageColorKey = "averageColor"
    nonisolated static let colorDescentsKey = "colorDescents"
    nonisolated static let showDescentsKey = "showDescentPins"
    nonisolated static let lineWidthKey = "trackLineWidth"
    static let defaultLineWidth = 3.5

    /// A part of the track drawn in one gradient colour (index into GradePalette.all).
    struct GradeSpan: Identifiable {
        let id: Int
        let range: ClosedRange<Double>
        let band: Int
    }

    /// What is not to be coloured: no band of the palette. The map draws it in its neutral
    /// colour (TrackColors), the profile plain.
    static let neutralBand = -1

    /// The colour of a place on the track: within a climb or descent that of its own gradient
    /// (detail) or of the average gradient of the whole climb, and grey outside of them.
    func gradeBand(at distance: Double, grade: Double, detail: Bool, climbs colourClimbs: Bool, descents: Bool) -> Int {
        // Only the climbs and descents that the settings let through are coloured: what is
        // too small to count as a climb stays plain.
        if colourClimbs, let climb = climbs.first(where: { $0.range.contains(distance) }) {
            return GradePalette.bandIndex(forGrade: detail ? grade : climb.averageGrade, onFoot: climb.onFoot)
        }
        if descents, let descent = self.descents.first(where: { $0.range.contains(distance) }) {
            return GradePalette.bandIndex(forGrade: detail ? grade : descent.averageGrade, onFoot: descent.onFoot)
        }
        // Outside of them the track has no colour of the scale: a gentle rise within a climb
        // is green, the same rise elsewhere is not.
        return Self.neutralBand
    }

    /// Whether a place lies in a climb or a descent, as far as those are coloured.
    func isColoured(at distance: Double, climbs colourClimbs: Bool, descents: Bool) -> Bool {
        (colourClimbs && climbs.contains { $0.range.contains(distance) })
            || (descents && self.descents.contains { $0.range.contains(distance) })
    }

    /// What a place on the track is drawn in: nothing of its own, the colour of a band of the
    /// gradient (index into GradePalette.all), or that of its surface.
    enum Fill: Equatable {
        case plain
        case grade(Int)
        case surface(SurfaceKind)
    }

    /// The gradient lies on the surface: a climb or descent that is coloured has the colour of
    /// its gradient, the rest of the track that of its surface where that is shown and known,
    /// and plain where neither is.
    func fill(at distance: Double, grade: Double, detail: Bool, climbs: Bool, descents: Bool, surface: Bool) -> Fill {
        if isColoured(at: distance, climbs: climbs, descents: descents) {
            return .grade(gradeBand(at: distance, grade: grade, detail: detail, climbs: climbs, descents: descents))
        }
        if surface, let kind = surfaceKind(at: distance) { return .surface(kind) }
        return .plain
    }

    /// The whole track cut into parts of one colour, for the line on the map.
    func gradeSpans(detail: Bool, climbs: Bool, descents: Bool) -> [GradeSpan] {
        guard let track, !track.stretches.isEmpty else { return [] }
        let bands = track.stretches.map {
            gradeBand(
                at: ($0.startKm + $0.endKm) * 500, grade: $0.grade, detail: detail, climbs: climbs, descents: descents)
        }
        var spans: [GradeSpan] = []
        var start = 0
        for index in 1...bands.count where index == bands.count || bands[index] != bands[start] {
            spans.append(
                GradeSpan(
                    id: spans.count,
                    range: (track.stretches[start].startKm * 1000)...(track.stretches[index - 1].endKm * 1000),
                    band: bands[start]))
            start = index
        }
        return spans
    }

    enum SurfaceState: Equatable {
        case idle
        /// Map data has to be downloaded first: the regions' names and the size in bytes
        /// (0 if unknown).
        case needsData(String, Int64)
        /// At work: what is being done, and progress from 0 to 1.
        case loading(String, Double)
        case failed(String)
    }

    nonisolated static let showSurfaceKey = "showSurface"

    /// Removing the matches affects only this route until it is opened again.
    /// An explicit reload bypasses the old match cache and uses the regional maps.
    private enum SurfaceMode { case automatic, removed, refresh }
    @Published private var surfaceMode = SurfaceMode.automatic

    private let surfaceDefaults: UserDefaults?
    @Published private var surfaceEnabled: Bool
    var showsSurface: Bool { surfaceMode != .removed && surfaceEnabled }

    var surfaceControlTitle: String {
        if !surface.isEmpty { return L("Show Surface") }
        if case .loading = surfaceState { return L("Loading Surface Data…") }
        if surfaceDiskTask != nil { return L("Loading Surface Data…") }
        if case .needsData = surfaceState { return L("Load Surface Data…") }
        return L("Load Surface Data")
    }

    func showSurface(_ enabled: Bool) {
        if enabled && surfaceMode == .removed { surfaceMode = .refresh }
        if surfaceEnabled != enabled {
            surfaceEnabled = enabled
            surfaceDefaults?.set(enabled, forKey: Self.showSurfaceKey)
        }
        updateSurface()
    }

    var canRemoveSurface: Bool { !readOnly && !surface.isEmpty }

    func removeSurface() {
        guard canRemoveSurface else { return }
        endEditing()
        recorded.surface = surface
        restoreSurface([])
        record(L("Remove Surface Data"))
        fileChanged()
    }

    /// The stretches of the surface a part of the track stands for: those whose middle lies in
    /// it, or the one its own middle lies in where it is too short to hold the middle of any.
    private func surfaceStretches(in range: ClosedRange<Double>, of track: GPXTrack) -> ClosedRange<Int> {
        let count = track.stretchCount
        let step = track.totalDistance / Double(count)
        let first = max(0, Int((range.lowerBound / step - 0.5).rounded(.up)))
        let last = min(count, Int((range.upperBound / step - 0.5).rounded(.up))) - 1
        if first <= last { return first...last }
        let one = min(count - 1, Int((range.lowerBound + range.upperBound) / 2 / step))
        return one...one
    }

    /// A part of the track moved to the ends of the stretches changeSurface sets for it, in metres.
    func surfaceRange(for range: ClosedRange<Double>) -> ClosedRange<Double>? {
        guard let track, track.totalDistance > 0 else { return nil }
        let step = track.totalDistance / Double(track.stretchCount)
        let stretches = surfaceStretches(in: range, of: track)
        return (Double(stretches.lowerBound) * step)...(Double(stretches.upperBound + 1) * step)
    }

    /// Puts a class of ground on parts of the track, over what is matched there: for ground
    /// that somebody knows better than the map data. The stretches of a part take its class,
    /// from the later of two parts that overlap. Every other stretch keeps its class, and is
    /// unknown where nothing was matched. One step to undo.
    func changeSurface(_ parts: [(range: ClosedRange<Double>, kind: SurfaceKind)]) {
        guard !readOnly, let track, track.totalDistance > 0 else { return }
        let count = track.stretchCount
        var kinds = surface.count == count ? surface : Array(repeating: SurfaceKind.unknown, count: count)
        for part in parts {
            for index in surfaceStretches(in: part.range, of: track) { kinds[index] = part.kind }
        }
        // Stretches that are all unknown are no surface, as in a file.
        if !kinds.contains(where: { $0 != .unknown }) { kinds = [] }
        guard kinds != surface else { return }
        endEditing()
        recorded.surface = surface
        restoreSurface(kinds)
        record(L("Change Surface"))
        fileChanged()
    }

    private func restoreSurface(_ kinds: [SurfaceKind]) {
        surfaceTask?.cancel()
        surfaceTask = nil
        surfaceDiskTask?.cancel()
        surfaceDiskTask = nil
        surfaceState = .idle
        surfaceMode = kinds.isEmpty ? .removed : .automatic
        setSurface(kinds)
    }

    /// Whether the surface is worked out from what is on this Mac while it is not shown. On,
    /// but for the tests, which look for nothing in map data.
    nonisolated static let surfaceOnDiskKey = "surfaceOnDisk"
    /// Finds the surface from what is on this Mac alone (SurfaceLoader.onDisk). A test puts
    /// its own in place.
    var surfaceOnDisk: (@Sendable (GPXTrack) async throws -> [SurfaceKind]?)? = {
        try await SurfaceLoader.onDisk(for: $0)
    }
    /// Working out the surface from what is on this Mac, while it is not shown.
    @Published private(set) var surfaceDiskTask: Task<Void, Never>?
    /// Whether that was tried for the open file: once is enough, until map data comes.
    private var surfaceDiskTried = false
    /// The surface along the track, once fetched; empty before.
    @Published private(set) var surfaceSpans: [SurfaceSpan] = []
    @Published private(set) var surfaceState = SurfaceState.idle
    private var surface: [SurfaceKind] = []
    private(set) var surfaceTask: Task<Void, Never>?
    // Tests supply regional maps and results without touching the network or the user's cache.
    var prepareSurfaceMaps = MapDataLoader.prepare
    var readSurface = SurfaceLoader.load
    var cachedSurface = SurfaceLoader.cached
    var storeSurface = SurfaceLoader.store

    /// The file the track came from, or was last saved to.
    @Published private(set) var fileURL: URL?
    /// True while a change could not be written to the file.
    @Published private(set) var autosaveFailed = false
    private var autosave: DispatchWorkItem?
    nonisolated static let autosaveKey = "autosave"
    nonisolated static let skipRecentsKey = "skipRecents"
    /// The setting: write every change to the GPX file right away instead of asking.
    @Published private(set) var autosaveOn = UserDefaults.standard.bool(forKey: ViewerModel.autosaveKey)
    /// Set once the user has chosen where to save; saving again then goes there without asking.
    private var saveURL: URL?

    /// The setting: take over a file that another program changed without asking, as long as
    /// nothing here is unsaved.
    nonisolated static let autoreloadKey = "autoreload"
    /// Looks once a second whether another program has written the open file.
    private var watcher: Timer?
    /// The file's modification date as this app last read or wrote it.
    private var knownStamp: Date?
    /// A newer date seen on the last look: the file is read once it has stayed the same for
    /// one more look, so that a program still writing is not caught half way.
    private var pendingStamp: Date?

    /// What belongs to the route and is kept in its file: the planned start, and what the time
    /// estimate assumes for the route's sport. Each open file has its own.
    @Published var fileSettings = FileSettings.defaults {
        didSet {
            if readOnly && fileSettings != savedSettings {
                fileSettings = oldValue
                return
            }
            if fileSettings != oldValue { fileSettingsChanged(from: oldValue) }
        }
    }
    private var settings: PaceSettings { fileSettings.pace }
    /// The settings as the open file has them, or as they were when a file without any was
    /// opened: what differs from them is a change to save.
    private var savedSettings = FileSettings.defaults

    private func fileSettingsChanged(from old: FileSettings) {
        if track != nil, !restoring { record(L("Change Settings"), key: "settings") }
        if fileSettings.pace != old.pace {
            estimate = track.flatMap { TimeEstimate(track: $0, settings: settings, surface: surface) }
            // A file without settings of its own starts from what was used last.
            fileSettings.storeLastUsed()
        }
        if fileSettings.sport.onFoot != old.sport.onFoot {
            // What counts as a climb, and the colours of the gradient, are others on foot.
            detectClimbs()
            selectedSection = nil  // the numbering has changed
        }
        startDate = fileSettings.shownStart
        updateDaylight()
        if track != nil, !hasUnsavedChanges || autosaveOn, fileSettings != savedSettings { fileChanged() }
    }
    private var climbSettings = ClimbSettings.current(onFoot: false)
    private var settingsObserver: NSObjectProtocol?
    private var resignObserver: NSObjectProtocol?

    private let listed: Bool

    /// A model that is not listed is that of no window, such as the one of a Quick Look preview: no
    /// menu acts on it, and the file it holds counts as open in no window, so that a file can be
    /// in a preview and in a window at once.
    init(surfaceDefaults: UserDefaults? = .standard, listed: Bool = true) {
        self.listed = listed
        // A nil store lets a test exercise the switch without starting lookups in other windows.
        self.surfaceDefaults = surfaceDefaults
        surfaceEnabled = surfaceDefaults?.bool(forKey: Self.showSurfaceKey) ?? false
        // Keep the lookup local to this window. A test supplying matches for
        // one route must not start map reads in other open windows.
        if UserDefaults.standard.object(forKey: Self.surfaceOnDiskKey) as? Bool == false {
            surfaceOnDisk = nil
            missingMapsOnDisk = nil
        }
        // Scrolling moves a label or a row away from under the mouse without the mouse
        // leaving it, so nothing says that it is no longer pointed at.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify]) { [weak self] event in
            self?.lastScroll = Date()
            if let self, self.hoveredClimb != nil { self.hoveredClimb = nil }
            if let self, self.hoveredWaypointIcon != nil { self.hoveredWaypointIcon = nil }
            self?.clearHoveredWaypoint()
            return event
        }
        recentFiles = (UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? [])
            .map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        settingsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.settingsChanged() }
        }
        // What waits to be written is written when the user turns to another program: the
        // file may be what he goes there for.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { if let self, self.autosaveOn { self.saveNow() } }
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkFileInBackground() }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        watcher = timer
        guard listed else { return }
        Self.all.append(self)
        if !Self.pending.isEmpty {
            let url = Self.pending.removeFirst()
            DispatchQueue.main.async { self.openInBackground(url: url) }
        }
    }

    private static func stamp(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Remembers the file as it is now, so that our own reading and writing is not taken for
    /// a change from outside.
    private func noteStamp() {
        knownStamp = fileURL.flatMap(Self.stamp(of:))
        pendingStamp = nil
    }

    func checkFile() {
        guard track != nil, let url = fileURL, let stamp = Self.stamp(of: url), stamp != knownStamp else {
            pendingStamp = nil
            return
        }
        guard stamp == pendingStamp else {
            pendingStamp = stamp
            return
        }
        // A save of our own is on its way and settles the matter.
        if autosave != nil { return }
        acceptReload(Result { try GPXLoader.load(url: url) }, from: url, stamp: stamp)
    }

    private func acceptReload(_ result: Result<GPXTrack, Error>, from url: URL, stamp: Date) {
        knownStamp = stamp
        pendingStamp = nil
        let loaded: GPXTrack
        switch result {
        case .failure(let error):
            // Incomplete XML can still be in the middle of a write. Only report
            // a complete document with unsupported or invalid requirements.
            if let issue = error as? GPXError, issue.updateRequirements != nil || issue == .invalidCompatibility {
                reportFileError(issue)
            }
            return
        case .success(let track): loaded = track
        }
        // The setting spares the question where reloading loses nothing.
        let unasked = UserDefaults.standard.bool(forKey: Self.autoreloadKey) && !hasUnsavedChanges
        guard unasked || askReload(hasUnsavedChanges) else {
            // The window no longer shows what the file holds: that is a change to save.
            if !hasUnsavedChanges { fileChanged() }
            return
        }
        reload(loaded, from: url)
    }

    /// Asks whether to take over the file as another program left it; `unsaved` says whether
    /// the window has changes that this would discard. A test answers in its place.
    var askReload: (_ unsaved: Bool) -> Bool = { unsaved in
        // No one is there to answer: the window stays as it is.
        if UserDefaults.standard.bool(forKey: ViewerModel.unattendedKey) { return false }
        let alert = NSAlert()
        alert.messageText = L("The file was changed by another program")
        alert.informativeText = L(
            unsaved
                ? "You have unsaved changes to waypoints or settings. Reloading the file discards them."
                : "Without reloading, saving from this window writes over what the other program changed.")
        alert.addButton(withTitle: L("Reload"))
        alert.addButton(withTitle: L(unsaved ? "Keep My Changes" : "Don't Reload"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Takes over the file as another program left it. When only the waypoints differ, the
    /// view stays as it is: zoom, map section and the waypoint being edited.
    private func reload(_ loaded: GPXTrack, from url: URL) {
        guard let track else { return }
        let sameRoute =
            track.points.count == loaded.points.count
            && zip(track.points, loaded.points).allSatisfy {
                $0.coordinate.latitude == $1.coordinate.latitude && $0.coordinate.longitude == $1.coordinate.longitude
                    && $0.elevation == $1.elevation
            }
        if loaded.readOnly && !readOnly && !askReadOnly(loaded.requirements) { return }
        guard sameRoute, track.segments.map(\.count) == loaded.segments.map(\.count),
            track.savedSurface == loaded.savedSurface, track.requirements == loaded.requirements
        else {
            show(loaded, waypoints: loaded.waypoints, from: url)
            return
        }
        let edited = waypoints.first { $0.id == editingWaypoint }
        reversedSinceSave = false
        adopt(loaded.settings)
        trackName = loaded.name
        savedName = loaded.name
        notes = loaded.notes
        savedNotes = loaded.notes
        // The disk snapshots can agree even when a removal or its undo is still unsaved.
        if hasUnsavedChanges && surface != loaded.savedSurface {
            restoreSurface(loaded.savedSurface)
            if surface.isEmpty {
                surfaceMode = .automatic
                surfaceDiskTried = false
                updateSurface()
            }
        }
        estimate = TimeEstimate(track: track, settings: settings, surface: surface)
        waypoints = loaded.waypoints
        editingWaypoint = edited.flatMap { old in
            waypoints.first {
                $0.name == old.name && abs($0.coordinate.latitude - old.coordinate.latitude) < 1e-6
                    && abs($0.coordinate.longitude - old.coordinate.longitude) < 1e-6
            }?.id
        }
        clearHoveredWaypoint()
        hasUnsavedChanges = false
        autosaveFailed = false
        saveURL = saveURL == nil ? nil : url
        updateDaylight()
        waypointVersion += 1
        resetHistory()
    }

    /// UI entry point: parsing does not hold up the main actor. The synchronous entry point
    /// below remains available for command-line checks and deterministic model tests.
    @discardableResult
    func openInBackground(url: URL) -> Task<Void, Never>? {
        if let other = Self.holder(of: url, except: self) {
            other.window?.makeKeyAndOrderFront(nil)
            return nil
        }
        guard confirmDiscard() else { return nil }
        readGeneration += 1
        reloadTask?.cancel()
        reloadTask = nil
        let generation = readGeneration
        let revision = documentRevision
        let reader = readDocument
        openTask?.cancel()
        let task = Task { [weak self] in
            do {
                let loaded = try await reader(url)
                guard let self, self.readGeneration == generation, !Task.isCancelled else { return }
                if let other = Self.holder(of: url, except: self) {
                    other.window?.makeKeyAndOrderFront(nil)
                    return
                }
                // Edits made while the read was in flight still need a discard decision.
                guard self.documentRevision == revision || self.confirmDiscard() else { return }
                guard !loaded.readOnly || self.askReadOnly(loaded.requirements) else { return }
                self.autosaveFailed = false
                self.show(loaded, waypoints: loaded.waypoints, from: url)
            } catch {
                guard let self, self.readGeneration == generation, !Task.isCancelled else { return }
                self.reportFileError(error)
            }
        }
        openTask = task
        return task
    }

    /// The timer reads changed files off the main actor; a save, edit or newer file invalidates
    /// that read rather than letting it replace the current plan.
    func checkFileInBackground() {
        guard reloadTask == nil, pendingSave == nil, track != nil, let url = fileURL,
            let stamp = Self.stamp(of: url), stamp != knownStamp
        else { return }
        guard stamp == pendingStamp else {
            pendingStamp = stamp
            return
        }
        guard autosave == nil else { return }
        let generation = readGeneration
        let revision = documentRevision
        let reader = readDocument
        reloadTask = Task { [weak self] in
            let result: Result<GPXTrack, Error>
            do { result = .success(try await reader(url)) } catch { result = .failure(error) }
            guard let self, self.readGeneration == generation, !Task.isCancelled else { return }
            self.reloadTask = nil
            guard self.fileURL == url, self.documentRevision == revision,
                Self.stamp(of: url) == stamp
            else { return }
            self.acceptReload(result, from: url, stamp: stamp)
        }
    }

    func open(url: URL) {
        if listed, let other = Self.holder(of: url, except: self) {
            other.window?.makeKeyAndOrderFront(nil)
            return
        }
        guard confirmDiscard() else { return }
        autosaveFailed = false
        do {
            let loaded = try GPXLoader.load(url: url)
            guard !loaded.readOnly || askReadOnly(loaded.requirements) else { return }
            show(loaded, waypoints: loaded.waypoints, from: url)
        } catch {
            reportFileError(error)
        }
    }

    private nonisolated static let timeZonesKey = "trackTimeZones"

    /// Finds the time zone at the start of the track: from what was found before for a place
    /// nearby, else by asking Apple's geocoder (needs the network).
    private func findTimeZone(for loaded: GPXTrack) {
        geocoder.cancelGeocode()
        guard let start = loaded.points.first?.coordinate else { return }
        // Half a degree is well within one time zone almost everywhere.
        let key = "\((start.latitude * 2).rounded() / 2),\((start.longitude * 2).rounded() / 2)"
        let known = UserDefaults.standard.dictionary(forKey: Self.timeZonesKey) as? [String: String] ?? [:]
        if let zone = known[key].flatMap(TimeZone.init(identifier:)) {
            if zone != timeZone { timeZone = zone }
            return
        }
        if timeZone != .current { timeZone = .current }
        let generation = loadCount
        geocoder.reverseGeocodeLocation(CLLocation(latitude: start.latitude, longitude: start.longitude)) {
            [weak self] places, _ in
            guard let zone = places?.first?.timeZone else { return }
            Task { @MainActor [weak self] in
                self?.acceptTimeZone(zone, key: key, generation: generation)
            }
        }
    }

    /// A late geocoder response must not change another file, even at the same latitude.
    func acceptTimeZone(_ zone: TimeZone, key: String, generation: Int) {
        guard loadCount == generation, track != nil else { return }
        var known = UserDefaults.standard.dictionary(forKey: Self.timeZonesKey) as? [String: String] ?? [:]
        known[key] = zone.identifier
        UserDefaults.standard.set(known, forKey: Self.timeZonesKey)
        if zone != timeZone {
            timeZone = zone
            waypointVersion += 1
        }
    }

    /// Takes over the settings a file carries; one without any starts from FileSettings.defaults.
    private func adopt(_ loaded: FileSettings?) {
        let adopted = loaded ?? .defaults
        // First, so that taking them over is not taken for a change to save.
        savedSettings = adopted
        fileSettings = adopted
        startDate = adopted.shownStart
    }

    /// keepSettings: the file brings a new route only; the settings stay as they are.
    private func show(_ loaded: GPXTrack, waypoints list: [Waypoint], from url: URL, keepSettings: Bool = false) {
        invalidateFileWork()
        findTimeZone(for: loaded)
        if keepSettings {
            savedSettings = loaded.settings ?? .defaults
        } else {
            adopt(loaded.settings)
            notes = loaded.notes
        }
        savedNotes = loaded.notes
        track = loaded
        reversedSinceSave = false
        trackName = loaded.name
        savedName = loaded.name
        renaming = false
        waypoints = list
        waypointVersion += 1
        hasUnsavedChanges = false
        editingWaypoint = nil
        editingEnd = nil
        markedRow = nil
        fileURL = url
        saveURL = nil
        hoverIndex = nil
        surfaceMode = .automatic
        setSurface(loaded.savedSurface, newTrack: true)
        detectClimbs()
        setZoom(nil)
        surfaceState = .idle
        updateSurface()
        resetSupply()
        updateSupply()
        noteRecent(url)
        noteStamp()
        resetHistory()
    }

    func showReplacePanel() {
        guard !readOnly, track != nil else { return }
        let panel = NSOpenPanel()
        panel.title = L("Replace Track")
        panel.message = L(
            "Choose the GPX file with the new route. The waypoints of the open file are kept and put onto it.")
        panel.prompt = L("Replace")
        panel.allowedContentTypes = [UTType(filenameExtension: "gpx") ?? .xml]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            replaceTrack(with: url)
        }
    }

    /// Takes the route from another file and keeps the waypoints and the file's settings: for
    /// a route that was changed in another program, which may have dropped them. The other file becomes the open one;
    /// waypoints it has itself are added unless they are among ours already.
    func replaceTrack(with url: URL) {
        guard !readOnly, track != nil else { return }
        // The other file becomes the open one here.
        if Self.holder(of: url, except: self) != nil {
            errorMessage = L("This file is open in another window.")
            return
        }
        if autosaveOn { saveNow() }
        do {
            let loaded = try GPXLoader.load(url: url)
            try loaded.requirements.requireWriter()
            var kept = waypoints
            var astray = 0
            for index in kept.indices {
                // The file is another one: nothing of its text belongs to these waypoints.
                kept[index].source = nil
                let hit = GPXLoader.nearest(to: kept[index].coordinate, in: loaded.points)
                kept[index].locate(on: loaded.points, selected: kept[index].selectedDistance)
                // The height of the route where it has one; a route without heights takes none away.
                if let distance = kept[index].distance,
                    let height = loaded.points[loaded.pointIndex(at: distance)].elevation
                {
                    kept[index].elevation = height
                }
                if (hit?.metres ?? .infinity) > 100 { astray += 1 }
            }
            let carried = kept.count
            var nextID = kept.map(\.id).max() ?? 0
            for var other in loaded.waypoints {
                let here = CLLocation(latitude: other.coordinate.latitude, longitude: other.coordinate.longitude)
                let known = kept.prefix(carried).contains {
                    $0.name == other.name
                        && CLLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude).distance(
                            from: here) < 100
                }
                if known { continue }
                nextID += 1
                other.id = nextID
                kept.append(other)
            }
            kept.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
            // Only the route is taken from the other file: start time, ride settings and notes stay ours.
            show(loaded, waypoints: kept, from: url, keepSettings: true)
            if carried > 0 { waypointsChanged() }  // they are not in the new file yet
            if fileSettings != savedSettings { fileChanged() }  // nor are our settings
            if notes != savedNotes { fileChanged() }  // nor our notes

            if astray > 0 {
                notice = Notice(
                    title: L("Track replaced"),
                    text: String(
                        format: L("%d of the %d waypoints are now more than 100 m from the route. Check their places."),
                        astray, carried))
            }
        } catch {
            reportFileError(error)
        }
    }

    /// How many files opened lately are kept, which is how many the start window shows, and
    /// how many of them the menu lists.
    static let recentLimit = 100
    static let recentMenuLimit = 12

    /// The files opened lately once another was opened: that one first, and no file twice.
    static func recents(_ list: [URL], opening url: URL) -> [URL] {
        Array(([url] + list.filter { $0.path != url.path }).prefix(recentLimit))
    }

    /// Those of the files that are there now: one that is gone is not offered, in the menu or
    /// in the start window, but stays in the list, since a drive may only not be connected.
    static func present(_ list: [URL]) -> [URL] {
        list.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func noteRecent(_ url: URL) {
        // Test runs and Quick Look previews leave the list alone.
        if UserDefaults.standard.bool(forKey: Self.skipRecentsKey) { return }
        Self.keep(Self.recents(recentFiles, opening: url))
    }

    func removeRecent(_ url: URL) {
        Self.keep(recentFiles.filter { $0.path != url.path })
    }

    /// Empties the list of the files opened lately, for the menu's Clear Menu. The files stay
    /// where they are, and one that is open stays open.
    static func clearRecents() {
        keep([])
    }

    /// The list of the files opened lately as it is from now on: in the settings, and in every
    /// window, since all of them list the same files.
    private static func keep(_ list: [URL]) {
        UserDefaults.standard.set(list.map(\.path), forKey: recentKey)
        for model in all { model.recentFiles = list }
    }

    // MARK: Supply

    enum SupplyState: Equatable {
        case idle, loading
        /// Map data is missing: the regions' names and what there is to download, in bytes.
        case needsData(String, Int64)
        case failed(String)
    }

    /// All places for supply found along the track, whatever the panel chooses of them.
    @Published private(set) var supplyCache: SupplyLoader.Cache?
    @Published private(set) var supplyState = SupplyState.idle
    /// Whether the panel behind the toolbar's button is open.
    @Published var showSupplyPanel = false {
        didSet {
            if !showSupplyPanel { showMoreSupply = false }
            if showSupplyPanel != oldValue { updateSupply() }
        }
    }
    // Keep checkboxes in place while the user changes the expanded selection.
    @Published private(set) var supplySelectionAtExpansion: Set<SupplyKind>?
    var showMoreSupply: Bool {
        get { supplySelectionAtExpansion != nil }
        set { supplySelectionAtExpansion = newValue ? SupplySettings.kinds : nil }
    }
    private var supplyReach: Double?
    private(set) var supplyTask: Task<Void, Never>?
    /// The user agreed to a download while the suggestions were switched off: the map data is
    /// fetched and nothing more. The suggestions stay off until the user switches them on.
    private var supplyAgreed = false
    private var supplyMemo: (key: String, places: [SupplyPlace])?
    /// The names of the extracts the track needs that are not on this Mac, by the list of
    /// regions on disk; nil without such a list. Nothing is fetched. A test puts its own in place.
    var missingMapsOnDisk: (@Sendable ([(latitude: Double, longitude: Double)]) -> [String]?)? = { places in
        guard let extracts = try? OSMExtracts.coveringOnDisk(places), !extracts.isEmpty else { return nil }
        return extracts.filter { !$0.isDownloaded }.map(\.name)
    }
    /// What missingMapsOnDisk gave for the open track and the distance searched, worked out
    /// when the track is opened: the panel knows what to show the moment it opens. Nil while
    /// it is not known.
    private var supplyMissing: (reach: Double, names: [String])?
    private(set) var supplyMissingTask: Task<Void, Never>?
    /// The distance that was last looked up on disk: once is enough for each.
    private var supplyMissingTried: Double?
    // Tests supply regional maps and places without touching the network, the user's cache or
    // the stored setting.
    var prepareSupplyMaps = MapDataLoader.prepare
    var readSupply = SupplyLoader.load
    var cachedSupply = SupplyLoader.cached
    var storeSupply = SupplyLoader.store
    var supplyShown: () -> Bool = { SupplySettings.shown }
    var showSupply: (Bool) -> Void = { UserDefaults.standard.set($0, forKey: SupplySettings.showKey) }
    var setSupplyReach: (Double) -> Void = { UserDefaults.standard.set($0, forKey: SupplySettings.reachKey) }

    private func resetSupply() {
        supplyTask?.cancel()
        supplyTask = nil
        supplyCache = nil
        supplyReach = nil
        supplyState = .idle
        supplyAgreed = false
        supplyMemo = nil
        supplyMissingTask?.cancel()
        supplyMissingTask = nil
        supplyMissing = nil
        supplyMissingTried = nil
    }

    private func findMissingMaps(_ points: [SupplyLoader.TrackPlace], reach: Double) {
        guard let find = missingMapsOnDisk, supplyMissingTried != reach else { return }
        supplyMissingTried = reach
        let load = loadCount
        supplyMissingTask?.cancel()
        supplyMissingTask = Task { [weak self] in
            let missing = await Task.detached(priority: .userInitiated) {
                find(SupplyLoader.regionSamples(along: points, reach: reach))
            }.value
            guard let self, self.loadCount == load, !Task.isCancelled else { return }
            self.supplyMissingTask = nil
            if let missing { self.supplyMissing = (reach, missing) }
        }
    }

    /// Finds the places along the track if the user wants them suggested and they are not
    /// there yet. Map data that is missing is only downloaded once the user has agreed.
    /// Switched off, nothing is read; the open panel alone asks whether map data is missing,
    /// since that decides what it shows.
    func updateSupply(retry: Bool = false, download: Bool = false) {
        guard let track, track.totalDistance > 0 else { return }
        if download, !supplyShown() { supplyAgreed = true }
        let wanted = supplyShown() || supplyAgreed
        let reach = max(SupplyLoader.baseReach, SupplySettings.reach)
        let points: [SupplyLoader.TrackPlace] = track.points.map {
            ($0.coordinate.latitude, $0.coordinate.longitude, $0.distance)
        }
        if wanted {
            if supplyReach != reach {
                supplyTask?.cancel()
                supplyTask = nil
                supplyReach = reach
                supplyState = .idle
            }
            if supplyCache?.covers(reach) == true { return }
            switch supplyState {
            case .loading: return
            case .failed where !retry: return
            case .needsData where !retry && !download: return
            default: break
            }
        } else {
            if supplyState != .idle, !showSupplyPanel || retry {
                supplyTask?.cancel()
                supplyTask = nil
                supplyState = .idle
            }
            guard showSupplyPanel else { return findMissingMaps(points, reach: reach) }
            guard supplyState == .idle, supplyTask == nil, supplyCache?.covers(reach) != true else { return }
        }
        if supplyCache == nil, let cached = cachedSupply(track) {
            if wanted { supplyCache = cached }
            if cached.covers(reach) {
                supplyAgreed = false
                return
            }
        }
        let load = loadCount
        let prepare = prepareSupplyMaps
        let read = readSupply
        if !wanted, let missing = supplyMissing, missing.reach == reach {
            // Known from what is on this Mac: the panel opens with its settings or with the
            // question, and only the size of the download is still asked for.
            guard !missing.names.isEmpty else { return }
            supplyState = .needsData(missing.names.joined(separator: ", "), 0)
        } else {
            supplyState = .loading
            startSupplyPhase(L("Looking up the region …"), at: 0)
        }
        supplyTask?.cancel()
        supplyTask = Task { [weak self] in
            do {
                let places = SupplyLoader.regionSamples(along: points, reach: reach)
                let prepared = try await prepare(places, download) {
                    [weak self] phase, text, value in
                    Task { @MainActor [weak self] in
                        guard let self, self.loadCount == load, self.supplyReach == reach, self.supplyState == .loading,
                            self.supplyPhase != L("Reading the map data …"), value >= self.supplyProgress.value
                        else { return }
                        if self.supplyPhase != phase { self.startSupplyPhase(phase, at: value) }
                        self.setSupplyProgress(phase, text, value, load)
                    }
                }
                guard let self, self.loadCount == load, !Task.isCancelled else { return }
                let extracts: [OSMExtract]
                switch prepared {
                case .needsData(let names, let bytes):
                    self.supplyTask = nil
                    self.supplyMissing = (reach, names.components(separatedBy: ", "))
                    self.supplyState = .needsData(names, bytes)
                    return
                case .ready(let ready): extracts = ready
                }
                self.supplyMissing = (reach, [])
                guard self.supplyShown() else {
                    self.supplyTask = nil
                    self.supplyAgreed = false
                    self.supplyState = .idle
                    // The surface was waiting for the same map data.
                    if download, case .needsData = self.surfaceState { self.updateSurface(retry: true) }
                    return
                }
                let label = L("Reading the map data …")
                self.startSupplyPhase(label, at: 0)
                let found = try await read(points, extracts.map(\.file), reach) {
                    [weak self] value in
                    Task { @MainActor [weak self] in
                        guard self?.supplyReach == reach else { return }
                        self?.setSupplyProgress(label, label, value, load)
                    }
                }
                guard self.loadCount == load, !Task.isCancelled, let track = self.track else { return }
                let cache = SupplyLoader.Cache(places: found, reach: reach)
                self.storeSupply(cache, track)
                self.supplyTask = nil
                self.supplyAgreed = false
                self.supplyMemo = nil
                self.supplyCache = cache
                self.supplyState = .idle
                // The surface was waiting for the same map data; not shown, it can be worked out now.
                if case .needsData = self.surfaceState { self.updateSurface(retry: true) }
                if self.surface.isEmpty {
                    self.surfaceDiskTried = false
                    self.updateSurface()
                }
            } catch {
                guard let self, self.loadCount == load, !Task.isCancelled, !(error is CancellationError) else { return }
                self.supplyTask = nil
                if wanted {
                    self.supplyState = .failed(error.localizedDescription)
                } else if self.supplyState == .loading {
                    // A lookup for the panel alone says nothing when it fails: the panel shows its settings.
                    self.supplyState = .idle
                }
            }
        }
    }

    private var supplyPhase = ""
    /// How far finding the places is; see surfaceProgress.
    let supplyProgress = SurfaceProgress()

    private func startSupplyPhase(_ label: String, at value: Double) {
        supplyPhase = label
        supplyProgress.text = label
        supplyProgress.value = value
    }

    private func setSupplyProgress(_ phase: String, _ text: String, _ value: Double, _ load: Int) {
        guard loadCount == load, supplyPhase == phase, supplyState == .loading, value >= supplyProgress.value else {
            return
        }
        supplyProgress.text = text
        supplyProgress.value = value
    }

    // MARK: Map data, for the surface and the supply alike

    /// What the map data is being fetched or read for, in one: the surface's state while it
    /// has something to say, else the supply's. Both read the same files, and one view shows
    /// it and asks for the download, on the map and in the supply's panel.
    var mapDataState: SurfaceState {
        if showsSurface, surfaceState != .idle { return surfaceState }
        switch supplyState {
        case .idle: return .idle
        case .loading: return .loading(supplyProgress.text, 0)
        case .needsData(let names, let bytes): return .needsData(names, bytes)
        case .failed(let message): return .failed(message)
        }
    }

    var mapDataProgress: SurfaceProgress {
        showsSurface && surfaceState != .idle
            ? surfaceProgress : supplyProgress
    }

    /// Whether the map says what is going on with the map data. For the supply only while
    /// the suggestions are wanted: what the open panel asks by itself stays in the panel.
    /// Not while the supply's panel says it: the same question or progress would stand twice,
    /// side by side.
    var showsMapDataOnMap: Bool {
        if showSupplyPanel, supplyState != .idle { return false }
        if showsSurface, surfaceState != .idle { return true }
        return supplyState != .idle && (supplyShown() || supplyAgreed)
    }

    /// Only the Download button grants consent. A retry or a lookup following
    /// another lookup checks again for missing regions before fetching anything.
    func fetchMapData(download: Bool = false) {
        if download {
            guard case .needsData = mapDataState else { return }
            if showSupplyPanel, !supplyShown() { supplyAgreed = true }
        }
        if showsSurface, surfaceState != .idle {
            updateSurface(retry: true, download: download)
        } else {
            updateSupply(retry: true, download: download)
        }
        // The map shows the download from here on; the panel has nothing to choose until it has ended.
        if download { showSupplyPanel = false }
    }

    /// Stops the lookup or download under way and asks again where map data is still missing.
    /// What has arrived of a download stays on disk and is taken up by the next one.
    func cancelMapData() {
        if showsSurface, case .loading = surfaceState {
            surfaceTask?.cancel()
            surfaceTask = nil
            surfaceState = .idle
            if surfaceMode == .refresh { surfaceMode = .removed }
            updateSurface()
        } else if supplyState == .loading {
            supplyTask?.cancel()
            supplyTask = nil
            supplyAgreed = false
            supplyState = .idle
            updateSupply()
        }
    }

    /// A shorter search can avoid a download only when the surface doesn't need it too.
    var availableSupplyReach: Double? {
        guard case .needsData = supplyState, supplyShown(), !showsSurface || surfaceState == .idle,
            let supplyCache, !supplyCache.covers(SupplySettings.reach)
        else { return nil }
        return SupplyLoader.reachChoices.last(where: supplyCache.covers)
    }

    func declineMapData() {
        guard case .needsData = mapDataState else { return }
        if let reach = availableSupplyReach {
            setSupplyReach(reach)
            updateSupply()
            return
        }
        if showsSurface, surfaceState != .idle { showSurface(false) }
        if case .needsData = supplyState {
            if supplyShown() { showSupply(false) }
            showSupplyPanel = false
            updateSupply()
        }
    }

    /// The suggestions on show: all of the kinds and within the distance the panel chooses,
    /// without what is a waypoint already.
    var shownSupply: [SupplyPlace] {
        let reach = SupplySettings.reach
        guard supplyShown(), let supplyCache, supplyCache.covers(reach), !supplyCache.places.isEmpty else {
            return []
        }
        let supply = supplyCache.places
        let kinds = SupplySettings.kinds
        // The arrivals follow the start, the tempo and the stops.
        let plan =
            "\(startDate?.timeIntervalSince1970 ?? 0)|\(elapsed(at: track?.totalDistance ?? 0) ?? 0)|\(timeZone.identifier)"
        let key = "\(kinds.map(\.rawValue).sorted())|\(reach)|\(waypointVersion)|\(supply.count)|\(plan)"
        if let supplyMemo, supplyMemo.key == key { return supplyMemo.places }
        let matches = SupplyLoader.chosen(from: supply, kinds: kinds, reach: reach)
        let places = timed(SupplyLoader.notTaken(matches, waypoints: waypoints.map(\.coordinate)))
        supplyMemo = (key, places)
        return places
    }

    /// Add the planned arrival at each suggestion if the route has a start time.
    func timed(_ places: [SupplyPlace]) -> [SupplyPlace] {
        guard startDate != nil else { return places }
        var timed = places
        for index in timed.indices {
            timed[index].arrival = clockTime(at: timed[index].distance)
        }
        return timed
    }

    /// The longest part of the track without a place of the chosen kinds, counting the
    /// suggestions on show and the file's own waypoints of those kinds. Nil without any.
    var supplyGap: (range: ClosedRange<Double>, distances: [Double])? {
        guard let track else { return nil }
        let kinds = Set(SupplySettings.kinds.map(\.waypoint))
        let places = shownSupply.map(\.distance) + waypoints.filter { kinds.contains($0.kind) }.compactMap(\.distance)
        guard let gap = SupplyLoader.longestGap(between: places, length: track.totalDistance) else { return nil }
        return (gap, places)
    }

    /// Makes a waypoint of a suggestion: with its name, its kind and its opening hours as the note.
    func adoptSupply(_ place: SupplyPlace) {
        guard !readOnly, let track else { return }
        let id = max(lastWaypointID, waypoints.map(\.id).max() ?? 0) + 1
        lastWaypointID = id
        var waypoint = Waypoint(
            id: id, name: place.title, kind: place.kind.waypoint, symbol: nil, coordinate: place.coordinate,
            distance: place.offset <= GPXLoader.offTrack ? place.distance : nil)
        if let distance = waypoint.distance {
            waypoint.elevation = track.points[track.pointIndex(at: distance)].elevation
        }
        waypoint.note = place.hours
        waypoints.append(waypoint)
        waypoints.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
        record(L("Add Waypoint"))
        waypointsChanged()
        UserDefaults.standard.set(true, forKey: Self.showWaypointsKey)
    }

    // MARK: Surface

    /// Works out the surface if it is not there yet. Shown, it is fetched as needed, and map
    /// data that is missing is only downloaded once the user has agreed (download). Not shown,
    /// it is worked out only from what is on this Mac, for the time estimate and for what an
    /// assistant asks: nothing is downloaded, nothing is asked, and nothing is said when it is not there.
    func updateSurface(retry: Bool = false, download: Bool = false) {
        guard let track, track.totalDistance > 0, surface.isEmpty, surfaceMode != .removed else { return }
        guard showsSurface else {
            if surfaceMode == .automatic { findSurfaceOnDisk(track) }
            return
        }
        // Shown, the surface is fetched as usual; what was being worked out unasked gives way.
        surfaceDiskTask?.cancel()
        surfaceDiskTask = nil
        switch surfaceState {
        case .loading: return
        case .failed where !retry: return
        case .needsData where !retry && !download: return
        default: break
        }
        if surfaceMode == .automatic, let kinds = cachedSurface(track) {
            setSurface(kinds)
            surfaceState = .idle
            return
        }
        let samples = SurfaceLoader.samples(for: track)
        let count = track.stretchCount
        let load = loadCount
        guard !samples.isEmpty else { return }
        let prepare = prepareSurfaceMaps
        let read = readSurface
        startSurfacePhase(L("Looking up the region …"), at: 0)
        surfaceTask = Task { [weak self] in
            do {
                // One place per kilometre or so is enough to tell the regions.
                let places = stride(from: 0, to: samples.count, by: 30).map {
                    (latitude: samples[$0].latitude, longitude: samples[$0].longitude)
                }
                let prepared = try await prepare(places, download) {
                    [weak self] phase, text, value in
                    Task { @MainActor [weak self] in
                        guard let self, self.loadCount == load, case .loading = self.surfaceState,
                            self.surfacePhase != L("Reading the map data …"), value >= self.surfaceProgress.value
                        else { return }
                        if self.surfacePhase != phase { self.startSurfacePhase(phase, at: value) }
                        self.setSurfaceProgress(phase, text, value, load)
                    }
                }
                guard self?.loadCount == load, !Task.isCancelled else { return }
                let extracts: [OSMExtract]
                switch prepared {
                case .needsData(let names, let bytes):
                    self?.surfaceState = .needsData(names, bytes)
                    return
                case .ready(let ready): extracts = ready
                }
                let label = L("Reading the map data …")
                self?.startSurfacePhase(label, at: 0)
                let kinds = try await read(samples, count, extracts.map(\.file)) { [weak self] value in
                    Task { @MainActor [weak self] in self?.setSurfaceProgress(label, label, value, load) }
                }
                guard let self, self.loadCount == load, !Task.isCancelled, let track = self.track else { return }
                self.storeSurface(kinds, track)
                self.setSurface(kinds)
                self.surfaceMode = .automatic
                self.surfaceState = .idle
                // The supply was waiting for the same map data.
                if case .needsData = self.supplyState { self.updateSupply(retry: true) }
            } catch {
                guard let self, self.loadCount == load, !Task.isCancelled else { return }
                if error is CancellationError || (error as? URLError)?.code == .cancelled {
                    self.surfaceState = .idle
                    if self.surfaceMode == .refresh { self.surfaceMode = .removed }
                } else {
                    self.surfaceState = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func findSurfaceOnDisk(_ track: GPXTrack) {
        guard let find = surfaceOnDisk, !surfaceDiskTried, surfaceDiskTask == nil, surfaceState == .idle else { return }
        surfaceDiskTried = true
        let load = loadCount
        surfaceDiskTask = Task { [weak self] in
            let kinds = try? await find(track)
            guard let self, self.loadCount == load, !Task.isCancelled else { return }
            self.surfaceDiskTask = nil
            guard let kinds, self.surface.isEmpty else { return }
            self.setSurface(kinds)
        }
    }

    /// The step of loading the surface that is under way; reports of an earlier one are late.
    private var surfacePhase = ""

    /// How far loading the surface is. An object of its own: only the progress bar watches
    /// it. As part of the model, every step would redraw map and profile, many times a second.
    let surfaceProgress = SurfaceProgress()

    private func setSurfaceProgress(_ phase: String, _ text: String, _ value: Double, _ load: Int) {
        // Reports can overtake each other: the bar never goes back.
        guard loadCount == load, surfacePhase == phase, case .loading = surfaceState, value >= surfaceProgress.value
        else { return }
        surfaceProgress.text = text
        surfaceProgress.value = value
    }

    /// A step of loading the surface begins.
    private func startSurfacePhase(_ label: String, at value: Double) {
        surfacePhase = label
        surfaceProgress.text = label
        surfaceProgress.value = value
        surfaceState = .loading(label, value)
    }

    private func setSurface(_ kinds: [SurfaceKind], newTrack: Bool = false) {
        let changed = newTrack || kinds != surface
        surface = kinds
        // Rougher ground rolls harder: the times are worked out anew with what is known now.
        if changed, let track {
            estimate = TimeEstimate(track: track, settings: settings, surface: kinds)
            updateDaylight()
            waypointVersion += 1
        }
        guard let track, !kinds.isEmpty else {
            surfaceSpans = []
            return
        }
        let step = track.totalDistance / Double(kinds.count)
        var spans: [SurfaceSpan] = []
        var start = 0
        for index in 1...kinds.count where index == kinds.count || kinds[index] != kinds[start] {
            spans.append(
                SurfaceSpan(id: spans.count, range: (Double(start) * step)...(Double(index) * step), kind: kinds[start])
            )
            start = index
        }
        surfaceSpans = spans
    }

    func surfaceKind(at distance: Double) -> SurfaceKind? {
        guard let track, !surface.isEmpty, track.totalDistance > 0 else { return nil }
        let index = Int(distance / track.totalDistance * Double(surface.count))
        return surface[max(0, min(surface.count - 1, index))]
    }

    /// How much of a part of the track has which surface, largest share first.
    func surfaceShares(in range: ClosedRange<Double>) -> [(kind: SurfaceKind, share: Double)] {
        var metres: [SurfaceKind: Double] = [:]
        for span in surfaceSpans {
            let lower = max(range.lowerBound, span.range.lowerBound)
            let upper = min(range.upperBound, span.range.upperBound)
            if upper > lower { metres[span.kind, default: 0] += upper - lower }
        }
        let total = metres.values.reduce(0, +)
        guard total > 0 else { return [] }
        return metres.map { ($0.key, $0.value / total) }.sorted { $0.1 > $1.1 }
    }

    // MARK: Waypoints

    /// The track point the pointer was last over in the profile; unlike hoverIndex it stays
    /// when the pointer leaves, so that the menu of a right click knows the place.
    var profileMenuIndex: Int?

    /// Adds a waypoint on the track where the profile was right-clicked.
    func addWaypointFromProfile(kind: WaypointKind) {
        guard let track, let index = profileMenuIndex, track.points.indices.contains(index) else { return }
        let point = track.points[index]
        // The place along the track is known: on a route of several laps the nearest point
        // of the line could be on another lap.
        addWaypoint(at: point.coordinate, kind: kind, distance: point.distance)
    }

    /// The waypoint whose editor is to open with the cursor in the name, all of it selected,
    /// so that typing gives the new waypoint its name. The editor's name field takes it from here.
    var waypointToName: Int?

    /// Adds a summit at the highest point of a climb, or at the lowest point of a descent, ready
    /// to be named. The bottom of a descent has the symbol of a summit too: it is the same kind
    /// of place, where the way up or down ends, and there is no kind of its own for it. Only
    /// its name, until one is typed, is not that of the kind: a valley is no summit.
    func addSummit(of climb: Climb) {
        guard let track else { return }
        let first = track.pointIndex(at: climb.startDistance)
        let last = track.pointIndex(at: climb.endDistance)
        guard first <= last else { return }
        let points = track.points[first...last]
        // A point without a height is neither the top nor the bottom.
        let place =
            climb.isDescent
            ? points.min { ($0.elevation ?? .infinity) < ($1.elevation ?? .infinity) }
            : points.max { ($0.elevation ?? -.infinity) < ($1.elevation ?? -.infinity) }
        guard let top = place else { return }
        addWaypoint(
            at: top.coordinate, kind: .summit, distance: top.distance, name: climb.isDescent ? L("Valley") : nil)
        waypointToName = editingWaypoint
        if let id = editingWaypoint { revealInList("w\(id)") }
    }

    /// Adds a waypoint at a place and opens it in the editor. Its name is that of its kind,
    /// unless another is given.
    func addWaypoint(
        at coordinate: CLLocationCoordinate2D, kind: WaypointKind, distance known: Double? = nil, name: String? = nil
    ) {
        guard !readOnly, let track else { return }
        // Never an id that a deleted waypoint had: undoing brings that one back.
        let id = max(lastWaypointID, waypoints.map(\.id).max() ?? 0) + 1
        lastWaypointID = id
        var waypoint = Waypoint(
            id: id, name: name ?? kind.title, kind: kind, symbol: nil, coordinate: coordinate,
            distance: known ?? GPXLoader.distance(of: coordinate, along: track.points),
            hasSelectedDistance: known != nil)
        if let distance = waypoint.distance {
            waypoint.elevation = track.points[track.pointIndex(at: distance)].elevation
        }
        waypoints.append(waypoint)
        waypoints.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
        record(L("Add Waypoint"))
        waypointsChanged()
        editingWaypoint = id
        // Show the result: the waypoints on the map and their list with the editor.
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: Self.showWaypointsKey)
        defaults.set(true, forKey: SidePanel.showKey)
        defaults.set(SidePanel.Tab.waypoints.rawValue, forKey: SidePanel.tabKey)
    }

    /// Puts a waypoint somewhere else and finds its new place along the track.
    func moveWaypoint(_ id: Int, to coordinate: CLLocationCoordinate2D) {
        guard !readOnly, let track, let index = waypoints.firstIndex(where: { $0.id == id }) else { return }
        waypoints[index].coordinate = coordinate
        waypoints[index].locate(on: track.points, selected: nil)
        waypoints[index].elevation = waypoints[index].distance.flatMap {
            track.points[track.pointIndex(at: $0)].elevation
        }
        waypoints.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
        record(L("Move Waypoint"))
        waypointsChanged()
    }

    /// Keep the recorded point itself. At a gap, looking up only its distance could
    /// move the waypoint to the last point of the previous segment.
    func choosePass(_ point: TrackPoint, for id: Int) {
        guard !readOnly, let index = waypoints.firstIndex(where: { $0.id == id }) else { return }
        waypoints[index].coordinate = point.coordinate
        waypoints[index].distance = point.distance
        waypoints[index].hasSelectedDistance = true
        waypoints[index].elevation = point.elevation
        sortWaypoints()
        record(L("Move Waypoint"))
        waypointsChanged()
    }

    /// Puts a waypoint onto the track at a distance from the start, as a road book gives it.
    /// The distance is kept as given: where the track passes a place twice, the nearest point
    /// could be on the other pass.
    func moveWaypoint(_ id: Int, toDistance metres: Double) {
        guard let track else { return }
        let distance = min(track.totalDistance, max(0, metres))
        choosePass(
            TrackPoint(
                coordinate: track.coordinate(at: distance),
                elevation: track.points[track.pointIndex(at: distance)].elevation, distance: distance), for: id)
    }

    func deleteWaypoint(_ id: Int) {
        guard !readOnly else { return }
        waypoints.removeAll { $0.id == id }
        if editingWaypoint == id { editingWaypoint = nil }
        if markedWaypoint == id { markedRow = nil }
        record(L("Delete Waypoint"))
        waypointsChanged()
    }

    /// The menu's: asks first. It is one step to undo, but it takes every waypoint at once, and
    /// with automatic saving the file has lost them a moment later. Without a waypoint there
    /// is nothing to ask.
    func askToDeleteAllWaypoints() {
        guard !readOnly, !waypoints.isEmpty, askDeleteAll() else { return }
        deleteAllWaypoints()
    }

    /// Asks whether every waypoint is to go. A test answers in its place.
    var askDeleteAll: () -> Bool = {
        // No one is there to answer: they go, as the menu's entry says.
        if UserDefaults.standard.bool(forKey: ViewerModel.unattendedKey) { return true }
        let alert = NSAlert()
        alert.messageText = L("Delete all waypoints?")
        alert.informativeText = L(
            "Every waypoint of this route is deleted, the hidden ones too.")
        alert.addButton(withTitle: L("Delete")).hasDestructiveAction = true
        alert.addButton(withTitle: L("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Every waypoint of the file goes, the hidden ones too. One step to undo.
    func deleteAllWaypoints() {
        guard !readOnly, !waypoints.isEmpty else { return }
        waypoints.removeAll()
        editingWaypoint = nil
        markedRow = nil
        record(L("Delete All Waypoints"))
        waypointsChanged()
    }

    /// Whether a stage ends at a waypoint: what its kind says, until it is set here; set back
    /// to that, it follows the kind again.
    func endsStage(_ waypoint: Waypoint) -> Binding<Bool> {
        Binding(
            get: { waypoint.endsStage },
            set: { on in
                self.binding(waypoint.id, \.stageEnd, default: nil).wrappedValue =
                    on == Waypoint.stageKinds.contains(waypoint.kind) ? nil : on
            })
    }

    /// For the editor: one property of a waypoint, read and written through the model.
    func binding<T: Equatable>(_ id: Int, _ keyPath: WritableKeyPath<Waypoint, T>, default fallback: T) -> Binding<T> {
        Binding(
            get: { self.waypoints.first { $0.id == id }?[keyPath: keyPath] ?? fallback },
            set: { value in
                // A field that only takes the focus writes its value back unchanged; that is no
                // change, and must not redraw the map's markers or write the file.
                guard !self.readOnly, let index = self.waypoints.firstIndex(where: { $0.id == id }),
                    self.waypoints[index][keyPath: keyPath] != value
                else { return }
                self.waypoints[index][keyPath: keyPath] = value
                // Typing a name is one step, not one for each letter.
                self.record(
                    L(keyPath == \Waypoint.name ? "Rename Waypoint" : "Change Waypoint"),
                    key: [AnyHashable(id), AnyHashable(keyPath)])
                self.waypointsChanged()
            })
    }

    /// The planned stop at a waypoint in seconds, 0 for none: what the editor's field and the
    /// menu of its row in the list set. None is no stop at all, not one of 0 minutes.
    func stop(_ id: Int) -> Binding<Double> {
        let stop = binding(id, \.stop, default: nil)
        return Binding(get: { stop.wrappedValue ?? 0 }, set: { stop.wrappedValue = $0 > 0 ? $0 : nil })
    }

    /// Hides or shows all the waypoints that match, in one step.
    func setHidden(_ hidden: Bool, where matches: (Waypoint) -> Bool) {
        guard !readOnly else { return }
        var changed = false
        for index in waypoints.indices where matches(waypoints[index]) && waypoints[index].hidden != hidden {
            waypoints[index].hidden = hidden
            changed = true
        }
        guard changed else { return }
        record(L(hidden ? "Hide Waypoints" : "Show Waypoints"))
        waypointsChanged()
    }

    // MARK: Several waypoints at once

    /// What is set of a waypoint when several are added or changed in one step, as an assistant
    /// does (MCPTools): each part only where it is given.
    struct WaypointEdit {
        var name: String?
        var kind: WaypointKind?
        /// Where it is. With a distance too, that is its place along the track as given: where
        /// the track passes a place twice, the nearest point could be on the other pass.
        var coordinate: CLLocationCoordinate2D?
        /// Metres along the track; without a coordinate the waypoint is put onto the track there.
        var distance: Double?
        /// A cut-off, or none; left out, it stays.
        var cutoff: Date??
        /// A planned stop in seconds, or none.
        var stop: Double??
        var note: String??
        var hidden: Bool?
        /// Whether a stage ends there; what its kind says anyway is not kept as set by hand.
        var endsStage: Bool?
    }

    private static func apply(_ edit: WaypointEdit, to waypoint: inout Waypoint, on track: GPXTrack) {
        if let name = edit.name { waypoint.name = name }
        if let kind = edit.kind { waypoint.kind = kind }
        let along = edit.distance.map { min(track.totalDistance, max(0, $0)) }
        if let coordinate = edit.coordinate {
            waypoint.coordinate = coordinate
            waypoint.distance = along ?? GPXLoader.distance(of: coordinate, along: track.points)
        } else if let along {
            waypoint.coordinate = track.coordinate(at: along)
            waypoint.distance = along
        }
        if edit.coordinate != nil || along != nil {
            // An MCP edit can give independent coordinates and a kilometre.
            // Only a position on the track can be verified again on import.
            waypoint.hasSelectedDistance =
                GPXLoader.selectedDistance(along, at: waypoint.coordinate, along: track.points) != nil
            waypoint.elevation = waypoint.distance.flatMap { track.points[track.pointIndex(at: $0)].elevation }
        }
        if let cutoff = edit.cutoff { waypoint.cutoff = cutoff }
        if let stop = edit.stop { waypoint.stop = stop.flatMap { $0 > 0 ? $0 : nil } }
        if let note = edit.note { waypoint.note = note.flatMap { $0.isEmpty ? nil : $0 } }
        if let hidden = edit.hidden { waypoint.hidden = hidden }
        if let ends = edit.endsStage {
            waypoint.stageEnd = ends == Waypoint.stageKinds.contains(waypoint.kind) ? nil : ends
        }
    }

    /// Whether two states of a waypoint are the same in all that an edit can set.
    private static func same(_ a: Waypoint, _ b: Waypoint) -> Bool {
        a.name == b.name && a.kind == b.kind && a.coordinate.latitude == b.coordinate.latitude
            && a.coordinate.longitude == b.coordinate.longitude && a.distance == b.distance
            && a.hasSelectedDistance == b.hasSelectedDistance && a.cutoff == b.cutoff
            && a.stop == b.stop && a.note == b.note && a.hidden == b.hidden && a.stageEnd == b.stageEnd
    }

    private func sortWaypoints() {
        waypoints.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
    }

    /// Adds waypoints in one step to undo and gives their ids, in the order given; one without
    /// a place is left out. A waypoint without a name has that of its kind. The editor stays
    /// closed: nobody at the window asked for them.
    @discardableResult func addWaypoints(_ edits: [WaypointEdit]) -> [Int] {
        guard !readOnly, let track else { return [] }
        var ids: [Int] = []
        for edit in edits where edit.coordinate != nil || edit.distance != nil {
            // Never an id that a deleted waypoint had: undoing brings that one back.
            let id = max(lastWaypointID, waypoints.map(\.id).max() ?? 0) + 1
            lastWaypointID = id
            let kind = edit.kind ?? .other
            var waypoint = Waypoint(
                id: id, name: kind.title, kind: kind, symbol: nil, coordinate: track.coordinate(at: 0), distance: nil)
            Self.apply(edit, to: &waypoint, on: track)
            waypoints.append(waypoint)
            ids.append(id)
        }
        guard !ids.isEmpty else { return [] }
        sortWaypoints()
        record(L(ids.count == 1 ? "Add Waypoint" : "Add Waypoints"))
        waypointsChanged()
        return ids
    }

    /// Changes waypoints in one step to undo; an id that no waypoint has is passed over, and
    /// where nothing comes out different there is no step.
    func changeWaypoints(_ edits: [(id: Int, edit: WaypointEdit)]) {
        guard !readOnly, let track else { return }
        var changed = waypoints
        var different = false
        for (id, edit) in edits {
            guard let index = changed.firstIndex(where: { $0.id == id }) else { continue }
            let old = changed[index]
            Self.apply(edit, to: &changed[index], on: track)
            if !Self.same(old, changed[index]) { different = true }
        }
        guard different else { return }
        waypoints = changed
        sortWaypoints()
        record(L(Set(edits.map(\.id)).count == 1 ? "Change Waypoint" : "Change Waypoints"))
        waypointsChanged()
    }

    /// Deletes waypoints in one step to undo.
    func deleteWaypoints(_ ids: Set<Int>) {
        guard !readOnly else { return }
        let gone = waypoints.filter { ids.contains($0.id) }.count
        guard gone > 0 else { return }
        waypoints.removeAll { ids.contains($0.id) }
        if let id = editingWaypoint, ids.contains(id) { editingWaypoint = nil }
        if let id = markedWaypoint, ids.contains(id) { markedRow = nil }
        if let id = hoveredWaypoint, ids.contains(id) { clearHoveredWaypoint() }
        record(L(gone == 1 ? "Delete Waypoint" : "Delete Waypoints"))
        waypointsChanged()
    }

    // MARK: Elevation

    enum ElevationState: Equatable {
        case idle
        /// Progress from 0 to 1.
        case loading(Double)
        case failed(String)
    }
    /// Fetching heights: for a file that has none, or in place of those it has.
    @Published private(set) var elevationState = ElevationState.idle
    /// A test waits for it.
    private(set) var elevationTask: Task<Void, Never>?
    typealias HeightSource =
        @Sendable ([CLLocationCoordinate2D], [Double], @escaping @Sendable (Double) -> Void) async throws -> [Double]
    /// Where the heights come from: a test gives its own, so that it needs no network.
    var heightSource: HeightSource = { try await ElevationLoader.load($0, distances: $1, progress: $2) }
    /// The heights that were fetched and are not in the file yet: saving writes them. In the
    /// order of the track as the window has it.
    private var loadedElevations: [Double]?
    /// Whether the track runs the other way round than in the file on disk: saving turns it there too.
    private(set) var reversedSinceSave = false

    private var surfaceForSave: GPXSurface? {
        guard let track else { return nil }
        if let matches = GPXSurface(track, kinds: surface) { return matches }
        return surfaceMode != .automatic || !track.savedSurface.isEmpty ? .remove : nil
    }

    /// A completed local match enables Save without dirtying a file just by opening it.
    var canSave: Bool {
        if hasUnsavedChanges { return true }
        if case .matches = surfaceForSave { return track?.savedSurface.isEmpty == true }
        return false
    }

    /// What the share button hands on: the file as saving would write it now.
    var shared: SharedGPX? {
        guard !readOnly, track != nil, let source = fileURL else { return nil }
        return SharedGPX(
            source: source, waypoints: waypoints, settings: fileSettings, notes: notes, elevations: loadedElevations,
            reversed: reversedSinceSave, zone: timeZone, surface: surfaceForSave)
    }

    private func resetElevation() {
        elevationTask?.cancel()
        elevationTask = nil
        loadedElevations = nil
        if elevationState != .idle { elevationState = .idle }
    }

    /// Fetches a height for every point of a track that has none (ElevationLoader), and with
    /// them everything that needs heights: profile, climbs, colours, time estimate.
    func loadElevation() {
        guard let track, !track.hasElevation else { return }
        fetchElevation()
    }

    /// The menu's: asks first, since the heights of the file are gone once it is saved and
    /// this is no step to undo. A file without heights has none to lose.
    func askToReplaceElevation() {
        guard !readOnly, let track else { return }
        if case .loading = elevationState { return }
        if track.hasElevation {
            let alert = NSAlert()
            alert.messageText = L("Replace the elevation data of this file?")
            alert.informativeText = L(
                "The heights of the track are replaced with publicly available elevation data. This only makes sense when the heights in the file are obviously wrong. Correct values do not become more accurate. This step cannot be undone."
            )
            alert.addButton(withTitle: L("Replace"))
            alert.addButton(withTitle: L("Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        replaceElevation()
    }

    /// Fetches a height for every point of the track, in place of the one the file gives it:
    /// for a file whose heights are wrong. Saving writes them.
    func replaceElevation() {
        guard track != nil else { return }
        fetchElevation()
    }

    private func fetchElevation() {
        guard !readOnly, let track else { return }
        if case .loading = elevationState { return }
        let load = loadCount
        let source = heightSource
        elevationState = .loading(0)
        let places = track.points.map(\.coordinate)
        let distances = track.points.map(\.distance)
        elevationTask = Task { [weak self] in
            do {
                let heights = try await source(places, distances) { value in
                    Task { @MainActor in
                        guard let self, self.loadCount == load, case .loading = self.elevationState else { return }
                        self.elevationState = .loading(value)
                    }
                }
                guard let self, self.loadCount == load, let track = self.track, !Task.isCancelled else { return }
                self.elevationState = .idle
                self.adopt(heights: heights, for: track)
            } catch {
                guard let self, self.loadCount == load, !(error is CancellationError), !Task.isCancelled else { return }
                if self.track?.hasElevation == true {
                    // The profile is where the panel would say it: the heights of the file stay.
                    self.elevationState = .idle
                    self.errorMessage = String(
                        format: L("The elevation data could not be loaded: %@"), error.localizedDescription)
                } else {
                    self.elevationState = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func adopt(heights: [Double], for old: GPXTrack) {
        let loaded = GPXLoader.track(old, withElevations: heights)
        guard loaded.hasElevation else { return }
        track = loaded
        loadedElevations = heights
        // Waypoints on the track get the height of their place, as new ones do.
        for index in waypoints.indices where waypoints[index].elevation == nil {
            if let distance = waypoints[index].distance {
                waypoints[index].elevation = loaded.points[loaded.pointIndex(at: distance)].elevation
            }
        }
        recorded.waypoints = waypoints
        estimate = TimeEstimate(track: loaded, settings: settings, surface: surface)
        detectClimbs()
        setZoom(nil)
        // The map draws the track anew, now with its colours.
        mapRevision += 1
        updateSurface()
        waypointsChanged()
    }

    /// From the menu: the route the other way round, start and finish swapped. Everything is
    /// worked out anew; saving writes the track that way. No step to undo: doing it again
    /// turns it back.
    func reverseTrack() {
        guard !readOnly, let old = track else { return }
        // The heights on their way are for the points in the order they have now.
        if case .loading = elevationState { return }
        endEditing()
        let turned = GPXLoader.reversed(old)
        track = turned
        reversedSinceSave.toggle()
        loadedElevations = loadedElevations.map { Array($0.reversed()) }
        // Each waypoint finds its place as opening the saved file will find it, also in what
        // undoing would bring back.
        func place(_ list: inout [Waypoint]) {
            for index in list.indices {
                let reversed = list[index].selectedDistance.map { max(0, old.totalDistance - $0) }
                list[index].locate(on: turned.points, selected: reversed)
            }
            list.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
        }
        place(&waypoints)
        changeSnapshots { snapshot in
            place(&snapshot.waypoints)
            snapshot.surface?.reverse()
        }
        // The stretches are as many and as long as before: the surface is the same, backwards.
        // What is still being worked out for the old order is of no use.
        surfaceTask?.cancel()
        surfaceTask = nil
        surfaceDiskTask?.cancel()
        surfaceDiskTask = nil
        surfaceDiskTried = false
        if case .loading = surfaceState { surfaceState = .idle }
        setSurface(Array(surface.reversed()), newTrack: true)
        detectClimbs()
        selectedSection = nil  // the numbering has changed
        hoveredClimb = nil
        hoverIndex = nil
        profileMenuIndex = nil
        setZoom(nil)
        resetSupply()
        updateSupply()
        updateSurface()
        findTimeZone(for: turned)
        waypointsChanged()
    }

    // MARK: Undo

    /// What undoing brings back: everything that is kept in the file.
    private struct Snapshot {
        var waypoints: [Waypoint]
        var settings: FileSettings
        var name = ""
        var notes = ""
        // Only a surface edit restores matches. Undoing a note or waypoint
        // must never roll back a lookup that completed in the meantime.
        var surface: [SurfaceKind]?
    }

    /// The state as it is now.
    private var snapshot: Snapshot {
        Snapshot(waypoints: waypoints, settings: fileSettings, name: trackName, notes: notes)
    }

    /// A change that can be taken back: the state before it, and its name for the menu.
    private struct Step {
        var before: Snapshot
        let name: String
    }

    private static let historyLimit = 200
    private var undoStack: [Step] = [] {
        didSet { if undoStack.last?.name != undoName { undoName = undoStack.last?.name } }
    }
    private var redoStack: [Step] = [] {
        didSet { if redoStack.last?.name != redoName { redoName = redoStack.last?.name } }
    }
    /// The names of the change that Undo would take back and of the one Redo would make again;
    /// nil when there is none.
    @Published private(set) var undoName: String?
    @Published private(set) var redoName: String?
    /// The state after the last change that was recorded: what the next change starts from.
    private var recorded = Snapshot(waypoints: [], settings: .defaults)
    /// What the last recorded change was made to, and when: more of the same soon after
    /// belongs to the same step.
    private var lastChange: (key: AnyHashable, at: Date)?
    /// True while a state is being brought back, which is not a change to record.
    private var restoring = false
    /// The highest id a waypoint of this file has had, deleted ones included.
    private var lastWaypointID = 0
    /// Stands before the id by which an assistant names a waypoint (MCPTools), and is another
    /// each time the waypoints are read from a file: their ids are counted anew then, and an id
    /// from before would name another waypoint.
    private(set) var waypointMark = ViewerModel.newMark(after: "")

    private nonisolated static func newMark(after old: String) -> String {
        let letters = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        var mark = old
        while mark == old { mark = String((0..<3).map { _ in letters.randomElement() ?? "a" }) }
        return mark
    }

    /// A file was opened, read anew or closed: nothing before that can be taken back.
    private func resetHistory() {
        undoStack = []
        redoStack = []
        lastChange = nil
        recorded = snapshot
        lastWaypointID = waypoints.map(\.id).max() ?? 0
        waypointMark = Self.newMark(after: waypointMark)
    }

    /// Notes a change that was just made, so that it can be taken back. Changes with the same
    /// key that follow each other closely are one step: the letters of a name, the steps of a number.
    private func record(_ name: String, key: AnyHashable? = nil) {
        guard !restoring else { return }
        let now = Date()
        defer {
            recorded = snapshot
            lastChange = key.map { ($0, now) }
        }
        if let key, let last = lastChange, last.key == key, now.timeIntervalSince(last.at) < 1.5, !undoStack.isEmpty {
            return
        }
        undoStack.append(Step(before: recorded, name: name))
        if undoStack.count > Self.historyLimit { undoStack.removeFirst() }
        if !redoStack.isEmpty { redoStack = [] }
    }

    private func changeSnapshots(_ change: (inout Snapshot) -> Void) {
        change(&recorded)
        for index in undoStack.indices { change(&undoStack[index].before) }
        for index in redoStack.indices { change(&redoStack[index].before) }
    }

    /// The file was written: each waypoint is now the <wpt> the writer made of it, also in the
    /// states that undoing would bring back. One that is not in the file is written anew.
    private func noteSources(saved: [Waypoint]? = nil, export: WaypointExport? = nil) {
        let saved = saved ?? waypoints
        let export = export ?? fileSettings.export
        var next = 0
        var sources: [Int: Int] = [:]
        for waypoint in saved where export.includes(waypoint) {
            sources[waypoint.id] = next
            next += 1
        }
        for index in waypoints.indices { waypoints[index].source = sources[waypoints[index].id] }
        let written = Dictionary(waypoints.map { ($0.id, $0) }) { first, _ in first }
        changeSnapshots { snapshot in
            for index in snapshot.waypoints.indices {
                snapshot.waypoints[index].source = written[snapshot.waypoints[index].id]?.source
            }
        }
    }

    private func inverse(of step: Step) -> Step {
        var before = recorded
        if step.before.surface != nil { before.surface = surface }
        return Step(before: before, name: step.name)
    }

    func undo() {
        endEditing()
        guard track != nil, let step = undoStack.popLast() else { return }
        redoStack.append(inverse(of: step))
        restore(step.before)
    }

    func redo() {
        endEditing()
        guard track != nil, let step = redoStack.popLast() else { return }
        undoStack.append(inverse(of: step))
        restore(step.before)
    }

    /// A field that is being typed in hands in its text first: a number that is still being
    /// typed becomes a change, and a field does not hold on to a text that is no longer true.
    private func endEditing() {
        for window in [NSApp.keyWindow, window] {
            if let window, window.firstResponder is NSText { window.makeFirstResponder(nil) }
        }
    }

    private func restore(_ snapshot: Snapshot) {
        restoring = true
        waypoints = snapshot.waypoints
        fileSettings = snapshot.settings
        trackName = snapshot.name
        notes = snapshot.notes
        restoring = false
        if let kinds = snapshot.surface { restoreSurface(kinds) }
        recorded = self.snapshot
        lastChange = nil
        let ids = Set(waypoints.map(\.id))
        if let id = editingWaypoint, !ids.contains(id) { editingWaypoint = nil }
        if let id = markedWaypoint, !ids.contains(id) { markedRow = nil }
        if let id = hoveredWaypoint, !ids.contains(id) { clearHoveredWaypoint() }
        waypointsChanged()
    }

    /// The menu's Undo and Redo: for the file of the window in front. In a panel that asks for
    /// something and in the settings they are for the text being typed, as everywhere else.
    static func undoOrRedo(redo: Bool) {
        var model: ViewerModel?
        if NSApp.modalWindow == nil {
            for window in [NSApp.keyWindow, NSApp.mainWindow] where model == nil {
                model = all.first { $0.window === window && window != nil }
            }
        }
        guard let model, model.track != nil else {
            NSApp.sendAction(Selector((redo ? "redo:" : "undo:")), to: nil, from: nil)
            return
        }
        if redo { model.redo() } else { model.undo() }
    }

    static func undoTitle(_ name: String?, redo: Bool) -> String {
        guard let name else { return L(redo ? "Redo" : "Undo") }
        return String(format: L(redo ? "Redo %@" : "Undo %@"), name)
    }

    private func waypointsChanged() {
        updateDaylight()  // stops shift the times of day
        waypointVersion += 1
        fileChanged()
    }

    /// Something that is kept in the file has changed: waypoints, or the file's settings.
    private func fileChanged() {
        guard !readOnly else { return }
        documentRevision += 1
        hasUnsavedChanges = true
        // Every change goes to the file by itself, once nothing has changed for a moment: the
        // wait gathers keystrokes, drags and a row of clicks into one writing of the file.
        // Leaving the app does not wait for it (see init), so a file taken from the Finder is up to date.
        autosave?.cancel()
        guard autosaveOn else { return }
        let work = DispatchWorkItem { [weak self] in self?.saveInBackground() }
        autosave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.autosaveWait, execute: work)
    }

    /// Seconds without a change after which the file is written.
    private static let autosaveWait = 2.0

    /// The automatic save runs off the main actor. There is only one writer at a time;
    /// newer edits remain dirty and get their own save after the first result is applied.
    func saveInBackground() {
        guard !readOnly else { return }
        autosave?.cancel()
        autosave = nil
        guard pendingSave == nil, hasUnsavedChanges, track != nil, let source = fileURL else { return }
        let request = DocumentSave(
            waypoints: waypoints, settings: fileSettings, notes: notes, elevations: loadedElevations,
            name: trackName == savedName ? nil : trackName, reversed: reversedSinceSave, source: source,
            target: saveURL ?? source,
            zone: timeZone, device: fileSettings.profile, export: fileSettings.export, surface: surfaceForSave)
        saveSequence += 1
        let sequence = saveSequence
        pendingSave = DocumentSaveJob(request: request, revision: documentRevision) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.saveSequence == sequence else { return }
                self.finishBackgroundSave()
            }
        }
    }

    private func finishBackgroundSave() {
        guard let job = pendingSave else { return }
        let result = job.finish()
        pendingSave = nil
        switch result {
        case .success:
            let request = job.request
            if loadedElevations == request.elevations { loadedElevations = nil }
            if request.reversed { reversedSinceSave.toggle() }
            if let snapshot = request.surface {
                track?.savedSurface = reversedSinceSave ? Array(snapshot.kinds.reversed()) : snapshot.kinds
            }
            savedSettings = request.settings
            savedNotes = request.notes
            if let name = request.name { savedName = name }
            noteSources(saved: request.waypoints, export: request.export)
            fileURL = request.target
            saveURL = request.target
            hasUnsavedChanges = documentRevision != job.revision
            autosaveFailed = false
            noteStamp()
            if hasUnsavedChanges, autosaveOn { fileChanged() }
        case .failure(let error):
            if !autosaveFailed { reportFileError(error, saving: true) }
            autosaveFailed = true
        }
    }

    /// Writes pending changes to the file without asking.
    func saveNow() {
        guard !readOnly else { return }
        finishBackgroundSave()
        autosave?.cancel()
        autosave = nil
        guard hasUnsavedChanges, track != nil, let source = fileURL else { return }
        let target = saveURL ?? source
        do {
            // Cut-offs are written with the offset of the track's time zone.
            try GPXWriter.write(
                waypoints, settings: fileSettings, notes: notes, elevations: loadedElevations,
                name: trackName == savedName ? nil : trackName, reversed: reversedSinceSave, source: source,
                to: target, in: timeZone, surface: surfaceForSave)
            if let snapshot = surfaceForSave { track?.savedSurface = snapshot.kinds }
            loadedElevations = nil
            reversedSinceSave = false
            savedSettings = fileSettings
            savedNotes = notes
            savedName = trackName
            noteSources()
            fileURL = target
            saveURL = target
            hasUnsavedChanges = false
            autosaveFailed = false
            noteStamp()
        } catch {
            // Tell once, not on every further change.
            if !autosaveFailed {
                reportFileError(error, saving: true)
            }
            autosaveFailed = true
        }
    }

    /// A cut-off to start from when the user switches one on: a little after the estimated arrival.
    func proposedCutoff(for waypoint: Waypoint) -> Date { proposedCutoff(at: waypoint.distance) }

    private func proposedCutoff(at distance: Double?) -> Date {
        let arrival = distance.flatMap(clockTime(at:)) ?? startDate ?? Date().addingTimeInterval(86_400)
        let halfHour = 1800.0
        return Date(timeIntervalSince1970: ((arrival.timeIntervalSince1970 + 3600) / halfHour).rounded(.up) * halfHour)
    }

    /// Writes the track with the current waypoints to a GPX file. Asks where the first time,
    /// so the original is only overwritten if the user chooses it.
    func save(choosingFile: Bool = false) {
        guard !readOnly else { return }
        finishBackgroundSave()
        guard track != nil, let source = fileURL else { return }
        autosave?.cancel()
        var target = saveURL
        if target == nil || choosingFile {
            let panel = NSSavePanel()
            panel.title = L("Save GPX File")
            panel.allowedContentTypes = [UTType(filenameExtension: "gpx") ?? .xml]
            panel.directoryURL = source.deletingLastPathComponent()
            panel.nameFieldStringValue = source.lastPathComponent
            guard panel.runModal() == .OK, let url = panel.url else { return }
            if Self.holder(of: url, except: self) != nil {
                errorMessage = L("This file is open in another window.")
                return
            }
            target = url
        }
        guard let target else { return }
        do {
            // Cut-offs are written with the offset of the track's time zone.
            try GPXWriter.write(
                waypoints, settings: fileSettings, notes: notes, elevations: loadedElevations,
                name: trackName == savedName ? nil : trackName, reversed: reversedSinceSave, source: source,
                to: target, in: timeZone, surface: surfaceForSave)
            if let snapshot = surfaceForSave { track?.savedSurface = snapshot.kinds }
            loadedElevations = nil
            reversedSinceSave = false
            savedSettings = fileSettings
            savedNotes = notes
            savedName = trackName
            noteSources()
            fileURL = target
            saveURL = target
            hasUnsavedChanges = false
            autosaveFailed = false
            noteStamp()
            noteRecent(target)
        } catch {
            reportFileError(error, saving: true)
        }
    }

    /// Set where no one is there to answer a question, as in the tests (TestDefaults): none is
    /// asked then. Unsaved changes are let go, and a file changed by another program is not
    /// read anew. Never set in the app's own settings.
    nonisolated static let unattendedKey = "unattended"

    /// Asks what to do with unsaved waypoints. False if the user wants to stay.
    func confirmDiscard() -> Bool {
        if autosaveOn { saveNow() }
        guard hasUnsavedChanges else { return true }
        if UserDefaults.standard.bool(forKey: Self.unattendedKey) { return true }
        let alert = NSAlert()
        alert.messageText = L("Save the changes to the file?")
        alert.informativeText = L("The changes to waypoints and settings will be lost otherwise.")
        alert.addButton(withTitle: L("Save…"))
        alert.addButton(withTitle: L("Cancel"))
        alert.addButton(withTitle: L("Don't Save"))
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            save()
            return !hasUnsavedChanges
        case .alertThirdButtonReturn:
            return true
        default:
            return false
        }
    }

    func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = L("Open GPX File")
        panel.allowedContentTypes = [UTType(filenameExtension: "gpx") ?? .xml]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            openInBackground(url: url)
        }
    }

    /// Shows a part of the track, or all of it for nil.
    /// Changes when the map is to show the whole track again, however the user has moved it.
    @Published private(set) var fitCount = 0

    /// Back to the whole track, in the profile and on the map.
    func showWholeTrack() {
        setZoom(nil)
        fitCount += 1
    }

    /// What a zoom to a range shows: the range as far as it lies on the track, and nil, the
    /// whole track, where that is all of it or less than 50 m.
    func part(_ range: ClosedRange<Double>?) -> ClosedRange<Double>? {
        guard let track, let range else { return nil }
        let lower = max(0, range.lowerBound)
        let upper = min(track.totalDistance, range.upperBound)
        guard upper - lower >= 50, upper - lower < track.totalDistance else { return nil }
        return lower...upper
    }

    /// Has the model at a part of the track while something is read from it, and at what the
    /// window shows again after: a picture of another part, which the window is not to follow.
    /// It is back before the window is drawn again.
    func looking<Result>(at range: ClosedRange<Double>?, _ read: () throws -> Result) rethrows -> Result {
        let (before, section) = (zoom, selectedSection)
        guard part(range) != before else { return try read() }
        setZoom(range)
        defer { setZoom(before, section: section) }
        return try read()
    }

    func setZoom(_ range: ClosedRange<Double>?, section: String? = nil) {
        guard let track else { return }
        let clamped = part(range)
        zoom = clamped
        selectedSection = clamped == nil ? nil : section
        dragSelection = nil
        visibleGrades = track.grades(in: clamped ?? track.fullRange)
        sectionStats = clamped.map(track.stats)
    }

    /// Zooms to a climb or descent with some road before and after it.
    func zoom(to climb: Climb) {
        setZoom(range(around: climb), section: climb.key)
    }

    /// A climb or descent with some road before and after it: it takes about three fifths of
    /// the width, enough around it to see where it lies.
    func range(around climb: Climb) -> ClosedRange<Double> {
        let margin = max(1000, climb.length * 0.35)
        return (climb.startDistance - margin)...(climb.endDistance + margin)
    }

    /// 2.5 km of the track to either side of a waypoint; nil for one that has no place on it.
    func range(around waypoint: Waypoint) -> ClosedRange<Double>? {
        waypoint.distance.map { ($0 - 2500)...($0 + 2500) }
    }

    /// Marks a climb or descent as the selected one, without zooming.
    func mark(climb: Climb) {
        if selectedSection != climb.key { selectedSection = climb.key }
    }

    /// A click on a climb's or descent's label on the map or above the profile: marks it
    /// and shows it in the list of an open side panel; a closed one stays closed. A double
    /// click zooms to it (zoom(to:)).
    func clicked(climb: Climb) {
        mark(climb: climb)
        if climb.isDescent { unfold(SidePanel.descentsOpenKey) }
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: SidePanel.showKey) as? Bool ?? true else { return }
        // Settings are only written when they change: every write makes settingsChanged run.
        let tab = SidePanel.Tab.climbs.rawValue
        if (defaults.string(forKey: SidePanel.tabKey) ?? tab) != tab { defaults.set(tab, forKey: SidePanel.tabKey) }
        revealInList(climb.key)
    }

    /// Folds out the lower part of a list in the side panel, which is folded away until it is
    /// wanted: the descents below the climbs, the waypoints off the track below the others.
    /// Done for an entry that is set off from outside the list, also while the side panel is
    /// closed, so that the entry is there to see when the panel opens. The part stays folded
    /// out until the user folds it away.
    private func unfold(_ key: String) {
        // Settings are only written when they change: every write makes settingsChanged run.
        if !UserDefaults.standard.bool(forKey: key) { UserDefaults.standard.set(true, forKey: key) }
    }

    /// The same for a waypoint, if it is one off the track.
    private func unfoldOffTrack(for id: Int) {
        if waypoints.contains(where: { $0.id == id && $0.distance == nil }) { unfold(SidePanel.offTrackOpenKey) }
    }

    /// A click on a waypoint's symbol on the map or above the profile, or on its stage: the
    /// waypoint is set off everywhere and comes into view in the list of an open side panel,
    /// which stays closed if it is. Its editor does not open: that is done in the list.
    func mark(waypoint id: Int) {
        if editingWaypoint != nil { editingWaypoint = nil }
        if editingEnd != nil { editingEnd = nil }
        if markedWaypoint != id { markedRow = .waypoint(id) }
        unfoldOffTrack(for: id)
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: SidePanel.showKey) as? Bool ?? true else { return }
        // Settings are only written when they change: every write makes settingsChanged run.
        let tab = SidePanel.Tab.waypoints.rawValue
        if (defaults.string(forKey: SidePanel.tabKey) ?? SidePanel.Tab.climbs.rawValue) != tab {
            defaults.set(tab, forKey: SidePanel.tabKey)
        }
        revealInList("w\(id)")
    }

    /// “Open in Google Maps” in the menu of a waypoint, wherever it is shown.
    func openInMaps(waypoint id: Int) {
        if let url = waypoints.first(where: { $0.id == id })?.mapsURL { NSWorkspace.shared.open(url) }
    }

    /// “Edit” in the menu of a waypoint, wherever it is shown: opens its editor, which is in
    /// the list of the side panel; a closed side panel opens for it.
    func edit(waypoint id: Int) {
        let defaults = UserDefaults.standard
        if !(defaults.object(forKey: SidePanel.showKey) as? Bool ?? true) {
            defaults.set(true, forKey: SidePanel.showKey)
        }
        let tab = SidePanel.Tab.waypoints.rawValue
        if (defaults.string(forKey: SidePanel.tabKey) ?? SidePanel.Tab.climbs.rawValue) != tab {
            defaults.set(tab, forKey: SidePanel.tabKey)
        }
        if editingWaypoint != id { editingWaypoint = id }
        revealInList("w\(id)")
    }

    /// Zooms to a few kilometres around a waypoint on the track.
    func show(waypoint: Waypoint) {
        // In the list, the double click that asks for this began with a click, which opened the
        // editor: it closes again, and the waypoint stays set off.
        if editingWaypoint != nil { editingWaypoint = nil }
        if markedWaypoint != waypoint.id { markedRow = .waypoint(waypoint.id) }
        revealInList("w\(waypoint.id)")
        guard let range = range(around: waypoint) else { return }
        setZoom(range)
    }

    /// Turns the range dragged out in the profile into the zoom, unless it is tiny.
    func commitDragSelection() {
        guard let track, let selection = dragSelection else { return }
        let visible = zoom ?? track.fullRange
        let smallest = max(100, (visible.upperBound - visible.lowerBound) * 0.01)
        if selection.upperBound - selection.lowerBound >= smallest {
            setZoom(selection)
        } else {
            dragSelection = nil
        }
    }

    /// When the athlete is where, with the settings of the file; nil without an estimate.
    var times: RouteTimes? {
        estimate.map {
            RouteTimes(estimate: $0, start: startDate, waypoints: waypoints, darkSpans: darkSpans, sunEvents: sunEvents)
        }
    }

    /// The same with other settings, for the track, the surface and the waypoints of the
    /// window: what an assistant asks for to try them (MCPTools). Nothing of the window changes.
    func times(with settings: FileSettings) -> RouteTimes? {
        guard let track, let estimate = TimeEstimate(track: track, settings: settings.pace, surface: surface) else {
            return nil
        }
        let plan = settings.shownStart.map {
            DaylightPlan(track: track, estimate: estimate, startDate: $0, waypoints: waypoints)
        }
        return RouteTimes(
            estimate: estimate, start: settings.shownStart, waypoints: waypoints, darkSpans: plan?.darkSpans ?? [],
            sunEvents: plan?.sunEvents ?? [])
    }

    /// Seconds spent at the planned stops of the waypoints in a part of the track. A stop
    /// counts from its waypoint on, not at it: arriving there, it is still to come.
    func stopTime(from lower: Double = -.infinity, before upper: Double) -> Double {
        RouteTimes.stopTime(of: waypoints, from: lower, before: upper)
    }

    /// Seconds from the start to reaching a distance: moving, breaks and planned stops.
    func elapsed(at distance: Double) -> Double? { times?.elapsed(at: distance) }

    /// Time of day on reaching a distance along the track; nil without a start time.
    func clockTime(at distance: Double) -> Date? { times?.clockTime(at: distance) }

    /// How much time the estimate leaves before a waypoint's cut-off (negative: too late), and
    /// how that is to be read (RouteTimes.reserve).
    func cutoffReserve(for waypoint: Waypoint) -> (seconds: Double, state: CutoffState)? {
        times?.reserve(before: waypoint.cutoff, at: waypoint.distance)
    }

    /// When the finish closes; nil without a cut-off there.
    var finishCutoff: Date? { fileSettings.cutoff }

    /// What the estimate leaves before the finish closes, read as before a waypoint's cut-off;
    /// nil without a start time.
    var finishReserve: (seconds: Double, state: CutoffState)? {
        times?.reserve(before: fileSettings.cutoff, at: track?.totalDistance)
    }

    /// Moves the start. Another day moves every cut-off by as many days, at the same time of
    /// day: the finish's and those of the waypoints, hidden ones too. Another time on the same
    /// day moves none, so that a start corrected by a few minutes leaves the cut-offs that were
    /// set from the event's rules alone. One step to undo. A start set where there was none
    /// moves nothing.
    func moveStart(to start: Date) {
        var settings = fileSettings
        var movedWaypoints = false
        let days =
            settings.start.flatMap {
                calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: calendar.startOfDay(for: start))
                    .day
            } ?? 0
        if days != 0 {
            func moved(_ date: Date) -> Date { calendar.date(byAdding: .day, value: days, to: date) ?? date }
            settings.cutoff = settings.cutoff.map(moved)
            for index in waypoints.indices {
                guard let cutoff = waypoints[index].cutoff else { continue }
                waypoints[index].cutoff = moved(cutoff)
                movedWaypoints = true
            }
        }
        settings.start = start
        // Its step to undo has the waypoints as they were before, too.
        fileSettings = settings
        if movedWaypoints { waypointsChanged() }
    }

    /// What is wrong with a waypoint's cut-off, said to the athlete; nil when nothing is. Such
    /// a cut-off is left as it is: before the start, after the finish closes, or earlier than
    /// that of a waypoint before it on the route (shown ones on the track only).
    func cutoffWarning(for waypoint: Waypoint) -> String? {
        guard let cutoff = waypoint.cutoff else { return waypoint.unreadableCutoff.map(FileSettings.unreadableWarning) }
        if let startDate, cutoff < startDate { return L("Before the start") }
        if let finish = fileSettings.cutoff, cutoff > finish { return L("After the finish closes") }
        guard let distance = waypoint.distance, !waypoint.hidden else { return nil }
        let before = waypoints.first { other in
            guard let at = other.distance, let closes = other.cutoff, !other.hidden else { return false }
            return at < distance && closes > cutoff
        }
        guard let before else { return nil }
        return String(format: L("Earlier than the cut-off at %@ before it"), before.name)
    }

    /// What is wrong with the start: only that the file has one that cannot be read.
    var startWarning: String? {
        fileSettings.start == nil ? fileSettings.unreadableStart.map(FileSettings.unreadableWarning) : nil
    }

    /// What is wrong with the finish's cut-off: before the start, or before a waypoint's cut-off,
    /// or the file has one that cannot be read.
    var finishCutoffWarning: String? {
        guard let cutoff = fileSettings.cutoff else {
            return fileSettings.unreadableCutoff.map(FileSettings.unreadableWarning)
        }
        if let startDate, cutoff < startDate { return L("Before the start") }
        guard let waypoint = waypoints.first(where: { ($0.cutoff ?? .distantPast) > cutoff }) else { return nil }
        return String(format: L("Earlier than the cut-off at %@"), waypoint.name)
    }

    /// A cut-off for the finish to start from: an hour after the estimated arrival, on the
    /// half hour, as for a waypoint.
    var proposedFinishCutoff: Date { proposedCutoff(at: track?.totalDistance) }

    // MARK: What the side list says of an entry

    /// The second line of a climb's row: its length, the steepest 200 m, the time it takes and
    /// its category.
    func listDetails(of climb: Climb) -> String {
        var parts = [Format.km(climb.length), String(format: L("max %@"), Format.percent(abs(climb.maxGrade)))]
        if let estimate { parts.append(Format.duration(estimate.movingTime(in: climb.range))) }
        if let category = climb.category { parts.append(category == 0 ? "HC" : String(format: L("Cat. %d"), category)) }
        return parts.joined(separator: " · ")
    }

    /// The third line of a climb's row: where it starts and when, from which height to which,
    /// and which climb it is again.
    func listPlace(of climb: Climb) -> String {
        var parts = [String(format: L("from %@"), Format.position(climb.startDistance))]
        if let time = clockTime(at: climb.startDistance) { parts.append(clock(time)) }
        parts.append(Format.height(climb.startElevation) + " → " + Format.metres(climb.endElevation))
        if let first = climb.sameAs {
            parts.append(String(format: L("same as %@"), Climb.label(first, descent: climb.isDescent)))
        }
        return parts.joined(separator: " · ")
    }

    /// The line under a waypoint's name: where it is along the track, when it is reached (or
    /// how long after the start, without a start time) and its kind.
    func listPlace(of waypoint: Waypoint) -> String {
        guard let distance = waypoint.distance else { return L("off the track") }
        var parts = [Format.position(distance)]
        if let time = clockTime(at: distance) {
            parts.append(clock(time))
        } else if let elapsed = elapsed(at: distance) {
            parts.append(String(format: L("after %@"), Format.duration(elapsed)))
        }
        if waypoint.kind != .other {
            parts.append(waypoint.kind.title)
        } else if let symbol = waypoint.symbol {
            parts.append(symbol)
        }
        return parts.joined(separator: " · ")
    }

    /// A start where there is none: tomorrow at six in the morning, to be changed; day and night
    /// come on with it.
    func setStart() {
        guard fileSettings.start == nil else { return }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        var settings = fileSettings
        settings.start = calendar.date(bySettingHour: 6, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        settings.dayNight = true
        fileSettings = settings
    }

    /// Sets the file's settings as a step to undo of its own, as an assistant does (MCPTools):
    /// not gathered with a change just before or after, as the steps of a number in a field are.
    func setFileSettings(_ settings: FileSettings) {
        lastChange = nil
        fileSettings = settings
        lastChange = nil
    }

    /// Takes the start away, and day and night with it, which need it; the cut-offs stay.
    func removeStart() {
        var settings = fileSettings
        settings.start = nil
        settings.dayNight = false
        fileSettings = settings
    }

    /// A time for the finish where it has none: the one proposed, to be changed. From the button
    /// in the finish's editor and the menu of its row, as the start's (setStart). What the file
    /// and the code call the finish's cut-off, the interface calls the finish time.
    func setFinishCutoff() {
        guard fileSettings.cutoff == nil else { return }
        fileSettings.cutoff = proposedFinishCutoff
    }

    /// Takes the finish's time away.
    func removeFinishCutoff() {
        if fileSettings.cutoff != nil { fileSettings.cutoff = nil }
    }

    /// The line under Start in the side list: its day and time, and the offset of the zone.
    var listStart: String? {
        guard let start = fileSettings.start else { return nil }
        return Format.dateAndClock(start, in: timeZone) + " · " + Format.offset(of: timeZone, at: start)
    }

    /// The line under Finish: how long the track is, and when the finish is reached (or how
    /// long after the start, without a start time).
    var listFinishPlace: String? {
        guard let track else { return nil }
        var parts = [Format.position(track.totalDistance)]
        if let time = clockTime(at: track.totalDistance) {
            parts.append(clock(time))
        } else if let elapsed = elapsed(at: track.totalDistance) {
            parts.append(String(format: L("after %@"), Format.duration(elapsed)))
        }
        return parts.joined(separator: " · ")
    }

    /// The finish's cut-off, as a waypoint's is shown, under its name of finish time; nil without one.
    var listFinishCutoff: String? {
        fileSettings.cutoff.map { cutoffText($0, reserve: finishReserve?.seconds, name: "Finish time %@") }
    }

    /// The waypoints of the side list that lie along the track, in route order.
    var waypointsOnTrack: [Waypoint] { waypoints.filter { $0.distance != nil } }

    /// The waypoints off the track, which the side list puts last under a heading of their own.
    var waypointsOffTrack: [Waypoint] { waypoints.filter { $0.distance == nil } }

    /// The cut-off, and how much time the estimate leaves before it or how late it arrives;
    /// nil without a cut-off.
    func listCutoff(of waypoint: Waypoint) -> String? {
        waypoint.cutoff.map { cutoffText($0, reserve: cutoffReserve(for: waypoint)?.seconds) }
    }

    private func cutoffText(_ cutoff: Date, reserve: Double?, name: String.LocalizationValue = "Cut-off %@") -> String {
        var text = String(format: L(name), clock(cutoff))
        if let reserve {
            text +=
                reserve >= 0
                ? " · " + String(format: L("%@ buffer"), Format.duration(reserve))
                : " · " + String(format: L("%@ late"), Format.duration(-reserve))
        }
        return text
    }

    /// The planned stop and, with a start time, when the athlete moves on; nil without a stop.
    func listStop(of waypoint: Waypoint) -> String? {
        guard let stop = waypoint.stop, stop > 0 else { return nil }
        var text = String(format: L("Stop %@"), Format.stop(stop))
        if let arrival = waypoint.distance.flatMap(clockTime(at:)) {
            text += " · " + String(format: L("on at %@"), clock(arrival.addingTimeInterval(stop)))
        }
        return text
    }

    /// Seconds in motion at night within a part of the track.
    func nightMovingTime(in range: ClosedRange<Double>) -> Double {
        times?.nightMovingTime(in: range) ?? 0
    }

    #if TESTHOOKS
        /// Median time of seven recalculations on the actual UI actor, without file I/O or drawing.
        func calculationTimings() -> [String: Any] {
            func measure(_ action: () -> Void) -> Double {
                var samples: [Double] = []
                for _ in 0..<7 {
                    let start = ContinuousClock.now
                    action()
                    let duration = start.duration(to: .now).components
                    samples.append(Double(duration.seconds) * 1000 + Double(duration.attoseconds) / 1e15)
                }
                return samples.sorted()[samples.count / 2]
            }
            return [
                "ok": true, "points": track?.points.count ?? 0, "stretches": track?.stretches.count ?? 0,
                "waypoints": waypoints.count, "hasStart": startDate != nil,
                "climbsMs": measure { detectClimbs() }, "daylightMs": measure { updateDaylight() },
            ]
        }
    #endif

    private func detectClimbs() {
        guard let track else {
            climbs = []
            descents = []
            return
        }
        let onFoot = fileSettings.sport.onFoot
        climbSettings = ClimbSettings.current(onFoot: onFoot)
        climbs = markRepeats(
            GPXLoader.detectClimbs(
                track.stretches, minGain: climbSettings.minGain, minGrade: climbSettings.minGrade, onFoot: onFoot),
            on: track)
        descents = markRepeats(
            GPXLoader.detectClimbs(
                track.stretches, minGain: climbSettings.minGain,
                minGrade: climbSettings.minGrade, descents: true, onFoot: onFoot), on: track)
    }

    /// Finds climbs that are the same road taken again, as on a track of several laps: most
    /// of the shorter one lies within 80 m of the other, and they are of similar length.
    private func markRepeats(_ list: [Climb], on track: GPXTrack) -> [Climb] {
        var result = list
        let paths = list.map { climb in
            track.coordinates(in: climb.range).map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
        }
        func same(_ a: Int, _ b: Int) -> Bool {
            let (short, long) = result[a].length <= result[b].length ? (a, b) : (b, a)
            guard result[short].length >= 0.6 * result[long].length, !paths[long].isEmpty else { return false }
            for fraction in [0.1, 0.3, 0.5, 0.7, 0.9] {
                let place = track.coordinate(at: result[short].startDistance + fraction * result[short].length)
                let here = CLLocation(latitude: place.latitude, longitude: place.longitude)
                if !paths[long].contains(where: { $0.distance(from: here) < 80 }) { return false }
            }
            return true
        }
        for first in result.indices where result[first].sameAs == nil {
            var ids = [result[first].id]
            for later in result.indices where later > first && result[later].sameAs == nil && same(first, later) {
                result[later].sameAs = result[first].id
                ids.append(result[later].id)
            }
            if ids.count > 1 {
                result[first].groupLabel =
                    (result[first].isDescent ? "↓" : "") + ids.map(String.init).joined(separator: "·")
            }
        }
        return result
    }

    /// Works out where along the track it is dark when the athlete gets there.
    private func updateDaylight() {
        guard let track, let estimate, let startDate else {
            darkSpans = []
            sunEvents = []
            return
        }
        let plan = DaylightPlan(track: track, estimate: estimate, startDate: startDate, waypoints: waypoints)
        darkSpans = plan.darkSpans
        sunEvents = plan.sunEvents
    }

    /// The limit the waypoints were last placed with.
    private var offTrack = GPXLoader.offTrack

    private func settingsChanged() {
        if let preference = surfaceDefaults?.bool(forKey: Self.showSurfaceKey), preference != surfaceEnabled {
            surfaceEnabled = preference
        }
        let auto = UserDefaults.standard.bool(forKey: Self.autosaveKey)
        if auto != autosaveOn {
            autosaveOn = auto
            if auto { saveNow() }
        }
        updateSurface()
        updateSupply()

        // What counts as off the track has changed: every waypoint finds its place anew. Nothing
        // of that is in the file, so this is no change to save.
        if offTrack != GPXLoader.offTrack {
            offTrack = GPXLoader.offTrack
            if let track, !waypoints.isEmpty {
                func place(_ list: inout [Waypoint]) {
                    for index in list.indices {
                        list[index].locate(on: track.points, selected: list[index].selectedDistance)
                    }
                    list.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
                }
                place(&waypoints)
                // And in what undoing would bring back.
                changeSnapshots { place(&$0.waypoints) }
                updateDaylight()  // stops shift the times of day
                waypointVersion += 1
            }
        }

        if units != Units.current { units = Units.current }

        if ClimbSettings.current(onFoot: fileSettings.sport.onFoot) != climbSettings {
            detectClimbs()
            selectedSection = nil  // the numbering has changed
        }
    }
}
