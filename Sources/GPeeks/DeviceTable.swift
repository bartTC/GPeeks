import SwiftUI

struct CompanionToggle: View {
    @EnvironmentObject private var model: ViewerModel

    var body: some View {
        Toggle(isOn: Binding(get: { model.showsCompanion }, set: model.showCompanion)) {
            Label("Companion", systemImage: "sidebar.right")
        }
        .toggleStyle(.button)
        .buttonStyle(.borderless)
        .foregroundStyle(model.showsCompanion ? Color.accentColor : Color.primary)
        .help("Show or hide the Companion preview")
        .fixedSize()
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            model.showsCompanion ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 5)
        )
        .padding(.horizontal, 6)
        .frame(height: 28)
    }
}

/// Export for Device: the device the file is written for, what is written of each waypoint and
/// what the device makes of it, and a copy of the file to take to the device.
struct DeviceTable: View {
    @EnvironmentObject private var model: ViewerModel

    private var target: DeviceProfile { model.fileSettings.profile }
    private var export: WaypointExport { model.fileSettings.export }

    private static let positionWidth: CGFloat = 84, noticeWidth: CGFloat = 234
    static let previewWidth: CGFloat = 328

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        ForEach(DeviceProfile.all) { card($0) }
                    }
                    table
                    let notes = model.courseNotes
                    if !notes.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(notes, id: \.self) { footnote($0) }
                        }
                    }
                }
                .padding(16)
                // Generic has no device notices, leaving room for the preview at the initial window width.
                .frame(
                    minWidth: model.showsCompanion && !target.isDevice ? 580 : 760,
                    maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                if model.showsCompanion {
                    Divider()
                    CompanionTimeline()
                        .frame(width: target.isDevice ? Self.previewWidth : 260)
                }
            }
            Divider()
            footer
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .frame(minHeight: 420, maxHeight: .infinity)
    }

    private func card(_ profile: DeviceProfile) -> some View {
        let selected = profile == target
        let shape = RoundedRectangle(cornerRadius: 10)
        return Button {
            model.chooseDevice(profile)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: profile.cardSymbol)
                    .font(.title2)
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                Text(profile.title).fontWeight(.semibold)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05), in: shape)
            .overlay(
                shape.strokeBorder(
                    selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1)
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(model.readOnly)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Toggle(
                "Include hidden waypoints",
                isOn: Binding(get: { export == .all }, set: { model.includeHidden($0) })
            )
            .disabled(model.readOnly)
            .fixedSize()
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { exportFiles }
                VStack(alignment: .leading, spacing: 2) { exportFiles }
            }
            .layoutPriority(1)
            let shared = model.sharedForDevice
            if !shared.isEmpty {
                ShareLink(items: shared, preview: { SharePreview($0.name) }) {
                    Label("Share…", systemImage: "square.and.arrow.up")
                }
                .fixedSize()
            }
            Button("Export…") { model.exportForDevice() }
                .buttonStyle(.borderedProminent)
                .disabled(model.readOnly)
                .fixedSize()
        }
    }

    private var exportFiles: some View {
        ForEach(model.exportNames, id: \.self) { name in
            Label(name, systemImage: "doc.text")
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    @ViewBuilder private var table: some View {
        if model.waypoints.isEmpty && !model.hasNotes {
            VStack(spacing: 4) {
                Text("No waypoints").font(.headline)
                Text("Add one with a right click on the map or on the profile.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let rows = model.deviceRows
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Waypoint").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Position").frame(width: Self.positionWidth, alignment: .trailing)
                    Text("Waypoint on device").frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)
                    if target.isDevice {
                        Text("Warning").frame(width: Self.noticeWidth, alignment: .leading)
                    }
                }
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .padding(.bottom, 4)
                Divider()
                ExportList {
                    LazyVStack(spacing: 0) {
                        // First, as in the list of the side panel.
                        if model.hasNotes {
                            notesRow
                            Divider()
                        }
                        ForEach(model.waypoints) { waypoint in
                            if let fate = rows[waypoint.id] {
                                row(waypoint, fate)
                                Divider()
                            }
                        }
                    }
                }
            }
        }
    }

    /// The notes on the route as a whole, where it has any: they are in the file in an element
    /// of GPeeks' own, which a device does not read.
    private var notesRow: some View {
        HStack(alignment: .top, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "note.text").frame(width: 20)
                Text("Notes").fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: "").frame(width: Self.positionWidth)
            HStack(spacing: 8) {
                Image(systemName: "note.text").frame(width: 20)
                Text("Notes")
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 16)
            if target.isDevice {
                VStack(alignment: .leading, spacing: 2) {
                    if target.notices.contains(.notesNotShown) {
                        notice(String(format: L("Not shown on the %@"), target.shortName))
                    }
                }
                .frame(width: Self.noticeWidth, alignment: .leading)
            }
        }
        .lineLimit(1)
        .padding(.vertical, 7)
        .modifier(ExportLink(row: .notes))
    }

    private func row(_ waypoint: Waypoint, _ fate: DeviceRow) -> some View {
        HStack(alignment: .top, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: waypoint.kind.systemImage)
                    .foregroundStyle(waypoint.kind.color)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: waypoint.name).fontWeight(.semibold)
                    Text(details(waypoint, fate)).font(.callout).foregroundStyle(.secondary)
                    if let note = waypoint.note, !note.isEmpty {
                        Text(verbatim: note).font(.callout)
                    }
                }
            }
            .opacity(fate.exported ? 1 : 0.45)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(position(waypoint, fate))
                .foregroundStyle(fate.exported ? .primary : .tertiary)
                .frame(width: Self.positionWidth, alignment: .trailing)
            written(waypoint, fate)
                .padding(.trailing, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
            if target.isDevice {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(fate.notices.enumerated()), id: \.offset) { notice(text($0.element, row: fate)) }
                }
                .frame(width: Self.noticeWidth, alignment: .leading)
            }
        }
        .monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 7)
        .modifier(ExportLink(row: .waypoint(waypoint.id)))
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.show(waypoint: waypoint) })
        .contextMenu {
            Button(L("Edit")) { model.edit(waypoint: waypoint.id) }
            Button(waypoint.hidden ? L("Show") : L("Hide")) {
                model.setHidden(!waypoint.hidden) { $0.id == waypoint.id }
            }
            Button(L("Open in Google Maps")) { model.openInMaps(waypoint: waypoint.id) }
        }
    }

    /// Where the waypoint is along the track. One without a place along it has the place of
    /// the track point nearest to it, marked as about there.
    private func position(_ waypoint: Waypoint, _ fate: DeviceRow) -> String {
        if let distance = waypoint.distance { return Format.km(distance) }
        return fate.nearest.map { "≈ " + Format.km($0) } ?? L("off the track")
    }

    /// What the plan says of the waypoint, as far as a device could differ in it.
    private func details(_ waypoint: Waypoint, _ fate: DeviceRow) -> String {
        var parts = [waypoint.kind.title]
        if let stop = waypoint.stop, stop > 0 { parts.append(String(format: L("Stop %@"), Format.stop(stop))) }
        if let cutoff = waypoint.cutoff {
            parts.append(String(format: L("Cut-off %@"), Format.clock(cutoff, in: model.timeZone)))
        }
        // Below 10 m a waypoint counts as on the track.
        if let beside = fate.beside, beside >= 10 {
            let metres = Format.metres(beside)
            parts.append(
                waypoint.distance == nil
                    ? String(format: L("%@ off the track"), metres) : String(format: L("%@ beside the track"), metres))
        }
        if waypoint.hidden { parts.append(L("Hidden")) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func written(_ waypoint: Waypoint, _ fate: DeviceRow) -> some View {
        if fate.exported {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: target.symbol(for: fate.type) ?? waypoint.kind.systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: fate.name).foregroundStyle(.secondary)
                    if let description = fate.description {
                        Text(descriptionText(description, times: fate.timingText)).font(.callout)
                    }
                    if let course = fate.course {
                        if let rest = course.rest {
                            Text(String(format: L("Stop %@"), Format.stop(rest))).font(.callout).foregroundStyle(
                                .secondary)
                        }
                        if case .countdown(let seconds) = course.cutoff {
                            tag(String(format: L("Countdown %@"), Format.duration(seconds)), changed: true)
                        } else if let cutoff = course.cutoff, let missing = text(cutoff) {
                            Text(missing).font(.callout).foregroundStyle(CutoffState.late.color)
                        }
                    }
                    let category = fate.course?.type.title ?? fate.type
                    tag(
                        String(format: fate.typeChanged ? L("Category → %@") : L("Category · %@"), category),
                        changed: fate.typeChanged)
                }
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "eye.slash").frame(width: 20)
                Text("Hidden, not exported")
            }
        }
    }

    private func tag(_ label: String, changed: Bool) -> some View {
        Text(label)
            .font(.callout)
            .foregroundStyle(changed ? .primary : .secondary)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(
                changed ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.07),
                in: RoundedRectangle(cornerRadius: 3))
    }

    private func descriptionText(_ description: String, times: String?) -> AttributedString {
        var text = AttributedString(description)
        text.foregroundColor = .secondary
        if let times, let range = text.range(of: times, options: .anchored) {
            text[range].foregroundColor = .primary
            text[range].backgroundColor = Color.accentColor.opacity(0.2)
        }
        return text
    }

    /// Why a cut-off is not in the FIT course; nil for one that is.
    private func text(_ cutoff: FITCourse.Cutoff) -> String? {
        switch cutoff {
        case .countdown: return nil
        case .noStart: return L("No cut-off, the route has no start time")
        case .beforeStart: return L("No cut-off, it is before the start")
        case .tooLate: return L("No cut-off, it is too long after the start")
        }
    }

    private func notice(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(CutoffState.tight.color)
                .frame(width: 18)
            Text(text)
        }
    }

    private func text(_ notice: DeviceRow.Notice, row: DeviceRow) -> String {
        switch notice {
        case .oneMarker(let other): return String(format: L("One marker together with %@"), other)
        case .nameCut(let name): return String(format: L("Name will be shortened to “%@”"), name)
        case .nameMayBeCut(let characters):
            return String(format: L("Name may be cut off after about %d characters"), characters)
                + "\n" + String(format: L("“%@”"), row.name)
        case .nameLineBreak: return L("Name contains a line break")
        case .descriptionMayBeCut(let lines, let width):
            return String(format: L("Description may be cut off (%d lines of about %d characters)"), lines, width)
                + "\n" + String(format: L("“%@”"), row.description ?? "")
        case .noCoursePointNote: return L("Note omitted from the FIT course")
        case .movedToFirstVisit(let metres):
            return String(format: L("Shown on the way out at %@"), Format.km(metres))
        case .notShown: return L("Not shown on the device")
        }
    }
}

/// A hover redraws the row backgrounds alone. Recomputing the device notices can
/// involve searching the entire track for earlier visits to each waypoint.
final class ExportHover: ObservableObject {
    @Published private(set) var row: ExportRow?

    func update(_ target: ExportRow, inside: Bool) {
        if inside {
            row = target
        } else if row == target {
            row = nil
        }
    }
}

private struct ExportLink: ViewModifier {
    @EnvironmentObject private var model: ViewerModel
    let row: ExportRow

    func body(content: Content) -> some View {
        let selected = model.activeExportRow == row
        Button {
            model.selectExportRow(row)
        } label: {
            content.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(ExportHighlight(hover: model.exportHover, row: row, selected: selected))
        .onHover { model.exportHover.update(row, inside: $0) }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(row)
    }
}

private struct ExportHighlight: View {
    @ObservedObject var hover: ExportHover
    let row: ExportRow
    let selected: Bool

    var body: some View {
        if selected {
            Color.accentColor.opacity(0.18)
        } else if hover.row == row {
            Color.primary.opacity(0.07)
        }
    }
}

private struct ExportList<Content: View>: View {
    @EnvironmentObject private var model: ViewerModel
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView { content() }
                .onChange(of: model.activeExportRow, initial: true) { _, row in
                    // Without an anchor a row already in view stays where it is.
                    if let row { scroll.scrollTo(row) }
                }
        }
    }
}

private struct CompanionTimeline: View {
    @EnvironmentObject private var model: ViewerModel

    var body: some View {
        let rows = model.timeline
        VStack(spacing: 0) {
            Label("Companion Preview", systemImage: "iphone")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            Divider()
            ExportList {
                VStack(alignment: .leading, spacing: 0) {
                    if model.hasNotes {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Ride notes").font(.headline)
                            note(model.notes)
                        }
                        .padding(16)
                        .modifier(ExportLink(row: .notes))
                        Divider()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { entry in
                            let item = row(entry, last: entry.id == rows.last?.id)
                            if let waypoint = entry.waypoint {
                                item.modifier(ExportLink(row: .waypoint(waypoint.id)))
                            } else {
                                item
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 14)
                }
                .textSelection(.disabled)
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private func row(_ row: TimelineRow, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 0) {
                Image(systemName: symbol(row))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Color.gray, in: Circle())
                if !last {
                    Rectangle()
                        .fill(Color.primary.opacity(0.15))
                        .frame(width: 3)
                        .frame(minHeight: 52, maxHeight: .infinity)
                        .overlay {
                            // How far it is down to the row below, beside the line between the two.
                            Text(Format.km(row.leg))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .fixedSize()
                                .rotationEffect(.degrees(-90))
                                .offset(x: -14)
                        }
                }
            }
            .frame(width: 52)
            VStack(alignment: .leading, spacing: 6) {
                Text(name(row))
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if row.cutoff != nil || row.planned != nil || (row.waypoint?.stop ?? 0) > 0 {
                    HStack(spacing: 8) {
                        if let stop = row.waypoint?.stop, stop > 0 {
                            Text(String(format: L("%@ break"), Format.stop(stop)))
                                .font(.callout.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                        if let planned = row.planned {
                            let clock = Format.clock(planned, in: model.timeZone)
                            Text(String(format: row.place == .start ? L("Start time %@") : L("Finish time %@"), clock))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        if let cutoff = row.cutoff {
                            Text(String(format: L("Cut-off %@"), Format.clock(cutoff, in: model.timeZone)))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if let text = row.waypoint?.note, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    note(text)
                }
            }
            .padding(.top, 3)
            .padding(.bottom, last ? 0 : 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func symbol(_ row: TimelineRow) -> String {
        switch row.place {
        case .start: return "play.fill"
        case .finish: return "flag.checkered"
        case .waypoint: return row.waypoint?.kind.systemImage ?? "mappin"
        }
    }

    private func name(_ row: TimelineRow) -> String {
        if let waypoint = row.waypoint { return waypoint.name }
        return row.place == .start ? L("Start") : L("Finish")
    }

    private func note(_ source: String) -> some View {
        Text(NoteMarkdown.preview(source))
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
    }
}
