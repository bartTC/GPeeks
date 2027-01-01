import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    @Suite struct OSMFileTests {
        @Test func invalidLengthsCannotEscapeTheBuffer() {
            for bytes: [UInt8] in [[0x05, 0x01], Array(repeating: 0xFF, count: 10), [0x80], [0xFF, 0xFF, 0x01]] {
                bytes.withUnsafeBytes { buffer in
                    var reader = OSMFile.Reader(buffer, from: 0, to: buffer.count)
                    let range = reader.range()
                    #expect(!reader.valid)
                    #expect(range.from == buffer.count && range.to == buffer.count)
                }
            }
        }

        @Test func overflowingDeltasAndCoordinatesAreRejected() {
            [UInt8(2)].withUnsafeBytes { buffer in
                var reader = OSMFile.Reader(buffer, from: 0, to: buffer.count)
                var id = Int64.max
                let accepted = reader.addSigned(to: &id)
                #expect(!accepted)
                #expect(id == Int64.max)
            }
            #expect(OSMFile.coordinate(Int64.max, granularity: 100, offset: 0) == nil)
            #expect(OSMFile.coordinate(1, granularity: 1, offset: Int64.max) == nil)
            #expect(abs((OSMFile.coordinate(100, granularity: 100, offset: 0) ?? 0) - 0.00001) < 1e-12)
        }

        @Test func validLengthsKeepTheExactRange() {
            [UInt8(2), 10, 20, 30].withUnsafeBytes { buffer in
                var reader = OSMFile.Reader(buffer, from: 0, to: buffer.count)
                let range = reader.range()
                #expect(reader.valid)
                #expect(range.from == 1 && range.to == 3)
                #expect(reader.varint() == 30)
            }
        }

        @Test func invalidBlobSizesAreRejectedBeforeAllocation() {
            // field 2, raw_size = UInt64.max; field 3, a small fake zlib payload.
            let bytes: [UInt8] = [0x10] + Array(repeating: 0xFF, count: 9) + [0x01, 0x1A, 7, 0, 0, 0, 0, 0, 0, 0]
            bytes.withUnsafeBytes { buffer in
                #expect(OSMFile.inflate(buffer, (0, buffer.count)) == nil)
            }
        }

        @Test func wideSearchFindsBothNodesAndWays() async throws {
            // A campsite at latitude 0.2° and one outlined by two untagged nodes nearby.
            func field(_ number: UInt8, _ bytes: [UInt8]) -> [UInt8] {
                [number * 8 + 2, UInt8(bytes.count)] + bytes
            }
            func blob(_ group: [UInt8]) -> [UInt8] {
                let table = field(1, []) + field(1, Array("tourism".utf8)) + field(1, Array("camp_site".utf8))
                let body = field(1, field(1, table) + field(2, group))
                let header = field(1, Array("OSMData".utf8)) + [24, UInt8(body.count)]
                return [0, 0, 0, UInt8(header.count)] + header + body
            }
            let ids = field(1, [2, 2, 2])
            let latitudes = field(8, [128, 146, 244, 1, 0, 0])
            let longitudes = field(9, [0, 20, 40])
            let tags = field(10, [1, 2, 0, 0, 0])
            let nodes = blob(field(2, ids + latitudes + longitudes + tags))
            let way = blob(field(3, [8, 4] + field(2, [1]) + field(3, [2]) + field(8, [4, 2])))
            let file = try Fixture.file("", name: "sites.osm.pbf")
            try Data(nodes + way).write(to: file)
            let points: [SupplyLoader.TrackPlace] = [(0, 0, 0)]
            let wide = try await SupplyLoader.load(points: points, files: [file], reach: 25_000) { _ in }
            #expect(wide.map(\.id) == [1, -4])
            let outline = try #require(wide.last)
            #expect(abs(outline.longitude - 0.000002) < 1e-10)
            let narrow = try await SupplyLoader.load(points: points, files: [file], reach: 10_000) { _ in }
            #expect(narrow.isEmpty)
        }

        @Test func truncatedMapFilesReportAnError() throws {
            let file = try Fixture.file("", name: "broken.osm.pbf")
            try Data([0, 0, 0, 20, 0x0A]).write(to: file)
            #expect(throws: (any Error).self) {
                _ = try OSMFile.segments(in: file, near: [], progress: { _ in })
            }
        }
    }
}
