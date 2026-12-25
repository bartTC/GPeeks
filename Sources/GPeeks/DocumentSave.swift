import Foundation

/// A frozen save request. Device choices and the route's zone cannot change halfway through it.
struct DocumentSave {
    let waypoints: [Waypoint]
    let settings: FileSettings
    let notes: String
    let elevations: [Double]?
    let name: String?
    /// The track the other way round than in the source.
    let reversed: Bool
    let source: URL
    let target: URL
    let zone: TimeZone
    let device: WaypointTarget
    let export: WaypointExport
    var surface: GPXSurface? = nil

    func write() throws {
        try GPXWriter.write(
            waypoints, settings: settings, notes: notes, elevations: elevations, name: name, reversed: reversed,
            source: source, to: target, in: zone, device: device, export: export, surface: surface)
    }
}

/// One background write. Explicit saving or closing can join it before touching the document.
/// The result is only accessed through the serial queue.
final class DocumentSaveJob: @unchecked Sendable {
    let request: DocumentSave
    let revision: Int
    private let queue = DispatchQueue(label: "GPeeks.document-save", qos: .userInitiated)
    private var result: Result<Void, Error>?

    init(request: DocumentSave, revision: Int, completion: @escaping @Sendable () -> Void) {
        self.request = request
        self.revision = revision
        queue.async {
            self.result = Result { try request.write() }
            completion()
        }
    }

    func finish() -> Result<Void, Error> { queue.sync { result! } }
}
