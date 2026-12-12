import Charts
import SwiftUI

/// The panel below the map: the figures of the track or of the chosen section, and under them
/// the elevation profile or, in its place, the table of stages.
struct ElevationPanel: View {
    let track: GPXTrack
    /// Whether the profile is filled with the gradient colours or in one colour.
    let colorByGrade: Bool
    /// Whether the climbs and the descents are marked with their numbers above the profile.
    let showClimbs: Bool
    let showDescents: Bool
    let showWaypoints: Bool
    static let showKey = "showProfilePanel"
    @AppStorage(ViewerModel.showSurfaceKey) private var showSurface = false
    @AppStorage(ElevationPanel.showSpeedKey) private var showSpeed = false
    static let showSpeedKey = "showSpeedLine"
    @AppStorage(ViewerModel.averageColorKey) private var averageColor = false
    @AppStorage(ViewerModel.colorDescentsKey) private var colorDescents = false
    @AppStorage(ViewerModel.colorClimbsKey) private var colorClimbs = true
    @AppStorage(ElevationPanel.nightShadeKey) private var nightShade = ElevationPanel.defaultNightShade
    static let nightShadeKey = "nightShade"
    static let defaultNightShade = 0.5
    @AppStorage("profileAxis") private var axisChoice = "km"
    /// What the panel shows: the elevation profile, or the table of stages in its place.
    @AppStorage("profilePanelView") private var panelView = "profile"
    private var showStages: Bool { panelView == "stages" }
    @EnvironmentObject private var model: ViewerModel

    /// What runs along the bottom of the profile: distance, time since the start or time of day.
    private enum Axis { case distance, elapsed, clock }

    private var axis: Axis {
        guard model.estimate != nil else { return .distance }
        switch axisChoice {
        case "elapsed": return .elapsed
        case "clock": return model.startDate != nil ? .clock : .elapsed
        default: return .distance
        }
    }

    /// Where a distance along the track lies on the x axis on reaching it: in kilometres or
    /// miles, or in hours since the start with breaks and planned stops.
    private func xa(_ metres: Double) -> Double {
        axis == .distance ? metres / Units.current.distance : (model.elapsed(at: metres) ?? 0) / 3600
    }

    /// The same on leaving the place: after a stop planned right there.
    private func xd(_ metres: Double) -> Double {
        axis == .distance ? metres / Units.current.distance : xa(metres + 0.01)
    }

    /// The distance that is reached at a position on the time axis.
    private func metres(atHours hours: Double) -> Double {
        var lower = range.lowerBound
        var upper = range.upperBound
        for _ in 0..<30 {
            let middle = (lower + upper) / 2
            if xa(middle) < hours { lower = middle } else { upper = middle }
        }
        return (lower + upper) / 2
    }

    /// Hours from midnight to the start, to put the marks of the axis on full hours of the day.
    private var clockOffset: Double {
        guard axis == .clock, let start = model.startDate else { return 0 }
        return start.timeIntervalSince(model.calendar.startOfDay(for: start)) / 3600
    }

    /// Evenly spaced marks of the axis. Those too close to the end are left out: the end has
    /// a mark of its own, which is always shown.
    private func ticks(_ lower: Double, _ upper: Double) -> [Double] {
        let span = upper - lower
        let steps: [Double] =
            axis == .distance
            ? [0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000]
            : [0.25, 0.5, 1, 2, 3, 6, 12, 24, 48]
        let step = steps.first { span / $0 <= 9 } ?? (steps.last ?? 1) * 2
        let offset = clockOffset
        let first = ((lower + offset) / step).rounded(.up) * step - offset
        let margin = span * (axis == .clock ? 0.13 : 0.1)
        return stride(from: first, through: upper, by: step).filter { $0 < upper - margin }
    }

    /// Heights for the marks of the y axis, in metres: at round numbers of the unit on show.
    private func heightTicks(_ lower: Double, _ upper: Double) -> [Double] {
        let unit = Units.current.height
        let span = (upper - lower) / unit
        let step = [10.0, 20, 50, 100, 200, 500, 1000, 2000, 5000].first { span / $0 <= 5 } ?? 10_000
        let first = (lower / unit / step).rounded(.up) * step
        return stride(from: first, through: upper / unit, by: step).map { $0 * unit }
    }

    /// What stands at the end of the axis: the distance, the time needed or the time of arrival.
    private func endLabel(_ upper: Double) -> String {
        switch axis {
        // The unit stands here, not in a line of its own below the axis.
        case .distance:
            return upper.formatted(.number.precision(.fractionLength(upper < 100 ? 1 : 0))) + " "
                + Units.current.distanceName
        case .elapsed: return Format.duration(upper * 3600)
        case .clock: return model.startDate.map { model.clock($0.addingTimeInterval(upper * 3600)) } ?? ""
        }
    }

    private func tickLabel(_ hours: Double) -> String {
        if axis == .clock, let start = model.startDate {
            let date = start.addingTimeInterval(hours * 3600)
            let sinceMidnight = (hours + clockOffset).truncatingRemainder(dividingBy: 24)
            return sinceMidnight < 0.01 || sinceMidnight > 23.99
                ? model.weekday(date)
                : model.time(date)
        }
        if axis == .distance { return hours.formatted(.number.precision(.fractionLength(0...1))) }
        let minutes = Int((hours * 60).rounded())
        return minutes % 60 == 0 ? "\(minutes / 60) h" : String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    private func withAxis<V: View>(_ chart: V, lower: Double, upper: Double) -> some View {
        chart.chartXAxis {
            AxisMarks(values: ticks(lower, upper)) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let x = value.as(Double.self) { Text(tickLabel(x)) }
                }
            }
            AxisMarks(values: [upper]) { _ in
                AxisTick()
                AxisValueLabel(anchor: .topTrailing) {
                    Text(endLabel(upper)).fontWeight(.bold).foregroundStyle(.primary)
                }
            }
        }
    }

    private struct ProfilePoint: Identifiable {
        let id: Int
        let km: Double
        let elevation: Double
    }

    /// The visible part of the track, in metres.
    private var range: ClosedRange<Double> { model.zoom ?? track.fullRange }

    /// The ends of the visible stretches: the outline of the profile.
    private var outline: [ProfilePoint] {
        let grades = model.visibleGrades
        guard let last = grades.last else { return [] }
        return grades.map { ProfilePoint(id: $0.id, km: xd($0.startKm * 1000), elevation: $0.startElevation) }
            + [ProfilePoint(id: last.id + 1, km: xa(last.endKm * 1000), elevation: last.endElevation)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // The tabs of the panel at the left; at the right what the panel shows is chosen. Not in the line of the figures below: that one
            // is full already, and on a small window the switches covered half of it.
            if track.hasElevation {
                HStack(spacing: 8) {
                    Picker("View", selection: $panelView) {
                        Text("Profile").tag("profile")
                        Text("Stages").tag("stages")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help("The elevation profile, or the stages from checkpoint to checkpoint and to where you sleep")
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        if track.hasElevation, model.estimate != nil {
                            // Day and night are a matter of this panel: the veil over the profile and
                            // the lines of sunset and sunrise in the stages. The start time they
                            // need is in the side panel, with what else the times are worked out from.
                            Toggle(
                                isOn: Binding(
                                    get: { model.fileSettings.dayNight && model.startDate != nil },
                                    set: { model.fileSettings.dayNight = $0 })
                            ) {
                                Label("Day/Night", systemImage: "moon.fill")
                            }
                            .toggleStyle(.button)
                            .controlSize(.small)
                            .fixedSize()
                            .disabled(model.startDate == nil)
                            .help(
                                "Dusk, night and dawn as a veil over the profile, and sunset and sunrise in the stages (needs a start time)"
                            )
                        }
                        if track.hasElevation, model.estimate != nil, !showStages {
                            Toggle(isOn: $showSpeed) {
                                Label("Speed", systemImage: "speedometer")
                            }
                            .toggleStyle(.button)
                            .controlSize(.small)
                            .fixedSize()
                            .help(
                                "A red line across the elevation profile: the speed the time estimate assumes, with its scale on the left."
                            )
                            // Without a start time there are no times of day: that choice is greyed out,
                            // and where it was made before, the duration is the one shown as chosen.
                            Picker(
                                "Axis",
                                selection: Binding(
                                    get: { axisChoice == "clock" && model.startDate == nil ? "elapsed" : axisChoice },
                                    set: { axisChoice = $0 })
                            ) {
                                Text(verbatim: Units.current.distanceName).tag("km")
                                Text("Duration").tag("elapsed")
                                Text("Time of day").tag("clock").selectionDisabled(model.startDate == nil)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .controlSize(.small)
                            .fixedSize()
                            .help(
                                "What runs along the profile: distance, time since the start, or time of day (needs a start time)"
                            )
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 10) {
                stats
                // Heights in place of the file's are being fetched; without any, the panel says so below.
                if track.hasElevation, case .loading(let value) = model.elevationState {
                    ProgressView(value: value)
                        .controlSize(.small)
                        .frame(width: 120)
                        .help("Loading elevation data …")
                }
            }
            if track.hasElevation, showStages {
                StageTable(track: track)
            } else if track.hasElevation {
                chart
            } else {
                // Said in full: without it, half the window is empty and nothing tells why.
                VStack(spacing: 6) {
                    Image(systemName: "mountain.2")
                        .font(.title)
                    Text("This file has no elevation data.")
                        .font(.headline)
                    Text(
                        "Its track points have a place but no height. Without heights there is no elevation profile, no climbs and descents, no gradient colours and no time estimate."
                    )
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                    switch model.elevationState {
                    case .loading(let value):
                        ProgressView(value: value) { Text("Loading elevation data …") }
                            .frame(width: 240)
                            .padding(.top, 6)
                    case .idle, .failed:
                        if case .failed(let reason) = model.elevationState {
                            Text(String(format: L("The elevation data could not be loaded: %@"), reason))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 460)
                        }
                        Button("Load Elevation Data") { model.loadElevation() }
                            .padding(.top, 6)
                            .help(
                                "Fetches a height for every point of the track from publicly available elevation data. Saving writes the heights into the file."
                            )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.background)
    }

    // MARK: Figures

    /// The row of figures above the chart. It never asks for more width than it is given:
    /// a row wider than the window would push the whole window content sideways. Instead it
    /// drops the less important figures until it fits, and is cut off if even that is too wide.
    private var stats: some View {
        Color.clear
            .frame(height: 22)
            .overlay(alignment: .leading) {
                ViewThatFits(in: .horizontal) {
                    statsRow(detail: 2)
                    statsRow(detail: 1)
                    statsRow(detail: 0)
                }
            }
            .clipped()
    }

    /// detail 2: everything; 1: without elevation range and pauses; 0: also
    /// without descent and time of day.
    private func statsRow(detail: Int) -> some View {
        HStack(spacing: detail == 0 ? 14 : 18) {
            if let section = model.sectionStats {
                Button {
                    model.setZoom(nil)
                } label: {
                    if detail == 2 {
                        Label("Whole track", systemImage: "arrow.left.and.right")
                    } else {
                        Image(systemName: "arrow.left.and.right")
                            .accessibilityLabel("Whole track")
                    }
                }
                .controlSize(.small)
                .help("Leave the section and show the whole track")
                stat(
                    LocalizedStringKey(Units.current.distanceName),
                    (range.lowerBound / Units.current.distance).formatted(.number.precision(.fractionLength(1)))
                        + "–"
                        + (range.upperBound / Units.current.distance).formatted(.number.precision(.fractionLength(1))))
                figures(
                    distance: section.distance, ascent: section.ascent, descent: section.descent,
                    low: nil, high: nil, detail: detail)
            } else {
                figures(
                    distance: track.totalDistance, ascent: track.ascent, descent: track.descent,
                    low: track.minElevation, high: track.maxElevation, detail: detail)
            }
        }
        .font(.callout)
        .lineLimit(1)
        .fixedSize()
    }

    @ViewBuilder
    private func figures(
        distance: Double, ascent: Double, descent: Double, low: Double?, high: Double?,
        detail: Int
    ) -> some View {
        stat("Distance", Format.km(distance))
        if track.hasElevation {
            stat("Ascent", Format.metres(ascent))
            if detail >= 1 { stat("Descent", Format.metres(descent)) }
            if detail == 2, let low, let high {
                stat("Elevation", Format.height(low) + "–" + Format.metres(high))
            }
        }
        if let estimate = model.estimate {
            let moving = estimate.movingTime(in: range)
            stat(
                // Already in the user's language: as a key it finds no translation and is shown as it is.
                LocalizedStringKey(model.fileSettings.sport.movingTime),
                detail == 2
                    ? Format.duration(moving) + " ("
                        + String(
                            format: L("%@ with breaks"),
                            Format.duration(
                                estimate.withPauses(moving)
                                    + model.stopTime(from: range.lowerBound, before: range.upperBound))) + ")"
                    : Format.duration(moving)
            )
            .help(model.fileSettings.sport.estimateHelp)
            if detail >= 1, let from = model.clockTime(at: range.lowerBound),
                let to = model.clockTime(at: range.upperBound)
            {
                if model.zoom == nil {
                    stat("Arrival", model.clock(to))
                } else {
                    stat("Time", model.clock(from) + "–" + model.time(to))
                }
            }
        }
    }

    private func stat(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack(spacing: 5) {
            Text(label).foregroundStyle(.secondary)
            Text(value).fontWeight(.medium).monospacedDigit()
        }
    }

    @ViewBuilder
    private var hoverReadout: some View {
        if let index = model.hoverIndex, track.points.indices.contains(index) {
            let p = track.points[index]
            Text(readout(for: p))
                .font(.callout)
                .monospacedDigit()
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5))
                .padding(.trailing, 44)
                .allowsHitTesting(false)
        }
    }

    private func readout(for p: TrackPoint) -> String {
        var parts = [Format.km(p.distance)]
        if let elevation = p.elevation { parts.append(Format.metres(elevation)) }
        if let grade = track.grade(at: p.distance) { parts.append(Format.percent(grade, signed: true)) }
        if showSurface, let kind = model.surfaceKind(at: p.distance), kind != .unknown { parts.append(kind.title) }
        if showSpeed, let speed = speed(at: p.distance) { parts.append(Format.speed(speed)) }
        if axis == .elapsed, let elapsed = model.elapsed(at: p.distance) {
            parts.append(String(format: L("after %@"), Format.duration(elapsed)))
        } else if let time = model.clockTime(at: p.distance) {
            parts.append(model.clock(time))
        } else if let estimate = model.estimate {
            parts.append(String(format: L("after %@"), Format.duration(estimate.movingTime(at: p.distance))))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Chart

    private var chart: some View {
        let points = outline
        let low = points.map(\.elevation).min() ?? 0
        let high = points.map(\.elevation).max() ?? 0
        let padding = max(10, (high - low) * 0.08)
        let floor = low - padding
        let climbs = ((showClimbs ? model.climbs : []) + (showDescents ? model.descents : [])).filter {
            $0.range.overlaps(range)
        }
        // Room above the profile for the climb numbers.
        let headroom = climbs.isEmpty ? padding : padding + (high - low) * 0.2
        let lowerKm = xa(range.lowerBound)
        let upperKm = max(xa(range.upperBound), lowerKm + 0.001)
        let speeds = showSpeed ? speedLine(floor: floor, top: high + headroom) : nil

        return withAxis(
            Chart {
                if colorBySurface {
                    areas(surfaceRuns, floor: floor, fading: true) { SurfaceKind(rawValue: $0)?.color }
                } else if colorByGrade {
                    areas(gradeRuns, floor: floor) {
                        GradePalette.all.indices.contains($0) ? GradePalette.all[$0].color : nil
                    }
                } else {
                    plainArea(points, floor: floor)
                }
                if let hovered = model.hoveredClimbRange, hovered.overlaps(range) {
                    // The climb or descent under the mouse: from where to where it goes.
                    RectangleMark(
                        xStart: .value("From", xd(max(hovered.lowerBound, range.lowerBound))),
                        xEnd: .value("To", xa(min(hovered.upperBound, range.upperBound)))
                    )
                    .foregroundStyle(Color(nsColor: SideLine.signal).opacity(0.3))
                }
                outlineMarks(points)
                if let speeds { speedMarks(speeds) }
                pauseMarks(upTo: upperKm)
                darkMarks
                waypointMarks
                cutoffMarks
                finishMark
                climbMarks(climbs, lift: padding * 0.6)
                markers
            }
            .chartXScale(domain: lowerKm...upperKm)
            .chartYScale(domain: floor...(high + headroom))
            .chartYAxis {
                // The scale of the speed line, on the other side and in its colour.
                AxisMarks(position: .leading, values: speeds?.ticks.map(\.y) ?? []) { value in
                    AxisTick().foregroundStyle(Self.speedColor)
                    AxisValueLabel {
                        if let y = value.as(Double.self),
                            let tick = speeds?.ticks.first(where: { abs($0.y - y) < 1e-6 })
                        {
                            Text(tick.label).foregroundStyle(Self.speedColor)
                        }
                    }
                }
                // Marks at round numbers of metres or of feet; the profile itself is in metres.
                AxisMarks(values: heightTicks(floor, high + headroom)) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel {
                        if let metres = value.as(Double.self) { Text(Format.height(metres)) }
                    }
                }
            }
            .chartYAxisLabel(Units.current.heightName)
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                if let metres = metres(atX: location.x, proxy: proxy, geometry: geometry) {
                                    model.hoverIndex = track.pointIndex(at: metres)
                                    model.profileMenuIndex = model.hoverIndex
                                }
                            case .ended:
                                model.hoverIndex = nil
                            }
                        }
                        .gesture(
                            DragGesture(minimumDistance: 4)
                                .onChanged { drag in
                                    guard let a = metres(atX: drag.startLocation.x, proxy: proxy, geometry: geometry),
                                        let b = metres(atX: drag.location.x, proxy: proxy, geometry: geometry)
                                    else { return }
                                    model.dragSelection = min(a, b)...max(a, b)
                                }
                                .onEnded { _ in model.commitDragSelection() }
                        )
                        .onTapGesture(count: 2) { model.setZoom(nil) }
                        .contextMenu {
                            Section("Add Waypoint") {
                                ForEach(WaypointKind.allCases, id: \.self) { kind in
                                    Button {
                                        model.addWaypointFromProfile(kind: kind)
                                    } label: {
                                        Label(kind.title, systemImage: kind.systemImage)
                                    }
                                }
                            }
                        }
                    if let frame = proxy.plotFrame {
                        let plot = geometry[frame]
                        let places = labelPlaces(proxy: proxy, geometry: geometry)
                        let labels = places.labels
                        if let flag = finishFlag {
                            finishLabel(flag)
                                .frame(width: 160, alignment: .trailing)
                                .position(
                                    x: plot.maxX - 80, y: plot.minY - 11 - (places.finishLifted ? Self.labelRow : 0)
                                )
                                .help(model.finishCutoff.map { L("Finish cut-off") + " " + model.clock($0) } ?? "")
                        }
                        // The line of a cut-off or stop that had to move up goes on to its label.
                        ForEach(labels.filter(\.lifted)) { label in
                            if let x = proxy.position(forX: xa(label.waypoint.distance ?? 0)) {
                                Path { path in
                                    path.move(to: CGPoint(x: plot.minX + x, y: plot.minY))
                                    path.addLine(to: CGPoint(x: plot.minX + x, y: plot.minY - Self.labelRow))
                                }
                                .stroke(flagColor(label.waypoint), lineWidth: (label.waypoint.stop ?? 0) > 0 ? 2 : 1)
                                .allowsHitTesting(false)
                            }
                        }
                        if places.finishLifted, let flag = finishFlag,
                            let x = proxy.position(forX: xa(track.totalDistance))
                        {
                            Path { path in
                                path.move(to: CGPoint(x: plot.minX + x, y: plot.minY))
                                path.addLine(to: CGPoint(x: plot.minX + x, y: plot.minY - Self.labelRow))
                            }
                            .stroke(flag.color.opacity(0.8), lineWidth: 1)
                            .allowsHitTesting(false)
                        }
                        // A line from each symbol down to its place on the profile.
                        Path { path in
                            for label in labels where label.iconOnly {
                                let distance = label.waypoint.distance ?? 0
                                let elevation = track.points[track.pointIndex(at: distance)].elevation ?? 0
                                guard let x = proxy.position(forX: xa(distance)),
                                    let y = proxy.position(forY: elevation)
                                else { continue }
                                path.move(to: CGPoint(x: label.center, y: plot.minY + label.y))
                                path.addLine(to: CGPoint(x: plot.minX + x, y: plot.minY + y))
                            }
                        }
                        .stroke(Color.primary.opacity(0.55), lineWidth: 1)
                        .allowsHitTesting(false)
                        ForEach(labels) { label in
                            Group {
                                if label.iconOnly {
                                    waypointIcon(label.waypoint)
                                } else {
                                    cutoffLabel(label.waypoint, stopInside: label.inside != nil)
                                }
                            }
                            .padding(2)
                            .zIndex(model.editingWaypoint == label.id ? 1 : 0)
                            .onHover { inside in model.hover(waypoint: label.id, from: .profile, inside: inside) }
                            // The menu its marker on the map, its stage and its row in the list have.
                            .contextMenu { WaypointMenu(model: model, waypoint: label.waypoint) }
                            // A click sets the waypoint off and shows it in the side panel's list, as on the map.
                            .onTapGesture { model.mark(waypoint: label.id) }
                            // Beside the click, not instead of it: a click then does not wait for a second one.
                            .simultaneousGesture(TapGesture(count: 2).onEnded { model.show(waypoint: label.waypoint) })
                            .position(
                                x: label.center,
                                y: plot.minY + (label.iconOnly ? label.y : -11 - (label.lifted ? Self.labelRow : 0)))
                        }
                        // The length of a stop that is wide enough for it, within the stop.
                        ForEach(labels.filter { $0.inside != nil }) { label in
                            if let place = label.inside {
                                Text(stopText(label.waypoint))
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.blue, in: RoundedRectangle(cornerRadius: 4))
                                    .fixedSize()
                                    .onTapGesture { model.mark(waypoint: label.id) }
                                    .position(x: plot.minX + place.x, y: plot.minY + place.y)
                            }
                        }
                        // The numbers of the climbs and descents take clicks here: the chart's own
                        // marks lie below this overlay and get none.
                        ForEach(climbs, id: \.key) { climb in
                            let from = xd(max(climb.startDistance, range.lowerBound))
                            let to = xa(min(climb.endDistance, range.upperBound))
                            let top = max(climb.startElevation, climb.endElevation) + padding * 0.6
                            if let x = proxy.position(forX: (from + to) / 2), let y = proxy.position(forY: top) {
                                Color.clear
                                    .frame(width: 26, height: 20)
                                    .contentShape(Rectangle())
                                    .onContinuousHover { phase in
                                        if case .active = phase {
                                            model.hover(climb: climb.key, inside: true)
                                        } else {
                                            model.hover(climb: climb.key, inside: false)
                                        }
                                    }
                                    .onTapGesture { model.clicked(climb: climb) }
                                    .simultaneousGesture(TapGesture(count: 2).onEnded { model.zoom(to: climb) })
                                    // The menu its row in the list and its flag on the map have.
                                    .contextMenu { ClimbMenu(model: model, climb: climb) }
                                    .position(x: plot.minX + x, y: plot.minY + y - 10)
                            }
                        }
                        // The callout is where the mouse is: here only for a symbol of the profile.
                        if model.hoveredWaypointPlace == .profile,
                            let hovered = labels.first(where: { $0.id == model.hoveredWaypoint })
                        {
                            // Below what the mouse is on, whatever its height, so that it never lies
                            // over it; above a symbol in the lower half, where it would leave the panel.
                            let y =
                                hovered.iconOnly
                                ? plot.minY + hovered.y : -11 - (hovered.lifted ? Self.labelRow : 0) + plot.minY
                            let above = hovered.iconOnly && hovered.y > plot.height / 2
                            WaypointCallout(model: model, waypoint: hovered.waypoint)
                                .fixedSize()
                                .frame(width: 0, height: 0, alignment: above ? .bottom : .top)
                                .position(
                                    x: min(plot.maxX - 130, max(plot.minX + 130, hovered.center)),
                                    y: y + (above ? -16 : 16))
                        }
                    }
                }
            }, lower: lowerKm, upper: upperKm
        )
        // Room above the chart for the labels of cut-offs and stops: one row, and a second one
        // while a label has to make way for a waypoint's symbol.
        .padding(.top, Self.labelRow + (model.profileLabelLift ? Self.labelRow : 0))
        .overlay(alignment: .topTrailing) { hoverReadout }
    }

    /// Neighbouring stretches of one colour, as one area: separate areas side by side would
    /// leave hairlines between them.
    private struct GradeRun: Identifiable {
        let id: Int
        let band: Int
        let plain: Bool
        var points: [ProfilePoint]
    }

    private var gradeRuns: [GradeRun] {
        var runs: [GradeRun] = []
        for g in model.visibleGrades {
            let middle = (g.startKm + g.endKm) * 500
            let band = model.gradeBand(
                at: middle, grade: g.grade, detail: !averageColor, climbs: colorClimbs, descents: colorDescents)
            // What is no climb or descent (or one whose colour is switched off) gets no gradient
            // colour, but the plain look of the profile.
            let plain = !model.isColoured(at: middle, climbs: colorClimbs, descents: colorDescents)
            if let last = runs.last, last.plain == plain, plain || last.band == band {
                runs[runs.count - 1].points.removeLast()
            } else {
                runs.append(GradeRun(id: g.id, band: band, plain: plain, points: []))
            }
            runs[runs.count - 1].points.append(
                ProfilePoint(id: g.id * 2, km: xd(g.startKm * 1000), elevation: g.startElevation))
            runs[runs.count - 1].points.append(
                ProfilePoint(id: g.id * 2 + 1, km: xa(g.endKm * 1000), elevation: g.endElevation))
        }
        return runs
    }

    /// Whether the profile is filled with the colours of the surface: when that is what the
    /// colours show and it is known.
    private var colorBySurface: Bool { showSurface && !model.surfaceSpans.isEmpty }

    /// The same for the surface; band is the kind of surface.
    private var surfaceRuns: [GradeRun] {
        var runs: [GradeRun] = []
        for g in model.visibleGrades {
            let kind = model.surfaceKind(at: (g.startKm + g.endKm) * 500) ?? .unknown
            if let last = runs.last, last.band == kind.rawValue {
                runs[runs.count - 1].points.removeLast()
            } else {
                runs.append(GradeRun(id: g.id, band: kind.rawValue, plain: false, points: []))
            }
            runs[runs.count - 1].points.append(
                ProfilePoint(id: g.id * 2, km: xd(g.startKm * 1000), elevation: g.startElevation))
            runs[runs.count - 1].points.append(
                ProfilePoint(id: g.id * 2 + 1, km: xa(g.endKm * 1000), elevation: g.endElevation))
        }
        return runs
    }

    /// The profile filled in the colours of the gradient or of the surface: each run in the
    /// colour of its band, and plain where it has none.
    @ChartContentBuilder
    private func areas(_ runs: [GradeRun], floor: Double, fading: Bool = false, color: @escaping (Int) -> Color?)
        -> some ChartContent
    {
        ForEach(runs) { run in
            // fading: the colour thins out towards the bottom, as the plain look of the profile does.
            let style =
                (run.plain ? nil : color(run.band)).map {
                    fading
                        ? AnyShapeStyle(
                            LinearGradient(colors: [$0, $0.opacity(0.3)], startPoint: .top, endPoint: .bottom))
                        : AnyShapeStyle($0)
                } ?? AnyShapeStyle(Self.plainFill)
            ForEach(run.points) { p in
                AreaMark(
                    x: .value("Distance", p.km), yStart: .value("Base", floor),
                    yEnd: .value("Elevation", p.elevation), series: .value("Section", run.id)
                )
                .foregroundStyle(style)
            }
        }
    }

    private static let plainFill = LinearGradient(
        colors: [.accentColor.opacity(0.45), .accentColor.opacity(0.05)],
        startPoint: .top, endPoint: .bottom)

    @ChartContentBuilder
    private func plainArea(_ points: [ProfilePoint], floor: Double) -> some ChartContent {
        ForEach(points) { p in
            AreaMark(x: .value("Distance", p.km), yStart: .value("Base", floor), yEnd: .value("Elevation", p.elevation))
                .foregroundStyle(Self.plainFill)
        }
    }

    // MARK: Speed

    private static let speedColor = Color.red

    /// The estimated speed over the visible part of the track, as a line across the profile.
    /// The chart has one scale, that of the heights: the speeds are put onto it, from standing
    /// still at the bottom to a round speed at the top, and have marks of their own on the left.
    private struct SpeedLine {
        let points: [ProfilePoint]
        let ticks: [(y: Double, label: String)]
    }

    /// The estimated riding speed around a place, in m/s: the average over a piece of road
    /// that grows with the part of the track on show, so that the line swings instead of
    /// jumping with every 100 m.
    private func speed(at distance: Double) -> Double? {
        guard let estimate = model.estimate else { return nil }
        let half = max(300, (range.upperBound - range.lowerBound) / 50) / 2
        let from = max(0, distance - half)
        let to = min(track.totalDistance, distance + half)
        let time = estimate.movingTime(in: from...to)
        return time > 0 ? (to - from) / time : nil
    }

    private func speedLine(floor: Double, top: Double) -> SpeedLine? {
        let count = 160
        let span = range.upperBound - range.lowerBound
        let samples: [(metres: Double, speed: Double)] = (0..<count).compactMap { index in
            let metres = range.lowerBound + span * Double(index) / Double(count - 1)
            return speed(at: metres).map { (metres, $0) }
        }
        guard samples.count > 1, top > floor else { return nil }
        // In the unit on show, up to the next ten.
        let unit = Units.current
        let fastest = (samples.map(\.speed).max() ?? 0) * 3600 / unit.distance
        let full = max(10, (fastest / 10).rounded(.up) * 10)
        func y(_ shown: Double) -> Double { floor + shown / full * (top - floor) }
        let step = full <= 50 ? 10.0 : 20.0
        let marks = Array(stride(from: 0, through: full, by: step))
        return SpeedLine(
            points: samples.enumerated().map {
                ProfilePoint(
                    id: $0.offset, km: xa($0.element.metres), elevation: y($0.element.speed * 3600 / unit.distance))
            },
            ticks: marks.map { (y($0), $0 == marks.last ? "\(Int($0)) \(unit.speedName)" : String(Int($0))) })
    }

    @ChartContentBuilder
    private func speedMarks(_ line: SpeedLine) -> some ChartContent {
        ForEach(line.points) { p in
            LineMark(x: .value("Distance", p.km), y: .value("Speed", p.elevation), series: .value("Line", "speed"))
                .foregroundStyle(Self.speedColor)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
        }
    }

    @ChartContentBuilder
    private func outlineMarks(_ points: [ProfilePoint]) -> some ChartContent {
        ForEach(points) { p in
            LineMark(x: .value("Distance", p.km), y: .value("Elevation", p.elevation))
                .foregroundStyle(colorByGrade || colorBySurface ? Color.primary.opacity(0.75) : Color.accentColor)
                .lineStyle(StrokeStyle(lineWidth: colorByGrade || colorBySurface ? 1 : 1.5))
        }
    }

    /// A bar over each climb or descent, as long as it and above its highest point, with its
    /// number on top.
    @ChartContentBuilder
    private func climbMarks(_ climbs: [Climb], lift: Double) -> some ChartContent {
        ForEach(climbs, id: \.key) { climb in
            let from = xd(max(climb.startDistance, range.lowerBound))
            let to = xa(min(climb.endDistance, range.upperBound))
            let top = max(climb.startElevation, climb.endElevation) + lift
            RuleMark(xStart: .value("From", from), xEnd: .value("To", to), y: .value("Elevation", top))
                .foregroundStyle(Color.primary.opacity(0.6))
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
            PointMark(x: .value("Distance", (from + to) / 2), y: .value("Elevation", top))
                .symbolSize(0)
                .annotation(position: .top, spacing: 2) { ClimbBadge(climb: climb, compact: true) }
        }
    }

    /// Dusk, dawn and night, as far as the athlete is on the road then: a veil over the profile.
    @ChartContentBuilder
    private var darkMarks: some ChartContent {
        ForEach(model.fileSettings.dayNight ? model.darkSpans.filter { $0.range.overlaps(range) } : []) { span in
            RectangleMark(
                xStart: .value("From", xa(max(span.range.lowerBound, range.lowerBound))),
                xEnd: .value("To", xa(min(span.range.upperBound, range.upperBound)))
            )
            .foregroundStyle(veil(night: span.isNight))
        }
    }

    /// The file's waypoints, as diamonds on the profile line.
    @ChartContentBuilder
    private var waypointMarks: some ChartContent {
        if showWaypoints {
            ForEach(model.shownWaypoints.filter { $0.distance.map(range.contains) ?? false }) { waypoint in
                let distance = waypoint.distance ?? 0
                PointMark(
                    x: .value("Distance", xa(distance)),
                    y: .value("Elevation", track.points[track.pointIndex(at: distance)].elevation ?? 0)
                )
                .symbol(.diamond)
                .symbolSize(55)
                .foregroundStyle(waypoint.kind.color)
            }
        }
    }

    /// Cut-off times and planned stops: a vertical line at the waypoint with a label above the
    /// chart, whether or not the other waypoints are shown.
    @ChartContentBuilder
    private var cutoffMarks: some ChartContent {
        ForEach(flagged) { waypoint in
            RuleMark(x: .value("Distance", xa(waypoint.distance ?? 0)))
                .foregroundStyle(flagColor(waypoint))
                // On a time axis a stop has a width; its edges are dotted.
                .lineStyle(
                    StrokeStyle(
                        lineWidth: (waypoint.stop ?? 0) > 0 ? 2 : 1,
                        dash: axis != .distance && (waypoint.stop ?? 0) > 0 ? [2, 4] : []))
        }
    }

    /// The cut-off at the finish, when the finish is on show: what the estimate leaves before
    /// it; without a start time, the cut-off itself.
    private var finishFlag: (text: String, color: Color)? {
        guard let cutoff = model.finishCutoff, range.contains(track.totalDistance) else { return nil }
        guard let reserve = model.finishReserve else { return (model.clock(cutoff), .secondary) }
        let text =
            reserve.seconds >= 0 ? "+" + Format.duration(reserve.seconds) : "−" + Format.duration(-reserve.seconds)
        return (text, reserve.state.color)
    }

    /// The line of the finish's cut-off, as that of a waypoint's.
    @ChartContentBuilder
    private var finishMark: some ChartContent {
        if let flag = finishFlag {
            RuleMark(x: .value("Distance", xa(track.totalDistance)))
                .foregroundStyle(flag.color.opacity(0.8))
                .lineStyle(StrokeStyle(lineWidth: 1))
        }
    }

    /// The label of the finish's cut-off: a flag and the reserve, at the right end of the row of labels.
    private func finishLabel(_ flag: (text: String, color: Color)) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "flag.fill")
            Text(flag.text).foregroundColor(flag.color).monospacedDigit()
        }
        .font(.caption.weight(.semibold))
        .fixedSize()
    }

    /// The colour of the line of a stop or a cut-off.
    private func flagColor(_ waypoint: Waypoint) -> Color {
        (waypoint.stop ?? 0) > 0
            ? Color.blue : (model.cutoffReserve(for: waypoint)?.state.color ?? Color.secondary).opacity(0.8)
    }

    /// The height of a row of labels above the chart.
    static let labelRow: CGFloat = 22

    private var flagged: [Waypoint] {
        model.shownWaypoints.filter {
            ($0.cutoff != nil || ($0.stop ?? 0) > 0) && ($0.distance.map(range.contains) ?? false)
        }
    }

    private struct PlacedLabel: Identifiable {
        let waypoint: Waypoint
        let center: CGFloat
        /// A waypoint without cut-off or stop: just its symbol.
        var iconOnly = false
        /// For a symbol: its middle, in points below the top of the plot.
        var y: CGFloat = 0
        /// For a cut-off or stop: moved up a row, out of the way of a symbol.
        var lifted = false
        /// For a stop on a time axis that is wide enough for it: where its length stands, in the
        /// middle below its dotted line, in the plot's coordinates. The label above the chart
        /// then has only the waypoint's symbol, on the blue square of a stop.
        var inside: CGPoint?
        var id: Int { waypoint.id }
    }

    /// Where the labels of cut-offs and stops go, above the chart: each over its line if there
    /// is room; where two would overlap, they stand side by side instead.
    private func labelPlaces(proxy: ChartProxy, geometry: GeometryProxy) -> (labels: [PlacedLabel], finishLifted: Bool)
    {
        guard let frame = proxy.plotFrame else { return ([], false) }
        let plot = geometry[frame]
        let font = NSFont.monospacedDigitSystemFont(
            ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .semibold)
        func measure(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
        // Stops whose time on the axis is wide enough to hold their length.
        var insides: [Int: CGPoint] = [:]
        if axis != .distance {
            for waypoint in flagged {
                guard let stop = waypoint.stop, stop > 0, let distance = waypoint.distance,
                    let from = proxy.position(forX: xa(distance)),
                    let end = proxy.position(forX: xa(distance) + stop / 3600),
                    let line = proxy.position(forY: track.points[track.pointIndex(at: distance)].elevation ?? 0)
                else { continue }
                let to = min(end, plot.width)
                guard to - from >= measure(stopText(waypoint)) + 28 else { continue }
                // Below the line; above it where the line is too near the bottom of the plot.
                insides[waypoint.id] = CGPoint(x: (from + to) / 2, y: line + 26 <= plot.height ? line + 14 : line - 14)
            }
        }
        let items: [(waypoint: Waypoint, center: CGFloat, width: CGFloat)] = flagged.compactMap { waypoint in
            guard let x = proxy.position(forX: xa(waypoint.distance ?? 0)) else { return nil }
            let hasStop = (waypoint.stop ?? 0) > 0
            // The symbol, or the label of a stop, and after it the cut-off as plain text. A
            // stop whose length stands within it has only its symbol up here, on a blue square.
            let head: CGFloat = !hasStop ? 23 : insides[waypoint.id] != nil ? 24 : measure(stopText(waypoint)) + 36
            let tail = cutoffText(waypoint).map { measure($0.reserve.isEmpty ? $0.time : $0.reserve) + 4 } ?? 0
            // A symbol stands over its line and the text beside it; a stop's label is centred.
            return (waypoint, plot.minX + x - (hasStop ? head / 2 : 11.5), head + tail)
        }.sorted { $0.center < $1.center }

        var lefts: [CGFloat] = []
        for (index, item) in items.enumerated() {
            let free = index == 0 ? plot.minX : lefts[index - 1] + items[index - 1].width + 4
            lefts.append(max(item.center, free))
        }
        // Pushed out on the right, they move back; clear of the finish's cut-off, which has the right end.
        let finishWidth = finishFlag.map { measure($0.text) + 26 }
        var limit = plot.maxX - (finishWidth ?? 0)
        for index in items.indices.reversed() {
            lefts[index] = min(lefts[index], limit - items[index].width)
            limit = lefts[index] - 4
        }
        var placed = items.indices.map {
            PlacedLabel(
                waypoint: items[$0].waypoint, center: lefts[$0] + items[$0].width / 2,
                inside: insides[items[$0].waypoint.id])
        }
        guard showWaypoints else { return (placed, false) }

        // The plot is lower by a row while labels are moved up. Whether one has to move is worked
        // out for the plot at its full height, so that the answer does not change with the move.
        let stretch = plot.height > 0 && model.profileLabelLift ? (plot.height + Self.labelRow) / plot.height : 1
        let others = model.shownWaypoints.filter { $0.cutoff == nil && ($0.stop ?? 0) <= 0 }
        let places: [(id: Int, x: CGFloat, y: CGFloat)] = others.compactMap { waypoint in
            guard let distance = waypoint.distance, range.contains(distance),
                let x = proxy.position(forX: xa(distance)),
                let y = proxy.position(forY: track.points[track.pointIndex(at: distance)].elevation ?? 0)
            else { return nil }
            return (waypoint.id, x, y)
        }
        let symbols = Self.symbols(
            at: places, in: plot, stretch: stretch,
            labels: items.indices.map { RowLabel(left: lefts[$0], width: items[$0].width) },
            finish: finishWidth.map { RowLabel(left: plot.maxX - $0, width: $0) })
        for symbol in symbols.symbols {
            guard let waypoint = others.first(where: { $0.id == symbol.id }) else { continue }
            placed.append(PlacedLabel(waypoint: waypoint, center: symbol.center, iconOnly: true, y: symbol.y))
        }
        for index in symbols.lifted { placed[index].lifted = true }
        let lift = !symbols.lifted.isEmpty || symbols.finishLifted
        if lift != model.profileLabelLift {
            Task { @MainActor in
                if model.profileLabelLift != lift { model.profileLabelLift = lift }
            }
        }
        return (placed, symbols.finishLifted)
    }

    /// A label in the row above the plot, of a cut-off or a stop: where it begins and how wide it is.
    struct RowLabel {
        let left: CGFloat
        let width: CGFloat
    }

    /// Where the symbols go, and what they push up a row.
    struct SymbolPlaces {
        /// A symbol's middle: `center` across the panel, `y` in points below the top of the plot.
        var symbols: [(id: Int, center: CGFloat, y: CGFloat)] = []
        /// The labels in the way of a symbol, by their place in the list given.
        var lifted: Set<Int> = []
        var finishLifted = false
    }

    /// The waypoints without cut-off or stop show their symbol a little above their place on the
    /// profile, on a line about as long as the symbol is high, where that is still free of other
    /// symbols. `places` are those places in the plot, from its left and its top. A symbol that
    /// reaches above the plot is where the labels are: those in its way move up a row.
    static func symbols(
        at places: [(id: Int, x: CGFloat, y: CGFloat)], in plot: CGRect, stretch: CGFloat, labels: [RowLabel],
        finish: RowLabel?
    ) -> SymbolPlaces {
        var result = SymbolPlaces()
        var taken: [CGRect] = []
        let half: CGFloat = 11
        for place in places {
            let center = min(plot.maxX - half, max(plot.minX + half, plot.minX + place.x))
            // Near the top of the profile the line is shorter: the symbol stays within the row above the plot.
            let middle = max(half - labelRow, place.y - 2 * half - 8)
            let box = CGRect(x: center - half - 1, y: middle - half - 1, width: 2 * half + 2, height: 2 * half + 2)
            if taken.contains(where: { $0.intersects(box) }) { continue }
            taken.append(box)
            result.symbols.append((place.id, center, middle))
            guard max(half - labelRow, place.y * stretch - 2 * half - 8) - half < 0 else { continue }
            for (index, label) in labels.enumerated()
            where label.left - 2 < center + half && label.left + label.width + 2 > center - half {
                result.lifted.insert(index)
            }
            // The finish's cut-off is one of them, at the right end of the row.
            if let finish, finish.left - 2 < center + half, finish.left + finish.width + 2 > center - half {
                result.finishLifted = true
            }
        }
        return result
    }

    /// A waypoint's symbol on its colour, as on the map.
    private func waypointIcon(_ waypoint: Waypoint) -> some View {
        Image(systemName: waypoint.kind.systemImage)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 19, height: 19)
            .background(waypoint.kind.color, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
            // The waypoint being edited has a ring in its own colour, around the symbol only;
            // so has the one under the mouse, wherever the mouse is on it.
            .overlay {
                if model.editingWaypoint == waypoint.id || model.hoveredWaypoint == waypoint.id {
                    Circle().stroke(waypoint.kind.color, lineWidth: 2.5).padding(-3.5)
                }
            }
    }

    private func stopText(_ waypoint: Waypoint) -> String {
        "⏸ " + Format.stop(waypoint.stop ?? 0)
    }

    /// The cut-off and what the estimate leaves before it.
    private func cutoffText(_ waypoint: Waypoint) -> (time: String, reserve: String, color: Color)? {
        WaypointCallout.cutoffText(waypoint, model: model)
    }

    /// A stop as a blue label, any other waypoint as its symbol; a cut-off follows as plain
    /// text, its reserve in green, yellow or red.
    private func cutoffLabel(_ waypoint: Waypoint, stopInside: Bool = false) -> some View {
        HStack(spacing: 4) {
            if (waypoint.stop ?? 0) > 0 {
                HStack(spacing: 4) {
                    Image(systemName: waypoint.kind.systemImage)
                    if !stopInside { Text(stopText(waypoint)).monospacedDigit() }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, stopInside ? 0 : 6)
                .padding(.vertical, stopInside ? 0 : 2)
                // Alone, the symbol is on a square: blue and angular says stop, as the label does.
                .frame(minWidth: stopInside ? 20 : nil, minHeight: stopInside ? 20 : nil)
                .background(Color.blue, in: RoundedRectangle(cornerRadius: 4))
                .overlay {
                    if model.editingWaypoint == waypoint.id || model.hoveredWaypoint == waypoint.id {
                        RoundedRectangle(cornerRadius: 6).stroke(Color.blue, lineWidth: 2.5).padding(-3)
                    }
                }
            } else {
                waypointIcon(waypoint)
            }
            if let cutoff = cutoffText(waypoint) {
                // Only the reserve: the time itself is in the callout under the mouse.
                Text(cutoff.reserve.isEmpty ? cutoff.time : cutoff.reserve)
                    .foregroundColor(cutoff.color)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
        }
        .fixedSize()
    }

    /// On a time axis, a planned stop: nothing moves, so the profile is left out there and a
    /// dotted line at the height of the place runs to a dotted line where the athlete moves on.
    @ChartContentBuilder
    private func pauseMarks(upTo limit: Double) -> some ChartContent {
        if axis != .distance {
            ForEach(model.shownWaypoints.filter { ($0.stop ?? 0) > 0 && ($0.distance.map(range.contains) ?? false) }) {
                waypoint in
                let distance = waypoint.distance ?? 0
                let from = xa(distance)
                let to = min(limit, from + (waypoint.stop ?? 0) / 3600)
                let elevation = track.points[track.pointIndex(at: distance)].elevation ?? 0
                RectangleMark(xStart: .value("From", from), xEnd: .value("To", to))
                    .foregroundStyle(BackgroundStyle())
                ForEach(darkness(during: waypoint, from: from, to: to)) { span in
                    RectangleMark(
                        xStart: .value("From", span.range.lowerBound), xEnd: .value("To", span.range.upperBound)
                    )
                    .foregroundStyle(veil(night: span.isNight))
                }
                RuleMark(xStart: .value("From", from), xEnd: .value("To", to), y: .value("Elevation", elevation))
                    .foregroundStyle(Color.blue)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [2, 4]))
                RuleMark(x: .value("To", to))
                    .foregroundStyle(Color.blue)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [2, 4]))
            }
        }
    }

    /// The colour laid over the profile in the dark; dusk and dawn get half of the night's strength.
    private func veil(night: Bool) -> Color {
        Color(red: 0.05, green: 0.08, blue: 0.3).opacity(night ? nightShade : nightShade / 2)
    }

    /// Dusk, dawn and night while the athlete stays at a waypoint, in hours on the time axis.
    private func darkness(during waypoint: Waypoint, from: Double, to: Double) -> [DarkSpan] {
        guard model.fileSettings.dayNight, let start = model.startDate, to > from else { return [] }
        // Steps of at most five minutes, and no more than 400 of them for a very long stop.
        let step = max(1.0 / 12, (to - from) / 400)
        var spans: [DarkSpan] = []
        var hour = from
        while hour < to {
            let end = min(to, hour + step)
            let time = start.addingTimeInterval((hour + end) / 2 * 3600)
            let height = Sun.elevation(
                at: time, latitude: waypoint.coordinate.latitude, longitude: waypoint.coordinate.longitude)
            if height < -0.833 {
                let isNight = height < -6
                if let last = spans.last, last.isNight == isNight, abs(last.range.upperBound - hour) < 1e-9 {
                    spans[spans.count - 1] = DarkSpan(range: last.range.lowerBound...end, isNight: isNight)
                } else {
                    spans.append(DarkSpan(range: hour...end, isNight: isNight))
                }
            }
            hour = end
        }
        return spans
    }

    /// The range being dragged out and the hover line.
    @ChartContentBuilder
    private var markers: some ChartContent {
        if let selection = model.dragSelection {
            RectangleMark(
                xStart: .value("From", xa(selection.lowerBound)), xEnd: .value("To", xa(selection.upperBound))
            )
            .foregroundStyle(Color.accentColor.opacity(0.25))
        }
        if let index = model.hoverIndex, track.points.indices.contains(index),
            range.contains(track.points[index].distance)
        {
            RuleMark(x: .value("Distance", xa(track.points[index].distance)))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1))
        }
    }

    /// Distance along the track, in metres, under a horizontal position in the chart overlay.
    private func metres(atX x: CGFloat, proxy: ChartProxy, geometry: GeometryProxy) -> Double? {
        guard let frame = proxy.plotFrame else { return nil }
        guard let value: Double = proxy.value(atX: x - geometry[frame].origin.x) else { return nil }
        return min(
            range.upperBound,
            max(range.lowerBound, axis == .distance ? value * Units.current.distance : metres(atHours: value)))
    }
}
