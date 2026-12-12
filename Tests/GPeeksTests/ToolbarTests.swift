import AppKit
import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The toolbar of a window, without its window: what the system asks of it while the user
    /// arranges it, and what its items show of the model.
    @MainActor @Suite struct ToolbarTests {
        init() {
            TestDefaults.pin()
            // The model asks the application for its windows.
            _ = NSApplication.shared
        }

        private func opened() throws -> ViewerModel {
            let model = ViewerModel()
            model.open(url: try Fixture.file(Fixture.line()))
            _ = try #require(model.track)
            return model
        }

        /// A toolbar in a window that is never shown: a toolbar without a window holds no
        /// items. Not put in as the app does it (install), which lets the system keep the
        /// arrangement in the settings.
        private func arranged() -> (bar: WindowToolbar, window: NSWindow) {
            let bar = WindowToolbar(model: ViewerModel())
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1100, height: 600), styleMask: [.titled], backing: .buffered,
                defer: true)
            window.isReleasedWhenClosed = false
            window.toolbar = bar.toolbar
            // Toolbars of one name share their arrangement, as the windows of the app do: each
            // test starts from that of a new toolbar, whatever the test before has made of it.
            while !bar.toolbar.items.isEmpty { bar.toolbar.removeItem(at: 0) }
            for (index, item) in WindowToolbar.defaultItems.enumerated() {
                bar.toolbar.insertItem(withItemIdentifier: item, at: index)
            }
            return (bar, window)
        }

        private func identifiers(_ bar: WindowToolbar) -> [String] { bar.toolbar.items.map(\.itemIdentifier.rawValue) }

        /// The three switches of the panels were held in their place and could not be dragged.
        @Test func everyItemCanBeMovedAndTakenOut() {
            let bar = WindowToolbar(model: ViewerModel())
            let allowed = bar.toolbarAllowedItemIdentifiers(bar.toolbar)
            for kind in WindowToolbar.Item.allCases { #expect(allowed.contains(kind.identifier), "\(kind)") }
            for item in bar.toolbarDefaultItemIdentifiers(bar.toolbar) {
                #expect(allowed.contains(item), "\(item.rawValue)")
            }
            #expect(bar.toolbarImmovableItemIdentifiers(bar.toolbar).isEmpty)
        }

        /// A new toolbar, from the left: the file and its name; after a flexible space the map
        /// and the button that shows the whole track on it; after another one what acts on the
        /// route; and, a fixed space apart, the three switches of the panels.
        @Test func aNewToolbar() {
            let (bar, window) = arranged()
            defer { window.toolbar = nil }
            #expect(
                identifiers(bar) == [
                    "open", "name", "NSToolbarFlexibleSpaceItem", "map", "fit", "NSToolbarFlexibleSpaceItem", "supply",
                    "device", "share", "NSToolbarSpaceItem", "displayPanel", "bottomPanel", "panel",
                ])
            #expect(bar.toolbarDefaultItemIdentifiers(bar.toolbar).map(\.rawValue) == identifiers(bar))
        }

        /// The switch of the side panel, the last item, taken to the front.
        @Test func aSwitchOfAPanelStandsWhereItIsPut() {
            let (bar, window) = arranged()
            defer { window.toolbar = nil }
            bar.toolbar.removeItem(at: 12)
            bar.toolbar.insertItem(withItemIdentifier: WindowToolbar.Item.panel.identifier, at: 0)
            #expect(
                identifiers(bar) == [
                    "panel", "open", "name", "NSToolbarFlexibleSpaceItem", "map", "fit", "NSToolbarFlexibleSpaceItem",
                    "supply", "device", "share", "NSToolbarSpaceItem", "displayPanel", "bottomPanel",
                ])
        }

        /// A second flexible space was gone again once the sheet was closed, and a fixed one
        /// was not offered at all. Here: a flexible one between the first item and the name,
        /// and two fixed ones after the supply's button.
        @Test func spacesOfBothKindsAsOftenAsWanted() {
            let (bar, window) = arranged()
            defer { window.toolbar = nil }
            let allowed = bar.toolbarAllowedItemIdentifiers(bar.toolbar)
            #expect(allowed.contains(.space))
            #expect(allowed.contains(.flexibleSpace))
            bar.toolbar.insertItem(withItemIdentifier: .flexibleSpace, at: 1)
            bar.toolbar.insertItem(withItemIdentifier: .space, at: 8)
            bar.toolbar.insertItem(withItemIdentifier: .space, at: 9)
            #expect(
                identifiers(bar) == [
                    "open", "NSToolbarFlexibleSpaceItem", "name", "NSToolbarFlexibleSpaceItem", "map", "fit",
                    "NSToolbarFlexibleSpaceItem", "supply", "NSToolbarSpaceItem", "NSToolbarSpaceItem", "device",
                    "share",
                    "NSToolbarSpaceItem", "displayPanel", "bottomPanel", "panel",
                ])
        }

        /// Each item is made, for the toolbar and for the sheet that arranges it, with a name
        /// to stand under it.
        @Test func everyItemIsMadeWithItsName() throws {
            let bar = WindowToolbar(model: ViewerModel())
            for kind in WindowToolbar.Item.allCases {
                for inserted in [true, false] {
                    let item = try #require(
                        bar.toolbar(
                            bar.toolbar, itemForItemIdentifier: kind.identifier, willBeInsertedIntoToolbar: inserted),
                        "\(kind)")
                    #expect(item.itemIdentifier == kind.identifier)
                    #expect(!item.label.isEmpty, "\(kind)")
                    #expect(!item.paletteLabel.isEmpty, "\(kind)")
                }
            }
        }

        private func item(_ kind: WindowToolbar.Item, of bar: WindowToolbar) throws -> NSToolbarItem {
            try #require(
                bar.toolbar(bar.toolbar, itemForItemIdentifier: kind.identifier, willBeInsertedIntoToolbar: false))
        }

        /// Without a file there is nothing to show whole, to share or to look at on a device;
        /// the first item opens a file, and the name is that of the app.
        @Test func withoutAFile() throws {
            let bar = WindowToolbar(model: ViewerModel())
            for kind in [WindowToolbar.Item.fit, .supply, .device, .share, .displayPanel] {
                #expect(!(try item(kind, of: bar).isEnabled), "\(kind)")
            }
            for kind in [WindowToolbar.Item.open, .map, .bottomPanel, .panel] {
                #expect(try item(kind, of: bar).isEnabled, "\(kind)")
            }
            #expect(try item(.open, of: bar).label == "Open")
            #expect((try item(.name, of: bar).view as? NSTextField)?.stringValue == "GPeeks")
        }

        /// With a file every item can be clicked; the first leads back to the list of files,
        /// and the name is the track's, also after it was given another one.
        @Test func withAFile() throws {
            let model = try opened()
            let bar = WindowToolbar(model: model)
            for kind in WindowToolbar.Item.allCases { #expect(try item(kind, of: bar).isEnabled, "\(kind)") }
            #expect(try item(.open, of: bar).label == "All Files")
            #expect(!model.trackName.isEmpty)
            #expect((try item(.name, of: bar).view as? NSTextField)?.stringValue == model.trackName)
            model.rename(to: "Round the Bodden")
            #expect((try item(.name, of: bar).view as? NSTextField)?.stringValue == "Round the Bodden")
        }

        /// The buttons are the toolbar's own, which the system gives one size and one place: they
        /// were bare pictures in a size of our choosing, larger than the switches beside them
        /// and not on one line with them.
        @Test func theButtonsAreDrawnByTheSystem() throws {
            let bar = WindowToolbar(model: try opened())
            for kind in [WindowToolbar.Item.open, .fit, .device] {
                let button = try item(kind, of: bar)
                #expect(button.isBordered, "\(kind)")
                #expect(
                    button.image?.symbolConfiguration
                        == NSImage(systemSymbolName: "eye", accessibilityDescription: nil)?.symbolConfiguration,
                    "\(kind)")
            }
            // The first item is named in the sheet that arranges the toolbar as it is in the toolbar.
            #expect(try item(.open, of: bar).paletteLabel == "All Files")
        }

        private func find<Kind: NSView>(_ kind: Kind.Type, in view: NSView?) -> Kind? {
            guard let view else { return nil }
            return (view as? Kind) ?? view.subviews.lazy.compactMap { find(kind, in: $0) }.first
        }

        /// The item of the map is a menu that shows which map is on, and nothing beside it:
        /// "Apple Maps" says what it is. The menu was titled "Map Type" whatever was chosen,
        /// then had "Map:" before it. Apple's map is the first, by its name.
        @Test func theMapItemShowsTheMapThatIsChosen() throws {
            UserDefaults.standard.set(MapKind.satellite.rawValue, forKey: MapKind.key)
            defer { UserDefaults.standard.removeObject(forKey: MapKind.key) }
            let bar = WindowToolbar(model: ViewerModel())
            let map = try item(.map, of: bar)
            #expect(find(NSTextField.self, in: map.view) == nil)
            let menu = try #require(map.view as? NSPopUpButton)
            #expect(menu.itemTitles == ["Apple Maps", "Satellite", "Hybrid", "OpenStreetMap", "CyclOSM"])
            #expect(menu.titleOfSelectedItem == "Satellite")
            // Choosing another one, as a click in the menu does.
            menu.selectItem(at: 0)
            #expect(menu.sendAction(menu.action, to: menu.target))
            #expect(UserDefaults.standard.string(forKey: MapKind.key) == MapKind.standard.rawValue)
        }

        /// The tooltip of an item names the key that does the same: the plain digits for the
        /// three panels, in the order of the View menu, and the digits with ⌥ for the maps.
        /// The maps had ⌘1 to ⌘5, and the tooltips of the panels named no key.
        @Test func theTooltipsNameTheKeys() throws {
            let bar = WindowToolbar(model: ViewerModel())
            #expect(try item(.map, of: bar).view?.toolTip == "Map type (⌥⌘1 to ⌥⌘5)")
            #expect(try item(.displayPanel, of: bar).toolTip?.hasSuffix(" (⌘1)") == true)
            #expect(try item(.panel, of: bar).toolTip?.hasSuffix(" (⌘2)") == true)
            #expect(try item(.bottomPanel, of: bar).toolTip?.hasSuffix(" (⌘3)") == true)
            #expect(try item(.fit, of: bar).toolTip?.hasSuffix(" (⌘0)") == true)
        }

        /// The share button hands on a file of the same name as the one open, with the track in it.
        @Test func sharingHandsOnTheFile() throws {
            let model = try opened()
            let bar = WindowToolbar(model: model)
            let picker = NSSharingServicePickerToolbarItem(itemIdentifier: WindowToolbar.Item.share.identifier)
            let shared = bar.items(for: picker)
            #expect(shared.count == 1)
            let url = try #require(shared.first as? URL)
            #expect(url.lastPathComponent == model.fileURL?.lastPathComponent)
            #expect(try String(contentsOf: url, encoding: .utf8).contains("<trkpt"))
            // Without a file there is nothing to hand on.
            #expect(WindowToolbar(model: ViewerModel()).items(for: picker).isEmpty)
        }
    }
}
