#if TESTHOOKS
    import AppKit
    import MapKit

    /// Only in builds made with `just mac build test`, which make GPeeksTest.app; never in GPeeks.
    ///
    /// Lets a test drive the app and ask what it shows, without mouse or keyboard and without
    /// the app coming to the front. Started with `-testSocket <path>`, the app listens on that
    /// socket: each connection sends one line, a command, and gets one line of JSON back.
    /// `Tools/uitest` is the other end.
    @MainActor
    enum TestHooks {
        /// The commands, as `help` lists them. Distances are metres from the start of the
        /// track; x and y are points in the window from its top left corner, as in a picture
        /// of the window at half its pixels.
        static let commands = [
            "help", "state", "open <path>", "close  (back to the start window)",
            "tool <name> [arguments as JSON]  (calls a tool of the MCP server, as an assistant does)",
            "picture map|profile <path>  (File › Save Picture, written to that path: the part the window is zoomed to)",
            "replace <path>  (Replace Track with that file)", "zoom <from> <to>",
            "whole", "timings  (median milliseconds for climbs and daylight over seven recalculations)",
            "map pan <dx> <dy>  (in widths and heights of what the map shows)",
            "map pitch <degrees>  (tilts the map; `state` says how far it let itself be tilted)",
            "map zoom <factor>  (under 1 zooms in)",
            "map center <latitude> <longitude> <zoom>  (that place in the middle of the map, at that zoom level, as `scene` gives it)",
            "scene  (what was set up by hand, as lines for Screenshots/scenes.txt)",
            "map zoomtest  (in and out ten times, animated)",
            "set <key> <value>  (a setting in UserDefaults)",
            "waypoint add <metres> <kind>", "waypoint move <id> <metres>", "waypoint pass <id> <number>",
            "waypoint delete <id>",
            "waypoint hide <id>", "waypoint show <id>", "waypoint mark <id>", "waypoint edit <id>",
            "end edit start|finish|none  (the editor of the start or the finish, the first and last row of the list of waypoints)",
            "notes set <text>  (the notes of the route; \\n in the text is a line break, no text takes them away)",
            "routeplan  (the route plan as Markdown)", "hover profile <index>|none", "hover climb <key>|none",
            "hover stage <row>|none  (a row of the table of stages, from 1)",
            "hover waypoint <id>|none [list|profile]  (its row in the side panel, or its symbol above the profile)",
            "climb <key> [click]  (zooms to a climb, c1, or a descent, d1, as a double click on it does; with click it is marked and shown in the list, as one click on its flag does)",
            "surface remove|on|off  (remove matches or toggle surface display)",
            "undo",
            "redo", "save", "rename <name>  (gives the track that name)",
            "rename  (opens the panel that asks for the name)",
            "click <x> <y> [count]", "drag <x1> <y1> <x2> <y2>", "scroll <x> <y> <dx> <dy>",
            "update <notes.html> [read-only]  (preview the update window with local release notes)",
            "about  (opens About GPeeks and answers the number of its window, for `shot`)",
            "settings <general|display|supply|storage|agents>  (opens the settings on that tab and answers the number of their window, for `shot`; 0 while it is still opening: ask again)",
            "window size <width> <height>",
            "window front  (before the windows of other programs, which keep the keyboard)",
            "window loose  (unties a popover from the window, so that `shot` can take each alone; it no longer follows the window)",
            "appearance light|dark|system",
            "supply place <name>  (toggles the popover of a visible suggestion)",
            "supply add  (presses Add Waypoint in the open popover)",
            "supply more on|off",
            "supply panel on|off  (the panel behind the toolbar's button)",
            "toolbar  (the items of the toolbar in their order, those the user can put in, and what the system has saved of it)",
            "toolbar customize  (opens the sheet that arranges the toolbar)",
            "toolbar done  (closes it, as its button does)",
            "toolbar insert <identifier> <index>  (as dragging an item in does; NSToolbarSpaceItem and NSToolbarFlexibleSpaceItem are the spaces)",
            "toolbar remove <index>",
            "shortcuts [all]  (menu entries with a key, or all entries including those without a key)",
            "device [karoo|generic|garmin]  (opens Export for Device)",
            "device companion [on|off]  (shows or hides the Companion preview)",
            "device click <x> <y>  (in Export for Device, from its top left)",
            "device hidden <on|off>  (whether hidden waypoints are written for the device too)",
            "device export <file.gpx>  (writes the copy for the device there, as Export… does after its file dialog)",
            "sport <cycling|hiking|running>  (sets what the route is for, as the tab Route of the side panel does)",
            "windows  (the numbers of the windows there are to see, the file's first, and where that is on the screen)",
            "mask <screen.png> <window.png> <out.png>  (the picture of the screen, cut to the shape of the window)",
            "compose <out.png> <number>=<png> …  (pictures of several windows as one, each where its window is)",
            "quit",
        ]

        private static var socket: LineSocket?

        /// Starts listening if the app was started for a test. False otherwise.
        static func start() -> Bool {
            guard let path = UserDefaults.standard.string(forKey: "testSocket") else { return false }
            socket = LineSocket(path: path) { await answer(to: $0) }
            return socket != nil
        }

        private static func answer(to line: String) async -> Data {
            var reply: [String: Any]
            do {
                let command = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if command.hasPrefix("tool ") {
                    reply = try await tool(command)
                } else if command.hasPrefix("picture ") {
                    reply = try await picture(command)
                } else {
                    reply = try run(command)
                }
                reply["ok"] = true
            } catch let problem as Problem {
                reply = ["ok": false, "error": problem.text]
            } catch {
                reply = ["ok": false, "error": error.localizedDescription]
            }
            return (try? JSONSerialization.data(withJSONObject: reply, options: [.sortedKeys])) ?? Data("{}".utf8)
        }

        private struct Problem: Error {
            let text: String
        }

        /// Calls a tool of MCPTools as an assistant does, by the line that comes over its socket,
        /// and answers what the tool said. A picture is too long to print: its length is said.
        private static func tool(_ line: String) async throws -> [String: Any] {
            let words = line.split(separator: " ", maxSplits: 2).map(String.init)
            guard words.count >= 2 else { throw Problem(text: "tool <name> [arguments as JSON]") }
            var arguments: [String: Any] = [:]
            if words.count > 2 {
                guard let given = (try? JSONSerialization.jsonObject(with: Data(words[2].utf8))) as? [String: Any]
                else { throw Problem(text: "the arguments are no JSON object: \(words[2])") }
                arguments = given
            }
            let answer = await MCPTools.answer(to: MCPServer.text(["tool": words[1], "arguments": arguments]))
            var said = (try? JSONSerialization.jsonObject(with: answer)) as? [String: Any] ?? [:]
            if let problem = said["error"] as? String { throw Problem(text: problem) }
            if let image = said["image"] as? String { said["image"] = "\(image.count) characters of base64" }
            return said
        }

        /// What File › Save Picture does once the user has chosen a place: the picture of the
        /// part the window is zoomed to, written to the path.
        private static func picture(_ line: String) async throws -> [String: Any] {
            let words = line.split(separator: " ", maxSplits: 2).map(String.init)
            guard words.count == 3, let subject = RoutePicture.Subject(rawValue: words[1]) else {
                throw Problem(text: "picture map|profile <path>")
            }
            let model = try model
            model.errorMessage = nil
            await model.writePicture(of: subject, to: URL(fileURLWithPath: words[2]))
            if let problem = model.errorMessage { throw Problem(text: problem) }
            return ["file": words[2]]
        }

        private static var model: ViewerModel {
            get throws {
                guard let model = ViewerModel.all.first else { throw Problem(text: "no window yet") }
                return model
            }
        }

        private static var map: MKMapView {
            get throws {
                func find(_ view: NSView) -> MKMapView? {
                    if let map = view as? MKMapView { return map }
                    return view.subviews.lazy.compactMap(find).first
                }
                guard let map = try model.window?.contentView.flatMap(find) else {
                    throw Problem(text: "no map: is a file open?")
                }
                return map
            }
        }

        private static func run(_ line: String) throws -> [String: Any] {
            let words = line.split(separator: " ").map(String.init)
            func number(_ index: Int) throws -> Double {
                guard words.indices.contains(index), let value = Double(words[index]) else {
                    throw Problem(text: "a number is missing: \(line)")
                }
                return value
            }
            func word(_ index: Int) throws -> String {
                guard words.indices.contains(index) else { throw Problem(text: "a word is missing: \(line)") }
                return words[index]
            }
            switch words.first ?? "" {
            case "help": return ["commands": commands]
            case "state": return try state()
            case "timings": return try model.calculationTimings()
            case "open":
                let path = String(line.dropFirst(5))
                guard FileManager.default.fileExists(atPath: path) else { throw Problem(text: "no file at \(path)") }
                try model.open(url: URL(fileURLWithPath: path))
            case "zoom": try model.setZoom(try number(1)...max(try number(1), try number(2)))
            case "whole": try model.showWholeTrack()
            case "map":
                let map = try map
                let shown = map.visibleMapRect
                switch try word(1) {
                case "pan":
                    map.setVisibleMapRect(
                        shown.offsetBy(dx: try number(2) * shown.width, dy: try number(3) * shown.height),
                        animated: false)
                case "zoom": zoom(map, by: try number(2), animated: false)
                case "center":
                    // MapKit fits the rectangle inside the safe area. On tile maps the map view
                    // extends 512 points beyond the visible container on each side.
                    let size = (map.superview as? MapContainer)?.bounds.size ?? map.bounds.size
                    guard size.width > 0, size.height > 0 else { throw Problem(text: "the map has no size yet") }
                    let scale = MKMapSize.world.width / (256 * pow(2, try number(4)))
                    let width = size.width * scale
                    let height = size.height * scale
                    let middle = MKMapPoint(CLLocationCoordinate2D(latitude: try number(2), longitude: try number(3)))
                    map.setVisibleMapRect(
                        MKMapRect(x: middle.x - width / 2, y: middle.y - height / 2, width: width, height: height),
                        animated: false)
                case "pitch":
                    guard let camera = map.camera.copy() as? MKMapCamera else { throw Problem(text: "no camera") }
                    camera.pitch = try number(2)
                    map.camera = camera
                case "zoomtest": zoomTest(step: 0)
                default: throw Problem(text: "unknown: \(line)")
                }
            case "set":
                let key = try word(1)
                let text = words.dropFirst(2).joined(separator: " ")
                if let value = Bool(text) {
                    UserDefaults.standard.set(value, forKey: key)
                } else if let value = Int(text) {
                    UserDefaults.standard.set(value, forKey: key)
                } else if let value = Double(text) {
                    UserDefaults.standard.set(value, forKey: key)
                } else {
                    UserDefaults.standard.set(text, forKey: key)
                }
            case "end":
                let model = try model
                guard try word(1) == "edit" else { throw Problem(text: "unknown: \(line)") }
                switch try word(2) {
                case "start": model.editingEnd = .start
                case "finish": model.editingEnd = .finish
                case "none": model.editingEnd = nil
                default: throw Problem(text: "start, finish or none")
                }
            case "notes":
                let model = try model
                guard try word(1) == "set" else { throw Problem(text: "set") }
                let text = String(line.dropFirst(9)).trimmingCharacters(in: .whitespaces)
                model.setNotes(text.replacingOccurrences(of: "\\n", with: "\n"))
            case "waypoint":
                let model = try model
                guard let track = model.track else { throw Problem(text: "no file open") }
                let what = try word(1)
                if what == "add" {
                    guard let kind = WaypointKind(rawValue: try word(3)) else {
                        throw Problem(text: "kinds: \(WaypointKind.allCases.map(\.rawValue).joined(separator: " "))")
                    }
                    let distance = try number(2)
                    model.addWaypoint(at: track.coordinate(at: distance), kind: kind, distance: distance)
                    break
                }
                let id = Int(try number(2))
                guard model.waypoints.contains(where: { $0.id == id }) else { throw Problem(text: "no waypoint \(id)") }
                switch what {
                case "move": model.moveWaypoint(id, toDistance: try number(3))
                case "pass":
                    guard let waypoint = model.waypoints.first(where: { $0.id == id }) else { break }
                    let visits = GPXLoader.visits(to: waypoint.coordinate, along: track.points)
                    guard let pass = Int(try word(3)), pass > 0, pass <= visits.count else {
                        throw Problem(text: "expected a pass from 1 to \(visits.count)")
                    }
                    model.choosePass(visits[pass - 1], for: id)
                case "delete": model.deleteWaypoint(id)
                case "hide": model.setHidden(true) { $0.id == id }
                case "show": model.setHidden(false) { $0.id == id }
                case "mark": model.mark(waypoint: id)
                case "edit": model.edit(waypoint: id)
                default: throw Problem(text: "unknown: \(line)")
                }
            case "hover":
                let model = try model
                let target = try word(2)
                switch try word(1) {
                case "profile": model.hoverIndex = Int(target)
                case "climb":
                    if target == "none" {
                        model.hoveredClimb = nil
                    } else {
                        model.hover(climb: target, inside: true)
                    }
                case "stage":
                    // The row of the table of stages, counted from 1, as the mouse on it does.
                    for stage in model.stages {
                        if let id = stage.waypoint?.id { model.hover(waypoint: id, from: .stages, inside: false) }
                    }
                    model.hoveredStage = nil
                    guard target != "none" else { break }
                    guard let row = Int(target), model.stages.indices.contains(row - 1) else {
                        throw Problem(text: "no stage \(target): there are \(model.stages.count)")
                    }
                    let stage = model.stages[row - 1]
                    model.hoveredStage = stage.range
                    if let id = stage.waypoint?.id { model.hover(waypoint: id, from: .stages, inside: true) }
                case "waypoint":
                    // Its row in the side panel's list, or its symbol above the profile.
                    guard target != "none" else {
                        model.clearHoveredWaypoint()
                        break
                    }
                    guard let id = Int(target), model.waypoints.contains(where: { $0.id == id }) else {
                        throw Problem(text: "no waypoint \(target)")
                    }
                    let place = words.count > 3 ? words[3] : "list"
                    guard place == "list" || place == "profile" else { throw Problem(text: "list or profile: \(line)") }
                    model.hover(waypoint: id, from: place == "list" ? .list : .profile, inside: true)
                default: throw Problem(text: "unknown: \(line)")
                }
            case "climb":
                let model = try model
                let key = try word(1)
                guard let climb = (model.climbs + model.descents).first(where: { $0.key == key }) else {
                    throw Problem(text: "no climb \(key)")
                }
                if words.count > 2, words[2] == "click" { model.clicked(climb: climb) } else { model.zoom(to: climb) }
            case "rename":
                let name = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                if name.isEmpty { try model.askForName() } else { try model.rename(to: name) }
            case "surface":
                let model = try model
                switch try word(1) {
                case "remove": model.removeSurface()
                case "on": model.showSurface(true)
                case "off": model.showSurface(false)
                default: throw Problem(text: "surface remove|on|off")
                }
            case "undo": try model.undo()
            case "redo": try model.redo()
            case "save": try model.saveNow()
            case "routeplan": return ["markdown": try model.routePlan?.markdown ?? ""]
            case "click":
                let count = words.count > 3 ? Int(try number(3)) : 1
                for click in 1...max(1, count) {
                    try post(.leftMouseDown, x: try number(1), y: try number(2), clicks: click)
                    try post(.leftMouseUp, x: try number(1), y: try number(2), clicks: click)
                }
            case "drag":
                let (fromX, fromY, toX, toY) = (try number(1), try number(2), try number(3), try number(4))
                try post(.leftMouseDown, x: fromX, y: fromY)
                for step in 1...10 {
                    let share = Double(step) / 10
                    try post(.leftMouseDragged, x: fromX + (toX - fromX) * share, y: fromY + (toY - fromY) * share)
                }
                try post(.leftMouseUp, x: toX, y: toY)
            case "scroll": try scroll(x: try number(1), y: try number(2), dx: try number(3), dy: try number(4))
            case "window":
                guard let window = try model.window else { throw Problem(text: "no window yet") }
                if try word(1) == "loose" {
                    // A window with another one tied to it cannot be photographed while it is
                    // on a desktop that is not shown; nor can the one tied to it.
                    for child in window.childWindows ?? [] { window.removeChildWindow(child) }
                    break
                }
                if try word(1) == "front" {
                    window.orderFrontRegardless()
                    break
                }
                guard try word(1) == "size" else { throw Problem(text: "unknown: \(line)") }
                // At the top left of the screen, clear of the menu bar and the Dock, where there is room.
                let size = NSSize(width: try number(2), height: try number(3))
                let room = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
                window.setFrame(
                    NSRect(origin: NSPoint(x: room.minX, y: room.maxY - size.height), size: size), display: true)
            case "appearance":
                switch try word(1) {
                case "light": NSApp.appearance = NSAppearance(named: .aqua)
                case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
                case "system": NSApp.appearance = nil
                default: throw Problem(text: "appearance light|dark|system")
                }
            case "supply":
                if try word(1) == "place" {
                    let map = try map
                    let name = words.dropFirst(2).joined(separator: " ")
                    guard let coordinator = map.delegate as? TrackMapView.Coordinator,
                        let view = map.annotations.compactMap({ $0 as? SupplyAnnotation })
                            .filter({ $0.place.title == name }).compactMap({ map.view(for: $0) })
                            .first(where: { map.visibleRect.intersects($0.convert($0.bounds, to: map)) })
                    else { throw Problem(text: "no visible suggestion named \(name)") }
                    coordinator.toggleSupply(view)
                    break
                }
                if try word(1) == "add" {
                    guard let coordinator = try map.delegate as? TrackMapView.Coordinator,
                        let stack = coordinator.supplyPopover?.contentViewController?.view as? NSStackView,
                        let buttons = stack.arrangedSubviews.last as? NSStackView,
                        let add = buttons.arrangedSubviews.last as? NSButton, add.title == L("Add Waypoint")
                    else { throw Problem(text: "no Add Waypoint button") }
                    add.performClick(nil)
                    break
                }
                if try word(1) == "more" {
                    try model.showMoreSupply = try word(2) == "on"
                    break
                }
                guard try word(1) == "panel" else { throw Problem(text: "unknown: \(line)") }
                try model.showSupplyPanel = try word(2) == "on"
            case "device":
                if words.count > 1 {
                    switch try word(1) {
                    case "karoo": try model.chooseDevice(.hammerheadKaroo)
                    case "generic": try model.chooseDevice(.generic)
                    case "garmin": try model.chooseDevice(.garminEdge1050)
                    case "companion": try model.showCompanion(words.count < 3 || words[2] == "on")
                    case "click":
                        guard let panel = try model.deviceWindow else { throw Problem(text: "no export window") }
                        try post(.leftMouseDown, x: number(2), y: number(3), in: panel)
                        try post(.leftMouseUp, x: number(2), y: number(3), in: panel)
                    case "hidden": try model.includeHidden(try word(2) == "on")
                    case "export":
                        let path = String(line.dropFirst("device export".count)).trimmingCharacters(in: .whitespaces)
                        try model.export(to: URL(fileURLWithPath: path))
                    default: throw Problem(text: "unknown: \(line)")
                    }
                }
                try model.showDeviceTable()
            case "sport":
                guard let sport = Sport(rawValue: try word(1)) else {
                    throw Problem(text: "sports: \(Sport.allCases.map(\.rawValue).joined(separator: " "))")
                }
                try model.fileSettings.sport = sport
            case "scene": return ["lines": try scene()]
            case "windows":
                let windows = try shownWindows()
                // Where the file's window is on the screen, as `screencapture -R` wants it:
                // from the top left corner of the first screen.
                let frame = windows[0].frame
                let top = (NSScreen.screens.first?.frame.maxY ?? frame.maxY) - frame.maxY
                return [
                    "numbers": windows.map { String($0.windowNumber) }.joined(separator: " "),
                    "rect": [frame.minX, top, frame.width, frame.height].map { String(Int($0.rounded())) }
                        .joined(separator: ","),
                    "active": NSApp.isActive,
                ]
            case "compose": try compose(words: Array(words.dropFirst()))
            case "mask": try mask(screen: try word(1), window: try word(2), out: try word(3))
            case "close": try model.closeFile()
            case "replace": try model.replaceTrack(with: URL(fileURLWithPath: String(line.dropFirst(8))))
            case "update":
                let data = try Data(contentsOf: URL(fileURLWithPath: word(1)))
                let release = AppRelease(version: "1.1", minimumMacOS: "14.0", reader: 2, writer: 2)
                let panel = AppUpdates.shared.show(release, readOnly: words.last == "read-only", notes: data)
                return ["number": panel.windowNumber]
            case "about":
                let before = Set(NSApp.windows.map(\.windowNumber))
                Credits.showAbout()
                guard let panel = NSApp.windows.first(where: { $0.isVisible && !before.contains($0.windowNumber) })
                else { throw Problem(text: "no About window") }
                return ["number": panel.windowNumber]
            case "settings":
                let tab = try word(1)
                guard let choice = SettingsView.Tab(rawValue: tab) else { throw Problem(text: "no such tab: \(tab)") }
                guard SettingsView.open(choice) else { throw Problem(text: "no Settings in the menu") }
                let window = NSApp.windows.first {
                    $0.isVisible && ($0.identifier?.rawValue.contains("Settings") ?? false)
                }
                return ["number": window?.windowNumber ?? 0]
            case "toolbar":
                guard let window = try model.window, let toolbar = window.toolbar else {
                    throw Problem(text: "no toolbar")
                }
                switch words.count > 1 ? words[1] : "" {
                case "insert":
                    toolbar.insertItem(withItemIdentifier: .init(try word(2)), at: Int(try number(3)))
                case "remove": toolbar.removeItem(at: Int(try number(2)))
                case "customize": toolbar.runCustomizationPalette(nil)
                case "done":
                    func buttons(_ view: NSView) -> [NSButton] {
                        (view as? NSButton).map { [$0] } ?? [] + view.subviews.flatMap(buttons)
                    }
                    let sheets = window.sheets
                    let all = sheets.flatMap { $0.contentView.map(buttons) ?? [] }
                    guard let done = sheets.first?.defaultButtonCell?.controlView as? NSButton ?? all.last else {
                        throw Problem(text: "no Done: \(sheets.count) sheets, buttons \(all.map(\.title))")
                    }
                    done.performClick(nil)
                default: break
                }
                let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
                return [
                    "identifier": toolbar.identifier,
                    "delegate": toolbar.delegate.map { String(describing: type(of: $0)) } ?? "none",
                    "items": toolbar.items.map(\.itemIdentifier.rawValue),
                    "visible": (toolbar.visibleItems ?? []).map(\.itemIdentifier.rawValue),
                    "allowed": toolbar.delegate?.toolbarAllowedItemIdentifiers?(toolbar).map(\.rawValue) ?? [],
                    "default": toolbar.delegate?.toolbarDefaultItemIdentifiers?(toolbar).map(\.rawValue) ?? [],
                    "customizable": toolbar.allowsUserCustomization, "autosaves": toolbar.autosavesConfiguration,
                    "running": toolbar.customizationPaletteIsRunning,
                    "sheets": window.sheets.map { String(describing: type(of: $0)) },
                    "saved": domain.filter { $0.key.localizedCaseInsensitiveContains("toolbar") }.mapValues {
                        String(describing: $0)
                    },
                ]
            case "shortcuts":
                func keys(_ item: NSMenuItem) -> String {
                    guard !item.keyEquivalent.isEmpty else { return "" }
                    let marks: [(NSEvent.ModifierFlags, String)] = [
                        (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘"),
                    ]
                    let held = marks.filter { item.keyEquivalentModifierMask.contains($0.0) }.map(\.1)
                    return held.joined() + item.keyEquivalent.uppercased()
                }
                func entries(_ menu: NSMenu) -> [[String: String]] {
                    menu.items.flatMap { item -> [[String: String]] in
                        let own = ["menu": menu.title, "title": item.title, "keys": keys(item)]
                        let include = !item.keyEquivalent.isEmpty || (words.last == "all" && !item.isSeparatorItem)
                        return (include ? [own] : []) + (item.submenu.map(entries) ?? [])
                    }
                }
                return ["shortcuts": entries(NSApp.mainMenu ?? NSMenu())]
            case "quit":
                // Without the question about unsaved changes, which nobody would answer.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { exit(0) }
            default: throw Problem(text: "unknown: \(line); try help")
            }
            return [:]
        }

        // MARK: What the app shows

        private static func state() throws -> [String: Any] {
            let model = try model
            var state: [String: Any] = [
                "unsaved": model.hasUnsavedChanges, "climbs": model.climbs.count, "descents": model.descents.count,
                "supply": model.shownSupply.count,
                "waypoints": model.waypoints.map { waypoint -> [String: Any] in
                    var told: [String: Any] = [
                        "id": waypoint.id, "name": waypoint.name, "kind": waypoint.kind.rawValue,
                        "hidden": waypoint.hidden,
                    ]
                    told["metres"] = waypoint.distance.map { ($0 * 10).rounded() / 10 }
                    told["stop"] = waypoint.stop
                    told["cutoff"] = waypoint.cutoff.map { GPXWriter.text(for: $0) }
                    return told
                },
            ]
            // What is still being fetched or worked out: a picture taken meanwhile shows it half done.
            var busy: [String] = []
            if case .loading = model.surfaceState { busy.append("surface") }
            if case .loading = model.supplyState { busy.append("supply") }
            if case .loading = model.elevationState { busy.append("elevation") }
            state["busy"] = busy
            state["surface"] =
                [
                    "label": model.surfaceControlTitle, "shown": model.showsSurface,
                    "spans": model.surfaceSpans.count, "canRemove": model.canRemoveSurface,
                ] as [String: Any]
            state["file"] = model.fileURL?.path
            state["error"] = model.errorMessage
            state["notice"] = model.notice?.text
            state["undo"] = model.undoName
            state["redo"] = model.redoName
            state["editing"] = model.editingWaypoint
            state["editingEnd"] = model.editingEnd.map { $0 == .start ? "start" : "finish" }
            state["notes"] = model.notes
            state["marked"] = model.markedWaypoint
            state["hoveredWaypoint"] = model.hoveredWaypoint
            state["hoveredClimb"] = model.hoveredClimb
            state["hoverIndex"] = model.hoverIndex
            state["section"] = model.selectedSection
            state["zoom"] = model.zoom.map { [$0.lowerBound, $0.upperBound] }
            if let track = model.track {
                state["track"] = [
                    "name": model.trackName, "metres": track.totalDistance.rounded(), "points": track.points.count,
                    "ascent": track.ascent.rounded(),
                ]
            }
            state["sport"] = model.fileSettings.sport.rawValue
            if let moving = model.estimate?.movingTime { state["movingSeconds"] = moving.rounded() }
            if let window = model.window {
                state["window"] = [
                    "number": window.windowNumber,
                    "frame": [window.frame.minX, window.frame.minY, window.frame.width, window.frame.height],
                    // MapKit draws neither map nor track while the window is wholly covered.
                    "visible": window.occlusionState.contains(.visible),
                ]
            }
            if let map = try? map {
                func name(_ object: AnyObject) -> String { String(describing: type(of: object)) }
                let shown = map.annotations.filter { map.view(for: $0).map { !$0.isHidden } ?? false }
                let region = map.region
                state["map"] = [
                    "center": [region.center.latitude, region.center.longitude],
                    "span": [region.span.latitudeDelta, region.span.longitudeDelta],
                    "pitch": map.camera.pitch, "pitchEnabled": map.isPitchEnabled,
                    "altitude": map.camera.centerCoordinateDistance.rounded(),
                    "annotations": Dictionary(grouping: map.annotations.map(name)) { $0 }.mapValues(\.count),
                    "annotationsShown": Dictionary(grouping: shown.map(name)) { $0 }.mapValues(\.count),
                    "overlays": map.overlays.count,
                ]
                if let level = (map.superview as? MapContainer)?.level, var held = state["map"] as? [String: Any] {
                    held["level"] = (level * 1000).rounded() / 1000
                    held["tiles"] = (map.delegate as? TrackMapView.Coordinator)?.tileLevel
                    state["map"] = held
                }
            }
            return state
        }

        // MARK: A scene

        /// What the app shows now, as the commands that bring it there again from a fresh
        /// start with the same file: for a picture that was set up by hand and is to be taken
        /// again and again (Screenshots/scenes.txt). The settings first, since they decide how
        /// much room the map has; the part of the map last, since zooming the profile moves it.
        private static func scene() throws -> [String] {
            let model = try model
            var lines: [String] = []
            if let frame = model.window?.frame {
                lines.append("window size \(Int(frame.width.rounded())) \(Int(frame.height.rounded()))")
            }
            // Every start of the test app is one with no settings: what is there was set since.
            let settings = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain) ?? [:]
            for (key, value) in settings.sorted(by: { $0.key < $1.key }) {
                // What the system keeps there, and what is about files, not about what is shown.
                if key.hasPrefix("NS") || key.hasPrefix("Apple") || key.hasPrefix("com.apple") { continue }
                if ["recentFiles", "trackTimeZones"].contains(key) { continue }
                // The sport and its numbers come with the file.
                let onFoot = [Sport.hiking, .running].flatMap {
                    [
                        FootSettings.paceKey($0), FootSettings.climbRateKey($0), FootSettings.pauseKey($0),
                        FootSettings.fatigueKey($0),
                    ]
                }
                if ([
                    Sport.key, RideSettings.powerKey, RideSettings.massKey, RideSettings.bikeKey,
                    RideSettings.maxSpeedKey, RideSettings.pauseKey, RideSettings.fatigueKey,
                ] + onFoot).contains(key) {
                    continue
                }
                switch value {
                case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID():
                    lines.append("set \(key) \(number.boolValue)")
                case let number as NSNumber: lines.append("set \(key) \(number)")
                case let text as String where !text.contains("\n"): lines.append("set \(key) \(text)")
                default: lines.append("# not taken along, `set` cannot write it: \(key)")
                }
            }
            if let section = model.selectedSection {
                lines.append("climb \(section)")
            } else if let zoom = model.zoom {
                lines.append("zoom \(Int(zoom.lowerBound.rounded())) \(Int(zoom.upperBound.rounded()))")
            }
            if let id = model.editingWaypoint {
                lines.append("waypoint edit \(id)")
            } else if let id = model.markedWaypoint {
                lines.append("waypoint mark \(id)")
            }
            if model.showSupplyPanel { lines.append("supply panel on") }
            // What the mouse is on, if it is on something that is set off for it.
            if let range = model.hoveredStage, let row = model.stages.firstIndex(where: { $0.range == range }) {
                lines.append("hover stage \(row + 1)")
            } else if let id = model.hoveredWaypoint, model.hoveredWaypointPlace != .map,
                model.hoveredWaypointPlace != .stages
            {
                lines.append("hover waypoint \(id) \(model.hoveredWaypointPlace == .profile ? "profile" : "list")")
            } else if let key = model.hoveredClimb {
                lines.append("hover climb \(key)")
            } else if let index = model.hoverIndex {
                lines.append("hover profile \(index)")
            }
            if let map = try? map, let level = (map.superview as? MapContainer)?.level {
                let rect = map.visibleMapRect
                let middle = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
                // The map first follows the settings and the zoom, on its own time.
                lines.append("wait 1")
                lines.append(String(format: "map center %.5f %.5f %.3f", middle.latitude, middle.longitude, level))
            }
            return lines
        }

        // MARK: Windows

        /// The windows there are to see: the file's first, then what is open over it (a
        /// popover, the device's table, About).
        private static func shownWindows() throws -> [NSWindow] {
            guard let main = try model.window else { throw Problem(text: "no window yet") }
            let others = NSApp.windows.filter {
                $0 !== main && $0.isVisible && $0.alphaValue > 0 && $0.frame.width > 1 && $0.frame.height > 1
            }
            return [main] + others
        }

        /// Puts pictures of several windows, each taken alone, into one: every window where
        /// it is on the screen, the later ones over the earlier ones.
        private static func compose(words: [String]) throws {
            guard let out = words.first, words.count > 1 else {
                throw Problem(text: "compose <out.png> <number>=<png> …")
            }
            var parts: [(frame: NSRect, image: NSBitmapImageRep)] = []
            for word in words.dropFirst() {
                let pair = word.split(separator: "=", maxSplits: 1).map(String.init)
                guard pair.count == 2, let number = Int(pair[0]),
                    let window = NSApp.windows.first(where: { $0.windowNumber == number })
                else { throw Problem(text: "no window for \(word)") }
                guard let data = FileManager.default.contents(atPath: pair[1]), let image = NSBitmapImageRep(data: data)
                else { throw Problem(text: "no picture at \(pair[1])") }
                parts.append((window.frame, image))
            }
            let all = parts.dropFirst().reduce(parts[0].frame) { $0.union($1.frame) }
            // Pixels for each point, as the first picture has them.
            let scale = CGFloat(parts[0].image.pixelsWide) / parts[0].frame.width
            guard
                let whole = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: Int((all.width * scale).rounded()),
                    pixelsHigh: Int((all.height * scale).rounded()), bitsPerSample: 8, samplesPerPixel: 4,
                    hasAlpha: true,
                    isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                let context = NSGraphicsContext(bitmapImageRep: whole)
            else { throw Problem(text: "no picture of \(all.size)") }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            for part in parts {
                let place = NSRect(
                    x: (part.frame.minX - all.minX) * scale, y: (part.frame.minY - all.minY) * scale,
                    width: part.frame.width * scale, height: part.frame.height * scale)
                part.image.draw(
                    in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
            }
            NSGraphicsContext.restoreGraphicsState()
            guard let data = whole.representation(using: .png, properties: [:]),
                FileManager.default.createFile(atPath: out, contents: data)
            else { throw Problem(text: "could not write \(out)") }
        }

        /// A picture of the screen where the window is has what no picture of the window alone
        /// has: the glass of a popover, with what lies behind it showing through. But it also
        /// has what is behind the window's round corners. The picture of the window alone
        /// knows its shape: that shape is cut out of the picture of the screen.
        private static func mask(screen: String, window: String, out: String) throws {
            func picture(_ path: String) throws -> NSBitmapImageRep {
                guard let data = FileManager.default.contents(atPath: path), let image = NSBitmapImageRep(data: data)
                else { throw Problem(text: "no picture at \(path)") }
                return image
            }
            let (seen, shape) = (try picture(screen), try picture(window))
            guard seen.pixelsWide == shape.pixelsWide, seen.pixelsHigh == shape.pixelsHigh else {
                throw Problem(
                    text: "the pictures differ in size: \(seen.pixelsWide)×\(seen.pixelsHigh) of the screen, "
                        + "\(shape.pixelsWide)×\(shape.pixelsHigh) of the window. Does something reach beyond the window?"
                )
            }
            guard
                let whole = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: seen.pixelsWide, pixelsHigh: seen.pixelsHigh, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                    bitsPerPixel: 0),
                let context = NSGraphicsContext(bitmapImageRep: whole)
            else { throw Problem(text: "no picture") }
            let all = NSRect(x: 0, y: 0, width: seen.pixelsWide, height: seen.pixelsHigh)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            seen.draw(in: all, from: .zero, operation: .copy, fraction: 1, respectFlipped: false, hints: nil)
            shape.draw(in: all, from: .zero, operation: .destinationIn, fraction: 1, respectFlipped: false, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            guard let data = whole.representation(using: .png, properties: [:]),
                FileManager.default.createFile(atPath: out, contents: data)
            else { throw Problem(text: "could not write \(out)") }
        }

        // MARK: The map

        private static func zoom(_ map: MKMapView, by factor: Double, animated: Bool) {
            let rect = map.visibleMapRect
            let width = rect.size.width * factor
            let height = rect.size.height * factor
            map.setVisibleMapRect(
                MKMapRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height),
                animated: animated)
        }

        /// For measuring how smoothly the map draws: it zooms in and out by itself, and
        /// `sample <pid>` shows meanwhile where the time goes.
        private static func zoomTest(step: Int) {
            guard let map = try? map, step < 10 else { return }
            zoom(map, by: step % 2 == 0 ? 0.35 : 1 / 0.35, animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { zoomTest(step: step + 1) }
        }

        // MARK: Mouse

        /// A place in the window, given from its top left corner, as AppKit wants it.
        private static func place(x: Double, y: Double, in target: NSWindow? = nil) throws -> (
            window: NSWindow, point: NSPoint
        ) {
            guard let window = try target ?? model.window else { throw Problem(text: "no window yet") }
            return (window, NSPoint(x: x, y: window.frame.height - y))
        }

        /// Puts a mouse event into the app's own queue: the mouse itself stays where it is, and
        /// so does every other program.
        private static func post(
            _ type: NSEvent.EventType, x: Double, y: Double, clicks: Int = 1, in target: NSWindow? = nil
        ) throws {
            let (window, point) = try place(x: x, y: y, in: target)
            guard
                let event = NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)
            else { throw Problem(text: "no event") }
            NSApp.postEvent(event, atStart: false)
        }

        /// A turn of the scroll wheel, handed to the view at that place.
        private static func scroll(x: Double, y: Double, dx: Double, dy: Double) throws {
            let (window, point) = try place(x: x, y: y)
            guard let view = window.contentView?.superview?.hitTest(point) ?? window.contentView?.hitTest(point),
                let made = CGEvent(
                    scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(dy), wheel2: Int32(dx),
                    wheel3: 0)
            else { throw Problem(text: "no view at \(x) \(y)") }
            let onScreen = window.convertPoint(toScreen: point)
            made.location = CGPoint(x: onScreen.x, y: (NSScreen.screens.first?.frame.height ?? 0) - onScreen.y)
            guard let event = NSEvent(cgEvent: made) else { throw Problem(text: "no event") }
            view.scrollWheel(with: event)
        }
    }
#endif
