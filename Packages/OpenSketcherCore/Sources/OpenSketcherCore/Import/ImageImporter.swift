import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The decoding half of the one import path (SPEC §11.1): validate, cap, downscale,
/// re-encode. Pure and thread-safe; `LibraryStore.importImage` is the only caller
/// that stores the result. Decoding goes through ImageIO only (SPEC §8).
public enum ImageImporter {
    /// The same cap the Share extension applies before depositing.
    public static let maxByteCount = SharedInbox.maxByteCount
    /// The longest side, in pixels, an incoming image may have.
    public static let maxPixelDimension = 16_384
    /// The most pixels an incoming image may have in total.
    public static let maxPixelCount = 100_000_000
    /// Stored originals are downscaled to this on the long side.
    public static let maxStoredDimension = 2048

    /// What the bytes claim to be, judged from the bytes themselves.
    public enum Format: Equatable, Sendable {
        case raster, svg, pdf
    }

    /// An image ready to store.
    public struct Prepared: Sendable {
        /// PNG, at most `maxStoredDimension` on the long side, upright.
        public let png: Data
        public let pixelWidth: Int
        public let pixelHeight: Int
    }

    public static func format(of data: Data) -> Format {
        if data.starts(with: Array("%PDF".utf8)) { return .pdf }
        return SVGDocument.looksLikeSVG(data) ? .svg : .raster
    }

    /// Whether these bytes are a picture the import path can take: an SVG, or a raster
    /// image ImageIO recognises. A cheap header check; no pixels are decoded. The Share
    /// extension asks this before depositing, so it never reports success for bytes
    /// the app will then refuse.
    public static func isReadable(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }
        switch format(of: data) {
        case .pdf: return false
        case .svg: return true
        case .raster:
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let type = CGImageSourceGetType(source), CGImageSourceGetCount(source) > 0
            else { return false }
            return UTType(type as String)?.conforms(to: .pdf) != true
        }
    }

    /// Validates and normalises raster image data. Throws `ImportError`.
    public static func prepare(_ data: Data) throws -> Prepared {
        guard !data.isEmpty else { throw ImportError.empty }
        guard data.count <= maxByteCount else { throw ImportError.fileTooLarge }
        guard format(of: data) != .pdf else { throw ImportError.pdfNotSupported }

        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
              let type = CGImageSourceGetType(source), CGImageSourceGetCount(source) > 0
        else { throw ImportError.unsupportedFormat }
        if let kind = UTType(type as String), kind.conforms(to: .pdf) { throw ImportError.pdfNotSupported }

        // Read the size from the header before decoding any pixels.
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0
        else { throw ImportError.decodeFailed }
        guard max(width, height) <= maxPixelDimension, width * height <= maxPixelCount else {
            throw ImportError.dimensionsTooLarge
        }

        // First frame only (GIF), EXIF rotation applied, never larger than the cap.
        guard let image = downscaled(source, maxDimension: maxStoredDimension),
              let png = pngData(image)
        else { throw ImportError.decodeFailed }
        return Prepared(png: png, pixelWidth: image.width, pixelHeight: image.height)
    }

    private static func downscaled(_ source: CGImageSource, maxDimension: Int) -> CGImage? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    /// The middle of a photo as a square JPEG, upright: the whole short side, with
    /// the long side trimmed equally at both ends. This is what the app's camera
    /// hands on (SPEC §3.2). Nil when the bytes are not a picture.
    public static func centredSquare(_ photo: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(photo as CFData, nil),
              let upright = downscaled(source, maxDimension: maxSquareSourceDimension)
        else { return nil }
        let side = min(upright.width, upright.height)
        let area = CGRect(x: (upright.width - side) / 2, y: (upright.height - side) / 2, width: side, height: side)
        let output = NSMutableData()
        guard let square = upright.cropping(to: area),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, square, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    /// A 4:3 photo this long still leaves a square larger than `maxStoredDimension`.
    static let maxSquareSourceDimension = 4096

    public static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// Decodes a file this package stored earlier.
    static func decodeStored(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
