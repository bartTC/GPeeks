import SwiftUI

/// Name, place and note of the waypoint under the mouse: shown where the mouse is, beside
/// the marker on the map or the symbol above the profile.
struct WaypointCallout: View {
    @ObservedObject var model: ViewerModel
    let waypoint: Waypoint

    /// The cut-off and what the estimate leaves before it.
    static func cutoffText(_ waypoint: Waypoint, model: ViewerModel) -> (time: String, reserve: String, color: Color)? {
        guard let cutoff = waypoint.cutoff else { return nil }
        guard let reserve = model.cutoffReserve(for: waypoint) else { return (model.clock(cutoff), "", .secondary) }
        let text =
            reserve.seconds >= 0 ? "+" + Format.duration(reserve.seconds) : "−" + Format.duration(-reserve.seconds)
        return (model.clock(cutoff), text, reserve.state.color)
    }

    var body: some View {
        var facts: [String] = []
        if let distance = waypoint.distance {
            facts.append(Format.position(distance))
            if let time = model.clockTime(at: distance) { facts.append(model.clock(time)) }
        }
        facts.append(waypoint.kind.title)
        let cutoff = Self.cutoffText(waypoint, model: model)
        return VStack(alignment: .leading, spacing: 2) {
            Text(waypoint.name).fontWeight(.semibold)
            Text(facts.joined(separator: " · ")).foregroundStyle(.secondary).monospacedDigit()
            if let cutoff {
                (Text(String(format: L("Cut-off %@"), cutoff.time)).foregroundColor(.secondary)
                    + Text(cutoff.reserve.isEmpty ? "" : "  " + cutoff.reserve).foregroundColor(cutoff.color))
                    .monospacedDigit()
            }
            if let note = waypoint.note, !note.isEmpty {
                // A long note is given its width: left to find it, the text is measured as one
                // line and then wrapped into several, which ran out of the callout's ground.
                if note.count > 36 {
                    Text(note).foregroundStyle(.secondary).lineLimit(4)
                        .frame(width: 244, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(note).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .font(.callout)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: 260, alignment: .leading)
        .fixedSize()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black.opacity(0.15), lineWidth: 0.5))
        .allowsHitTesting(false)
    }
}
