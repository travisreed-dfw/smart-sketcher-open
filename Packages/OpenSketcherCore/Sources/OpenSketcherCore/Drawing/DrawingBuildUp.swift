import PencilKit

/// The build-up helper (SPEC §3.5): one drawing becomes a lesson whose first step
/// shows the first strokes and each later step adds more, in the order drawn.
public enum DrawingBuildUp {
    public static let stepCountRange = 2...12

    /// Up to `count` cumulative drawings; the last is the whole drawing. A drawing
    /// with fewer strokes than `count` yields one step per stroke.
    public static func steps(of spec: DrawingSpec, count: Int) throws -> [DrawingSpec] {
        let strokes = try spec.drawing().strokes
        let count = min(max(count, 1), strokes.count)
        guard count > 0 else { return [] }
        return (1...count).map { step in
            // Spread the strokes evenly; round up so the last step always has them all.
            let shown = (step * strokes.count + count - 1) / count
            return DrawingSpec(drawing: PKDrawing(strokes: Array(strokes.prefix(shown))), canvasSize: spec.canvasSize)
        }
    }
}
