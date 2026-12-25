import SwiftUI
import WebKit

/// Only request static files on the project site. The feed never supplies a download URL.
final class UpdateSource: NSObject, URLSessionTaskDelegate {
    static func allowed(_ url: URL?) -> Bool {
        url?.scheme == "https" && url?.host == "gpeeks.app" && url?.user == nil && url?.password == nil
            && (url?.port == nil || url?.port == 443)
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(Self.allowed(request.url) ? request : nil)
    }

    static func load(_ url: URL) async throws -> Data {
        guard allowed(url) else { throw URLError(.badURL) }
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        request.setValue("GPeeks", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request, delegate: UpdateSource())
        guard (response as? HTTPURLResponse)?.statusCode == 200,
            response.mimeType == (url == Services.updates ? "application/json" : "text/html")
        else { throw URLError(.badServerResponse) }
        return data
    }
}

@MainActor final class AppUpdates: NSObject, NSWindowDelegate {
    static let shared = AppUpdates()
    private var task: Task<Void, Never>?
    private var window: NSWindow?
    private let policy: UpdateCheck = {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return UpdateCheck(
            defaults: .standard,
            installed: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            system: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)")
    }()

    func check(_ request: UpdateRequest) {
        task?.cancel()
        task = Task {
            do {
                guard
                    let (release, decision, notes) = try await policy.lookup(
                        request, at: Date(), load: UpdateSource.load),
                    !Task.isCancelled
                else { return }
                switch decision {
                case .current:
                    report(L("GPeeks is up to date"), String(format: L("You’re using GPeeks %@."), policy.installed))
                case .unsupported:
                    let text: String
                    if case .file(let required) = request, required.reader > GPXCompatibility.reader {
                        text = L("The latest release cannot open this file.")
                    } else {
                        text = L("The latest release cannot save changes to this file.")
                    }
                    report(L("No compatible update available"), text)
                case .systemTooOld:
                    report(
                        L("A newer macOS is required"),
                        String(
                            format: L("GPeeks %@ requires macOS %@ or later."), release.version, release.minimumMacOS))
                case .available, .readOnly:
                    show(release, readOnly: decision == .readOnly, notes: notes)
                }
            } catch {
                guard request != .automatic, !Task.isCancelled else { return }
                report(L("Could not check for updates"), L("Check your internet connection and try again later."))
            }
        }
    }

    private func report(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }

    func windowWillClose(_ notification: Notification) { window = nil }

    @discardableResult func show(_ release: AppRelease, readOnly: Bool, notes: Data?) -> NSWindow {
        window?.close()
        let panel = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.title = L("Software Update")
        let view = UpdatePanel(installed: policy.installed, version: release.version, readOnly: readOnly, notes: notes)
        {
            [weak panel, policy] action in
            switch action {
            case .download: NSWorkspace.shared.open(Services.releases)
            case .skip: policy.skip(release.version)
            case .later: policy.remindLater(at: Date())
            }
            panel?.close()
        }
        let content = NSHostingView(rootView: view)
        panel.contentView = content
        panel.setContentSize(content.fittingSize)
        panel.center()
        window = panel
        panel.makeKeyAndOrderFront(nil)
        return panel
    }
}

private struct UpdatePanel: View {
    enum Action { case skip, later, download }
    let installed: String
    let version: String
    let readOnly: Bool
    let notes: Data?
    let choose: (Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 5) {
                    Text("A new version of GPeeks is available").font(.headline)
                    Text(
                        verbatim: String(
                            format: L("GPeeks %@ is available. You’re using version %@."), version, installed))
                    if readOnly { Text("This update can open the file in read-only mode.") }
                }
            }
            if let notes {
                ReleaseNotes(html: notes)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator))
            }
            HStack {
                Button("Skip This Version") { choose(.skip) }
                Spacer()
                Button("Remind Me Later") { choose(.later) }.keyboardShortcut(.cancelAction)
                Button("Download…") { choose(.download) }.keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(22)
        .frame(width: 514)
    }
}

private struct ReleaseNotes: NSViewRepresentable {
    let html: Data
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: config)
        view.load(html, mimeType: "text/html", characterEncodingName: "utf-8", baseURL: URL(string: "about:blank")!)
        return view
    }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
