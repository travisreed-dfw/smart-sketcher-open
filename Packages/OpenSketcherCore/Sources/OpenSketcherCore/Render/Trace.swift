import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

/// Trace mode: turns a photo into dark lines on white (SPEC §3.2) with Core Image's
/// edge filter and a threshold, so a child has something to trace.
enum Trace {
    /// Software rendering with colour management off keeps the result the same on
    /// every machine, which the golden tests rely on.
    private static let context = CIContext(options: [
        .useSoftwareRenderer: true,
        .workingColorSpace: NSNull(),
        .outputColorSpace: NSNull(),
        .cacheIntermediates: false,
    ])

    /// - Parameters:
    ///   - scale: canvas pixels per projector pixel; blur and edge strength follow it
    ///     so the lines look the same at any render size.
    ///   - contentRect: where the picture sits on the canvas (top-left origin). The
    ///     picture's own outline against the letterbox is not drawn as a line.
    static func lineArt(
        _ buffer: PixelBuffer, detail: Double, scale: Int, contentRect: CGRect
    ) -> PixelBuffer? {
        guard let image = buffer.makeCGImage() else { return nil }
        let extent = CGRect(x: 0, y: 0, width: buffer.width, height: buffer.height)
        let blurRadius = 0.3 * Double(scale)

        let grey = CIFilter.colorControls()
        grey.inputImage = CIImage(cgImage: image, options: [.colorSpace: NSNull()])
        grey.saturation = 0
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = grey.outputImage?.clampedToExtent()
        blur.radius = Float(blurRadius)
        let edges = CIFilter.edges()
        edges.inputImage = blur.outputImage
        edges.intensity = Float(scale)
        guard let output = edges.outputImage else { return nil }

        var edgeBytes = [UInt8](repeating: 0, count: buffer.bytes.count)
        edgeBytes.withUnsafeMutableBytes { pointer in
            context.render(
                output, toBitmap: pointer.baseAddress!, rowBytes: buffer.width * PixelBuffer.bytesPerPixel,
                bounds: extent, format: .RGBA8, colorSpace: nil
            )
        }

        let threshold = self.threshold(detail: detail)
        let keep = lineArea(contentRect: contentRect, extent: extent, band: (blurRadius * 2).rounded(.up) + 2)
        // Whole pixels whose centres fall inside the area where lines are wanted.
        let columns = max(0, Int((keep.minX - 0.5).rounded(.up)))..<min(buffer.width, Int((keep.maxX - 0.5).rounded(.up)))
        let rows = max(0, Int((keep.minY - 0.5).rounded(.up)))..<min(buffer.height, Int((keep.maxY - 0.5).rounded(.up)))
        var out = PixelBuffer(
            width: buffer.width, height: buffer.height, bytes: [UInt8](repeating: 255, count: buffer.bytes.count)
        )
        guard !columns.isEmpty, !rows.isEmpty else { return out }
        let ink = UInt8(clamping: threshold)
        edgeBytes.withUnsafeBufferPointer { edges in
            out.bytes.withUnsafeMutableBufferPointer { pixels in
                for y in rows {
                    var index = (y &* buffer.width &+ columns.lowerBound) &* PixelBuffer.bytesPerPixel
                    for _ in columns {
                        if edges[index] >= ink || edges[index &+ 1] >= ink || edges[index &+ 2] >= ink {
                            pixels[index] = 0
                            pixels[index &+ 1] = 0
                            pixels[index &+ 2] = 0
                        }
                        index &+= PixelBuffer.bytesPerPixel
                    }
                }
            }
        }
        return out
    }

    /// The filter output (0...255) at which a pixel becomes part of a line. Core
    /// Image's edge filter answers with the *square* of the local contrast, so the
    /// cut-off is chosen as a contrast (80 = only bold edges, 10 = nearly everything)
    /// and squared to match.
    static func threshold(detail: Double) -> Int {
        let range = EditRecipe.traceDetailRange
        let detail = min(max(detail, range.lowerBound), range.upperBound)
        let contrast = 80 - 70 * detail
        return max(1, Int((contrast * contrast / 255).rounded()))
    }

    /// The content rectangle, pulled in by `band` on every side that is a visible
    /// boundary against the letterbox.
    private static func lineArea(contentRect: CGRect, extent: CGRect, band: Double) -> CGRect {
        var (minX, minY, maxX, maxY) = (contentRect.minX, contentRect.minY, contentRect.maxX, contentRect.maxY)
        if minX > extent.minX + 0.5 { minX += band }
        if minY > extent.minY + 0.5 { minY += band }
        if maxX < extent.maxX - 0.5 { maxX -= band }
        if maxY < extent.maxY - 0.5 { maxY -= band }
        return CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
    }
}
