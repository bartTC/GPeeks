import AppKit
import Combine
import MapKit
import QuickLookUI

/// The Quick Look preview of a GPX file, which the Finder shows at the space bar: the map of the
/// window with the route and its waypoints, over Apple's map, with nothing to set and nothing
/// to edit.
///
/// It runs in an app extension, `GPeeks.app/Contents/PlugIns/QuickLook.appex`, whose binary is a
/// copy of the app's: `main.swift` starts the extension where it finds itself inside one. macOS
/// puts a preview into a sandbox, which gives it the file to read and nothing of what GPeeks
/// keeps: neither its settings nor its caches nor the map data. So a preview can show neither
/// the surface nor places of supply.
@MainActor
enum QuickLookPreview {
    /// The settings every model of a preview has, whatever the extension has among its own. No
    /// file is written or noted as opened lately, no question is asked, and nothing is looked up
    /// in map data. The map shows the line in one colour and the waypoints, and nothing else of
    /// what the display panel of the window offers.
    static let settings: [String: Bool] = [
        ViewerModel.autosaveKey: false, ViewerModel.skipRecentsKey: true, ViewerModel.unattendedKey: true,
        ViewerModel.showSurfaceKey: false, ViewerModel.surfaceOnDiskKey: false, SupplySettings.showKey: false,
        DisplaySetting.waypoints.key: true, DisplaySetting.climbColours.key: false,
        DisplaySetting.descentColours.key: false, DisplaySetting.climbs.key: false,
        DisplaySetting.descents.key: false, DisplaySetting.kmMarkers.key: false,
    ]

    /// Puts the settings in the place of command line arguments, which come before stored settings
    /// and are never stored.
    static func pinSettings() {
        var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments.merge(settings) { _, pinned in pinned }
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    /// The model of a preview with the file read, or nil where the file cannot be read.
    static func model(of url: URL) -> ViewerModel? {
        let model = ViewerModel(surfaceDefaults: nil, listed: false)
        model.open(url: url)
        guard model.track != nil else {
            model.retire()
            return nil
        }
        return model
    }

    /// The map of a preview: the whole route over Apple's map, whatever map is chosen in the app,
    /// flat and without the control for tilting it.
    static func scene(of model: ViewerModel, appearance: NSAppearance) -> TrackMapView? {
        guard let track = model.track else { return nil }
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return RoutePicture.scene(
            of: model, track: track, zoom: nil, active: nil, kind: dark ? .dark : .light, relief: false)
    }

    /// Whether this process is the extension and not the app.
    nonisolated static var isExtension: Bool { Bundle.main.bundleURL.pathExtension == "appex" }

    /// Hands the process to Foundation's entry point of an app extension, which takes the place
    /// of `main` in an extension built by Xcode. It serves the previews and does not return.
    nonisolated static func runExtension() -> Never {
        exit(NSExtensionMain(CommandLine.argc, CommandLine.unsafeArgv))
    }
}

@_silgen_name("NSExtensionMain")
private func NSExtensionMain(_ argc: Int32, _ argv: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32

/// The view of one preview. `QuickLook.plist`, the Info.plist of the extension, names it by the
/// name it has in Objective-C.
@objc(GPeeksQuickLookPreview)
final class QuickLookPreviewController: NSViewController, QLPreviewingController {
    private let container = MapContainer()
    private let state = TrackMapView.Coordinator()
    private var model: ViewerModel?
    private var changes: AnyCancellable?

    override func loadView() {
        container.map.delegate = state
        container.frame = NSRect(x: 0, y: 0, width: 900, height: 600)
        view = container
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        QuickLookPreview.pinSettings()
        guard let model = QuickLookPreview.model(of: url) else {
            // With an error Quick Look shows what it shows for any file: its icon, name and size.
            handler(CocoaError(.fileReadCorruptFile))
            return
        }
        self.model = model
        draw()
        // What the model works out after the file is read, such as the time zone, changes what
        // the map shows; the map takes over only the difference.
        changes = model.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.draw() }
        handler(nil)
    }

    // Quick Look asks for the preview before its view is in a window: the map is filled as soon
    // as it is there and has a size.
    override func viewDidLayout() {
        super.viewDidLayout()
        draw()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        draw()
    }

    /// Brings the map up to date with the model, once the map is in a window and laid out. With
    /// the track put on before that, MapKit draws neither its map nor the track inside a preview,
    /// only the markers.
    private func draw() {
        guard let model, view.window != nil, container.map.bounds.width > 0 else { return }
        QuickLookPreview.scene(of: model, appearance: container.effectiveAppearance)?.update(container, state: state)
    }

    deinit {
        // One extension serves many previews, one after the other: the timer and the observers
        // of a model would outlive each of them.
        if let model { Task { @MainActor in model.retire() } }
    }
}
