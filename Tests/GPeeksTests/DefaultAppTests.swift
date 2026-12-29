import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The app that opens GPX files, as Settings › General offers it. A Mac of its own stands in
    /// for macOS: three apps, two of them copies of GPeeks.
    @MainActor @Suite struct DefaultAppTests {
        /// What macOS is asked and told, and what it answers.
        private final class Mac: @unchecked Sendable {
            static let xcode = URL(fileURLWithPath: "/Applications/Xcode.app")
            static let avenue = URL(fileURLWithPath: "/Applications/Avenue.app")
            static let gpeeks = URL(fileURLWithPath: "/Applications/GPeeks.app")
            static let build = URL(fileURLWithPath: "/Users/rider/GPeeks/GPeeks.app")
            static let ids = [
                xcode: "com.apple.dt.Xcode", avenue: "com.vincentneo.Avenue", gpeeks: "app.gpeeks.GPeeks",
                build: "app.gpeeks.GPeeks",
            ]

            var apps = [Mac.xcode, Mac.gpeeks, Mac.build, Mac.avenue]
            var current: URL? = Mac.xcode
            var refuses = false
            var asked: [URL] = []
            /// What macOS answers with, held back so that a test sees the time before the answer.
            var answer: (() -> Void)?

            var system: DefaultApp.System {
                DefaultApp.System(
                    apps: { self.apps },
                    current: { self.current },
                    identifier: { Mac.ids[$0] },
                    name: { $0.deletingPathExtension().lastPathComponent },
                    set: { url, done in
                        self.asked.append(url)
                        self.answer = {
                            if self.refuses {
                                done(CocoaError(.userCancelled))
                            } else {
                                self.current = url
                                done(nil)
                            }
                        }
                    })
            }
        }

        /// Lets the answer of macOS reach the model, which takes it on the main actor.
        private func settle() async {
            for _ in 0..<5 { await Task.yield() }
            try? await Task.sleep(for: .milliseconds(20))
        }

        @Test func theAppsAreListedByNameWithTheOneThatOpensTheFiles() {
            let mac = Mac()
            let model = DefaultApp(system: mac.system, own: Mac.build)
            model.refresh()
            #expect(model.choices.map(\.name) == ["Avenue", "GPeeks", "Xcode"])
            #expect(model.current == "com.apple.dt.Xcode")
        }

        /// macOS records the app by its bundle identifier, so two copies are one choice. Which copy
        /// stands for them: the one that opens the files, else the one that asks, else the first
        /// macOS names.
        @Test func theCopiesOfAnAppAreOneChoice() {
            let mac = Mac()
            func gpeeks(asking own: URL) -> URL? {
                let model = DefaultApp(system: mac.system, own: own)
                model.refresh()
                #expect(model.choices.count == 3)
                return model.choices.first { $0.id == "app.gpeeks.GPeeks" }?.url
            }
            // Xcode opens the files: the copy that asks.
            #expect(gpeeks(asking: Mac.build) == Mac.build)
            // Another app asks: the first copy macOS names.
            #expect(gpeeks(asking: Mac.avenue) == Mac.gpeeks)
            // The copy in Applications opens the files: that one, whichever asks.
            mac.current = Mac.gpeeks
            #expect(gpeeks(asking: Mac.build) == Mac.gpeeks)
        }

        @Test func theAppThatOpensTheFilesIsAChoiceEvenWhenMacOSLeavesItOut() {
            let mac = Mac()
            mac.apps = [Mac.avenue]
            let model = DefaultApp(system: mac.system, own: Mac.build)
            model.refresh()
            #expect(model.choices.map(\.name) == ["Avenue", "Xcode"])
            #expect(model.current == "com.apple.dt.Xcode")
        }

        @Test func aMacWithNoAppForGPXFilesHasNoChoice() {
            let mac = Mac()
            mac.apps = []
            mac.current = nil
            let model = DefaultApp(system: mac.system, own: Mac.build)
            model.refresh()
            #expect(model.choices.isEmpty)
            #expect(model.current == nil)
        }

        @Test func choosingAnAppMakesItTheOneThatOpensTheFiles() async {
            let mac = Mac()
            let model = DefaultApp(system: mac.system, own: Mac.build)
            model.refresh()
            model.choose("app.gpeeks.GPeeks")
            #expect(mac.asked == [Mac.build])
            // Shown at once, before macOS has answered.
            #expect(model.current == "app.gpeeks.GPeeks")
            mac.answer?()
            await settle()
            #expect(mac.current == Mac.build)
            #expect(model.current == "app.gpeeks.GPeeks")
            #expect(model.choices.first { $0.id == "app.gpeeks.GPeeks" }?.url == Mac.build)
        }

        @Test func anAppMacOSRefusesIsNotShownAsChosen() async {
            let mac = Mac()
            mac.refuses = true
            let model = DefaultApp(system: mac.system, own: Mac.build)
            model.refresh()
            model.choose("com.vincentneo.Avenue")
            #expect(model.current == "com.vincentneo.Avenue")
            mac.answer?()
            await settle()
            #expect(mac.current == Mac.xcode)
            #expect(model.current == "com.apple.dt.Xcode")
        }

        @Test func theAppThatAlreadyOpensTheFilesAndAnUnknownOneAreNotAskedFor() {
            let mac = Mac()
            let model = DefaultApp(system: mac.system, own: Mac.build)
            model.refresh()
            model.choose("com.apple.dt.Xcode")
            model.choose("org.example.Nothing")
            #expect(mac.asked.isEmpty)
            #expect(model.current == "com.apple.dt.Xcode")
        }

        /// What another program changed, such as the Finder's Get Info window, is shown the next
        /// time the choice is read.
        @Test func aChangeMadeElsewhereIsReadAgain() {
            let mac = Mac()
            let model = DefaultApp(system: mac.system, own: Mac.build)
            model.refresh()
            mac.current = Mac.avenue
            model.refresh()
            #expect(model.current == "com.vincentneo.Avenue")
        }
    }
}
