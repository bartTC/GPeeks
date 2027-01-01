import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct SettingsViewTests {
        /// The settings window opens on the tab it was left on. A name that is no tab, such as the
        /// "waypoints" a released version stored, opens General and not an empty window.
        @Test func aStoredTabThatIsNoTabOpensGeneral() {
            #expect(SettingsView.Tab.named("display") == .display)
            #expect(SettingsView.Tab.named("supply") == .supply)
            #expect(SettingsView.Tab.named("storage") == .storage)
            #expect(SettingsView.Tab.named("agents") == .agents)
            #expect(SettingsView.Tab.named("waypoints") == .general)
            #expect(SettingsView.Tab.named("") == .general)
        }
    }
}
