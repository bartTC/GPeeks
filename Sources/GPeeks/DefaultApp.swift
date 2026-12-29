import AppKit
import UniformTypeIdentifiers

/// The app macOS opens a GPX file with, and the apps it could be: the choice in Settings › General.
/// macOS keeps that choice and GPeeks keeps none, so it is read again each time it is shown, and
/// agrees with what the Finder's Get Info window says.
@MainActor
final class DefaultApp: ObservableObject {
    /// An app that opens GPX files.
    struct Choice: Identifiable, Equatable {
        /// The bundle identifier.
        let id: String
        let name: String
        let url: URL
    }

    /// What is asked of macOS, so that a test can stand in for it.
    struct System {
        /// Every app that opens GPX files, the most suitable first.
        var apps: () -> [URL]
        /// The app a double click on a GPX file opens.
        var current: () -> URL?
        var identifier: (URL) -> String?
        var name: (URL) -> String
        /// Makes an app the one that opens GPX files, and says when macOS has done so or has refused.
        var set: (URL, @escaping @Sendable (Error?) -> Void) -> Void
    }

    static let shared = DefaultApp()

    @Published private(set) var choices: [Choice] = []
    /// The bundle identifier of the app that opens GPX files, nil where there is none.
    @Published private(set) var current: String?

    private let system: System
    private let own: URL

    /// `own` is the copy of GPeeks that asks.
    init(system: System = .workspace, own: URL = Bundle.main.bundleURL) {
        self.system = system
        self.own = own
    }

    func refresh() {
        let current = system.current()
        choices = Self.choices(
            apps: system.apps(), current: current, own: own, identifier: system.identifier, name: system.name)
        self.current = current.flatMap(system.identifier)
    }

    /// The picker shows the app at once, and what macOS says once it has answered: for some types
    /// macOS asks the user first, and may refuse.
    func choose(_ id: String) {
        guard id != current, let choice = choices.first(where: { $0.id == id }) else { return }
        current = id
        system.set(choice.url) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    /// One choice for each bundle identifier, by name. Launch Services records the app of a type
    /// by its bundle identifier, so the copies of one app on a Mac are one choice. The copy that
    /// stands for them is the one macOS opens GPX files with now, else the copy of GPeeks that
    /// asks, else the one macOS finds most suitable.
    nonisolated static func choices(
        apps: [URL], current: URL?, own: URL, identifier: (URL) -> String?, name: (URL) -> String
    ) -> [Choice] {
        var found: [String: URL] = [:]
        // The app that opens the files is a choice even where macOS leaves it out of its list.
        for url in [current, own].compactMap({ $0 }) + apps {
            guard let id = identifier(url), found[id] == nil else { continue }
            // The copy that asks counts only where macOS knows GPeeks as an app for GPX files.
            guard url != own || url == current || apps.contains(where: { identifier($0) == id }) else { continue }
            found[id] = url
        }
        return found.map { Choice(id: $0.key, name: name($0.value), url: $0.value) }
            .sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
            }
    }
}

extension DefaultApp.System {
    /// The type macOS gives a file that ends in .gpx.
    private static var gpx: UTType { UTType(filenameExtension: "gpx") ?? .xml }

    static var workspace: Self {
        Self(
            apps: { NSWorkspace.shared.urlsForApplications(toOpen: gpx) },
            current: { NSWorkspace.shared.urlForApplication(toOpen: gpx) },
            identifier: { Bundle(url: $0)?.bundleIdentifier },
            name: {
                // The name as the Finder shows it, which ends in .app where the user has that shown.
                let name = FileManager.default.displayName(atPath: $0.path)
                return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
            },
            set: { url, done in NSWorkspace.shared.setDefaultApplication(at: url, toOpen: gpx, completion: done) })
    }
}
