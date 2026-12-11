import AppKit
import SwiftUI

/// An entry of a waypoint's menu, which is the same wherever it opens: on its marker on the
/// map, on its symbol in the profile, on its rows in the table of stages and in the side
/// panel's list.
enum WaypointMenuEntry: Hashable {
    case edit, stop, endsStage, openInMaps
    case hide, show, hideKind, showKind, hideOthers, showAll
    case delete
}

extension ViewerModel {
    /// The entries of a waypoint's menu, in three groups: the waypoint itself, what is shown,
    /// and deleting, last and set apart. Only what does something now is in it, nothing dimmed:
    /// a hidden waypoint has Show and not Hide, "Hide All Others" needs another one that is
    /// shown. A waypoint off the track has no stop and ends no stage, so neither is offered.
    func menu(for id: Int) -> [[WaypointMenuEntry]] {
        guard let waypoint = waypoints.first(where: { $0.id == id }) else { return [] }
        let others = waypoints.filter { $0.id != id }
        let kin = others.filter { $0.kind == waypoint.kind }
        var own: [WaypointMenuEntry] = [.edit]
        if waypoint.distance != nil { own += [.stop, .endsStage] }
        own.append(.openInMaps)
        var shown: [WaypointMenuEntry] = [waypoint.hidden ? .show : .hide]
        // Of all those of its kind or all others: only where that is more than this one alone.
        if kin.contains(where: { !$0.hidden }) { shown.append(.hideKind) }
        if others.contains(where: { !$0.hidden }) { shown.append(.hideOthers) }
        if kin.contains(where: \.hidden) { shown.append(.showKind) }
        if others.contains(where: \.hidden) { shown.append(.showAll) }
        return [own, shown, [.delete]]
    }

    func title(of entry: WaypointMenuEntry, for waypoint: Waypoint) -> String {
        switch entry {
        case .edit: L("Edit")
        case .stop: L("Stop")
        case .endsStage: L("Ends a stage")
        case .openInMaps: L("Open in Google Maps")
        case .hide: L("Hide")
        case .show: L("Show")
        case .hideKind: String(format: L("Hide All “%@”"), waypoint.kind.title)
        case .showKind: String(format: L("Show All “%@”"), waypoint.kind.title)
        case .hideOthers: L("Hide All Others")
        case .showAll: L("Show All")
        case .delete: L("Delete")
        }
    }

    /// What an entry of the menu does. The stop and the end of a stage are set through
    /// stop(_:) and endsStage(_:), as in the editor.
    func perform(_ entry: WaypointMenuEntry, on id: Int) {
        guard let waypoint = waypoints.first(where: { $0.id == id }) else { return }
        switch entry {
        case .edit: edit(waypoint: id)
        case .stop: break
        case .endsStage: endsStage(waypoint).wrappedValue.toggle()
        case .openInMaps: openInMaps(waypoint: id)
        case .hide: setHidden(true) { $0.id == id }
        case .show: setHidden(false) { $0.id == id }
        case .hideKind: setHidden(true) { $0.kind == waypoint.kind }
        case .showKind: setHidden(false) { $0.kind == waypoint.kind }
        case .hideOthers: setHidden(true) { $0.id != id }
        case .showAll: setHidden(false) { _ in true }
        case .delete: deleteWaypoint(id)
        }
    }

    /// The menu for the map, which is AppKit's: the same entries as WaypointMenu.
    func waypointMenu(for id: Int) -> NSMenu? {
        guard let waypoint = waypoints.first(where: { $0.id == id }) else { return nil }
        let result = NSMenu(title: L("Waypoint"))
        for (index, group) in menu(for: id).enumerated() {
            if index > 0 { result.addItem(.separator()) }
            for entry in group {
                let title = title(of: entry, for: waypoint)
                switch entry {
                case .stop:
                    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                    let choices = NSMenu(title: title)
                    let current = waypoint.stop ?? 0
                    for seconds in StopField.choices(with: current) {
                        let choice = ActionMenuItem(StopField.text(seconds)) { [weak self] in
                            self?.stop(id).wrappedValue = seconds
                        }
                        choice.state = seconds == current ? .on : .off
                        choices.addItem(choice)
                    }
                    item.submenu = choices
                    result.addItem(item)
                default:
                    let item = ActionMenuItem(title) { [weak self] in self?.perform(entry, on: id) }
                    if entry == .endsStage { item.state = waypoint.endsStage ? .on : .off }
                    result.addItem(item)
                }
            }
        }
        return result
    }
}

/// A waypoint's menu for SwiftUI's contextMenu: the same entries as on the map.
struct WaypointMenu: View {
    let model: ViewerModel
    let waypoint: Waypoint

    var body: some View {
        let groups = model.menu(for: waypoint.id)
        ForEach(groups.indices, id: \.self) { index in
            if index > 0 { Divider() }
            ForEach(groups[index], id: \.self) { entry in
                let title = model.title(of: entry, for: waypoint)
                switch entry {
                case .stop:
                    Picker(title, selection: model.stop(waypoint.id)) {
                        ForEach(StopField.choices(with: waypoint.stop ?? 0), id: \.self) { seconds in
                            Text(verbatim: StopField.text(seconds)).tag(seconds)
                        }
                    }
                case .endsStage:
                    Toggle(title, isOn: model.endsStage(waypoint))
                case .delete:
                    Button(title, role: .destructive) { model.perform(entry, on: waypoint.id) }
                default:
                    Button(title) { model.perform(entry, on: waypoint.id) }
                }
            }
        }
    }
}

/// A menu item that runs a closure: it is its own target.
final class ActionMenuItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(chosen), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError("not from a nib") }

    @objc private func chosen() { run() }
}
