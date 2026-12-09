#if canImport(CoreGraphics)
import CoreGraphics

public extension Frame {
    /// Encodes an image, stretching it to exactly 160 x 128. Fitting, cropping and
    /// editing are the caller's job; transparency is flattened onto white.
    init?(cgImage: CGImage) {
        let width = Frame.width
        let height = Frame.height
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            context.fill(rect)
            context.interpolationQuality = .high
            context.draw(cgImage, in: rect)
            return true
        }
        guard drawn else { return nil }
        self.init(rgba: pixels)
    }

    /// The frame as the projector will show it (after RGB565 quantisation).
    func cgImage() -> CGImage? {
        let data = rgba()
        guard let provider = CGDataProvider(data: CFDataCreate(nil, data, data.count)) else { return nil }
        return CGImage(
            width: Frame.width, height: Frame.height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: Frame.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}
#endif
