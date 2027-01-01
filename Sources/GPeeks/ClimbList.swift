import SwiftUI

/// The panel on the right. Its first tab has what belongs to the route as a whole and is kept
/// in its file: what the time estimate assumes, and the notes. The others list the track's
/// climbs and its waypoints in route order, each with a part below that is folded away until
/// it is wanted: the descents, and the waypoints off the track.
struct SidePanel: View {
    enum Tab: String, CaseIterable, Identifiable {
        /// Climbs and descents share a tab: the descents are below the climbs, folded away.
        case route, climbs, waypoints
        var id: String { rawValue }
        var title: String {
            switch self {
            case .route: return L("Route")
            case .climbs: return L("Grades")
            case .waypoints: return L("Waypoints")
            }
        }
    }

    let track: GPXTrack
    @EnvironmentObject private var model: ViewerModel
    static let showKey = "showClimbList"
    static let tabKey = "sidePanelTab"
    static let offTrackOpenKey = "offTrackWaypointsOpen"
    static let descentsOpenKey = "descentsOpen"
    @AppStorage(SidePanel.tabKey) private var tab: Tab = .climbs
    /// Whether the lower part of a list is shown under its heading, or folded away: the
    /// waypoints off the track, and the descents. Folded away until the user folds it out or
    /// clicks one of its entries on the map or above the profile (ViewerModel.unfold); it then
    /// stays as it is, in every window and for every file.
    @AppStorage(SidePanel.offTrackOpenKey) private var offTrackOpen = false
    @AppStorage(SidePanel.descentsOpenKey) private var descentsOpen = false
    @AppStorage(ClimbSettings.minGainKey) private var minGain = ClimbSettings.defaultMinGain
    @AppStorage(ClimbSettings.minGradeKey) private var minGrade = ClimbSettings.defaultMinGrade
    /// The same two for a route on foot, which the pickers show then.
    private var onFoot: Bool { model.fileSettings.sport.onFoot }
    @AppStorage(ClimbSettings.footMinGainKey) private var footMinGain = ClimbSettings.defaultMinGain
    @AppStorage(ClimbSettings.footMinGradeKey) private var footMinGrade = ClimbSettings.defaultFootMinGrade

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("List", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 10)
            .padding(.top, 9)
            .padding(.bottom, 7)
            if tab == .climbs, track.hasElevation { thresholds }
            Divider()
            switch tab {
            case .route:
                route
            case .climbs:
                grades
            case .waypoints:
                waypoints
            }
        }
        .frame(width: 280)
        .background(.background)
    }

    /// The route as a whole: what its time estimate assumes, which needs the heights, and below
    /// it the notes, in a field that takes the height that is left and is written in as it stands.
    private var route: some View {
        VStack(alignment: .leading, spacing: 0) {
            if track.hasElevation {
                SpeedPanel().disabled(model.readOnly)
                    .font(.callout)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                Divider()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Notes").font(.callout).fontWeight(.semibold)
                TextEditor(text: Binding(get: { model.notes }, set: { model.setNotes($0) }))
                    .font(.callout)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 2)
                    .padding(.vertical, 5)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
                    .frame(maxHeight: .infinity)
                    .accessibilityLabel(Text("Notes"))
                    .disabled(model.readOnly)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    /// What counts as a climb or descent; applies to the lists, the map and the profile. How
    /// they are drawn there is chosen in the Display panel on the map, with all else of the kind.
    private var thresholds: some View {
        HStack(spacing: 4) {
            Text("from")
            Picker("Minimum gain", selection: onFoot ? $footMinGain : $minGain) {
                ForEach(ClimbSettings.gainChoices, id: \.self) { Text(Format.gain(Double($0))).tag($0) }
            }
            Text("and")
            Picker("Minimum grade", selection: onFoot ? $footMinGrade : $minGrade) {
                ForEach(onFoot ? ClimbSettings.footGradeChoices : ClimbSettings.gradeChoices, id: \.self) {
                    Text(verbatim: "⌀ \($0) %").tag($0)
                }
            }
        }
        .labelsHidden()
        .fixedSize()
        .font(.callout)
        .help("A climb or descent only counts from this gain and average grade")
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.bottom, 9)
    }

    /// The climbs in route order and, below them, the descents under a heading that folds them
    /// away, as the waypoints off the track are below the others.
    @ViewBuilder
    private var grades: some View {
        if !track.hasElevation {
            note("This file has no elevation data.")
        } else if model.climbs.isEmpty && model.descents.isEmpty {
            note("No climbs or descents above the threshold.")
        } else {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if model.climbs.isEmpty {
                            noteText("No climbs above the threshold.")
                            Divider()
                        }
                        ForEach(model.climbs, id: \.key) { climb in
                            row(climb)
                            Divider().padding(.leading, 46)
                        }
                        if !model.descents.isEmpty {
                            foldHeading(
                                "Descents", count: model.descents.count, open: $descentsOpen,
                                collapse: "Collapse the descents", expand: "Expand the descents")
                            if descentsOpen {
                                ForEach(model.descents, id: \.key) { descent in
                                    row(descent)
                                    Divider().padding(.leading, 46)
                                }
                            }
                        }
                    }
                }
                // What was clicked on the map comes into view.
                .onChange(of: model.listReveal) { _, reveal in
                    if let reveal { scroll.scrollTo(reveal.key, anchor: .center) }
                }
                .onAppear {
                    // The click that made this list appear.
                    if let reveal = model.listReveal, reveal.at.timeIntervalSinceNow > -1 {
                        scroll.scrollTo(reveal.key, anchor: .center)
                    }
                }
            }
        }
    }

    /// What a list says instead of its entries, with the room below it left empty.
    private func note(_ text: LocalizedStringKey) -> some View {
        VStack {
            noteText(text)
            Spacer()
        }
    }

    private func noteText(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
    }

    private func row(_ climb: Climb) -> some View {
        Button {
            model.mark(climb: climb)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                ClimbBadge(climb: climb)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(Format.gain(abs(climb.gain))).fontWeight(.semibold)
                        Spacer()
                        Text("⌀ " + Format.percent(abs(climb.averageGrade))).fontWeight(.semibold)
                    }
                    .font(.body)
                    .foregroundStyle(.primary)
                    Text(model.listDetails(of: climb))
                    Text(model.listPlace(of: climb))
                }
                .monospacedDigit()
            }
            .rowStyle(selected: model.selectedSection == climb.key)
        }
        .buttonStyle(.plain)
        .onContinuousHover { phase in
            if case .active = phase {
                model.hover(climb: climb.key, inside: true)
            } else {
                model.hover(climb: climb.key, inside: false)
            }
        }
        // A click marks, a double click zooms: on the map, above the profile and here.
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.zoom(to: climb) })
        // The menu its number above the profile and its flag on the map have.
        .contextMenu { ClimbMenu(model: model, climb: climb) }
    }

    private var waypoints: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Start and finish are there with the heights, which the times of day need.
            if model.waypoints.isEmpty && !track.hasElevation {
                note("No waypoints yet. Right-click the map to add one.")
            } else {
                ScrollViewReader { scroll in
                    // A List, for its swipe to delete.
                    let stages = model.stageNumbers
                    let offTrack = model.waypointsOffTrack
                    List {
                        if track.hasElevation { endRow(.start) }
                        if model.waypoints.isEmpty {
                            note("No waypoints yet. Right-click the map to add one.")
                                .padding(.horizontal, -8)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                        ForEach(model.waypointsOnTrack) { listRow($0, stage: stages[$0.id]) }
                        if track.hasElevation { endRow(.finish) }
                        // The waypoints off the track last, under a heading that folds them away.
                        if !offTrack.isEmpty {
                            foldHeading(
                                "Off the Track", count: offTrack.count, open: $offTrackOpen,
                                collapse: "Collapse the waypoints off the track",
                                expand: "Expand the waypoints off the track"
                            )
                            .padding(.horizontal, -8)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            if offTrackOpen {
                                ForEach(offTrack) { listRow($0, stage: nil) }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .environment(\.defaultMinListRowHeight, 0)
                    // The waypoint that was clicked on the map or above the profile comes into view;
                    // the model has folded its part of the list out before.
                    .onChange(of: model.listReveal) { _, reveal in
                        if let id = reveal?.waypointID { scroll.scrollTo(id, anchor: .center) }
                    }
                    .onAppear {
                        // The click that made this list appear.
                        if let reveal = model.listReveal, reveal.at.timeIntervalSinceNow > -1,
                            let id = reveal.waypointID
                        {
                            scroll.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }
            if model.hasUnsavedChanges && (!model.autosaveOn || model.autosaveFailed) {
                Divider()
                HStack {
                    Spacer(minLength: 0)
                    Button("Save…") { model.save() }
                        .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
    }

    /// The first or the last row of the list of waypoints: the start with its time, the finish
    /// with its cut-off. A click opens their editor beside the row, as a waypoint's does.
    private func endRow(_ end: ViewerModel.RouteEnd) -> some View {
        VStack(spacing: 0) {
            Button {
                if model.editingEnd != end { model.editingEnd = end }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: end == .start ? "play.fill" : "flag.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .waypointCircle(end == .start ? Color.green : Color(nsColor: MapFlag.text))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(end == .start ? "Start" : "Finish").fontWeight(.semibold)
                            .font(.body)
                            .foregroundStyle(.primary)
                        switch end {
                        case .start:
                            Text(model.listStart ?? L("No start time"))
                        case .finish:
                            if let place = model.listFinishPlace { Text(place) }
                            if let cutoff = model.listFinishCutoff {
                                Text(cutoff).foregroundStyle(model.finishReserve?.state.color ?? Color.secondary)
                            }
                        }
                        if let warning = end == .start ? model.startWarning : model.finishCutoffWarning {
                            Label(warning, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                    }
                    .monospacedDigit()
                }
                .rowStyle(selected: model.editingEnd == end)
            }
            .buttonStyle(.plain)
            .contextMenu { endMenu(end) }
            .background(
                StayingPopover(isPresented: model.editingEnd == end) { RouteEndEditor(model: model, end: end) })
            Divider().padding(.leading, 46)
        }
        .padding(.horizontal, -8)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    /// Set or remove the start's time or the finish's.
    @ViewBuilder
    private func endMenu(_ end: ViewerModel.RouteEnd) -> some View {
        switch end {
        case .start:
            if model.fileSettings.start == nil {
                Button("Set Start Time") { model.setStart() }
            } else {
                Button("Remove Start Time") { model.removeStart() }
            }
        case .finish:
            if model.fileSettings.cutoff == nil {
                Button("Set Finish Time") { model.setFinishCutoff() }
            } else {
                Button("Remove Finish Time") { model.removeFinishCutoff() }
            }
        }
    }

    /// A row of the list of waypoints, with its divider and its swipes.
    private func listRow(_ waypoint: Waypoint, stage: Int?) -> some View {
        VStack(spacing: 0) {
            row(waypoint, stage: stage)
            Divider().padding(.leading, 46)
        }
        // A plain List still keeps its rows 8 points from its edges.
        .padding(.horizontal, -8)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .swipeActions(edge: .trailing) {
            Button("Delete", role: .destructive) { model.deleteWaypoint(waypoint.id) }
        }
        // The other way: hide the waypoint, or show it again.
        .swipeActions(edge: .leading) {
            Button(waypoint.hidden ? "Show" : "Hide") {
                model.binding(waypoint.id, \.hidden, default: false).wrappedValue = !waypoint.hidden
            }
            .tint(.gray)
        }
    }

    /// The heading over the lower part of a list, with the number of its entries: the descents
    /// below the climbs, the waypoints off the track below the others. A click folds the part
    /// away or out again.
    private func foldHeading(
        _ title: LocalizedStringKey, count: Int, open: Binding<Bool>, collapse: LocalizedStringKey,
        expand: LocalizedStringKey
    ) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { open.wrappedValue.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(open.wrappedValue ? 90 : 0))
                        .frame(width: 24)
                    Text(title).fontWeight(.semibold)
                    Text(verbatim: "\(count)").foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.04))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(open.wrappedValue ? collapse : expand)
            Divider()
        }
    }

    private func row(_ waypoint: Waypoint, stage: Int?) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Button {
                if model.editingWaypoint != waypoint.id { model.editingWaypoint = waypoint.id }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    // Under the mouse the symbol turns into the eye that hides the waypoint or shows it again.
                    if model.hoveredWaypointIcon == waypoint.id {
                        Image(systemName: waypoint.hidden ? "eye.slash" : "eye")
                            .font(.system(size: 11))
                            .waypointCircle(Color(nsColor: MapFlag.text))
                    } else {
                        waypoint.kind.listImage
                            .waypointCircle(waypoint.hidden ? Color.gray : waypoint.kind.color)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(waypoint.name).fontWeight(.semibold).lineLimit(2)
                                .font(.body)
                                .foregroundStyle(.primary)
                            Spacer(minLength: 0)
                            // The number of the stage that ends here, as the table of stages counts them.
                            if let stage {
                                Text("Stage \(stage)").fixedSize()
                                    .help("A stage ends here")
                            }
                        }
                        Text(model.listPlace(of: waypoint))
                        if let cutoff = model.listCutoff(of: waypoint) {
                            Text(cutoff).foregroundStyle(
                                model.cutoffReserve(for: waypoint)?.state.color ?? Color.secondary)
                        }
                        if let warning = model.cutoffWarning(for: waypoint) {
                            Label(warning, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                        if let stop = model.listStop(of: waypoint) { Text(stop).foregroundStyle(Color.blue) }
                        if let note = waypoint.note.map(NoteMarkdown.plain), !note.isEmpty { Text(note).lineLimit(3) }
                    }
                    .monospacedDigit()
                    .opacity(waypoint.hidden ? 0.45 : 1)
                }
                .rowStyle(selected: model.activeWaypoint == waypoint.id)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded { model.show(waypoint: waypoint) })
        }
        // Over the symbol lies the button that hides the waypoint; the symbol itself is part of the row's button.
        .overlay(alignment: .topLeading) {
            Button {
                // With the option key, all waypoints follow this one, as layers do in a drawing program.
                if NSEvent.modifierFlags.contains(.option) {
                    model.setHidden(!waypoint.hidden) { _ in true }
                } else {
                    model.binding(waypoint.id, \.hidden, default: false).wrappedValue = !waypoint.hidden
                }
            } label: {
                Color.clear.frame(width: 32, height: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 8)
            .padding(.top, 3)
            .onContinuousHover { phase in
                if case .active = phase {
                    if !model.scrolling, model.hoveredWaypointIcon != waypoint.id {
                        model.hoveredWaypointIcon = waypoint.id
                    }
                } else if model.hoveredWaypointIcon == waypoint.id {
                    model.hoveredWaypointIcon = nil
                }
            }
            .help(
                waypoint.hidden
                    ? "Hidden. Click to show the waypoint on the map and in the profile again. With ⌥: all waypoints."
                    : "Hide the waypoint on the map and in the profile. With ⌥: all waypoints."
            )
            .accessibilityLabel(waypoint.hidden ? "Show waypoint" : "Hide waypoint")
        }
        .background(
            model.activeWaypoint == waypoint.id
                ? Color.accentColor.opacity(0.18)
                : model.hoveredWaypoint == waypoint.id ? Color.primary.opacity(0.08) : .clear
        )
        .contextMenu { WaypointMenu(model: model, waypoint: waypoint) }
        // The waypoint under the mouse is set off here, on the map and in the profile.
        // Not while the list scrolls: the rows then only pass by. The next move of the mouse sets the row off.
        .onContinuousHover { phase in
            if case .active = phase {
                model.hover(waypoint: waypoint.id, from: .list, inside: true)
            } else {
                model.hover(waypoint: waypoint.id, from: .list, inside: false)
            }
        }
        // The editor opens beside the row, so the list stays where it is.
        .background(
            StayingPopover(isPresented: model.editingWaypoint == waypoint.id) {
                WaypointEditor(model: model, id: waypoint.id)
            })
    }
}

/// The editor of the start's time or of the finish's, in a popover beside its row. Both are
/// set in the same way: a button where there is none, and with one its date and time and the
/// button that takes it away. A waypoint's cut-off is set so too (WaypointEditor).
struct RouteEndEditor: View {
    @ObservedObject var model: ViewerModel
    let end: ViewerModel.RouteEnd

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch end {
            case .start: start.disabled(model.readOnly)
            case .finish: finish.disabled(model.readOnly)
            }
            if let warning = end == .start ? model.startWarning : model.finishCutoffWarning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Done") { model.editingEnd = nil }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(14)
        .frame(width: 290, alignment: .leading)
    }

    @ViewBuilder
    private var start: some View {
        Text("Start").font(.headline)
        if let start = model.fileSettings.start {
            HStack(spacing: 8) {
                DatePicker(
                    "Start", selection: Binding(get: { start }, set: { model.moveStart(to: $0) }),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .labelsHidden()
                // The time at the event, wherever the Mac is.
                .environment(\.timeZone, model.timeZone)
                .environment(\.calendar, model.calendar)
                // Not to choose: it is the zone of the place where the track starts.
                Text(Format.offset(of: model.timeZone, at: start))
                    .foregroundStyle(.secondary)
                    .help(model.timeZone.identifier)
                Spacer(minLength: 0)
                Button {
                    model.removeStart()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .help("Remove the start time")
            }
        } else {
            Button("Set Start Time") { model.setStart() }
        }
    }

    @ViewBuilder
    private var finish: some View {
        Text("Finish").font(.headline)
        if let cutoff = model.fileSettings.cutoff {
            HStack(spacing: 8) {
                CutoffPicker(
                    title: "Finish time",
                    date: Binding(get: { cutoff }, set: { model.fileSettings.cutoff = $0 }),
                    earliest: model.startDate
                )
                .environment(\.timeZone, model.timeZone)
                .environment(\.calendar, model.calendar)
                // The time it leaves from the start, as the event may give it.
                if let start = model.fileSettings.start {
                    Text(Format.duration(cutoff.timeIntervalSince(start)))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
                Button {
                    model.removeFinishCutoff()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .help("Remove the finish time")
            }
            if model.startDate == nil {
                Text("With a start time, the buffer to the estimated arrival is shown.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Button("Set Finish Time") { model.setFinishCutoff() }
        }
    }
}

/// The editor of one waypoint, shown in a popover beside its row. A view of its own that
/// watches the model itself: its popover is given it once and never a new copy, so a text
/// field in it keeps its cursor and its scroll position while the rest of the app redraws.
struct WaypointEditor: View {
    @ObservedObject var model: ViewerModel
    let id: Int

    /// Whether this editor was opened for a waypoint that is still to be named; asked once.
    private func takeFocus() -> Bool {
        guard model.waypointToName == id else { return false }
        model.waypointToName = nil
        return true
    }

    /// As wide as the widest label of the editor, in the language shown.
    private static let labelWidth: CGFloat = {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let labels: [String.LocalizationValue] = ["Name", "Kind", "Note", "Position", "Stop", "Cut-off"]
        let widths = labels.map {
            (L($0) as NSString).size(withAttributes: [.font: font]).width
        }
        return ceil(widths.max() ?? 0) + 1
    }()

    /// The label of a row, flush right in the column of labels; empty, it keeps the column's place.
    private func label(_ key: String.LocalizationValue?) -> some View {
        Text(verbatim: key.map { L($0) } ?? "").frame(width: Self.labelWidth, alignment: .trailing)
    }

    var body: some View {
        if let waypoint = model.waypoints.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 8) {
                // One column of labels and one of fields, in three groups: what it is, where it is
                // and how long the athlete stays, and what it means for the plan. Rows with a label
                // of a set width, not a Grid: that made the column of labels twice as wide as
                // its widest label.
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        label("Name")
                        NameField(text: model.binding(id, \.name, default: ""), takesFocus: takeFocus())
                    }
                    HStack(spacing: 8) {
                        label("Kind")
                        Picker("Kind", selection: model.binding(id, \.kind, default: .other)) {
                            ForEach(WaypointKind.allCases) { kind in
                                Label {
                                    Text(kind.title)
                                } icon: {
                                    kind.image
                                }.tag(kind)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    // The note: free text, such as the opening hours a suggested place came with.
                    HStack(alignment: .top, spacing: 8) {
                        // At the first line of a note of several lines, not at its middle.
                        label("Note").padding(.top, 4)
                        NoteBox(
                            text: Binding(
                                get: { waypoint.note ?? "" },
                                set: { model.binding(id, \.note, default: nil).wrappedValue = $0.isEmpty ? nil : $0 }))
                    }
                    Divider()
                    // Where it is along the track, as a number: the same place as its marker, which
                    // follows what is typed here, as this follows the marker.
                    HStack(spacing: 8) {
                        label("Position")
                        HStack(spacing: 4) {
                            let shown = ((waypoint.distance ?? 0) / Units.current.distance * 10).rounded() / 10
                            StepField(
                                value: Binding(
                                    get: { shown },
                                    set: { typed in
                                        // Leaving the field without a change moves nothing.
                                        if waypoint.distance == nil || abs(typed - shown) >= 0.05 {
                                            model.moveWaypoint(id, toDistance: typed * Units.current.distance)
                                        }
                                    }), step: 0.1, blank: waypoint.distance == nil
                            )
                            .frame(width: 100)
                            Text(verbatim: Units.current.distanceName)
                            if let track = model.track {
                                let visits = GPXLoader.visits(to: waypoint.coordinate, along: track.points)
                                if visits.count > 1 {
                                    Menu("Choose Pass") {
                                        ForEach(visits.indices, id: \.self) { index in
                                            let distance = visits[index].distance
                                            Button {
                                                model.choosePass(visits[index], for: id)
                                            } label: {
                                                let title = "\(index + 1) · " + Format.km(distance, digits: 2)
                                                if waypoint.distance == distance {
                                                    Label(title, systemImage: "checkmark")
                                                } else {
                                                    Text(verbatim: title)
                                                }
                                            }
                                        }
                                    }
                                    .fixedSize()
                                }
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        label("Stop")
                        StopField(value: model.stop(id), choices: StopField.choices)
                            .frame(width: 100)
                    }
                    .help("Time planned here, for a meal or a sleep. It is added to all later times of day.")
                    Divider()
                    // The switch stands where the fields begin.
                    HStack(spacing: 8) {
                        label(nil)
                        Toggle("Ends a stage", isOn: model.endsStage(waypoint))
                            .help(
                                "The table of stages below the map has a row that ends here. On by itself for checkpoints, food, lodging, camping, ferries and other transport."
                            )
                    }
                    // The cut-off, set as the times of start and finish are: a button where there
                    // is none, and with one its date and time and the button that takes it away.
                    let cutoffTime = model.binding(id, \.cutoff, default: nil)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            if let cutoff = waypoint.cutoff {
                                label("Cut-off")
                                CutoffPicker(
                                    title: "Cut-off",
                                    date: Binding(get: { cutoff }, set: { cutoffTime.wrappedValue = $0 }),
                                    earliest: model.startDate
                                )
                                .environment(\.timeZone, model.timeZone)
                                .environment(\.calendar, model.calendar)
                                Spacer(minLength: 0)
                                Button {
                                    cutoffTime.wrappedValue = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                }
                                .buttonStyle(.plain)
                                .help("Remove the cut-off time")
                            } else {
                                label(nil)
                                Button("Set Cut-off Time") {
                                    cutoffTime.wrappedValue = model.proposedCutoff(for: waypoint)
                                }
                            }
                        }
                        Group {
                            if waypoint.cutoff != nil, model.startDate == nil {
                                Text("With a start time, the buffer to the estimated arrival is shown.")
                                    .foregroundStyle(.secondary)
                            }
                            // Also for a cut-off in the file that could not be read.
                            if let warning = model.cutoffWarning(for: waypoint) {
                                Label(warning, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }
                        }
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                        // Where the fields begin.
                        .padding(.leading, Self.labelWidth + 8)
                    }
                }
                .disabled(model.readOnly)
                HStack {
                    Button("Delete", role: .destructive) { model.deleteWaypoint(id) }.disabled(model.readOnly)
                    Spacer()
                    Button("Done") { model.editingWaypoint = nil }
                        .keyboardShortcut(.defaultAction)
                }
                // Set apart from the fields above.
                .padding(.top, 8)
            }
            .controlSize(.small)
            .padding(12)
            .frame(width: 340)
        }
    }
}

/// The field for a waypoint's note: it wraps its text and is as high as the text needs, so
/// that all of a long note is seen at once. SwiftUI's TextField with a vertical axis stayed
/// one line in the popover and scrolled its text out of sight.
private struct NoteField: NSViewRepresentable {
    @Binding var text: String
    /// Told when the field takes the keyboard and when it gives it up.
    var focusChanged: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Field: NSTextField {
        var focusChanged: (Bool) -> Void = { _ in }

        override func becomeFirstResponder() -> Bool {
            let taken = super.becomeFirstResponder()
            if taken { focusChanged(true) }
            return taken
        }
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = Field(string: text)
        field.focusChanged = focusChanged
        context.coordinator.focusChanged = focusChanged
        field.placeholderString = L("Note")
        // No bezel of its own: AppKit draws the rounded one for a single line only, and the
        // square one does not go with the name's field. NoteBox draws the ground and the ring.
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.controlSize = .small
        field.font = .systemFont(ofSize: NSFont.systemFontSize(for: .small))
        field.usesSingleLineMode = false
        field.maximumNumberOfLines = 0
        field.lineBreakMode = .byWordWrapping
        field.cell?.wraps = true
        field.cell?.isScrollable = false
        field.delegate = context.coordinator
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.text = $text
        // Not while it is being typed in: that would move the cursor.
        if field.currentEditor() == nil, field.stringValue != text { field.stringValue = text }
    }

    /// As wide as it is given, and as high as its text is at that width.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView field: NSTextField, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite, let cell = field.cell else { return nil }
        let height = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000)).height
        return CGSize(width: width, height: ceil(height))
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        var focusChanged: (Bool) -> Void = { _ in }
        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            text.wrappedValue = field.stringValue
            // The next line may need a higher field.
            field.invalidateIntrinsicContentSize()
        }

        func controlTextDidEndEditing(_ notification: Notification) { focusChanged(false) }
    }
}

/// The note's field on a rounded ground like the name's, with the ring of the field that has
/// the keyboard.
private struct NoteBox: View {
    @Binding var text: String
    @State private var focused = false

    var body: some View {
        NoteField(text: $text) { focused = $0 }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor.opacity(0.6), lineWidth: 3).padding(-1.5)
                }
            }
    }
}

/// A one-line text field of AppKit's own. SwiftUI's TextField did not scroll its text along
/// with the cursor in the popover, so the end of a long name could not be reached.
private struct NameField: NSViewRepresentable {
    @Binding var text: String
    /// The field takes the keyboard as soon as it is shown, with its text selected.
    var takesFocus = false

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    /// A text field that can take the keyboard by itself once it is in its window.
    final class Field: NSTextField {
        var takesFocus = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard takesFocus, window != nil else { return }
            takesFocus = false
            // After the popover is on screen: before that its window does not take the keyboard.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, let window = self.window else { return }
                window.makeKey()
                window.makeFirstResponder(self)
            }
        }
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = Field(string: text)
        if takesFocus { field.takesFocus = true }
        field.placeholderString = L("Name")
        field.bezelStyle = .roundedBezel
        field.controlSize = .small
        field.font = .systemFont(ofSize: NSFont.systemFontSize(for: .small))
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        // As wide as the popover lets it be, not as wide as its text.
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.text = $text
        // Not while it is being typed in: that would move the cursor.
        if field.currentEditor() == nil, field.stringValue != text { field.stringValue = text }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { text.wrappedValue = field.stringValue }
        }
    }
}

/// Shows a view in a popover to the left of the view it is the background of. SwiftUI's own
/// popover closes on any click outside of it; this one stays until isPresented is false.
/// The content is made once when the popover opens and has to follow changes by itself.
private struct StayingPopover<Content: View>: NSViewRepresentable {
    let isPresented: Bool
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> NSView { NSView() }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func updateNSView(_ view: NSView, context: Context) {
        let coordinator = context.coordinator
        coordinator.wanted = isPresented
        guard isPresented else {
            // Not within this update: closing makes AppKit ask SwiftUI for what can take the
            // focus, and asked in the middle of an update that never ends (the app hung).
            if coordinator.popover != nil {
                DispatchQueue.main.async { if !coordinator.wanted { coordinator.close() } }
            }
            return
        }
        if coordinator.host == nil {
            let host = NSHostingController(rootView: AnyView(content()))
            // The popover follows the size of its content, which grows with the cut-off time.
            host.sizingOptions = .preferredContentSize
            let popover = NSPopover()
            popover.behavior = .applicationDefined
            popover.contentViewController = host
            coordinator.host = host
            coordinator.popover = popover
        }
        coordinator.show(from: view)
        // A view that is not in its window yet cannot show a popover.
        if coordinator.popover?.isShown == false {
            DispatchQueue.main.async { [weak view] in
                if let view { coordinator.show(from: view) }
            }
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.wanted = false
        coordinator.close()
    }

    final class Coordinator {
        var popover: NSPopover?
        var host: NSHostingController<AnyView>?
        var wanted = false

        func show(from view: NSView) {
            guard wanted, let popover, !popover.isShown, view.window != nil else { return }
            popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minX)
        }

        func close() {
            popover?.close()
            popover = nil
            host = nil
        }
    }
}

extension View {
    fileprivate func waypointCircle(_ color: Color) -> some View {
        self
            .foregroundStyle(color)
            .frame(width: 27, height: 27)
            .background(Color(nsColor: WaypointKind.markerBackground), in: Circle())
            .overlay(Circle().strokeBorder(color, lineWidth: 1.5))
            // Keep the text column and the overlaid hide button aligned with the other rows.
            .frame(width: 24, height: 22)
    }

    /// Layout of a list row: first line as given, further lines small and grey.
    fileprivate func rowStyle(selected: Bool) -> some View {
        self
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Color.accentColor.opacity(0.18) : .clear)
            .contentShape(Rectangle())
    }
}

/// A climb's or descent's number on the colour of its average gradient; the same in list,
/// profile and map.
struct ClimbBadge: View {
    let climb: Climb
    var compact = false

    var body: some View {
        let band = GradePalette.band(for: climb)
        Text(climb.label)
            .font((compact ? Font.caption2 : Font.caption).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(band.darkBackground ? .white : .black)
            .frame(minWidth: compact ? 16 : 24, minHeight: compact ? 15 : 20)
            .background(band.color, in: RoundedRectangle(cornerRadius: compact ? 4 : 5))
            .overlay(RoundedRectangle(cornerRadius: compact ? 4 : 5).stroke(.black.opacity(0.35), lineWidth: 0.5))
    }
}

/// The date and time of a cut-off. Nothing before the start can be chosen; a cut-off that is
/// before it already, as a file may bring, is shown as it is, with no limit, and left to the
/// athlete, whom the warning beside it tells.
struct CutoffPicker: View {
    let title: LocalizedStringKey
    @Binding var date: Date
    let earliest: Date?

    var body: some View {
        if let earliest, date >= earliest {
            DatePicker(title, selection: $date, in: earliest..., displayedComponents: [.date, .hourAndMinute])
                .labelsHidden()
        } else {
            DatePicker(title, selection: $date, displayedComponents: [.date, .hourAndMinute])
                .labelsHidden()
        }
    }
}
