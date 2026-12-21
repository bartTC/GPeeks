// Draw a URL with the Mac's built-in QR generator. Each terminal cell holds two rows.
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

let generator = CIFilter.qrCodeGenerator()
generator.message = Data(CommandLine.arguments[1].utf8)
guard let image = generator.outputImage else { exit(1) }

let size = Int(image.extent.width)
var pixels = [UInt8](repeating: 0, count: size * size)
CIContext().render(
    image, toBitmap: &pixels, rowBytes: size, bounds: image.extent,
    format: .L8, colorSpace: CGColorSpaceCreateDeviceGray()
)

func black(_ x: Int, _ y: Int) -> Bool {
    guard (0..<size).contains(x), (0..<size).contains(y) else { return false }
    return pixels[y * size + x] < 128
}

// Leave a white margin on all sides, even in terminals with a dark background.
for y in stride(from: -4, to: size + 4, by: 2) {
    var row = "\u{1B}[30;107m"
    for x in -4..<(size + 4) {
        let top = black(x, y)
        let bottom = black(x, y + 1)
        row += top ? (bottom ? "█" : "▀") : (bottom ? "▄" : " ")
    }
    print(row + "\u{1B}[0m")
}
