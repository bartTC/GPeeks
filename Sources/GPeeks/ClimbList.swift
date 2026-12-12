import SwiftUI

/// The panel on the right: the track's climbs, descents and waypoints in route order, and above
/// the waypoints the notes on the route as a whole.
/// Clicking an entry zooms the map and the profile to it.
struct SidePanel: View {
    enum Tab: String, CaseIterable, Identifiable {
        /// Climbs and descents share a tab; Filter says which of them it lists.
        case climbs, waypoints
        var id: String { rawValue }
        var title: String {
            switch self {
            case .climbs: return L("Grades")
            case .waypoints: return L("Waypoints")
            }
        }
    }

    /// Which of climbs and descents the list shows.
    enum Filter: String, CaseIterable, Identifiable {
        case climbs, descents
        var id: String { rawValue }
        var title: String {
            switch self {
            case .climbs: return L("Climbs")
            case .descents: return L("Descents")
            }
        }
    }

    let track: GPXTrack
    @EnvironmentObject private var model: ViewerModel
    static let showKey = "showClimbList"
    static let tabKey = "sidePanelTab"
    static let filterKey = "sectionFilter"
    static let offTrackOpenKey = "offTrackWaypointsOpen"
    static let waypointsOpenKey = "trackWaypointsOpen"
    static let notesOpenKey = "routeNotesOpen"
    @AppStorage(SidePanel.tabKey) private var tab: Tab = .climbs
    @AppStorage(SidePanel.filterKey) private var filter: Filter = .climbs
    /// Whether the waypoints off the track are shown under their heading, or folded away.
    @AppStorage(SidePanel.offTrackOpenKey) private var offTrackOpen = true
    /// The same for the notes on the route and for the waypoints on the track, start and finish with them.
    @AppStorage(SidePanel.notesOpenKey) private var notesOpen = true
    @AppStorage(SidePanel.waypointsOpenKey) private var waypointsOpen = true
    @AppStorage(ClimbSettings.minGainKey) private var minGain = ClimbSettings.defaultMinGain
    @AppStorage(ClimbSettings.minGradeKey) private var minGrade = ClimbSettings.defaultMinGrade
    /// The same two for a route on foot, which the pickers show then.
    private var onFoot: Bool { model.fileSettings.sport.onFoot }
    @AppStorage(ClimbSettings.footMinGainKey) private var footMinGain = ClimbSettings.defaultMinGain
    @AppStorage(ClimbSettings.footMinGradeKey) private var footMinGrade = ClimbSettings.defaultFootMinGrade
    @AppStorage(ViewerModel.showClimbsKey) private var showClimbPins = true
    @AppStorage(ViewerModel.showDescentsKey) private var showDescentPins = false
    @AppStorage(ViewerModel.climbAverageKey) private var climbAverage = false
    @AppStorage(ViewerModel.descentAverageKey) private var descentAverage = false
    @AppStorage(ViewerModel.colorDescentsKey) private var colorDescents = false
    @AppStorage(ViewerModel.colorClimbsKey) private var colorClimbs = true
    @AppStorage(ViewerModel.colorByGradeKey) private var colorByGrade = true
    @AppStorage(ViewerModel.showSurfaceKey) private var showSurface = false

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
            if tab != .waypoints, track.hasElevation { thresholds }
            Divider()
            switch tab {
            case .climbs:
                switch filter {
                case .climbs:
                    sections(model.climbs, empty: "No climbs above the threshold.")
                case .descents:
                    sections(model.descents, empty: "No descents above the threshold.")
                }
            case .waypoints:
                waypoints
            }
        }
        .frame(width: 270)
        .background(.background)
    }

    /// What counts as a climb or descent; applies to the lists, the map and the profile.
    private var thresholds: some View {
        VStack(alignment: .leading, spacing: 7) {
            Picker("Show", selection: $filter) {
                ForEach(Filter.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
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
            // How the climbs, or the descents, are shown on the map and in the profile: each
            // with the list of its own.
            switch filter {
            case .climbs:
                Toggle("Color climbs", isOn: $colorClimbs)
                    .disabled(showSurface || !colorByGrade)
                    .help(
                        "The colours of the climbs on the map and in the profile. Only with the colours set to Grade.")
                Toggle("Color by the climb's average", isOn: $climbAverage)
                    .disabled(showSurface || !colorByGrade || !colorClimbs)
                    .help(
                        "Off: each 100 m of a climb in the colour of its own gradient. On: the whole climb in the one colour of its average gradient. Only with the colours set to Grade."
                    )
                Toggle("Mark climbs", isOn: $showClimbPins)
                    .help("The numbered labels on the map and above the profile.")
            case .descents:
                Toggle("Color descents", isOn: $colorDescents)
                    .disabled(showSurface || !colorByGrade)
                    .help(
                        "The blue colours of the descents on the map and in the profile. Only with the colours set to Grade."
                    )
                Toggle("Color by the descent's average", isOn: $descentAverage)
                    .disabled(showSurface || !colorByGrade || !colorDescents)
                    .help(
                        "Off: each 100 m of a descent in the colour of its own gradient. On: the whole descent in the one colour of its average gradient. Only with the colours set to Grade."
                    )
                Toggle("Mark descents", isOn: $showDescentPins)
                    .help("The numbered labels on the map and above the profile.")
            }
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.bottom, 9)
        // The last of the two switched off: nothing is coloured by grade any more, and the
        // choice in the toolbar says so. Choosing Grade there colours the climbs again.
        .onChange(of: colorClimbs || colorDescents) { _, coloured in
            if !coloured, colorByGrade, !showSurface { colorByGrade = false }
        }
    }

    @ViewBuilder
    private func sections(_ list: [Climb], empty: LocalizedStringKey) -> some View {
        if list.isEmpty {
            note(track.hasElevation ? empty : "This file has no elevation data.")
        } else {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(list, id: \.key) { climb in
                            row(climb)
                            Divider().padding(.leading, 46)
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

    private func note(_ text: LocalizedStringKey) -> some View {
        VStack {
            Text(text)
                .foregroundStyle(.secondary)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            Spacer()
        }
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
        .contextMenu {
            if !climb.isDescent {
                Button(L("Add Waypoint at Highest Point")) { model.addSummit(of: climb) }
            }
        }
    }

    private var waypoints: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { scroll in
                // A List, for its swipe to delete.
                let stages = model.stageNumbers
                let onTrack = model.waypointsOnTrack
                let offTrack = model.waypointsOffTrack
                List {
                    // In three parts, each under a heading that folds it away: what the athlete
                    // has written down about the route, the way from start to finish, and the
                    // waypoints off the track.
                    heading(
                        "Notes", count: nil, open: $notesOpen, collapse: "Collapse the notes",
                        expand: "Expand the notes")
                    if notesOpen { notesRow }
                    heading(
                        "Waypoints", count: onTrack.count, open: $waypointsOpen, collapse: "Collapse the waypoints",
                        expand: "Expand the waypoints")
                    if waypointsOpen {
                        // Start and finish are there with the heights, which the times of day need.
                        if track.hasElevation { endRow(.start) }
                        if model.waypoints.isEmpty {
                            note("No waypoints yet. Right-click the map to add one.")
                                .padding(.horizontal, -8)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                        ForEach(onTrack) { listRow($0, stage: stages[$0.id]) }
                        if track.hasElevation { endRow(.finish) }
                    }
                    if !offTrack.isEmpty {
                        heading(
                            "Off the Track", count: offTrack.count, open: $offTrackOpen,
                            collapse: "Collapse the waypoints off the track",
                            expand: "Expand the waypoints off the track")
                        if offTrackOpen {
                            ForEach(offTrack) { listRow($0, stage: nil) }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.defaultMinListRowHeight, 0)
                // The waypoint that was clicked on the map or above the profile comes into view.
                .onChange(of: model.listReveal) { _, reveal in
                    if let id = reveal?.waypointID {
                        unfold(for: id)
                        scroll.scrollTo(id, anchor: .center)
                    }
                }
                // An editor opens beside its row, so a folded row comes out first.
                .onChange(of: model.editingWaypoint) { _, id in
                    if let id { unfold(for: id) }
                }
                .onChange(of: model.editingEnd) { _, end in
                    if end != nil, !waypointsOpen { waypointsOpen = true }
                }
                .onChange(of: model.editingNotes) { _, editing in
                    if editing, !notesOpen { notesOpen = true }
                }
                // Folded away, the notes have no row for their editor to stand beside.
                .onChange(of: notesOpen) { _, open in
                    if !open, model.editingNotes { model.editingNotes = false }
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

    /// The notes on the route as a whole, the first row of the list: the text itself, or where
    /// there is none yet what a click does. A click opens their editor beside the row.
    private var notesRow: some View {
        VStack(spacing: 0) {
            Button {
                if !model.editingNotes { model.editingNotes = true }
            } label: {
                Group {
                    if model.hasNotes {
                        Text(model.notes.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .lineLimit(8)
                            .multilineTextAlignment(.leading)
                    } else {
                        Text("No notes yet. Click to write some.").font(.callout)
                    }
                }
                .rowStyle(selected: model.editingNotes)
            }
            .buttonStyle(.plain)
            .background(StayingPopover(isPresented: model.editingNotes) { RouteNotesEditor(model: model) })
            Divider()
        }
        .padding(.horizontal, -8)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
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
                        .foregroundStyle(end == .start ? Color.green : Color.primary)
                        .font(.title3)
                        .frame(width: 24, height: 22)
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

    /// Set or remove the start's time or the finish's cut-off.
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
                Button("Set Finish Cut-off") { model.fileSettings.cutoff = model.proposedFinishCutoff }
            } else {
                Button("Remove Finish Cut-off") { model.fileSettings.cutoff = nil }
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

    /// The heading over a part of the list, with how many entries the part has where that says
    /// something; a click folds the part away or out again.
    private func heading(
        _ title: LocalizedStringKey, count: Int?, open: Binding<Bool>, collapse: LocalizedStringKey,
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
                    if let count { Text(verbatim: "\(count)").foregroundStyle(.secondary) }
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
        .padding(.horizontal, -8)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    /// Folds out the part of the list that has the waypoint with this id.
    private func unfold(for id: Int) {
        if model.waypointsOffTrack.contains(where: { $0.id == id }) {
            if !offTrackOpen { offTrackOpen = true }
        } else if !waypointsOpen {
            waypointsOpen = true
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
                            .foregroundStyle(Color.primary)
                            .font(.body)
                            .frame(width: 24, height: 22)
                    } else {
                        Image(systemName: waypoint.kind.systemImage)
                            .foregroundStyle(waypoint.hidden ? Color.gray : waypoint.kind.color)
                            .font(.title3)
                            .frame(width: 24, height: 22)
                            .opacity(waypoint.hidden ? 0.6 : 1)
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
                        if let note = waypoint.note, !note.isEmpty { Text(note).lineLimit(3) }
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

/// The editor of the start's time or of the finish's cut-off, in a popover beside its row.
struct RouteEndEditor: View {
    @ObservedObject var model: ViewerModel
    let end: ViewerModel.RouteEnd

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch end {
            case .start: start
            case .finish: finish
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
        Toggle(
            "Cut-off time",
            isOn: Binding(
                get: { model.fileSettings.cutoff != nil },
                set: { model.fileSettings.cutoff = $0 ? model.proposedFinishCutoff : nil }))
        if let cutoff = model.fileSettings.cutoff {
            HStack(spacing: 8) {
                CutoffPicker(
                    title: "Finish cut-off",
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
            }
            if model.startDate == nil {
                Text("With a start time, the buffer to the estimated arrival is shown.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The editor of the route's notes, in a popover beside their row: a field of plain text and
/// nothing else. A view of its own that watches the model itself, as WaypointEditor is.
struct RouteNotesEditor: View {
    @ObservedObject var model: ViewerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Notes").font(.headline)
            TextEditor(text: Binding(get: { model.notes }, set: { model.setNotes($0) }))
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 2)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
                .frame(width: 340, height: 220)
            HStack {
                Spacer()
                // The return key is the field's, for a new line.
                Button("Done") { model.editingNotes = false }
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(14)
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
        let widths = ["Name", "Kind", "Note", "Position", "Stop"].map {
            (L($0) as NSString).size(withAttributes: [.font: font]).width
        }
        return ceil(widths.max() ?? 0) + 1
    }()

    /// The label of a row, flush right in the column of labels; empty, it keeps the column's place.
    private func label(_ key: String) -> some View {
        Text(verbatim: key.isEmpty ? "" : L(key)).frame(width: Self.labelWidth, alignment: .trailing)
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
                                Label(kind.title, systemImage: kind.systemImage).tag(kind)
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
                        }
                    }
                    HStack(spacing: 8) {
                        label("Stop")
                        StopField(value: model.stop(id), choices: StopField.choices)
                            .frame(width: 100)
                    }
                    .help("Time planned here, for a meal or a sleep. It is added to all later times of day.")
                    Divider()
                    // The two switches stand where the fields begin.
                    HStack(spacing: 8) {
                        label("")
                        Toggle("Ends a stage", isOn: model.endsStage(waypoint))
                            .help(
                                "The table of stages below the map has a row that ends here. On by itself for checkpoints, food, lodging, camping, ferries and other transport."
                            )
                    }
                    HStack(alignment: .top, spacing: 8) {
                        label("")
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle(
                                "Cut-off time",
                                isOn: Binding(
                                    get: { waypoint.cutoff != nil },
                                    set: { on in
                                        model.binding(id, \.cutoff, default: nil).wrappedValue =
                                            on ? model.proposedCutoff(for: waypoint) : nil
                                    }))
                            if let cutoff = waypoint.cutoff {
                                CutoffPicker(
                                    title: "Cut-off",
                                    date: Binding(
                                        get: { cutoff },
                                        set: { model.binding(id, \.cutoff, default: nil).wrappedValue = $0 }),
                                    earliest: model.startDate
                                )
                                .environment(\.timeZone, model.timeZone)
                                .environment(\.calendar, model.calendar)
                                .padding(.leading, 18)
                                if model.startDate == nil {
                                    Text("With a start time, the buffer to the estimated arrival is shown.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            // Also for a cut-off in the file that could not be read.
                            if let warning = model.cutoffWarning(for: waypoint) {
                                Label(warning, systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                                    .padding(.leading, 18)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                HStack {
                    Button("Delete", role: .destructive) { model.deleteWaypoint(id) }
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
