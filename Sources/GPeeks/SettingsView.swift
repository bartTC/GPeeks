import SwiftUI

/// The app's settings window, in tabs. What is set here holds for every file; the settings of
/// one file are in SpeedPanel and in the file itself.
struct SettingsView: View {
    /// The tab that is shown, and shown again the next time.
    static let tabKey = "settingsTab"
    enum Tab: String, CaseIterable {
        case general, display, supply, storage, agents

        /// The tab a stored name opens. Released versions stored "waypoints", which is no tab of
        /// this window: such a name opens General.
        static func named(_ name: String) -> Tab { Tab(rawValue: name) ?? .general }
    }

    /// The toolbar popover has a separate hosting controller outside the app's Settings scene.
    @discardableResult
    static func open(_ tab: Tab) -> Bool {
        UserDefaults.standard.set(tab.rawValue, forKey: tabKey)
        guard let item = NSApp.mainMenu?.items.first?.submenu?.items.first(where: { $0.keyEquivalent == "," }),
            let action = item.action
        else { return false }
        return NSApp.sendAction(action, to: item.target, from: item)
    }

    @AppStorage(SupplySettings.pinsKey) private var pins = SupplySettings.defaultPins
    @AppStorage(SettingsView.tabKey) private var tab = Tab.general.rawValue
    @AppStorage(TileCache.limitKey) private var limitMB = TileCache.defaultLimitMB
    @AppStorage(ViewerModel.autosaveKey) private var autosave = false
    @AppStorage(ViewerModel.autoreloadKey) private var autoreload = false
    @AppStorage(UpdateCheck.automaticKey) private var automaticUpdates = true
    @AppStorage(AgentAccess.key) private var agentAccess = false
    @AppStorage(ElevationPanel.nightShadeKey) private var nightShade = ElevationPanel.defaultNightShade
    @AppStorage(ViewerModel.lineWidthKey) private var lineWidth = ViewerModel.defaultLineWidth
    @AppStorage(GPXLoader.offTrackKey) private var offTrack = GPXLoader.defaultOffTrack
    @AppStorage(Units.key) private var units = Units.current.rawValue
    @ObservedObject private var cache = TileCache.shared
    @ObservedObject private var surface = SurfaceStore.shared
    @ObservedObject private var defaultApp = DefaultApp.shared

    private static let limits = [250, 500, 1024, 2048, 5120]

    /// The height of every slider, in whole points. A slider's own height is 19.5 points without
    /// tick marks and 21 with them. A tab whose height ends on half a point is taller than its
    /// window, whose height is in whole points, and then shows a scroll bar.
    private static let sliderHeight: CGFloat = 21

    /// The icon of an app at the size of a menu item: a menu shows an image at the size it has.
    private static func icon(of app: URL) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: app.path)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }

    var body: some View {
        TabView(selection: Binding(get: { Tab.named(tab).rawValue }, set: { tab = $0 })) {
            Form {
                Section {
                    if !defaultApp.choices.isEmpty {
                        Picker(
                            "Default app for GPX files",
                            selection: Binding(get: { defaultApp.current ?? "" }, set: { defaultApp.choose($0) })
                        ) {
                            ForEach(defaultApp.choices) { choice in
                                Label {
                                    Text(choice.name)
                                } icon: {
                                    Image(nsImage: Self.icon(of: choice.url))
                                }
                                .tag(choice.id)
                            }
                        }
                    }
                    Toggle("Automatically check for updates", isOn: $automaticUpdates)
                }
                Section {
                    Toggle("Save all changes to the GPX file immediately", isOn: $autosave)
                    Toggle("Reload the file without asking when another program changes it", isOn: $autoreload)
                } header: {
                    Text("Saving")
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("General", systemImage: "gearshape") }
            .tag(Tab.general.rawValue)
            Form {
                Section {
                    Picker("Units", selection: $units) {
                        ForEach(Units.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .help("How distances, heights and speeds are shown. Weights stay in kilograms.")
                }
                Section {
                    Slider(value: $lineWidth, in: 2...9, step: 0.5) {
                        Text("Width of the track")
                    } minimumValueLabel: {
                        Image(systemName: "line.diagonal").imageScale(.small)
                    } maximumValueLabel: {
                        Image(systemName: "line.diagonal").imageScale(.large)
                    }
                    .frame(height: Self.sliderHeight)
                } header: {
                    Text("Map")
                }
                Section {
                    Slider(value: $nightShade, in: 0.05...0.8) {
                        Text("Shading of the night")
                    } minimumValueLabel: {
                        Image(systemName: "sun.max")
                    } maximumValueLabel: {
                        Image(systemName: "moon.fill")
                    }
                    .frame(height: Self.sliderHeight)
                } header: {
                    Text("Elevation profile")
                }
                Section {
                    Picker("Off the track beyond", selection: $offTrack) {
                        ForEach(GPXLoader.offTrackChoices, id: \.self) { metres in
                            Text(
                                metres < 1000
                                    ? Format.metres(metres)
                                    : Format.km(metres, digits: units == Units.metric.rawValue ? 0 : 1)
                            ).tag(metres)
                        }
                    }
                    .help(
                        "A waypoint further from the track than this has no kilometre and no times, and is not shown in the elevation profile."
                    )
                } header: {
                    Text("Waypoints")
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Display", systemImage: "paintbrush") }
            .tag(Tab.display.rawValue)
            VStack(alignment: .leading, spacing: 0) {
                Text("Always show in the supply panel")
                    .padding([.top, .horizontal], 20)
                Form {
                    Section {
                        SupplyCategoryGrid(categories: [.water, .shop, .food], selection: $pins)
                    } header: {
                        Text("Food and water")
                    }
                    Section {
                        SupplyCategoryGrid(categories: [.lodging, .hut, .camping, .caravan], selection: $pins)
                    } header: {
                        Text("Overnight stays")
                    }
                    Section {
                        SupplyCategoryGrid(categories: [.fuel, .toilet, .shelter], selection: $pins)
                    } header: {
                        Text("Facilities")
                    }
                }
                .formStyle(.grouped)
                Button("Restore Defaults") { pins = SupplySettings.defaultPins }
                    .padding([.horizontal, .bottom], 20)
            }
            .tabItem { Label("Supply", systemImage: "cart") }
            .tag(Tab.supply.rawValue)
            Form {
                Section {
                    Picker("Maximum size", selection: $limitMB) {
                        ForEach(Self.limits, id: \.self) { megabytes in
                            Text(verbatim: megabytes < 1024 ? "\(megabytes) MB" : "\(megabytes / 1024) GB").tag(
                                megabytes)
                        }
                    }
                    LabeledContent("Used") {
                        Text(usage).monospacedDigit()
                    }
                    LabeledContent("Delete stored tiles") {
                        Button("Clear Cache") { cache.clear() }
                            .disabled(cache.tileCount == 0)
                    }
                } header: {
                    Text("Tile cache")
                }
                Section {
                    LabeledContent("Used") {
                        Text(
                            ByteCountFormatter.string(fromByteCount: surface.usedBytes, countStyle: .file) + " · "
                                + String(format: L("%d regions"), surface.regionCount)
                        ).monospacedDigit()
                    }
                    LabeledContent("Delete map data for the surface") {
                        Button("Delete") { surface.clear() }
                            .disabled(surface.usedBytes == 0)
                    }
                } header: {
                    Text("Surface cache")
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Storage", systemImage: "internaldrive") }
            .tag(Tab.storage.rawValue)
            Form {
                Section {
                    Toggle(isOn: $agentAccess) {
                        Text("Enable MCP server")
                        // The second line is small, under the first.
                        Text("AI agents such as Claude can read and change the open routes")
                    }
                } header: {
                    Text("MCP server")
                }
                Section {
                    LabeledContent {
                        Button("Add to Claude Desktop…") { AgentSetup.addToClaudeDesktop() }
                    } label: {
                        Text(verbatim: "Claude Desktop")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("By hand, for any AI agent: add this to the MCP servers in its configuration.")
                        Text(verbatim: AgentSetup.configuration(executable: AgentSetup.executable))
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Copy") { AgentSetup.copyConfiguration() }
                    }
                } header: {
                    Text("Connect an AI agent")
                }
                Section {
                    Text(
                        "The GPeeks skill tells an AI agent how GPeeks keeps a route in its GPX file, to change it while GPeeks is closed."
                    )
                    if let page = URL(string: Services.skillPage) { Link("Get the skill", destination: page) }
                } header: {
                    Text("Skill")
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("AI Integration", systemImage: "sparkles") }
            .tag(Tab.agents.rawValue)
        }
        .onAppear { surface.refresh() }
        .onAppear { defaultApp.refresh() }
        // The Finder's Get Info window changes the same choice while the settings are open.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            defaultApp.refresh()
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { cache.prune() }
        .onChange(of: limitMB) { cache.prune() }
    }

    private var usage: String {
        let size = ByteCountFormatter.string(fromByteCount: cache.usedBytes, countStyle: .file)
        return size + " · " + String(format: L("%@ tiles"), cache.tileCount.formatted())
    }
}
