import CoreGraphics

/// Where a source lands on the canvas for a given recipe: pure geometry, no pixels.
/// Canvas coordinates here have the origin at the top-left and y pointing down.
struct Placement: Equatable {
    /// Maps the source's unit square (top-left origin) onto the canvas.
    let transform: CGAffineTransform
    /// The canvas rectangle covered by the (cropped) content.
    let contentRect: CGRect

    init(sourceSize: CGSize, recipe: EditRecipe, canvasSize: CGSize) {
        let turns = recipe.normalisedTurns
        let turned = turns.isMultiple(of: 2)
            ? sourceSize : CGSize(width: sourceSize.height, height: sourceSize.width)
        let crop = (recipe.crop ?? .full).clamped
        let cropSize = CGSize(width: crop.width * turned.width, height: crop.height * turned.height)

        let scaleX = canvasSize.width / max(cropSize.width, 1)
        let scaleY = canvasSize.height / max(cropSize.height, 1)
        let base = recipe.fit == .fit ? min(scaleX, scaleY) : max(scaleX, scaleY)
        let zoom = min(max(recipe.zoom, EditRecipe.zoomRange.lowerBound), EditRecipe.zoomRange.upperBound)
        let scale = base * zoom

        let centre = CGPoint(
            x: canvasSize.width * (0.5 + recipe.panX), y: canvasSize.height * (0.5 + recipe.panY)
        )
        let size = CGSize(width: cropSize.width * scale, height: cropSize.height * scale)
        contentRect = CGRect(
            x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height
        )

        // Turned unit square -> canvas: the crop's centre lands on `centre`.
        let place = CGAffineTransform(
            a: turned.width * scale, b: 0, c: 0, d: turned.height * scale,
            tx: centre.x - (crop.x + crop.width / 2) * turned.width * scale,
            ty: centre.y - (crop.y + crop.height / 2) * turned.height * scale
        )
        transform = Self.orientation(turns: turns, flipH: recipe.flipHorizontal, flipV: recipe.flipVertical)
            .concatenating(place)
    }

    /// Source unit square -> turned unit square: flips first, then clockwise turns.
    static func orientation(turns: Int, flipH: Bool, flipV: Bool) -> CGAffineTransform {
        let flip = CGAffineTransform(
            a: flipH ? -1 : 1, b: 0, c: 0, d: flipV ? -1 : 1, tx: flipH ? 1 : 0, ty: flipV ? 1 : 0
        )
        let turn: CGAffineTransform = switch turns {
        case 1: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1, ty: 0)   // (p, q) -> (1 - q, p)
        case 2: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 1, ty: 1)  // (1 - p, 1 - q)
        case 3: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 1)   // (q, 1 - p)
        default: .identity
        }
        return flip.concatenating(turn)
    }

    /// Draws `image` onto a transparent canvas. The result is premultiplied RGBA.
    func draw(_ image: CGImage, canvasWidth: Int, canvasHeight: Int) -> PixelBuffer? {
        PixelBuffer.drawing(width: canvasWidth, height: canvasHeight) { context in
            context.interpolationQuality = .high
            // Switch to the top-left origin this type's maths uses.
            context.translateBy(x: 0, y: CGFloat(canvasHeight))
            context.scaleBy(x: 1, y: -1)
            context.clip(to: contentRect)
            context.concatenate(transform)
            // Core Graphics draws images bottom-up; turn the unit square back over.
            context.translateBy(x: 0, y: 1)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
    }
}
