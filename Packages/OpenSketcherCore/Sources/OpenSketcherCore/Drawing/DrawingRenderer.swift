import CoreGraphics
import PencilKit
import SketcherKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Turns a `DrawingSpec` into a transparent picture of its strokes. The result enters
/// `RenderPipeline` like any other picture.
enum DrawingRenderer {
    static func image(_ spec: DrawingSpec, scale: Int) throws -> CGImage {
        let canvas = spec.canvasSize
        let pointsPerPixel = canvas.width / CGFloat(Frame.width)
        let drawing = try spec.drawing().thickened(minimumWidth: DrawingSpec.minimumStrokeWidth * pointsPerPixel)
        let rect = CGRect(origin: .zero, size: canvas)
        let imageScale = CGFloat(Frame.width * scale) / canvas.width
        guard let image = lightAppearanceImage(of: drawing, rect: rect, scale: imageScale) else {
            throw RenderError.renderFailed
        }
        return image
    }

    /// PencilKit adapts ink colours to the current appearance (black ink turns white
    /// in dark mode). The projector always gets the light rendering.
    private static func lightAppearanceImage(of drawing: PKDrawing, rect: CGRect, scale: CGFloat) -> CGImage? {
        #if canImport(UIKit)
        var image: CGImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = drawing.image(from: rect, scale: scale).cgImage
        }
        return image
        #else
        var image: CGImage?
        let render = { image = drawing.image(from: rect, scale: scale).cgImage(forProposedRect: nil, context: nil, hints: nil) }
        if let light = NSAppearance(named: .aqua) {
            light.performAsCurrentDrawingAppearance(render)
        } else {
            render()
        }
        return image
        #endif
    }
}
