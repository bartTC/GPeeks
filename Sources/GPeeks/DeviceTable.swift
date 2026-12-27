import SwiftUI

/// What becomes of a waypoint on the device the file is written for: what is written, and what
/// the device shows of it. Not read from a device: worked out from what was found by trying
/// (Documentation/hammerhead-karoo.md), so it is only as good as the last trial.
struct DeviceFate {
    enum Outcome {
        /// The device has a type for this kind.
        case same
        /// It arrives, as another type: the device has none for this kind.
        case other
        /// Not written as a waypoint, so the device never sees it.
        case notWritten
        /// Written, but what a device makes of the name was never tried.
        case untried
        /// The file on disk does not have this type yet: it was not saved since it was opened,
        /// or since the device was chosen. A device gets what the file has.
        case unsaved
    }

    let outcome: Outcome
    /// The name as the file has it, with what GPeeks adds for the device.
    let name: String
    /// What stands in <sym> and <type>; nil for a waypoint that is not written.
    let type: String?
    /// The symbol the device shows for the type, as near as the system's symbols come to it.
    let symbol: String?
    /// What the file on disk has in place of the type, where it is not saved yet.
    var inFile: String?

    init(_ waypoint: Waypoint, target: WaypointTarget, export: WaypointExport, zone: TimeZone) {
        name = waypoint.name + (GPXWriter.label(for: waypoint, in: zone, target: target) ?? "")
        guard export.includes(waypoint) else {
            outcome = .notWritten
            type = nil
            symbol = nil
            return
        }
        let written = waypoint.kind.gpxName(for: target)
        type = written
        symbol = target.symbol(for: written)
        if waypoint.fileTypes != [written, written] {
            // The Karoo wants both <sym> and <type>, so one of them alone is not it either.
            outcome = .unsaved
            inFile = waypoint.fileTypes.first { $0 != written } ?? waypoint.fileTypes.first
        } else if target.tested == nil {
            outcome = .untried
        } else {
            outcome = target.own(waypoint.kind) ? .same : .other
        }
    }
}

extension WaypointTarget {
    /// When it was last tried what the device makes of a file; nil where it never was.
    var tested: Date? {
        switch self {
        case .karoo:
            return DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 8).date
        case .plain: return nil
        }
    }

    /// Whether the device has a type that means this kind, and not just one to stand in for it.
    func own(_ kind: WaypointKind) -> Bool {
        switch self {
        case .karoo: return ![.shop, .toilet, .checkpoint, .ferry, .transport, .fuel].contains(kind)
        case .plain: return true
        }
    }

    /// The Karoo's symbol for each of the types GPeeks writes, as seen in the Hammerhead dashboard.
    func symbol(for type: String) -> String? {
        guard self == .karoo else { return nil }
        switch type {
        case "Food": return "fork.knife"
        case "Water": return "waterbottle.fill"
        case "Lodging": return "bed.double.fill"
        case "Camping": return "tent.fill"
        case "Summit": return "mountain.2.fill"
        case "Danger": return "exclamationmark.triangle.fill"
        case "Parking": return "car.fill"
        default: return "circle.fill"
        }
    }
}

/// A device selection changes the GPX target. Companion only previews the notes.
struct DeviceTable: View {
    @EnvironmentObject private var model: ViewerModel
    @AppStorage(WaypointTarget.key) private var targetName = WaypointTarget.karoo.rawValue
    @AppStorage(WaypointExport.key) private var exportName = WaypointExport.shown.rawValue

    private var target: WaypointTarget { WaypointTarget(rawValue: targetName) ?? .karoo }
    private var export: WaypointExport { WaypointExport(rawValue: exportName) ?? .shown }

    private static let positionWidth: CGFloat = 84, typeWidth: CGFloat = 150, statusWidth: CGFloat = 250

    var body: some View {
        VStack(spacing: 12) {
            Picker(
                "On the Device",
                selection: Binding(
                    get: { model.showsCompanionNotes ? nil : target },
                    set: { model.previewDevice($0) })
            ) {
                Text(WaypointTarget.karoo.title).tag(WaypointTarget?.some(.karoo))
                if target == .plain {
                    Text(target.title).tag(WaypointTarget?.some(.plain))
                }
                Text(verbatim: "Companion").tag(WaypointTarget?.none)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
            if model.showsCompanionNotes {
                CompanionNotes()
            } else {
                table
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .frame(minWidth: 760, maxWidth: .infinity, minHeight: 240, maxHeight: .infinity)
    }

    @ViewBuilder private var table: some View {
        if model.waypoints.isEmpty && !model.hasNotes {
            VStack(spacing: 4) {
                Text("No waypoints").font(.headline)
                Text("Add one with a right click on the map or on the profile.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                if target == .karoo {
                    Text(
                        "The Karoo knows fewer waypoint types than this app. The table shows how each waypoint arrives on the device. Those marked yellow get a substitute type, which you can change in the Hammerhead dashboard after the import."
                    )
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
                HStack(spacing: 0) {
                    Text("Waypoint").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Position").frame(width: Self.positionWidth, alignment: .trailing)
                    Text("Name in the file").frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)
                    Text("Type on the device").frame(width: Self.typeWidth, alignment: .leading)
                    Text("Outcome").frame(width: Self.statusWidth, alignment: .leading)
                }
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
                Divider()
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // First, as in the list of the side panel.
                        if model.hasNotes {
                            notesRow
                            Divider()
                        }
                        ForEach(model.waypoints) { waypoint in
                            row(waypoint)
                            Divider()
                        }
                    }
                }
                // Muted and last: a note on where this comes from, not part of the preview.
                Text(
                    String(format: L("%@ is currently set as the target for waypoints in the settings."), target.title)
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.top, 10)
            }
        }
    }

    /// The notes on the route as a whole, where it has any: they are in the file in an element
    /// of GPeeks' own, which a device does not read, so none shows them.
    private var notesRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "note.text").frame(width: 20)
                Text("Notes").fontWeight(.medium)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: "").frame(width: Self.positionWidth)
            Text(verbatim: "").frame(maxWidth: .infinity).padding(.leading, 16)
            Text(verbatim: "").frame(width: Self.typeWidth)
            HStack(spacing: 6) {
                Image(systemName: icon(.notWritten))
                    .foregroundStyle(color(.notWritten))
                    .frame(width: 18)
                Text("Not shown on the GPS device")
            }
            .frame(width: Self.statusWidth, alignment: .leading)
        }
        .font(.callout)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }

    private func row(_ waypoint: Waypoint) -> some View {
        let fate = DeviceFate(waypoint, target: target, export: export, zone: model.timeZone)
        return HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: waypoint.kind.systemImage)
                    .foregroundStyle(waypoint.kind.color)
                    .frame(width: 20)
                Text(waypoint.name).fontWeight(.medium)
                Text(waypoint.kind.title)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(waypoint.distance.map { Format.km($0) } ?? L("off the track"))
                .frame(width: Self.positionWidth, alignment: .trailing)
            Text(fate.type == nil ? "" : fate.name)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
            HStack(spacing: 7) {
                if let symbol = fate.symbol {
                    Image(systemName: symbol).frame(width: 20)
                }
                Text(fate.type ?? "")
            }
            .frame(width: Self.typeWidth, alignment: .leading)
            HStack(spacing: 6) {
                Image(systemName: icon(fate.outcome))
                    .foregroundStyle(color(fate.outcome))
                    .frame(width: 18)
                Text(text(fate, hidden: waypoint.hidden))
            }
            .frame(width: Self.statusWidth, alignment: .leading)
        }
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(model.activeWaypoint == waypoint.id ? Color.accentColor.opacity(0.18) : .clear)
        .contentShape(Rectangle())
        // As in the table of stages: a click sets the waypoint off everywhere, without its editor.
        .onTapGesture { model.mark(waypoint: waypoint.id) }
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.show(waypoint: waypoint) })
        .contextMenu {
            Button(L("Edit")) { model.edit(waypoint: waypoint.id) }
            Button(waypoint.hidden ? L("Show") : L("Hide")) {
                model.setHidden(!waypoint.hidden) { $0.id == waypoint.id }
            }
            Button(L("Open in Google Maps")) { model.openInMaps(waypoint: waypoint.id) }
        }
    }

    private func icon(_ outcome: DeviceFate.Outcome) -> String {
        switch outcome {
        case .same: return "checkmark.circle.fill"
        case .other: return "arrow.triangle.swap"
        case .notWritten: return "eye.slash.fill"
        case .untried: return "questionmark.circle.fill"
        case .unsaved: return "exclamationmark.triangle.fill"
        }
    }

    private func color(_ outcome: DeviceFate.Outcome) -> Color {
        switch outcome {
        case .same: return CutoffState.ok.color
        case .other: return CutoffState.tight.color
        case .notWritten: return CutoffState.late.color
        case .untried: return .primary
        case .unsaved: return CutoffState.late.color
        }
    }

    private func text(_ fate: DeviceFate, hidden: Bool) -> String {
        var text: String
        switch fate.outcome {
        case .same: text = L("Arrives with its own type")
        case .other: text = String(format: L("Arrives as %@: no type of its own"), fate.type ?? "")
        case .notWritten: return L("Not on the device: hidden")
        case .untried: text = L("Written; not tried on a device")
        case .unsaved:
            text =
                fate.inFile.map { String(format: L("Not saved: the file has “%@”"), $0) }
                ?? L("Not saved: no type in the file")
        }
        // Hidden here, and still written for the device (WaypointExport.all).
        if hidden { text += " " + L("(hidden here)") }
        return text
    }
}

private struct CompanionNotes: View {
    @EnvironmentObject private var model: ViewerModel

    var body: some View {
        let waypoints = model.waypoints.filter {
            guard let note = $0.note else { return false }
            return !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if !model.hasNotes && waypoints.isEmpty {
            ContentUnavailableView("No notes", systemImage: "note.text")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if model.hasNotes {
                        note(model.notes)
                    }
                    ForEach(waypoints) { waypoint in
                        note(waypoint.note ?? "", at: waypoint)
                    }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: 620, alignment: .leading)
                .frame(maxWidth: .infinity)
                .textSelection(.disabled)
            }
        }
    }

    private func note(_ source: String, at waypoint: Waypoint? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: waypoint?.kind.systemImage ?? "note.text")
                    .foregroundStyle(waypoint?.kind.color ?? .secondary)
                    .frame(width: 20)
                Text(waypoint?.name ?? L("Route notes"))
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if let waypoint {
                    if waypoint.hidden { Text("(hidden here)").foregroundStyle(.secondary) }
                    Spacer()
                    Text(waypoint.distance.map { Format.km($0) } ?? L("off the track"))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(NoteMarkdown.preview(source))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Note")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.tertiary)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
