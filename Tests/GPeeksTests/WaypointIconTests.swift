import AppKit
import Testing

@testable import GPeeks

extension AllTests {
    @MainActor @Suite struct WaypointIconTests {
        @Test func mapAndSidebarUseTheSameOpticalCorrections() {
            let map = CGRect(x: 0, y: 0, width: 14, height: 14)
            let list = CGRect(x: 0, y: 0, width: 19, height: 19)
            for kind in WaypointKind.allCases {
                let expected: (CGRect, CGRect)
                switch kind {
                case .fuel:
                    expected = (CGRect(x: 1, y: 0, width: 14, height: 14), CGRect(x: 1, y: 0, width: 19, height: 19))
                case .checkpoint:
                    expected = (CGRect(x: 2, y: 1, width: 12, height: 12), CGRect(x: 2, y: 1, width: 17, height: 17))
                case .lodging:
                    expected = (CGRect(x: 1, y: 1, width: 12, height: 12), CGRect(x: 1, y: 1, width: 17, height: 17))
                case .shop, .toilet:
                    expected = (
                        CGRect(x: 0.5, y: 0.5, width: 13, height: 13), CGRect(x: 0.5, y: 0.5, width: 18, height: 18)
                    )
                case .shelter:
                    expected = (
                        CGRect(x: -0.5, y: 0.5, width: 13, height: 13), CGRect(x: -0.5, y: 0.5, width: 18, height: 18)
                    )
                case .summit:
                    expected = (
                        CGRect(x: 0.5, y: 1.5, width: 13, height: 13), CGRect(x: 0.5, y: 1.5, width: 18, height: 18)
                    )
                case .danger:
                    expected = (CGRect(x: 0, y: 1, width: 14, height: 14), CGRect(x: 0, y: 1, width: 19, height: 19))
                default: expected = (map, list)
                }
                #expect(kind.iconRect(in: map) == expected.0)
                #expect(kind.iconRect(in: list) == expected.1)
            }
        }

        @Test func everyKindHasADistinctTemplateAndTintedMapGlyph() throws {
            var drawings = Set<Data>()
            var colors = Set<NSColor>()
            for kind in WaypointKind.allCases {
                let icon = kind.icon
                #expect(icon.isTemplate)
                #expect(icon.size == NSSize(width: 16, height: 16))
                let color = try #require(kind.nsColor.usingColorSpace(.sRGB))
                #expect(colors.insert(color).inserted)
                #expect(color.alphaComponent == 1)
                let glyph = kind.mapIcon
                #expect(glyph.size == NSSize(width: 14, height: 14))
                let data = try #require(glyph.tiffRepresentation)
                let bitmap = try #require(NSBitmapImageRep(data: data))
                // A thin stroke can straddle two pixels at 1×. Count the area it covers across both.
                var coverage: CGFloat = 0
                var strongest: NSColor?
                for y in 0..<bitmap.pixelsHigh {
                    for x in 0..<bitmap.pixelsWide {
                        guard let pixel = bitmap.colorAt(x: x, y: y) else { continue }
                        coverage += pixel.alphaComponent
                        if pixel.alphaComponent > (strongest?.alphaComponent ?? 0) { strongest = pixel }
                    }
                }
                let tint = try #require(strongest)
                #expect(abs(tint.redComponent - color.redComponent) < 0.02)
                #expect(abs(tint.greenComponent - color.greenComponent) < 0.02)
                #expect(abs(tint.blueComponent - color.blueComponent) < 0.02)
                #expect(coverage > CGFloat(bitmap.pixelsWide * bitmap.pixelsHigh) * 0.1, "\(kind) is too faint")
                #expect(drawings.insert(data).inserted, "\(kind) repeats another icon")
            }
        }
    }
}
