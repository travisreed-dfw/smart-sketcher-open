import CoreGraphics
import Foundation

/// A plain RGBA8888 bitmap, top row first. The render pipeline's working format:
/// everything between "draw the source" and "encode the Frame" is arithmetic on one
/// of these, which keeps those stages deterministic and testable.
struct PixelBuffer: Equatable, Sendable {
    static let bytesPerPixel = 4

    let width: Int
    let height: Int
    var bytes: [UInt8]

    init(width: Int, height: Int, bytes: [UInt8]) {
        precondition(bytes.count == width * height * Self.bytesPerPixel, "buffer size mismatch")
        self.width = width
        self.height = height
        self.bytes = bytes
    }

    /// A buffer filled with one colour.
    init(width: Int, height: Int, fill: PixelColor, alpha: UInt8 = 255) {
        var bytes = [UInt8](repeating: alpha, count: width * height * Self.bytesPerPixel)
        for index in stride(from: 0, to: bytes.count, by: Self.bytesPerPixel) {
            bytes[index] = fill.red
            bytes[index + 1] = fill.green
            bytes[index + 2] = fill.blue
        }
        self.init(width: width, height: height, bytes: bytes)
    }

    func offset(x: Int, y: Int) -> Int { (y * width + x) * Self.bytesPerPixel }

    func color(x: Int, y: Int) -> PixelColor {
        let index = offset(x: x, y: y)
        return PixelColor(red: bytes[index], green: bytes[index + 1], blue: bytes[index + 2])
    }

    mutating func set(_ color: PixelColor, x: Int, y: Int) {
        let index = offset(x: x, y: y)
        bytes[index] = color.red
        bytes[index + 1] = color.green
        bytes[index + 2] = color.blue
        bytes[index + 3] = 255
    }
}

// MARK: - Core Graphics bridge

extension PixelBuffer {
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private static let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    /// Runs `draw` in a transparent sRGB bitmap context of the given size and returns
    /// the (premultiplied) pixels. The context uses Core Graphics' bottom-left origin.
    static func drawing(width: Int, height: Int, _ draw: (CGContext) -> Void) -> PixelBuffer? {
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * bytesPerPixel, space: colorSpace, bitmapInfo: bitmapInfo
        ) else { return nil }
        draw(context)
        guard let data = context.data else { return nil }
        let count = width * height * bytesPerPixel
        let bytes = [UInt8](UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: count))
        return PixelBuffer(width: width, height: height, bytes: bytes)
    }

    /// Decodes any image into straight sRGB pixels at its own size.
    init?(cgImage: CGImage) {
        let (width, height) = (cgImage.width, cgImage.height)
        guard let buffer = PixelBuffer.drawing(width: width, height: height, { context in
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        }) else { return nil }
        self = buffer
    }

    /// An opaque image of the buffer (alpha is ignored).
    func makeCGImage() -> CGImage? {
        let info = CGImageAlphaInfo.noneSkipLast.rawValue
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: width * Self.bytesPerPixel, space: Self.colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}
