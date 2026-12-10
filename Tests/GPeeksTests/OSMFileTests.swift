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

        @Test func truncatedMapFilesReportAnError() throws {
            let file = try Fixture.file("", name: "broken.osm.pbf")
            try Data([0, 0, 0, 20, 0x0A]).write(to: file)
            #expect(throws: (any Error).self) {
                _ = try OSMFile.segments(in: file, near: [], progress: { _ in })
            }
        }
    }
}
