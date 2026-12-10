import Foundation
import PencilKit
import SketcherKit

/// A saved drawing: PencilKit's own data plus the size of the canvas it was drawn on.
/// Rendered through `RenderPipeline`; editable again on iPhone and iPad.
public struct DrawingSpec: Codable, Equatable, Hashable, Sendable {
    /// A canvas with the projector's shape. Any multiple works; this is the default.
    public static let defaultCanvasSize = CGSize(width: Frame.width * 4, height: Frame.height * 4)
    /// The thinnest stroke, in projector pixels, that is left alone when rendering.
    public static let minimumStrokeWidth = 1.5

    /// `PKDrawing.dataRepresentation()`.
    public var data: Data
    public var canvasWidth: Double
    public var canvasHeight: Double

    public init(data: Data, canvasSize: CGSize = DrawingSpec.defaultCanvasSize) {
        self.data = data
        canvasWidth = canvasSize.width
        canvasHeight = canvasSize.height
    }

    public init(drawing: PKDrawing, canvasSize: CGSize = DrawingSpec.defaultCanvasSize) {
        self.init(data: drawing.dataRepresentation(), canvasSize: canvasSize)
    }

    public var canvasSize: CGSize { CGSize(width: max(canvasWidth, 1), height: max(canvasHeight, 1)) }

    public func drawing() throws -> PKDrawing {
        do { return try PKDrawing(data: data) } catch { throw RenderError.invalidDrawing }
    }

    public var strokeCount: Int { (try? drawing().strokes.count) ?? 0 }
}

extension PKDrawing {
    /// A copy in which every stroke is at least `minimumWidth` canvas points wide, so
    /// a fine pen line is still there after the downscale to the projector (SPEC §3.5).
    func thickened(minimumWidth: CGFloat) -> PKDrawing {
        PKDrawing(strokes: strokes.map { stroke in
            let stretch = max(sqrt(abs(stroke.transform.a * stroke.transform.d - stroke.transform.b * stroke.transform.c)), 0.001)
            let widest = stroke.path.map { max($0.size.width, $0.size.height) * stretch }.max() ?? 0
            guard widest > 0, widest < minimumWidth else { return stroke }
            let factor = minimumWidth / widest
            let points = stroke.path.map { point in
                PKStrokePoint(
                    location: point.location, timeOffset: point.timeOffset,
                    size: CGSize(width: point.size.width * factor, height: point.size.height * factor),
                    opacity: point.opacity, force: point.force, azimuth: point.azimuth, altitude: point.altitude
                )
            }
            var copy = stroke
            copy.path = PKStrokePath(controlPoints: points, creationDate: stroke.path.creationDate)
            return copy
        })
    }
}
