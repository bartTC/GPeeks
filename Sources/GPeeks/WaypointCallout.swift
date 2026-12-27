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

    /// The width a text may have before it wraps.
    private static let textWidth: CGFloat = 244

    /// Whether a text is too long for one line of the callout.
    private static func wraps(_ text: String, weight: NSFont.Weight = .regular) -> Bool {
        let size = NSFont.preferredFont(forTextStyle: .callout).pointSize
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return (text as NSString).size(withAttributes: [.font: font]).width > textWidth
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
            // A long text is given its width: left to find it, the text is measured as one
            // line and then wrapped into several, which ran out of the callout's ground.
            if Self.wraps(waypoint.name, weight: .semibold) {
                Text(waypoint.name).fontWeight(.semibold).lineLimit(3)
                    .frame(width: Self.textWidth, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(waypoint.name).fontWeight(.semibold).lineLimit(1)
            }
            Text(facts.joined(separator: " · ")).foregroundStyle(.secondary).monospacedDigit()
            if let cutoff {
                (Text(String(format: L("Cut-off %@"), cutoff.time)).foregroundColor(.secondary)
                    + Text(cutoff.reserve.isEmpty ? "" : "  " + cutoff.reserve).foregroundColor(cutoff.color))
                    .monospacedDigit()
            }
            if let note = waypoint.note.map(NoteMarkdown.plain), !note.isEmpty {
                if Self.wraps(note) {
                    Text(note).foregroundStyle(.secondary).lineLimit(4)
                        .frame(width: Self.textWidth, alignment: .leading)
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
