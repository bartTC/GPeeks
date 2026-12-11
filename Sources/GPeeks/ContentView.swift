import CoreLocation
import SwiftUI
import UniformTypeIdentifiers

// No @State in this app: it is a macro in the macOS 27 SDK, and its compiler plugin ships only
// with full Xcode, not with the command line tools. View state lives in ViewerModel or @AppStorage.
struct ContentView: View {
    @EnvironmentObject private var model: ViewerModel
    @AppStorage(MapKind.key) private var mapKind: MapKind = .standard
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(ViewerModel.colorByGradeKey) private var colorByGrade = true
    @AppStorage(ViewerModel.showClimbsKey) private var showClimbPins = true
    @AppStorage(ViewerModel.showDescentsKey) private var showDescentPins = false
    @AppStorage("showKmMarkers") private var showKmMarkers = true
    @AppStorage(ViewerModel.lineWidthKey) private var lineWidth = ViewerModel.defaultLineWidth
    @AppStorage(SidePanel.showKey) private var showClimbList = true
    @AppStorage(ViewerModel.showWaypointsKey) private var showWaypoints = true
    /// Whether the panel below the map, with profile and stages, is there at all.
    @AppStorage(ElevationPanel.showKey) private var showProfilePanel = true
    /// Which tab of the panel on the map is open: "display", "speed", or "" for none.
    @AppStorage("mapPanelTab") private var mapPanelTab = "display"
    @AppStorage(ViewerModel.showSurfaceKey) private var showSurface = false
    // Read here so that the map follows what the supply's panel chooses.
    @AppStorage(SupplySettings.showKey) private var showSupply = false
    @AppStorage(SupplySettings.kindsKey) private var supplyKinds = SupplySettings.defaultKinds
    @AppStorage(SupplySettings.reachKey) private var supplyReach = SupplyLoader.defaultReach
    @AppStorage(SupplySettings.openOnlyKey) private var supplyOpenOnly = false
    @AppStorage(ViewerModel.climbAverageKey) private var climbAverage = false
    @AppStorage(ViewerModel.descentAverageKey) private var descentAverage = false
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
                                .overlay(alignment: .topLeading) { displayPanel(track) }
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
                                    track: track, colorByGrade: colorMode(track) == 1, showClimbs: showClimbPins,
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
        // The width of the window, in steps, for the title in the toolbar.
        .background {
            GeometryReader { space in
                Color.clear.onChange(of: (space.size.width / 20).rounded(.down) * 20, initial: true) { _, width in
                    if model.windowWidth.value != width { model.windowWidth.value = width }
                }
            }
        }
        .navigationTitle(model.track == nil ? "GPeeks" : model.trackName)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { DispatchQueue.main.async { model.openInBackground(url: url) } }
            }
            return true
        }
        // One toolbar in which every item can be moved anywhere or taken out. For that no item
        // has a place of its own: .navigation holds one at the leading edge, .primaryAction at
        // the trailing one. The window's title is not in it (see windowToolbarStyle in
        // main.swift): it takes all the room up to the trailing items, so that nothing can
        // stand beside it; the file's name is an item instead. The items come in this order,
        // from the left, and the flexible space parts them into a left and a right group.
        .toolbar(id: "main") {
            ToolbarItem(id: "open") {
                // With a file open: back to the list of files, which offers to open another.
                // There, where there is nothing to go back to: the panel for choosing a file.
                if model.track != nil {
                    Button {
                        model.closeFile()
                    } label: {
                        Label("All Files", systemImage: "chevron.backward").imageScale(.large)
                    }
                    .help("Close the file and go back to the list of files")
                } else {
                    Button {
                        model.showOpenPanel()
                    } label: {
                        Label("Open", systemImage: "folder").imageScale(.large)
                    }
                    .help("Open a GPX file")
                }
            }
            // The symbols are large: shown with their names below them ("Icon and Text"), they
            // would else be smaller than alone. An item that is no button gets its name from
            // a label around it, whose "icon" is the item: the name, the colours, the map.
            ToolbarItem(id: "name") {
                // A double click on the name asks for another one, as File > Rename… does.
                ToolbarTitle(name: model.track == nil ? "GPeeks" : model.trackName, window: model.windowWidth) {
                    model.askForName()
                }
                .popover(isPresented: $model.renaming, arrowEdge: .bottom) {
                    RenamePanel().environmentObject(model)
                }
            }
            if #available(macOS 26.0, *) {
                ToolbarSpacer(.fixed)
            }
            ToolbarItem(id: "colors") {
                // What the colours of the track and of the profile show. Its first choice
                // says what the switch is about; "Off" alone did not.
                Picker(
                    "Colors",
                    selection: Binding(
                        get: { colorMode(hasElevation: model.track?.hasElevation ?? false) },
                        set: { mode in
                            colorByGrade = mode == 1
                            showSurface = mode == 2
                            // Grade with neither climbs nor descents coloured would show nothing.
                            if mode == 1, !colorClimbs, !colorDescents { colorClimbs = true }
                        })
                ) {
                    Text("No Colors").tag(0)
                    if model.track?.hasElevation ?? true { Text("Grade").tag(1) }
                    Text("Surface").tag(2)
                }
                .pickerStyle(.segmented)
                .disabled(model.track == nil)
                .help("What the colours of the track and of the profile show: the gradient, the surface, or nothing.")
            }
            if #available(macOS 26.0, *) {
                ToolbarSpacer(.flexible)
            }
            ToolbarItem(id: "map") {
                // A menu with a title of its own: a picker in menu style starts out without
                // a title in the toolbar, until something is chosen.
                Label {
                    Text("Map Type")
                } icon: {
                    Menu {
                        Picker("Map Type", selection: $mapKind) {
                            ForEach(MapKind.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } label: {
                        // What it chooses, not what is chosen: that has the tick in the menu.
                        Text("Map Type")
                    }
                    .help("Map type (⌘1 to ⌘5)")
                }
            }
            ToolbarItem(id: "fit") {
                Button {
                    model.showWholeTrack()
                } label: {
                    Label("Whole Track", systemImage: "arrow.up.left.and.arrow.down.right").imageScale(.large)
                }
                .help("Show the whole track on the map and in the profile (⌘0)")
                .disabled(model.track == nil)
                .padding(.horizontal, 4)
            }
            ToolbarItem(id: "supply") {
                // A switch to look at, a button to click: it is lit while supply points are
                // suggested, and a click opens the panel, where that is switched.
                Toggle(isOn: Binding(get: { showSupply }, set: { _ in model.showSupplyPanel.toggle() })) {
                    Label("Supply", systemImage: "cart.badge.plus").imageScale(.large)
                }
                .help("Suggest water, shops and other places for supply along the track, from OpenStreetMap (⌥⌘V)")
                .disabled(model.track == nil)
                .popover(isPresented: $model.showSupplyPanel, arrowEdge: .bottom) {
                    SupplyPanel().environmentObject(model)
                }
                .padding(.horizontal, 4)
            }
            ToolbarItem(id: "device") {
                Button {
                    model.showDeviceTable()
                } label: {
                    Label("On the Device", systemImage: "checklist").imageScale(.large)
                }
                .help("What the GPS device shows of each waypoint, and which it does not get")
                .disabled(model.track == nil)
                .padding(.horizontal, 4)
            }
            ToolbarItem(id: "share") {
                shareButton
                    .padding(.horizontal, 4)
            }
            ToolbarItem(id: "bottomPanel") {
                Toggle(isOn: $showProfilePanel) {
                    Label("Bottom panel", systemImage: "rectangle.bottomthird.inset.filled").imageScale(.large)
                }
                .help("Show or hide the panel below the map, with the elevation profile and the stages")
                .padding(.horizontal, 4)
            }
            .customizationBehavior(.disabled)
            ToolbarItem(id: "panel") {
                Toggle(isOn: $showClimbList) {
                    Label("Side panel", systemImage: "sidebar.right").imageScale(.large)
                }
                .help("Show or hide the side panel")
                .padding(.horizontal, 4)
            }
            .customizationBehavior(.disabled)
        }
        .alert(
            "Error",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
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

    @ViewBuilder private var shareButton: some View {
        if let shared = model.shared {
            ShareLink(item: shared, preview: SharePreview(shared.source.lastPathComponent)) {
                Label("Share", systemImage: "square.and.arrow.up").imageScale(.large)
            }
            .help("Share the GPX file")
        } else {
            Button {
            } label: {
                Label("Share", systemImage: "square.and.arrow.up").imageScale(.large)
            }
            .disabled(true)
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
        _ = (supplyKinds, supplyReach, supplyOpenOnly)
        return TrackMapView(
            track: track, loadCount: model.loadCount, fitCount: model.fitCount, kind: mapKind, units: model.units,
            timeZone: model.timeZone,
            colorByGrade: colorMode(track) == 1,
            gradeSpans: colorMode(track) == 1 && (colorClimbs || colorDescents)
                ? model.gradeSpans(
                    detail: !climbAverage, descentDetail: !descentAverage, climbs: colorClimbs, descents: colorDescents)
                : [],
            surfaceSpans: showSurface ? model.surfaceSpans : [],
            climbs: (showClimbPins ? model.climbs : []) + (showDescentPins ? model.descents : []),
            waypoints: showWaypoints ? model.shownWaypoints : [],
            waypointVersion: model.waypointVersion,
            stageNumbers: model.stageNumbers,
            finishCutoff: model.finishCutoff.map(model.clock),
            activeWaypoint: model.activeWaypoint,
            hoveredWaypoint: model.hoveredWaypoint,
            showKmMarkers: showKmMarkers, zoom: model.zoom, hoverIndex: model.hoverIndex,
            lineWidth: lineWidth, darkMode: colorScheme == .dark, highlight: model.hoveredClimbRange,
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
            // The panel's 282 points, its padding and the gap to the window's edge.
            panelInset: mapPanelTab.isEmpty ? 0 : 282 + 20 + 10,
            supply: showSupply ? model.shownSupply : [],
            onAdoptSupply: { model.adoptSupply($0) })
    }

    /// Floats over the map, below the scale: tabs for what is drawn on the map and in the
    /// profile, and for what the time estimate assumes. Clicking the open tab closes the panel.
    private func displayPanel(_ track: GPXTrack) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                panelTab("display", "Display", systemImage: "eye")
                if track.hasElevation {
                    panelTab("speed", "Speed", systemImage: "speedometer")
                }
            }
            if mapPanelTab == "speed", track.hasElevation {
                SpeedPanel().frame(width: 282)
            } else if mapPanelTab == "display" || mapPanelTab == "grade"
                || (mapPanelTab == "speed" && !track.hasElevation)
            {
                displayOptions(track).frame(width: 282)
            }
        }
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
        .padding(.leading, 10)
        .padding(.top, 46)
    }

    private func panelTab(_ id: String, _ title: LocalizedStringKey, systemImage: String) -> some View {
        Button {
            mapPanelTab = mapPanelTab == id ? "" : id
        } label: {
            Label(title, systemImage: systemImage)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    mapPanelTab == id ? Color.accentColor.opacity(0.3) : Color.primary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 5)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Show or hide this part of the panel")
    }

    /// What the colours of the track and of the profile show: 0 nothing, 1 the gradient, 2 the
    /// surface. Only ever one of them; kept in the two settings there were before.
    private func colorMode(_ track: GPXTrack) -> Int { colorMode(hasElevation: track.hasElevation) }

    private func colorMode(hasElevation: Bool) -> Int {
        showSurface ? 2 : (colorByGrade && hasElevation && (colorClimbs || colorDescents) ? 1 : 0)
    }

    private func displayOptions(_ track: GPXTrack) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            option(model.units == .metric ? "Kilometre markers" : "Mile markers", isOn: $showKmMarkers)
            if !model.waypoints.isEmpty {
                option("Waypoints", isOn: $showWaypoints)
            }
            if track.hasElevation {
                // Always there: the times of day everywhere come from it. Whether day and
                // night are shown is switched in the panel below, where they are shown.
                HStack(spacing: 6) {
                    Text("Start")
                    if model.fileSettings.start != nil {
                        DatePicker("Start", selection: startDate, displayedComponents: [.date, .hourAndMinute])
                            .labelsHidden()
                            // The time at the event, wherever the Mac is.
                            .environment(\.timeZone, model.timeZone)
                            .environment(\.calendar, model.calendar)
                            .controlSize(.small)
                        // Not to choose: it is the zone of the place where the track starts.
                        Text(Format.offset(of: model.timeZone, at: startDate.wrappedValue))
                            .font(.caption)
                            .help(model.timeZone.identifier)
                        Spacer(minLength: 0)
                        Button {
                            var settings = model.fileSettings
                            settings.start = nil
                            settings.dayNight = false
                            model.fileSettings = settings
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .help("Remove the start time")
                    } else {
                        Spacer(minLength: 0)
                        WarningSign(text: model.startWarning)
                        Button("Set Start Time") {
                            // Tomorrow at six, to be changed; day and night come on with it.
                            var settings = model.fileSettings
                            settings.start = startDate.wrappedValue
                            settings.dayNight = true
                            model.fileSettings = settings
                        }
                        .controlSize(.small)
                    }
                }
                .help("Planned start: gives the times of day and the sections in the dark")
                // Moving the start to another day moves it by as many days (ViewerModel.moveStart).
                HStack(spacing: 6) {
                    Text("Finish cut-off")
                    if let cutoff = model.finishCutoff {
                        CutoffPicker(title: "Finish cut-off", date: finishCutoff, earliest: model.startDate)
                            .environment(\.timeZone, model.timeZone)
                            .environment(\.calendar, model.calendar)
                            .controlSize(.small)
                        // The time it leaves from the start, as the event may give it.
                        if let start = model.fileSettings.start {
                            Text(Format.duration(cutoff.timeIntervalSince(start))).font(.caption).monospacedDigit()
                        }
                        WarningSign(text: model.finishCutoffWarning)
                        Spacer(minLength: 0)
                        Button {
                            model.fileSettings.cutoff = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .help("Remove the finish cut-off")
                    } else {
                        Spacer(minLength: 0)
                        WarningSign(text: model.finishCutoffWarning)
                        Button("Set Finish Cut-off") { model.fileSettings.cutoff = model.proposedFinishCutoff }
                            .controlSize(.small)
                    }
                }
            }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }

    /// What the colours mean, at the top right of the map: the scale of the gradient, or the
    /// surfaces with their share of the part of the track on show. Never both.
    @ViewBuilder
    private func legends(_ track: GPXTrack) -> some View {
        let grade = colorMode(track) == 1 && (colorClimbs || colorDescents)
        let shares =
            showSurface && model.surfaceState == .idle ? model.surfaceShares(in: model.zoom ?? track.fullRange) : []
        // Until the surface is there, its place is taken by what is going on with the map data:
        // the question for the download, the progress, a failure.
        let fetching = showSurface && model.surfaceState != .idle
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
                        Text("© OpenStreetMap").font(.caption2)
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
    private var finishCutoff: Binding<Date> {
        Binding(
            get: { model.fileSettings.cutoff ?? model.proposedFinishCutoff },
            set: { model.fileSettings.cutoff = $0 })
    }

    /// The planned start as a Date; until one is chosen, tomorrow at six in the morning.
    private var startDate: Binding<Date> {
        Binding(
            get: {
                if let start = model.fileSettings.start { return start }
                let calendar = model.calendar
                let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                return calendar.date(bySettingHour: 6, minute: 0, second: 0, of: tomorrow) ?? tomorrow
            },
            set: { model.moveStart(to: $0) }
        )
    }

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

/// The name of the file in the toolbar, in a label that names the item. It gives way to the buttons: in a narrow window it is
/// cut short so that all of them still fit, in a wide one it has more room.
private struct ToolbarTitle: View {
    let name: String
    @ObservedObject var window: WindowWidth
    /// What a double click on the name does.
    let rename: () -> Void
    /// What the other items of the toolbar take together, in points.
    private static let others: CGFloat = 730

    var body: some View {
        let most = min(360, max(120, window.value - Self.others))
        Label {
            Text("Track")
        } icon: {
            Text(name)
                .font(.headline)
                .lineLimit(1)
                .padding(.horizontal, 4)
                // As wide as the name, up to the limit.
                .frame(maxWidth: most)
                .fixedSize(horizontal: true, vertical: false)
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: rename)
                .help("Double-click to rename the track")
        }
        // A new view for each name and limit: the toolbar measures an item once, so that the
        // name of a file opened from the list of files was cut to the width of "GPeeks", or ran
        // over its neighbours. The whole item is new, the label with it: a new name within
        // the same label is not measured again.
        .id("\(name) \(most)")
    }
}

/// The panel under the track's name in the toolbar that asks for another name.
private struct RenamePanel: View {
    @EnvironmentObject private var model: ViewerModel

    var body: some View {
        HStack(spacing: 8) {
            TextField("Name", text: $model.nameDraft)
                .textFieldStyle(.roundedBorder)
                .frame(width: 260)
                .onSubmit { model.commitName() }
            Button("OK") { model.commitName() }
                .keyboardShortcut(.defaultAction)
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
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    String(format: L("Map data needed: %@"), names)
                        + (bytes > 0
                            ? " (" + ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) + ")" : "")
                )
                .fixedSize(horizontal: false, vertical: true)
                Button("Download") { model.fetchMapData() }.controlSize(.small)
            }
            .font(.caption)
        case .loading:
            SurfaceProgressBar(progress: model.mapDataProgress)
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

/// An orange sign that says in its tooltip what is wrong; nothing when nothing is.
struct WarningSign: View {
    let text: String?

    var body: some View {
        if let text {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .help(text)
        }
    }
}
