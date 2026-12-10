import CoreGraphics
import SketcherKit

/// Something that can be projected.
public enum RenderSource: Sendable {
    case image(CGImage)
    case text(TextSpec)
    case drawing(DrawingSpec)
}

public enum RenderError: Error, Equatable, Sendable {
    /// The item's stored file or data is missing or unreadable.
    case missingContent
    /// Drawing data that PencilKit cannot read.
    case invalidDrawing
    /// The system could not allocate or draw the image.
    case renderFailed
}

/// The result of one pass through the pipeline.
public struct RenderedImage: Sendable {
    /// What is sent to the projector.
    public let frame: Frame
    /// The same picture before the final downsample, for a sharp on-screen preview.
    public let preview: CGImage

    /// The "as projected" preview: the frame decoded back, pixel for pixel.
    public var projected: CGImage { RenderPipeline.image(of: frame) }
}

/// The one path from anything to a projector `Frame` (SPEC §11.1). Images, text,
/// drawings and sequence steps all pass through `render`; the on-screen previews are
/// by-products of the same pass, so they cannot disagree with what is sent.
///
/// The app reaches it through `ItemRenderer`, which applies feature flags and keeps
/// the work off the main thread.
///
/// Stages: draw the source into a canvas `supersample` times the frame size
/// (turn, flip, crop, fit/fill, zoom, pan) → brightness/contrast → flatten onto the
/// background → trace → line thickness → invert → downsample (line-preserving for
/// pictures, coverage for text and drawings) → RGB565.
public enum RenderPipeline {
    /// Canvas pixels per projector pixel for a normal render (SPEC §4.6).
    public static let supersample = 4
    /// Width over height of the projector frame.
    public static let frameAspect = Double(Frame.width) / Double(Frame.height)

    static func render(_ source: RenderSource, recipe: EditRecipe = EditRecipe()) throws -> RenderedImage {
        let canvas = try canvas(source, recipe: recipe, scale: supersample)
        // Pictures keep their darkest point so thin lines survive. Type and drawings
        // keep the weight they were given: the app made their strokes itself, so
        // none is too thin to survive (SPEC §4.6).
        let small = switch source {
        case .text: Downsample.coverage(canvas, factor: supersample, lightInk: recipe.invert)
        case .drawing: Downsample.coverage(canvas, factor: supersample, lightInk: recipe.invert, gain: 1)
        case .image: Downsample.linePreserving(canvas, factor: supersample)
        }
        guard let frame = Frame(rgba: small.bytes), let preview = canvas.makeCGImage() else {
            throw RenderError.renderFailed
        }
        return RenderedImage(frame: frame, preview: preview)
    }

    /// The edited picture at `scale` times the frame size, for Export / Share.
    static func export(
        _ source: RenderSource, recipe: EditRecipe = EditRecipe(), scale: Int = 16
    ) throws -> CGImage {
        guard let image = try canvas(source, recipe: recipe, scale: min(max(scale, 1), 32)).makeCGImage() else {
            throw RenderError.renderFailed
        }
        return image
    }

    /// A frame as an image, one image pixel per projector pixel. Also what the demo
    /// mode's virtual projector shows.
    public static func image(of frame: Frame) -> CGImage {
        let buffer = PixelBuffer(width: Frame.width, height: Frame.height, bytes: frame.rgba())
        guard let image = buffer.makeCGImage() else {
            preconditionFailure("a frame-sized bitmap can always be wrapped in a CGImage")
        }
        return image
    }

    /// Every stage before the downsample.
    static func canvas(_ source: RenderSource, recipe: EditRecipe, scale: Int) throws -> PixelBuffer {
        let (width, height) = (Frame.width * scale, Frame.height * scale)
        let content: CGImage = switch source {
        case .image(let image): image
        case .text(let spec): try TextRenderer.image(spec, scale: scale)
        case .drawing(let spec): try DrawingRenderer.image(spec, scale: scale)
        }
        let placement = Placement(
            sourceSize: CGSize(width: content.width, height: content.height), recipe: recipe,
            canvasSize: CGSize(width: width, height: height)
        )
        guard let drawn = placement.draw(content, canvasWidth: width, canvasHeight: height) else {
            throw RenderError.renderFailed
        }
        var canvas = Tone.flatten(drawn, recipe: recipe)
        if recipe.trace {
            guard let traced = Trace.lineArt(
                canvas, detail: recipe.traceDetail, scale: scale, contentRect: placement.contentRect
            ) else { throw RenderError.renderFailed }
            canvas = traced
        }
        let range = EditRecipe.lineThicknessRange
        let steps = min(max(recipe.lineThickness, range.lowerBound), range.upperBound)
        // One step is one pass at the normal supersample; keep that width at any scale.
        LineThickness.apply(&canvas, passes: steps * max(1, scale / supersample))
        if recipe.invert { Tone.invert(&canvas) }
        return canvas
    }
}
