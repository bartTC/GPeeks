import SwiftUI

/// A part of the track that ends at a waypoint marked as the end of a stage (by its kind:
/// checkpoint, food, lodging, camping, ferry, transport; or by hand in its editor), or at the finish.
struct Stage: Identifiable {
    let id: Int
    let range: ClosedRange<Double>
    /// Where the stage ends; nil for the last one, which ends at the finish.
    let waypoint: Waypoint?
}

extension ViewerModel {
    /// The track cut at the waypoints that end a stage. A hidden waypoint ends none: its stage
    /// goes on to the next. Empty when no waypoint ends a stage.
    var stages: [Stage] {
        guard let track else { return [] }
        let ends = waypoints.filter { $0.endsStage && !$0.hidden && $0.distance != nil }
        guard !ends.isEmpty else { return [] }
        var stages: [Stage] = []
        var from = 0.0
        for waypoint in ends {
            // A checkpoint at the start, or two at the same place, end no stage of their own.
            guard let to = waypoint.distance, to - from >= 50 else { continue }
            stages.append(Stage(id: waypoint.id, range: from...to, waypoint: waypoint))
            from = to
        }
        if track.totalDistance - from >= 50 {
            stages.append(Stage(id: -1, range: from...track.totalDistance, waypoint: nil))
        }
        return stages
    }

    /// The number of the stage each waypoint ends, counted from 1 as the table of stages has
    /// them, by the waypoint's id. A waypoint that ends no stage is not in it.
    var stageNumbers: [Int: Int] {
        var numbers: [Int: Int] = [:]
        for (index, stage) in stages.enumerated() {
            if let id = stage.waypoint?.id { numbers[id] = index + 1 }
        }
        return numbers
    }

    /// The rows of the table of stages, in the order the athlete meets them: the start first,
    /// then the stages with the planned stops and the sunsets and sunrises put among them by
    /// time. A stage stands where the athlete arrives at its end, so a sunset on the way there
    /// comes before it, and a stop at its end right after it. Empty when there are no stages.
    var stageLines: [StageLine] {
        let stages = stages
        guard !stages.isEmpty else { return [] }
        func time(_ distance: Double) -> Double { elapsed(at: distance) ?? distance }
        var rows = [StageLine(id: "start", time: 0, content: .start)]
        rows += stages.map { StageLine(id: "s\($0.id)", time: time($0.range.upperBound), content: .stage($0)) }
        for waypoint in waypoints {
            guard let stop = waypoint.stop, stop > 0, let distance = waypoint.distance else { continue }
            // A stop stands below the row of its waypoint; one that ends no stage gets a row for that.
            if !stages.contains(where: { $0.waypoint?.id == waypoint.id }) {
                rows.append(StageLine(id: "w\(waypoint.id)", time: time(distance), content: .waypoint(waypoint)))
            }
            rows.append(StageLine(id: "p\(waypoint.id)", time: time(distance), content: .stop(waypoint)))
        }
        if fileSettings.dayNight, let start = startDate {
            rows += sunEvents.map {
                StageLine(
                    id: "u\($0.time.timeIntervalSince1970)", time: $0.time.timeIntervalSince(start), content: .sun($0))
            }
        }
        // Stable: at the same moment the start comes first, then the stage, then the stop at its end.
        return rows.enumerated().sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map(\.element)
    }
}

/// A row of the table of stages: the start, a stage, or between and within the stages a
/// planned stop, or the sun going down or coming up.
struct StageLine: Identifiable {
    enum Content {
        /// Where the route begins: the first row, always.
        case start
        case stage(Stage)
        /// A waypoint with a stop that ends no stage: where the stop's row belongs to.
        case waypoint(Waypoint)
        case stop(Waypoint)
        case sun(SunEvent)
    }
    let id: String
    /// Seconds since the start at which the athlete is there.
    let time: Double
    let content: Content
}

/// The stages as a table, in place of the elevation profile: how long each is, how much it
/// climbs, how long it takes, and when the athlete is there.
struct StageTable: View {
    let track: GPXTrack
    @EnvironmentObject private var model: ViewerModel

    /// The titles of the two columns of time in motion are those of a bike; title(_:) has them
    /// for the sport of the route.
    private static let columns: [(title: LocalizedStringKey, width: CGFloat)] = [
        ("Length", 84), ("Ascent", 76), ("Riding time", 84), ("Riding time at night", 130), ("Arrival", 96),
        ("Departure", 96), ("Buffer", 84),
    ]

    private func title(_ index: Int) -> Text {
        switch index {
        case 2: return Text(model.fileSettings.sport.movingTime)
        case 3: return Text(model.fileSettings.sport.movingTimeAtNight)
        default: return Text(Self.columns[index].title)
        }
    }

    var body: some View {
        let lines = model.stageLines
        if lines.isEmpty {
            // What to do, not what is missing.
            VStack(spacing: 4) {
                Text("No stages").font(.headline)
                Text("Mark a waypoint as the end of a stage.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Stage").frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(Self.columns.indices, id: \.self) { index in
                        title(index).frame(width: Self.columns[index].width, alignment: .trailing)
                    }
                }
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
                Divider()
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(lines) { line in
                            switch line.content {
                            case .start: startRow
                            case .stage(let stage): row(stage)
                            case .waypoint(let waypoint): row(waypoint: waypoint)
                            case .stop(let waypoint): row(stop: waypoint)
                            case .sun(let event): row(event)
                            }
                            Divider()
                        }
                    }
                }
            }
            .onDisappear { model.hoveredStage = nil }
        }
    }

    /// Where the route begins, with the time it does: as the last row is the finish, so that
    /// the table has the whole of the route from its first minute to its last.
    private var startRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "play.fill")
                    .foregroundStyle(Color.green)
                    .frame(width: 20)
                Text(L("Start")).fontWeight(.medium)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Self.columns.indices, id: \.self) { index in
                Text(index == Self.departureColumn ? (model.startDate.map(model.clock) ?? "") : "")
                    .frame(width: Self.columns[index].width, alignment: .trailing)
            }
        }
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }

    /// A waypoint that ends no stage and has a stop: when the athlete gets there. What a stage
    /// has of length, ascent and moving time it has not.
    private func row(waypoint: Waypoint) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: waypoint.kind.systemImage)
                    .foregroundStyle(waypoint.kind.color)
                    .frame(width: 20)
                Text(waypoint.name).fontWeight(.medium)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Self.columns.indices, id: \.self) { index in
                Text(index == Self.arrivalColumn ? arrival(at: waypoint.distance ?? 0) : "")
                    .frame(width: Self.columns[index].width, alignment: .trailing)
            }
        }
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(model.activeWaypoint == waypoint.id ? Color.accentColor.opacity(0.18) : .clear)
        .contentShape(Rectangle())
        .onTapGesture { model.mark(waypoint: waypoint.id) }
        .contextMenu { WaypointMenu(model: model, waypoint: waypoint) }
    }

    /// A planned stop: a row on a darker ground below that of its waypoint, with how long it
    /// is and when the athlete moves on.
    private func row(stop waypoint: Waypoint) -> some View {
        let distance = waypoint.distance ?? 0
        return HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "pause.fill")
                    .foregroundStyle(Color.blue)
                    .frame(width: 20)
                Text(String(format: L("Stop %@"), Format.stop(waypoint.stop ?? 0)) + " · " + waypoint.name)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Self.columns.indices, id: \.self) { index in
                Text(index == Self.departureColumn ? arrival(at: distance, after: waypoint.stop ?? 0) : "")
                    .frame(width: Self.columns[index].width, alignment: .trailing)
            }
        }
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(model.activeWaypoint == waypoint.id ? Color.accentColor.opacity(0.18) : Color.black.opacity(0.14))
        .contentShape(Rectangle())
        .onTapGesture { model.mark(waypoint: waypoint.id) }
        .contextMenu { WaypointMenu(model: model, waypoint: waypoint) }
    }

    /// A sunset or sunrise: a thick golden line through the table, with a pill at its left
    /// end that says which and when.
    private func row(_ event: SunEvent) -> some View {
        let gold = Color(red: 0.74, green: 0.58, blue: 0.22)
        return HStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: event.rising ? "sunrise.fill" : "sunset.fill")
                Text((event.rising ? L("Sunrise") : L("Sunset")) + " " + model.clock(event.time))
            }
            .font(.callout.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.black)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 9)
            .padding(.vertical, 2)
            .background(gold, in: Capsule())
            Rectangle().fill(gold).frame(height: 3)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private static let arrivalColumn = 4
    private static let departureColumn = 5

    private func row(_ stage: Stage) -> some View {
        let end = stage.range.upperBound
        let cells: [(text: String, color: Color)] = [
            (Format.km(stage.range.upperBound - stage.range.lowerBound), .primary),
            (Format.metres(track.stats(in: stage.range).ascent), .primary),
            (model.estimate.map { Format.duration($0.movingTime(in: stage.range)) } ?? "", .primary),
            (night(in: stage.range), .primary),
            (arrival(at: end), .primary),
            ("", .primary),
            stage.waypoint == nil ? finishBuffer : buffer(stage.waypoint),
        ]
        return HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: stage.waypoint?.kind.systemImage ?? "flag.fill")
                    .foregroundStyle(stage.waypoint?.kind.color ?? Color.primary)
                    .frame(width: 20)
                Text(stage.waypoint?.name ?? L("Finish")).fontWeight(.medium)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(cells.indices, id: \.self) { index in
                let warning = index == cells.count - 1 ? warning(stage.waypoint) : nil
                // What is wrong with the cut-off, as a sign beside its buffer and in its tooltip.
                (warning == nil
                    ? Text(cells[index].text).foregroundStyle(cells[index].color)
                    : Text(Image(systemName: "exclamationmark.triangle.fill")).foregroundStyle(.orange)
                        + Text(verbatim: " ") + Text(cells[index].text).foregroundStyle(cells[index].color))
                    .frame(width: Self.columns[index].width, alignment: .trailing)
                    .help(warning ?? "")
            }
        }
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            stage.waypoint != nil && model.activeWaypoint == stage.waypoint?.id
                ? Color.accentColor.opacity(0.18)
                : model.hoveredStage == stage.range ? Color.primary.opacity(0.08) : .clear
        )
        .contentShape(Rectangle())
        // The stage under the mouse is set off on the map; not while the table scrolls.
        .onContinuousHover { phase in
            if case .active = phase {
                if !model.scrolling, model.hoveredStage != stage.range { model.hoveredStage = stage.range }
            } else if model.hoveredStage == stage.range {
                model.hoveredStage = nil
            }
            // The waypoint the stage ends at is set off as under the mouse anywhere else.
            if let id = stage.waypoint?.id {
                if case .active = phase {
                    model.hover(waypoint: id, from: .stages, inside: true)
                } else {
                    model.hover(waypoint: id, from: .stages, inside: false)
                }
            }
        }
        // A click sets off the waypoint the stage ends at, here, in the side panel and on the
        // map, without opening its editor; a closed side panel stays closed.
        .onTapGesture {
            if let id = stage.waypoint?.id { model.mark(waypoint: id) }
        }
        .contextMenu {
            // Hidden, or no longer ending a stage, the waypoint's row goes and the stage runs on to the next.
            if let waypoint = stage.waypoint { WaypointMenu(model: model, waypoint: waypoint) }
        }
        // A double click zooms the map, and the profile behind this table, to the stage.
        // Beside the click, not instead of it: a click then does not wait for a second one.
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.setZoom(stage.range) })
    }

    /// How much of a stage's moving time is at night (sun more than 6° below the horizon), and
    /// what share of it that is: what the profile shows as its dark parts. Nothing without a
    /// start time or without night.
    private func night(in range: ClosedRange<Double>) -> String {
        guard let total = model.estimate?.movingTime(in: range), total > 0 else { return "" }
        let seconds = model.nightMovingTime(in: range)
        // Any night at all counts: a stage of a few hundred metres has less than a minute of it.
        guard seconds >= 1 else { return "" }
        return Format.duration(seconds) + " (\(Int((min(1, seconds / total) * 100).rounded())) %)"
    }

    /// The time of day at the end of a stage, or without a start time the time since the start.
    /// after: seconds stayed there, for the time the athlete moves on.
    private func arrival(at distance: Double, after stop: Double = 0) -> String {
        if let time = model.clockTime(at: distance) { return model.clock(time.addingTimeInterval(stop)) }
        if let elapsed = model.elapsed(at: distance) {
            return String(format: L("after %@"), Format.duration(elapsed + stop))
        }
        return ""
    }

    /// What the estimate leaves before the finish closes; without a start time, the cut-off itself.
    private var finishBuffer: (text: String, color: Color) {
        guard let cutoff = model.finishCutoff else { return ("", .primary) }
        guard let reserve = model.finishReserve else { return (model.clock(cutoff), .primary) }
        let text =
            reserve.seconds >= 0 ? "+" + Format.duration(reserve.seconds) : "−" + Format.duration(-reserve.seconds)
        return (text, reserve.state.color)
    }

    /// What is wrong with the cut-off at the end of a stage: a waypoint's, or for nil the finish's.
    private func warning(_ waypoint: Waypoint?) -> String? {
        waypoint.map(model.cutoffWarning(for:)) ?? model.finishCutoffWarning
    }

    /// What the estimate leaves before the cut-off; without a start time, the cut-off itself.
    private func buffer(_ waypoint: Waypoint?) -> (text: String, color: Color) {
        guard let waypoint, let cutoff = waypoint.cutoff else { return ("", .primary) }
        guard let reserve = model.cutoffReserve(for: waypoint) else { return (model.clock(cutoff), .primary) }
        let text =
            reserve.seconds >= 0 ? "+" + Format.duration(reserve.seconds) : "−" + Format.duration(-reserve.seconds)
        return (text, reserve.state.color)
    }
}
