import SwiftUI
import Testing

@testable import GPeeks

extension AllTests {
    /// The keys of the numbered entries of the View menu, as the menu is given them. That the
    /// menu bar carries them, and no key twice, is tried in the test app (`just mac ui shortcuts`).
    @MainActor @Suite struct ShortcutTests {
        /// ⌘1 to ⌘3 show and hide the three panels, in the order of the View menu: the panel
        /// on the map, the one beside it, the one below it. They had no key, ⌃⌘I and ⌥⌘P.
        @Test func thePlainDigitsSwitchThePanels() {
            #expect(FileCommands.displayPanelShortcut == KeyboardShortcut("1", modifiers: .command))
            #expect(FileCommands.sidePanelShortcut == KeyboardShortcut("2", modifiers: .command))
            #expect(FileCommands.profilePanelShortcut == KeyboardShortcut("3", modifiers: .command))
        }

        /// ⌥⌘1 to ⌥⌘5 choose the map, in the order of the toolbar's menu. With ⌥ and not with
        /// ⇧: ⇧⌘3 to ⇧⌘5 take pictures of the screen, whatever app is in front.
        @Test func theDigitsWithOptionChooseTheMap() {
            let maps: [(MapKind, KeyEquivalent)] = [
                (.standard, "1"), (.satellite, "2"), (.hybrid, "3"), (.osm, "4"), (.cyclosm, "5"),
            ]
            #expect(maps.count == MapKind.allCases.count)
            for (map, key) in maps {
                #expect(
                    FileCommands.shortcut(for: map) == KeyboardShortcut(key, modifiers: [.command, .option]), "\(map)")
            }
        }
    }
}
