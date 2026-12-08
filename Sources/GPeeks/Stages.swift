import SwiftUI

/// A part of the track that ends at a checkpoint or at a place to sleep, or at the finish.
struct Stage: Identifiable {
    let id: Int
    let range: ClosedRange<Double>
    /// Where the stage ends; nil for the last one, which ends at the finish.
    let waypoint: Waypoint?
}

extension ViewerModel {
    /// The kinds of waypoint a stage ends at: where the rider has to be by some time, or stays
    /// for long. Water, shops and warnings are on the way, not the end of anything.
    static let stageKinds: Set<WaypointKind> = [.checkpoint, .lodging, .camping]

    /// The track cut at its checkpoints and places to sleep. Empty when it has none of them.
    var stages: [Stage] {
        guard let track else { return [] }
        let ends = waypoints.filter { Self.stageKinds.contains($0.kind) && $0.distance != nil }
        guard !ends.isEmpty else { return [] }
        var stages: [Stage] = []
        var from = 0.0
        for waypoint in ends {
            // A checkpoint at the start, or two at the same place, end no stage of their own.
            guard let to = waypoint.distance, to - from >= 50 else { continue }
            stages.append(Stage(id: waypoint.id, range: from...to, waypoint: waypoint))
            from = to
        }
        if track.totalDistance - from >= 50 { stages.append(Stage(id: -1, range: from...track.totalDistance, waypoint: nil)) }
        return stages
    }
}

/// The stages as a table, in place of the elevation profile: how long each is, how much it
/// climbs, how long it takes, and when the rider is there.
struct StageTable: View {
    let track: GPXTrack
    @EnvironmentObject private var model: ViewerModel

    private static let columns: [(title: LocalizedStringKey, width: CGFloat)] = [
        ("Length", 84), ("Ascent", 76), ("Riding time", 84), ("Arrival", 96), ("Stop", 76), ("Buffer", 84),
    ]

    var body: some View {
        let stages = model.stages
        if stages.isEmpty {
            Text("No stages yet. A stage ends at a checkpoint, a lodging or a campsite.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Stage").frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(Self.columns.indices, id: \.self) { index in
                        Text(Self.columns[index].title).frame(width: Self.columns[index].width, alignment: .trailing)
                    }
                }
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
                Divider()
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(stages) { stage in
                            row(stage)
                            Divider()
                        }
                    }
                }
            }
            .onDisappear { model.hoveredStage = nil }
        }
    }

    private func row(_ stage: Stage) -> some View {
        let end = stage.range.upperBound
        let cells: [(text: String, color: Color)] = [
            (Format.km(stage.range.upperBound - stage.range.lowerBound), .primary),
            (Format.metres(track.stats(in: stage.range).ascent), .primary),
            (model.estimate.map { Format.duration($0.ridingTime(in: stage.range)) } ?? "", .primary),
            (arrival(at: end), .primary),
            (stage.waypoint?.stop.flatMap { $0 > 0 ? Format.stop($0) : nil } ?? "", .blue),
            buffer(stage.waypoint),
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
                Text(cells[index].text)
                    .foregroundStyle(cells[index].color)
                    .frame(width: Self.columns[index].width, alignment: .trailing)
            }
        }
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(model.hoveredStage == stage.range ? Color.primary.opacity(0.08) : .clear)
        .contentShape(Rectangle())
        // The stage under the mouse is set off on the map; not while the table scrolls.
        .onContinuousHover { phase in
            if case .active = phase {
                if !model.scrolling, model.hoveredStage != stage.range { model.hoveredStage = stage.range }
            } else if model.hoveredStage == stage.range {
                model.hoveredStage = nil
            }
        }
        // A double click zooms the map, and the profile behind this table, to the stage.
        .onTapGesture(count: 2) { model.setZoom(stage.range) }
    }

    /// The time of day at the end of a stage, or without a start time the time since the start.
    private func arrival(at distance: Double) -> String {
        if let time = model.clockTime(at: distance) { return Format.clock(time) }
        if let elapsed = model.elapsed(at: distance) { return String(format: L("after %@"), Format.duration(elapsed)) }
        return ""
    }

    /// What the estimate leaves before the cut-off; without a start time, the cut-off itself.
    private func buffer(_ waypoint: Waypoint?) -> (text: String, color: Color) {
        guard let waypoint, let cutoff = waypoint.cutoff else { return ("", .primary) }
        guard let reserve = model.cutoffReserve(for: waypoint) else { return (Format.clock(cutoff), .primary) }
        let text = reserve.seconds >= 0 ? "+" + Format.duration(reserve.seconds) : "−" + Format.duration(-reserve.seconds)
        return (text, reserve.state.color)
    }
}
