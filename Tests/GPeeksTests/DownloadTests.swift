import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// Downloading the extracts: up to three at once, one bar for all of them, and a download
    /// that broke off going on where it stopped. The server is a stand-in (Server below): no
    /// network is used.
    @Suite struct DownloadTests {
        /// A made-up server, one for each test by its host name.
        final class Server: URLProtocol {
            enum Reply {
                case redirect(String)
                /// The status, the headers and the body; with cut, only that many bytes of the
                /// body come before the connection breaks.
                case answer(Int, [String: String], Data, cut: Int? = nil)
            }

            nonisolated(unsafe) static var replies: [String: (URLRequest) -> Reply] = [:]
            nonisolated(unsafe) static var requests: [URLRequest] = []

            static func configuration(host: String, _ reply: @escaping (URLRequest) -> Reply) -> URLSessionConfiguration
            {
                replies[host] = reply
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [Server.self]
                return configuration
            }

            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                Self.requests.append(request)
                guard let url = request.url, let reply = Self.replies[url.host ?? ""]?(request) else {
                    client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
                    return
                }
                switch reply {
                case .redirect(let target):
                    let response = HTTPURLResponse(
                        url: url, statusCode: 302, httpVersion: "HTTP/1.1", headerFields: ["Location": target])!
                    client?.urlProtocol(
                        self, wasRedirectedTo: URLRequest(url: URL(string: target)!), redirectResponse: response)
                case .answer(let status, let headers, let body, let cut):
                    var fields = headers
                    fields["Content-Length"] = String(body.count)
                    // As Geofabrik sends it; without it URLSession holds the answer back until
                    // it has 512 bytes to guess the type from.
                    fields["Content-Type"] = "application/octet-stream"
                    let response = HTTPURLResponse(
                        url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: fields)!
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    if let cut {
                        client?.urlProtocol(self, didLoad: body.prefix(cut))
                        // A moment later, as a real connection breaks: else URLSession drops
                        // what it has not yet handed on.
                        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) {
                            self.client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
                        }
                    } else {
                        client?.urlProtocol(self, didLoad: body)
                        client?.urlProtocolDidFinishLoading(self)
                    }
                }
            }

            override func stopLoading() {}
        }

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let host = UUID().uuidString.lowercased() + ".example"
        /// 1000 bytes that say where each of them is.
        static let body = Data((0..<1000).map { UInt8($0 % 251) })

        init() { Server.requests = [] }

        var extract: OSMExtract {
            OSMExtract(
                id: "europe_norway", name: "Norway", url: URL(string: "https://\(host)/norway-latest.osm.pbf")!,
                directory: folder)
        }

        var dated: String { "https://\(host)/norway-261210.osm.pbf" }

        private func download(_ reply: @escaping (URLRequest) -> Server.Reply) async throws {
            try await OSMExtracts.download(extract, configuration: Server.configuration(host: host, reply)) { _, _ in }
        }

        /// The address of the extract leads to the dated file, which arrives whole.
        @Test func aDownloadFollowsTheAddressToTheDatedFile() async throws {
            let dated = self.dated
            try await download { request in
                request.url?.absoluteString == dated
                    ? .answer(200, ["ETag": "\"a\""], Self.body) : .redirect(dated)
            }
            #expect(try Data(contentsOf: extract.file) == Self.body)
            #expect(!FileManager.default.fileExists(atPath: extract.partFile.path))
            #expect(!FileManager.default.fileExists(atPath: extract.partInfo.path))
        }

        /// The connection breaks after 400 bytes: they stay, with the dated file and its ETag.
        /// The next download asks the dated file for the rest, and only if it is still the same.
        @Test func aDownloadThatBrokeOffGoesOn() async throws {
            let dated = self.dated
            await #expect(throws: (any Error).self) {
                try await download { request in
                    request.url?.absoluteString == dated
                        ? .answer(200, ["ETag": "\"a\""], Self.body, cut: 400) : .redirect(dated)
                }
            }
            #expect(try Data(contentsOf: extract.partFile) == Self.body.prefix(400))
            #expect(!extract.isDownloaded)
            Server.requests = []
            try await download { request in
                guard request.url?.absoluteString == dated, request.value(forHTTPHeaderField: "Range") == "bytes=400-",
                    request.value(forHTTPHeaderField: "If-Range") == "\"a\""
                else { return .answer(500, [:], Data()) }
                return .answer(206, ["Content-Range": "bytes 400-999/1000", "ETag": "\"a\""], Self.body.dropFirst(400))
            }
            #expect(Server.requests.map(\.url?.absoluteString) == [dated])
            #expect(try Data(contentsOf: extract.file) == Self.body)
            #expect(!FileManager.default.fileExists(atPath: extract.partFile.path))
        }

        /// The dated file has changed since the part arrived: the server sends it whole, and
        /// it takes the place of the part instead of being added to it.
        @Test func aFileThatChangedStartsAgain() async throws {
            try writePart()
            let fresh = Data(repeating: 7, count: 800)
            try await download { _ in .answer(200, ["ETag": "\"b\""], fresh) }
            #expect(try Data(contentsOf: extract.file) == fresh)
        }

        /// The dated file is gone from the server (Geofabrik keeps them for a while): the
        /// download starts again at the address of the extract.
        @Test func aDatedFileThatIsGoneStartsAgain() async throws {
            try writePart()
            let newer = "https://\(host)/norway-261211.osm.pbf"
            let dated = self.dated
            try await download { request in
                switch request.url?.absoluteString {
                case dated: return .answer(404, [:], Data())
                case newer: return .answer(200, ["ETag": "\"c\""], Self.body)
                default: return .redirect(newer)
                }
            }
            #expect(try Data(contentsOf: extract.file) == Self.body)
        }

        /// 400 bytes of the dated file, as a download that broke off leaves them.
        private func writePart() throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Self.body.prefix(400).write(to: extract.partFile)
            try JSONEncoder().encode(OSMExtracts.PartInfo(url: URL(string: dated)!, validator: "\"a\""))
                .write(to: extract.partInfo)
        }

        /// Seven regions, three at a time: never more, and every one of them.
        @Test func atMostThreeAtOnce() async throws {
            final class Count: @unchecked Sendable {
                let lock = NSLock()
                var now = 0
                var most = 0
                var done: [Int] = []
            }
            let count = Count()
            try await OSMExtracts.forEach(Array(0..<7), atMost: 3) { index, _ in
                count.lock.withLock {
                    count.now += 1
                    count.most = max(count.most, count.now)
                }
                try await Task.sleep(for: .milliseconds(30))
                count.lock.withLock {
                    count.now -= 1
                    count.done.append(index)
                }
            }
            #expect(count.most == 3)
            #expect(count.done.sorted() == Array(0..<7))
        }

        /// The bar and the megabytes beside it say the same: the bytes of all regions. In the
        /// picture of the bug, the bar counted the regions done before Austria and stood at a
        /// third while the label said 86 of 818 MB.
        @Test func oneBarForAllRegions() {
            let progress = CombinedProgress(count: 2)
            // The second has not said yet how large it is: each counts half.
            var now = progress.update(0, written: 50_000_000, total: 100_000_000)
            #expect(now.megabytes == "50 MB")
            #expect(now.value == 0.25)
            now = progress.update(1, written: 30_000_000, total: 300_000_000)
            #expect(now.megabytes == "80 of 400 MB")
            #expect(now.value == 0.2)
            now = progress.update(0, written: 100_000_000, total: 100_000_000)
            #expect(now.megabytes == "130 of 400 MB")
            #expect(now.value == 0.325)
        }
    }
}
