import AppKit
import SwiftUI

/// An entry of the menu of a climb or descent, which is the same wherever it opens: on its row
/// in the side panel's list, on its number above the profile and on its flag on the map.
enum ClimbMenuEntry: Hashable {
    case highestPoint, lowestPoint
}

extension ViewerModel {
    /// A climb has its top to put a waypoint on, a descent its bottom.
    func menu(for climb: Climb) -> [ClimbMenuEntry] {
        [climb.isDescent ? .lowestPoint : .highestPoint]
    }

    func title(of entry: ClimbMenuEntry) -> String {
        switch entry {
        case .highestPoint: L("Add Waypoint at Highest Point")
        case .lowestPoint: L("Add Waypoint at Lowest Point")
        }
    }

    func perform(_ entry: ClimbMenuEntry, on climb: Climb) {
        switch entry {
        case .highestPoint, .lowestPoint: addSummit(of: climb)
        }
    }

    /// The menu for the map, which is AppKit's: the same entries as ClimbMenu.
    func climbMenu(for key: String) -> NSMenu? {
        guard let climb = (climbs + descents).first(where: { $0.key == key }) else { return nil }
        let result = NSMenu()
        for entry in menu(for: climb) {
            result.addItem(ActionMenuItem(title(of: entry)) { [weak self] in self?.perform(entry, on: climb) })
        }
        return result
    }
}

/// The menu of a climb or descent for SwiftUI's contextMenu: the same entries as on the map.
struct ClimbMenu: View {
    let model: ViewerModel
    let climb: Climb

    var body: some View {
        ForEach(model.menu(for: climb), id: \.self) { entry in
            Button(model.title(of: entry)) { model.perform(entry, on: climb) }
        }
    }
}
