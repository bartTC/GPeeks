import CoreLocation
import SwiftUI
import UniformTypeIdentifiers

// No @State in this app: it is a macro in the macOS 27 SDK, and its compiler plugin ships only
// with full Xcode, not with the command line tools. View state lives in ViewerModel or @AppStorage.
struct ContentView: View {
    @EnvironmentObject private var model: ViewerModel
    @AppStorage(MapKind.key) private var mapKind = MapKind.defaultKind
    @AppStorage(ViewerModel.showClimbsKey) private var showClimbPins = true
    @AppStorage(ViewerModel.showDescentsKey) private var showDescentPins = false
    @AppStorage(DisplaySetting.kmMarkersKey) private var showKmMarkers = true
    @AppStorage(ViewerModel.lineWidthKey) private var lineWidth = ViewerModel.defaultLineWidth
    @AppStorage(ElevationPanel.nightShadeKey) private var nightShade = ElevationPanel.defaultNightShade
    @AppStorage(SidePanel.showKey) private var showClimbList = true
    /// Whether the panel on the map, with what is drawn on it, is there.
    static let showDisplayKey = "showDisplayPanel"
    @AppStorage(ContentView.showDisplayKey) private var showDisplayPanel = true
    @AppStorage(ViewerModel.showWaypointsKey) private var showWaypoints = true
    /// Whether the panel below the map, with profile and stages, is there at all.
    @AppStorage(ElevationPanel.showKey) private var showProfilePanel = true
    // Read here so that the map follows what the supply's panel chooses.
    @AppStorage(SupplySettings.showKey) private var showSupply = false
    @AppStorage(SupplySettings.kindsKey) private var supplyKinds = SupplySettings.defaultKinds
    @AppStorage(SupplySettings.reachKey) private var supplyReach = SupplyLoader.defaultReach
    @AppStorage(ViewerModel.averageColorKey) private var averageColor = false
    @AppStorage(ViewerModel.colorDescentsKey) private var colorDescents = false
    @AppStorage(ViewerModel.colorClimbsKey) private var colorClimbs = true
    /// The height of the panel below the map, as dragged at its upper edge.
    @AppStorage("profilePanelHeight") private var profileHeight = ContentView.defaultProfileHeight
    private static let defaultProfileHeight = 262.0

    var body: some View {
        Group {
            if let track = model.track {
                HStack(spacing: 0) {
                    GeometryReader { space in
                        // Never so high that nothing is left of the map.
                        let most = max(160, space.size.height - 140)
                        VStack(spacing: 0) {
                            mapView(track)
                                .overlay { markerCallout }
                                .overlay(alignment: .topTrailing) {
                                    VStack(alignment: .trailing, spacing: 0) {
                                        legends(track)
                                        attribution
                                    }
                                }
                                .overlay(alignment: .topLeading) {
                                    if showDisplayPanel { displayPanel(track) }
                                }
                            if showProfilePanel {
                                // The edge between map and panel is dragged to make the panel higher or lower;
                                // a double click gives it its first height again.
                                Divider()
                                    .overlay {
                                        EdgeHandle(height: min(profileHeight, most)) { height in
                                            // Dragged down to the bottom, the panel goes; the menu and the
                                            // toolbar bring it back at the height it had.
                                            if let height, height < 80 {
                                                showProfilePanel = false
                                            } else {
                                                profileHeight =
                                                    height.map { min(most, max(160, $0)) } ?? Self.defaultProfileHeight
                                            }
                                        }
                                        .frame(height: 9)
                                    }
                                    .zIndex(1)
                                ElevationPanel(
                                    track: track, colorByGrade: gradeColoured(track), showClimbs: showClimbPins,
                                    showDescents: showDescentPins,
                                    showWaypoints: showWaypoints
                                )
                                .frame(height: min(most, max(160, profileHeight)))
                            }
                        }
                    }
                    if showClimbList {
                        Divider()
                        SidePanel(track: track)
                    }
                }
            } else if model.recentFiles.isEmpty {
                ContentUnavailableView {
                    Label("No File Open", systemImage: "map")
                } description: {
                    Text("Open a GPX file or drop one onto the window.")
                } actions: {
                    Button("Open GPX File…") { model.showOpenPanel() }
                }
            } else {
                Dashboard()
            }
        }
        .frame(minWidth: 940, minHeight: 520)
        // The toolbar is not made here: it is AppKit's, see WindowToolbar.
        .navigationTitle(model.documentTitle)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { DispatchQueue.main.async { model.openInBackground(url: url) } }
            }
            return true
        }
        .alert(
            "Error",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            if let required = model.updateRequirements {
                Button("Check for Updates…") { AppUpdates.shared.check(.file(required)) }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .alert(
            model.notice?.title ?? "",
            isPresented: Binding(
                get: { model.notice != nil },
                set: { if !$0 { model.notice = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.notice?.text ?? "")
        }
    }

    /// The callout of the waypoint whose marker the mouse is on: above the marker, or below
    /// it where there is no room above, and within the map.
    @ViewBuilder private var markerCallout: some View {
        if model.hoveredWaypointPlace == .map,
            let waypoint = model.waypoints.first(where: { $0.id == model.hoveredWaypoint })
        {
            GeometryReader { space in
                let marker = model.hoveredMarkerFrame
                let above = marker.minY > 120
                WaypointCallout(model: model, waypoint: waypoint)
                    .fixedSize()
                    .frame(width: 0, height: 0, alignment: above ? .bottom : .top)
                    .position(
                        x: min(max(140, space.size.width - 140), max(140, marker.midX)),
                        y: above ? marker.minY - 6 : marker.maxY + 6)
            }
            .allowsHitTesting(false)
        }
    }

    private func mapView(_ track: GPXTrack) -> TrackMapView {
        let selectClimb: (String) -> Void = { key in
            if let climb = (model.climbs + model.descents).first(where: { $0.key == key }) {
                model.clicked(climb: climb)
            }
        }
        let zoomClimb: (String) -> Void = { key in
            if let climb = (model.climbs + model.descents).first(where: { $0.key == key }) { model.zoom(to: climb) }
        }
        let zoomWaypoint: (Int) -> Void = { id in
            if let waypoint = model.waypoints.first(where: { $0.id == id }) { model.show(waypoint: waypoint) }
        }
        let selectWaypoint: (Int) -> Void = { id in model.mark(waypoint: id) }
        let addWaypoint: (CLLocationCoordinate2D, WaypointKind) -> Void = { place, kind in
            model.addWaypoint(at: place, kind: kind)
        }
        let moveWaypoint: (Int, CLLocationCoordinate2D) -> Void = { id, place in
            model.moveWaypoint(id, to: place)
        }
        // Read here, so that the map is made again the moment the supply's panel changes one:
        // the model reads the same values from the defaults.
        _ = (supplyKinds, supplyReach)
        let byGrade = gradeColoured(track)
        return TrackMapView(
            track: track, loadCount: model.mapRevision, fitCount: model.fitCount, kind: mapKind, units: model.units,
            timeZone: model.timeZone,
            colorByGrade: byGrade,
            gradeSpans: byGrade
                ? model.gradeSpans(detail: !averageColor, climbs: colorClimbs, descents: colorDescents) : [],
            surfaceSpans: model.showsSurface ? model.surfaceSpans : [],
            darkSpans: model.shownDarkSpans, nightShade: nightShade,
            climbs: (showClimbPins ? model.climbs : []) + (showDescentPins ? model.descents : []),
            waypoints: showWaypoints ? model.shownWaypoints : [],
            waypointVersion: model.waypointVersion,
            stageNumbers: model.stageNumbers,
            finishCutoff: model.finishCutoff.map(model.clock),
            activeWaypoint: model.activeWaypoint,
            hoveredWaypoint: model.hoveredWaypoint,
            showKmMarkers: showKmMarkers, zoom: model.zoom, hoverIndex: model.hoverIndex,
            lineWidth: lineWidth, highlight: model.hoveredClimbRange,
            onHoverClimb: { key in
                if let key {
                    model.hover(climb: key, inside: true)
                } else if model.hoveredClimb != nil {
                    model.hoveredClimb = nil
                }
            },
            onHoverWaypoint: { id, frame in
                model.hover(waypoint: id, from: .map, inside: frame != nil, frame: frame ?? .zero)
            },
            onSelectClimb: selectClimb, onZoomClimb: zoomClimb, onZoomWaypoint: zoomWaypoint,
            onSelectWaypoint: selectWaypoint, onAddWaypoint: addWaypoint,
            onMoveWaypoint: moveWaypoint,
            waypointMenu: { model.waypointMenu(for: $0) },
            climbMenu: { model.climbMenu(for: $0) },
            // The panel's 282 points, its padding and the gap to the window's edge.
            panelInset: showDisplayPanel ? 282 + 20 + 10 : 0,
            supply: showSupply ? model.shownSupply : [],
            onAdoptSupply: { model.adoptSupply($0) })
    }

    /// Floats over the map, below the scale: what is drawn on the map and in the profile. On a
    /// map too low for them the choices scroll, rather than run out over the profile.
    private func displayPanel(_ track: GPXTrack) -> some View {
        ViewThatFits(in: .vertical) {
            displayOptions(track)
            ScrollView { displayOptions(track) }
        }
        .frame(width: 282)
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
        .padding(.leading, 10)
        .padding(.top, 46)
        .padding(.bottom, 10)
    }

    /// Whether climbs or descents have the colours of their gradient: a track without heights
    /// has none to colour.
    private func gradeColoured(_ track: GPXTrack) -> Bool {
        track.hasElevation && (colorClimbs || colorDescents)
    }

    /// Everything that says how the route is drawn, on the map and in the profile, in the one
    /// place: what its colours show, and which marks stand on it. Three switches for the
    /// colours, each by itself: the surface, and on it the gradient of the climbs and of the
    /// descents; all three off is the plain colour of the track. A choice that does not apply
    /// is not there, rather than greyed: a track without heights has no switches for the
    /// gradient, and the colour by the average comes with the gradient coloured.
    private func displayOptions(_ track: GPXTrack) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Colors").fontWeight(.semibold)
            // The surface first: it is the ground the colours of the gradient lie on.
            Toggle(isOn: Binding(get: { model.showsSurface }, set: { model.showSurface($0) })) {
                Text(model.surfaceControlTitle).frame(maxWidth: .infinity, alignment: .leading)
            }
            .disabled(track.totalDistance <= 0)
            if track.hasElevation {
                option("Color climbs", isOn: $colorClimbs)
                option("Color descents", isOn: $colorDescents)
                if colorClimbs || colorDescents {
                    option("Average grade", isOn: $averageColor)
                        .help(
                            "On: every climb and descent has one colour from start to end, that of its average gradient. Off: the colour changes along the way with how steep it is at each place."
                        )
                }
            }
            // A line between the two groups: both have rows for climbs and descents, and a
            // heading alone is read past.
            Divider().padding(.vertical, 3)
            Text("Markers").fontWeight(.semibold)
            option(model.units == .metric ? "Kilometre markers" : "Mile markers", isOn: $showKmMarkers)
            if !model.waypoints.isEmpty {
                option("Waypoints", isOn: $showWaypoints)
            }
            if track.hasElevation {
                option("Climbs", isOn: $showClimbPins)
                option("Descents", isOn: $showDescentPins)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }

    /// What the colours mean, at the top right of the map: the scale of the gradient, or the
    /// surfaces with their share of the part of the track on show; both where both are shown.
    @ViewBuilder
    private func legends(_ track: GPXTrack) -> some View {
        let grade = gradeColoured(track)
        let shares =
            model.showsSurface && model.surfaceState == .idle
            ? model.surfaceShares(in: model.zoom ?? track.fullRange) : []
        // Until the surface or the supply is there, this place is taken by what is going on with
        // the map data: the question for the download, the progress, a failure.
        let fetching = model.showsMapDataOnMap
        if fetching {
            MapDataStatus()
                .frame(width: 230, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                .padding([.top, .trailing], 10)
        } else if grade || !shares.isEmpty {
            VStack(alignment: .trailing, spacing: 4) {
                if grade { GradeLegend(onFoot: model.fileSettings.sport.onFoot) }
                if !shares.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(shares, id: \.kind) { entry in
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 2).fill(entry.kind.color).frame(width: 14, height: 8)
                                Text(entry.kind.title)
                                Spacer(minLength: 12)
                                Text((entry.share * 100).formatted(.number.precision(.fractionLength(0))) + " %")
                                    .monospacedDigit()
                            }
                        }
                        Text(verbatim: "© OpenStreetMap").font(.caption2)
                    }
                    .font(.caption)
                    .frame(width: 170)
                }
            }
            // Straight on the map, without a box; a halo in the colour of the background keeps
            // the text readable on whatever lies under it.
            .shadow(color: Color(nsColor: .textBackgroundColor), radius: 1.5)
            .shadow(color: Color(nsColor: .textBackgroundColor), radius: 1.5)
            .padding([.top, .trailing], 10)
        }
    }

    /// When the finish closes; only read while there is a cut-off.
    private func option(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// OSM-based tiles may only be shown with a visible credit.
    @ViewBuilder private var attribution: some View {
        if let source = mapKind.tileSource {
            Text(source.attribution)
                .font(.caption2)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 4))
                .padding(6)
        }
    }
}

/// The panel under the track's name in the toolbar that asks for another name.
/// A switch of the display panel, for whoever reads or sets it without a view: an assistant
/// with `set_display`, and the picture of the profile. Each has the name an assistant knows it
/// by, its key in the settings of the app, and what it is until the user sets it, which is
/// what the views that show it start from too.
enum DisplaySetting: String, CaseIterable {
    case surface
    case climbColours = "climb_colours"
    case descentColours = "descent_colours"
    case averageGradient = "average_gradient"
    case kmMarkers = "km_markers"
    case waypoints, climbs, descents

    static let kmMarkersKey = "showKmMarkers"

    var key: String {
        switch self {
        case .surface: return ViewerModel.showSurfaceKey
        case .climbColours: return ViewerModel.colorClimbsKey
        case .descentColours: return ViewerModel.colorDescentsKey
        case .averageGradient: return ViewerModel.averageColorKey
        case .kmMarkers: return Self.kmMarkersKey
        case .waypoints: return ViewerModel.showWaypointsKey
        case .climbs: return ViewerModel.showClimbsKey
        case .descents: return ViewerModel.showDescentsKey
        }
    }

    /// On until the user turns it off, or off until they turn it on.
    var unlessSet: Bool {
        switch self {
        case .climbColours, .kmMarkers, .waypoints, .climbs: return true
        case .surface, .descentColours, .averageGradient, .descents: return false
        }
    }

    func isOn(in defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: key) as? Bool ?? unlessSet }
}

struct RenamePanel: View {
    @EnvironmentObject private var model: ViewerModel

    var body: some View {
        HStack(spacing: 8) {
            TextField("Name", text: $model.nameDraft)
                .textFieldStyle(.roundedBorder)
                .frame(width: 260)
                .onSubmit { model.commitName() }
            Button("OK") { model.commitName() }
                .keyboardShortcut(.defaultAction)
                // As wide as its text: beside the field it was cut to "…".
                .fixedSize()
        }
        .padding(12)
    }
}

/// What is going on with the map data, which the surface and the supply points both read:
/// the question for a download, its progress, a failure. The same view wherever one of the
/// two is switched on, the side panel and the supply's panel.
struct MapDataStatus: View {
    @EnvironmentObject private var model: ViewerModel

    var body: some View {
        switch model.mapDataState {
        case .needsData(let names, let bytes):
            let needed = MapDataStatus.needed(names: names, bytes: bytes)
            let fallback = model.availableSupplyReach.map(SupplySettings.reachLabel)
            VStack(alignment: .leading, spacing: 8) {
                Text(
                    fallback == nil
                        ? String(format: L("Map data needed: %@"), needed.summary)
                        : String(
                            format: L("Map data needed for %@: %@"), SupplySettings.reachLabel(SupplySettings.reach),
                            needed.summary)
                )
                .fixedSize(horizontal: false, vertical: true)
                if let list = needed.list {
                    Text(list).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Button("Download") { model.fetchMapData(download: true) }
                    Button(fallback.map { String(format: L("Use %@"), $0) } ?? L("Not Now")) {
                        model.declineMapData()
                    }
                }
            }
        case .loading:
            VStack(alignment: .leading, spacing: 8) {
                SurfaceProgressBar(progress: model.mapDataProgress)
                Button("Cancel") { model.cancelMapData() }.controlSize(.small)
            }
        case .failed(let message):
            HStack(alignment: .top) {
                Text(message).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Try Again") { model.fetchMapData() }.controlSize(.small)
            }
        case .idle:
            EmptyView()
        }
    }
}

extension MapDataStatus {
    /// How the missing regions are named in the question. Up to three are named in the
    /// sentence; more are counted there and listed below it, so that the sentence stays one.
    static func needed(names: String, bytes: Int64) -> (summary: String, list: String?) {
        let size = bytes > 0 ? " (" + ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) + ")" : ""
        let count = names.components(separatedBy: ", ").count
        guard count > 3 else { return (names + size, nil) }
        return (String(format: L("%d regions"), count) + size, names)
    }
}

/// The bar that shows how far loading the surface is; it alone is redrawn with every step.
private struct SurfaceProgressBar: View {
    @ObservedObject var progress: SurfaceProgress

    var body: some View {
        ProgressView(value: progress.value) { Text(progress.text).font(.caption).monospacedDigit() }
            .controlSize(.small)
    }
}

/// The edge above the panel below the map, to be dragged up and down. A view of AppKit's own:
/// a drag has to remember the height it started from, and this app keeps no @State.
private struct EdgeHandle: NSViewRepresentable {
    /// The height of the panel as it is.
    let height: Double
    /// The height the drag asks for; nil after a double click, for the height it had at first.
    let onChange: (Double?) -> Void

    func makeNSView(context: Context) -> Handle { Handle() }

    func updateNSView(_ view: Handle, context: Context) {
        view.height = height
        view.onChange = onChange
    }

    final class Handle: NSView {
        var height = 0.0
        var onChange: ((Double?) -> Void)?
        private var start: (height: Double, y: CGFloat)?

        // The cursor follows the mouse over this view by a tracking area, not by a cursor
        // rectangle: the window's rectangles go stale when the app comes back from another
        // one, and the arrow for dragging then stayed all over the window.
        private var area: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let area { removeTrackingArea(area) }
            let area = NSTrackingArea(
                rect: bounds, options: [.cursorUpdate, .mouseEnteredAndExited, .activeInKeyWindow], owner: self)
            addTrackingArea(area)
            self.area = area
        }

        override func cursorUpdate(with event: NSEvent) { NSCursor.resizeUpDown.set() }
        override func mouseEntered(with event: NSEvent) { NSCursor.resizeUpDown.set() }
        override func mouseExited(with event: NSEvent) { if start == nil { NSCursor.arrow.set() } }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                start = nil
                onChange?(nil)
            } else {
                start = (height, event.locationInWindow.y)
            }
        }

        override func mouseDragged(with event: NSEvent) {
            // In a window y grows upwards: dragging up makes the panel higher.
            if let start { onChange?(start.height + Double(event.locationInWindow.y - start.y)) }
        }

        override func mouseUp(with event: NSEvent) {
            start = nil
            // The drag may have ended away from the edge.
            if !bounds.contains(convert(event.locationInWindow, from: nil)) { NSCursor.arrow.set() }
        }
    }
}
