import Foundation
import Network

/// A socket in the file system, which other programs of the same user reach by its path. Each
/// connection sends one line and gets one line back; then it is closed. A line is answered on
/// the main actor, where the models of the windows are; the answer may take its time, as a
/// picture of the map does, and the app goes on meanwhile.
@MainActor
final class LineSocket {
    private let listener: NWListener
    private let path: String

    /// Listens at the path, in place of a socket that an earlier run has left there. Nil when
    /// no listener can be made for the path.
    init?(path: String, answer: @escaping @MainActor (String) async -> Data) {
        try? FileManager.default.removeItem(atPath: path)
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .unix(path: path)
        guard let listener = try? NWListener(using: parameters) else { return nil }
        listener.newConnectionHandler = { connection in
            connection.start(queue: .main)
            Self.receive(from: connection, after: Data(), answer: answer)
        }
        listener.stateUpdateHandler = { state in
            // For this user alone: what comes in here is carried out.
            if case .ready = state { chmod(path, 0o600) }
        }
        listener.start(queue: .main)
        self.listener = listener
        self.path = path
    }

    /// Stops listening and takes the socket out of the file system.
    func stop() {
        listener.cancel()
        try? FileManager.default.removeItem(atPath: path)
    }

    private nonisolated static func receive(
        from connection: NWConnection, after earlier: Data, answer: @escaping @MainActor (String) async -> Data
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, done, error in
            let all = earlier + (data ?? Data())
            guard let end = all.firstIndex(of: 10) else {
                if done || error != nil {
                    connection.cancel()
                } else {
                    receive(from: connection, after: all, answer: answer)
                }
                return
            }
            let line = String(decoding: all[..<end], as: UTF8.self)
            Task { @MainActor in
                let reply = await answer(line)
                connection.send(content: reply + Data([10]), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
    }
}
