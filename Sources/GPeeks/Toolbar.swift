import AppKit
import Combine
import SwiftUI

/// The toolbar of a window: AppKit's NSToolbar, with this object as its delegate.
///
/// Not SwiftUI's `.toolbar(id:)`. That keeps a list of its own of what stands in the toolbar
/// and brings the toolbar back to it when the user clicks Done: a space dragged in was gone
/// again, and only the spaces the code names were offered at all. An NSToolbar is what the
/// Finder has: every item can be moved and taken out, spaces of both kinds can be put in as
/// often as wanted, and the system keeps the arrangement. Like a view, the toolbar does no
/// work of its own: it reads the model and the settings, and calls the model.
@MainActor
final class WindowToolbar: NSObject, NSToolbarDelegate, NSPopoverDelegate, NSSharingServicePickerToolbarItemDelegate {
    /// The items of GPeeks' own. The name of a case is what the system keeps the arrangement by.
    enum Item: String, CaseIterable {
        case open, name, map, fit, supply, device, share, displayPanel, bottomPanel, panel

        var identifier: NSToolbarItem.Identifier { NSToolbarItem.Identifier(rawValue) }
    }

    /// A new toolbar, from the left: the file and its name; after a flexible space the map and
    /// the button that shows the whole track on it; after another one what acts on the route;
    /// and, a fixed space apart, the switches of the three panels around the map.
    static let defaultItems: [NSToolbarItem.Identifier] =
        [Item.open, .name].map(\.identifier) + [.flexibleSpace] + [Item.map, .fit].map(\.identifier) + [.flexibleSpace]
        + [Item.supply, .device, .share].map(\.identifier) + [.space]
        + [Item.displayPanel, .bottomPanel, .panel].map(\.identifier)
    /// What the user can put into the toolbar: every item, and both kinds of space.
    static let allowedItems: [NSToolbarItem.Identifier] = Item.allCases.map(\.identifier) + [.space, .flexibleSpace]

    let toolbar = NSToolbar(identifier: "main")
    private weak var model: ViewerModel?
    private weak var window: NSWindow?
    /// The items that stand in the toolbar now, to bring up to date.
    private var shown: [Item: NSToolbarItem] = [:]
    private var watching: Set<AnyCancellable> = []
    private lazy var supplyPopover = popover(SupplyPanel())
    private lazy var renamePopover = popover(RenamePanel())
    /// When the supply's panel was closed last: a click on its button closes the panel by
    /// itself, being a click beside it, and must not open it again.
    private var supplyClosed = Date.distantPast

    init(model: ViewerModel) {
        self.model = model
        super.init()
        toolbar.delegate = self
        toolbar.allowsUserCustomization = true
        // Symbols alone, until the user chooses otherwise: the names are in the tooltips.
        toolbar.displayMode = .iconOnly
        // What the model publishes arrives before the value is set: looked at a moment later.
        let changes: [AnyPublisher<Void, Never>] = [
            model.$track.map { _ in }.eraseToAnyPublisher(),
            model.$trackName.map { _ in }.eraseToAnyPublisher(),
            model.$showSupplyPanel.map { _ in }.eraseToAnyPublisher(),
            model.$renaming.map { _ in }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).map { _ in }
                .eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(changes)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
            .store(in: &watching)
    }

    /// Gives the window this toolbar. The system keeps what the user makes of it.
    func install(in window: NSWindow) {
        self.window = window
        toolbar.autosavesConfiguration = true
        window.toolbarStyle = .unified
        // The name of the file is an item of the toolbar, so that others can stand beside it.
        window.titleVisibility = .hidden
        window.toolbar = toolbar
        refresh()
    }

    // MARK: What the toolbar is asked

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { Self.defaultItems }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { Self.allowedItems }

    /// No item is held in its place: each can be moved anywhere, and taken out.
    func toolbarImmovableItemIdentifiers(_ toolbar: NSToolbar) -> Set<NSToolbarItem.Identifier> { [] }

    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar inserted: Bool
    ) -> NSToolbarItem? {
        guard let kind = Item(rawValue: identifier.rawValue) else { return nil }
        let item = make(kind)
        // Whether it can be clicked is said here (refresh), not asked of the target.
        item.autovalidates = false
        // The other one the toolbar asks for is the picture in the sheet that arranges it.
        if inserted { shown[kind] = item }
        refresh(kind, item)
        return item
    }

    func toolbarDidRemoveItem(_ notification: Notification) {
        guard let item = notification.userInfo?["item"] as? NSToolbarItem,
            let kind = Item(rawValue: item.itemIdentifier.rawValue), shown[kind] === item
        else { return }
        shown[kind] = nil
    }

    // MARK: The items

    private func make(_ kind: Item) -> NSToolbarItem {
        switch kind {
        case .open:
            // With a file open: back to the list of files, which offers to open another.
            // There, where there is nothing to go back to: the panel for choosing a file.
            return button(kind, symbol: "folder", label: L("Open"), help: L("Open a GPX file"), #selector(openOrBack))
        case .name:
            let item = NSToolbarItem(itemIdentifier: kind.identifier)
            let name = NSTextField(labelWithString: "GPeeks")
            name.font = .preferredFont(forTextStyle: .headline)
            name.lineBreakMode = .byTruncatingTail
            // It gives way to the buttons: in a narrow window the name is cut short.
            name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            name.translatesAutoresizingMaskIntoConstraints = false
            name.widthAnchor.constraint(lessThanOrEqualToConstant: 360).isActive = true
            // A double click on the name asks for another one, as File > Rename… does.
            let click = NSClickGestureRecognizer(target: self, action: #selector(rename))
            click.numberOfClicksRequired = 2
            click.delaysPrimaryMouseButtonEvents = false
            name.addGestureRecognizer(click)
            item.view = name
            item.label = L("Track")
            item.paletteLabel = L("Track")
            item.toolTip = L("Double-click to rename the track")
            let entry = NSMenuItem(title: L("Rename…"), action: #selector(rename), keyEquivalent: "")
            entry.target = self
            item.menuFormRepresentation = entry
            return item
        case .map:
            // A menu that shows the map chosen: what is on the map can be read from the
            // toolbar, as from the tick in the View menu. No word before it: the names of the
            // maps say what it is.
            let item = NSToolbarItem(itemIdentifier: kind.identifier)
            let choice = NSPopUpButton(frame: .zero, pullsDown: false)
            choice.bezelStyle = .toolbar
            for map in MapKind.allCases {
                choice.addItem(withTitle: map.title)
                choice.lastItem?.representedObject = map.rawValue
            }
            choice.target = self
            choice.action = #selector(chooseMap(_:))
            choice.toolTip = L("Map type (⌥⌘1 to ⌥⌘5)")
            item.view = choice
            item.label = L("Map")
            item.paletteLabel = L("Map")
            // In the menu of a window too narrow for the toolbar: the maps as a menu of their own.
            let entry = NSMenuItem(title: L("Map"), action: nil, keyEquivalent: "")
            let menu = NSMenu()
            for map in MapKind.allCases {
                let line = NSMenuItem(title: map.title, action: #selector(chooseMap(_:)), keyEquivalent: "")
                line.target = self
                line.representedObject = map.rawValue
                menu.addItem(line)
            }
            entry.submenu = menu
            item.menuFormRepresentation = entry
            return item
        case .fit:
            return button(
                kind, symbol: "arrow.up.left.and.arrow.down.right", label: L("Whole Track"),
                help: L("Show the whole track on the map and in the profile (⌘0)"), #selector(fit))
        case .supply:
            // A switch to look at, a button to click: it is lit while supply points are
            // suggested, and a click opens the panel, where that is switched.
            return toggle(
                kind, symbol: "cart.badge.plus", label: L("Supply"),
                help: L("Suggest water, shops and other places for supply along the track, from OpenStreetMap (⌥⌘V)"),
                #selector(supply))
        case .device:
            return button(
                kind, symbol: "checklist", label: L("On the Device"),
                help: L("What the GPS device shows of each waypoint, and which it does not get"), #selector(device))
        case .share:
            let item = NSSharingServicePickerToolbarItem(itemIdentifier: kind.identifier)
            item.delegate = self
            item.image = Self.symbol("square.and.arrow.up")
            item.label = L("Share")
            item.paletteLabel = L("Share")
            item.toolTip = L("Share the GPX file")
            return item
        // The three parts of the window around the map, each with its switch: the panel on
        // the map, the one below it, the one beside it.
        case .displayPanel:
            return toggle(
                kind, symbol: "eye", label: L("Display"),
                help: L("Show or hide the panel on the map, with the colours of the track and its markers (⌘1)"),
                #selector(toggleDisplayPanel))
        case .bottomPanel:
            return toggle(
                kind, symbol: "rectangle.bottomthird.inset.filled", label: L("Bottom panel"),
                help: L("Show or hide the panel below the map, with the elevation profile and the stages (⌘3)"),
                #selector(toggleBottomPanel))
        case .panel:
            return toggle(
                kind, symbol: "sidebar.right", label: L("Side panel"), help: L("Show or hide the side panel (⌘2)"),
                #selector(toggleSidePanel))
        }
    }

    private static func symbol(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
    }

    private func button(_ kind: Item, symbol: String, label: String, help: String, _ action: Selector) -> NSToolbarItem
    {
        let item = NSToolbarItem(itemIdentifier: kind.identifier)
        item.image = Self.symbol(symbol)
        item.label = label
        item.paletteLabel = label
        item.toolTip = help
        item.target = self
        item.action = action
        // The button of a toolbar, as other apps have it: the system gives the symbol its
        // size, its room and its ground. Without this the bare picture stands there.
        item.isBordered = true
        return item
    }

    /// A button that is lit while what it stands for is on.
    private func toggle(_ kind: Item, symbol: String, label: String, help: String, _ action: Selector) -> NSToolbarItem
    {
        let item = NSToolbarItemGroup(
            itemIdentifier: kind.identifier, images: [Self.symbol(symbol)], selectionMode: .selectAny, labels: [label],
            target: self, action: action)
        item.label = label
        item.paletteLabel = label
        item.toolTip = help
        item.subitems.first?.toolTip = help
        return item
    }

    // MARK: What the items show

    /// Whether a setting is on that is on until somebody switches it off.
    private static func on(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private func refresh() {
        for (kind, item) in shown { refresh(kind, item) }
        guard let model else { return }
        present(supplyPopover, model.showSupplyPanel, at: .supply)
        present(renamePopover, model.renaming, at: .name)
    }

    /// Brings one item up to date. Only what differs is set: this runs at every change of a setting.
    private func refresh(_ kind: Item, _ item: NSToolbarItem) {
        guard let model else { return }
        let open = model.track != nil
        var enabled = true
        var lit: Bool?
        switch kind {
        case .open:
            let label = open ? L("All Files") : L("Open")
            if item.label != label {
                item.label = label
                // The sheet that arranges the toolbar shows this name, under the same symbol.
                item.paletteLabel = label
                item.image = Self.symbol(open ? "chevron.backward" : "folder")
                item.toolTip = open ? L("Close the file and go back to the list of files") : L("Open a GPX file")
            }
        case .name:
            let name = model.documentTitle
            if let field = item.view as? NSTextField, field.stringValue != name { field.stringValue = name }
        case .map:
            let chosen = UserDefaults.standard.string(forKey: MapKind.key) ?? MapKind.standard.rawValue
            if let choice = item.view as? NSPopUpButton, choice.selectedItem?.representedObject as? String != chosen {
                choice.selectItem(at: choice.indexOfItem(withRepresentedObject: chosen))
            }
            for entry in item.menuFormRepresentation?.submenu?.items ?? [] {
                entry.state = entry.representedObject as? String == chosen ? .on : .off
            }
        case .fit, .device: enabled = open
        case .share: enabled = open && !model.readOnly && model.fileURL != nil
        case .supply: (enabled, lit) = (open, SupplySettings.shown)
        case .displayPanel: (enabled, lit) = (open, Self.on(ContentView.showDisplayKey))
        case .bottomPanel: lit = Self.on(ElevationPanel.showKey)
        case .panel: lit = Self.on(SidePanel.showKey)
        }
        if item.isEnabled != enabled { item.isEnabled = enabled }
        if let group = item as? NSToolbarItemGroup {
            for part in group.subitems where part.isEnabled != enabled { part.isEnabled = enabled }
            if let lit, group.isSelected(at: 0) != lit { group.setSelected(lit, at: 0) }
        }
    }

    // MARK: What a click does

    @objc private func openOrBack() {
        guard let model else { return }
        if model.track != nil { model.closeFile() } else { model.showOpenPanel() }
    }

    @objc private func rename() { model?.askForName() }

    /// From the menu in the toolbar, or from an entry of the menu that stands for it.
    @objc private func chooseMap(_ sender: Any) {
        let entry = (sender as? NSPopUpButton)?.selectedItem ?? sender as? NSMenuItem
        guard let kind = entry?.representedObject as? String else { return }
        UserDefaults.standard.set(kind, forKey: MapKind.key)
    }

    @objc private func fit() { model?.showWholeTrack() }

    @objc private func device() { model?.showDeviceTable() }

    @objc private func supply() {
        // The click has switched the button by itself: it shows the setting, not the click.
        refresh()
        guard let model, Date().timeIntervalSince(supplyClosed) > 0.3 else { return }
        model.showSupplyPanel.toggle()
    }

    @objc private func toggleDisplayPanel() { flip(ContentView.showDisplayKey) }

    @objc private func toggleBottomPanel() { flip(ElevationPanel.showKey) }

    @objc private func toggleSidePanel() { flip(SidePanel.showKey) }

    private func flip(_ key: String) {
        UserDefaults.standard.set(!Self.on(key), forKey: key)
        refresh()
    }

    /// What the share button hands on: the file as saving would write it now.
    func items(for pickerToolbarItem: NSSharingServicePickerToolbarItem) -> [Any] {
        guard let shared = model?.shared, let url = try? shared.written() else { return [] }
        return [url]
    }

    // MARK: The panels under an item

    private func popover(_ content: some View) -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        if let model { popover.contentViewController = NSHostingController(rootView: content.environmentObject(model)) }
        return popover
    }

    /// Opens or closes a panel under its item. Where the item is not to be seen (taken out
    /// of the toolbar, or in the menu of a narrow window), the panel hangs from the toolbar's
    /// lower edge, in the middle of the window.
    private func present(_ popover: NSPopover, _ open: Bool, at kind: Item) {
        guard open != popover.isShown else { return }
        guard open else { return popover.close() }
        if let item = shown[kind], item.isVisible {
            popover.show(relativeTo: item)
        } else if let view = window?.contentView {
            let top = view.isFlipped ? view.bounds.minY : view.bounds.maxY - 1
            popover.show(
                relativeTo: NSRect(x: view.bounds.midX, y: top, width: 1, height: 1), of: view, preferredEdge: .minY)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        guard let model, let popover = notification.object as? NSPopover else { return }
        if popover === supplyPopover {
            supplyClosed = Date()
            if model.showSupplyPanel { model.showSupplyPanel = false }
        } else if popover === renamePopover, model.renaming {
            model.renaming = false
        }
    }
}
