import CoreGraphics
import Foundation
import SketcherKit
import Testing
@testable import OpenSketcherCore

@Suite struct RenderPipelineTests {
    private func frame(_ image: CGImage, _ edit: (inout EditRecipe) -> Void = { _ in }) throws -> Frame {
        var recipe = EditRecipe()
        edit(&recipe)
        return try RenderPipeline.render(.image(image), recipe: recipe).frame
    }

    /// The frame's four corner regions, sampled away from any edges.
    private func corners(_ frame: Frame) -> [PixelColor] {
        let (left, right, top, bottom) = (Frame.width / 4, Frame.width * 3 / 4, Frame.height / 4, Frame.height * 3 / 4)
        return [frame.color(x: left, y: top), frame.color(x: right, y: top),
                frame.color(x: left, y: bottom), frame.color(x: right, y: bottom)]
    }

    private func expectCorners(_ frame: Frame, _ expected: [PixelColor], sourceLocation: SourceLocation = #_sourceLocation) {
        for (actual, wanted) in zip(corners(frame), expected) {
            #expect(actual.isClose(to: wanted), "\(actual) is not \(wanted)", sourceLocation: sourceLocation)
        }
    }

    private let red = TestImages.red
    private let green = TestImages.green
    private let blue = TestImages.blue
    private let yellow = TestImages.yellow

    @Test func anUneditedImageKeepsItsOrientation() throws {
        expectCorners(try frame(TestImages.quadrants()), [red, green, blue, yellow])
    }

    @Test func rotationIsClockwise() throws {
        // A 5:4 source fills the frame; turned, it is fitted with bars left and right.
        let turned = try frame(TestImages.quadrants()) { $0.rotateClockwise(); $0.fit = .fill }
        expectCorners(turned, [blue, red, yellow, green])
        let upsideDown = try frame(TestImages.quadrants()) { $0.quarterTurns = 2 }
        expectCorners(upsideDown, [yellow, blue, green, red])
    }

    @Test func flipsMirrorThePicture() throws {
        expectCorners(try frame(TestImages.quadrants()) { $0.flipHorizontally() }, [green, red, yellow, blue])
        expectCorners(try frame(TestImages.quadrants()) { $0.flipVertically() }, [blue, yellow, red, green])
    }

    @Test func cropShowsOnlyTheChosenPart() throws {
        let cropped = try frame(TestImages.quadrants()) {
            $0.crop = CropRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        }
        expectCorners(cropped, [yellow, yellow, yellow, yellow])
    }

    @Test func fitLetterboxesWithTheBackgroundAndFillCovers() throws {
        let wide = TestImages.solid(red, width: 200, height: 50)
        let background = PixelColor(red: 0, green: 0, blue: 255)
        let fitted = try frame(wide) { $0.background = background }
        #expect(fitted.color(x: Frame.width / 2, y: 4).isClose(to: background))
        #expect(fitted.color(x: Frame.width / 2, y: Frame.height / 2).isClose(to: red))
        #expect(fitted.color(x: Frame.width / 2, y: Frame.height - 5).isClose(to: background))
        let filled = try frame(wide) { $0.fit = .fill; $0.background = background }
        #expect(filled.color(x: Frame.width / 2, y: 4).isClose(to: red))
    }

    @Test func panMovesAndZoomEnlarges() throws {
        let dot = TestImages.image(width: Frame.width, height: Frame.height) { x, y in
            (70..<90).contains(x) && (54..<74).contains(y) ? .black : .white
        }
        let plain = try #require(try frame(dot).darkBounds)
        let panned = try #require(try frame(dot) { $0.panX = 0.25 }.darkBounds)
        #expect(panned.minX - plain.minX == Frame.width / 4)
        let zoomed = try #require(try frame(dot) { $0.zoom = 2 }.darkBounds)
        #expect(abs((zoomed.maxX - zoomed.minX) - 2 * (plain.maxX - plain.minX)) <= 3)
    }

    @Test func transparentAreasShowTheBackground() throws {
        // A clear image with an opaque black square in the middle.
        let image = try #require(PixelBuffer.drawing(width: Frame.width, height: Frame.height) { context in
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.fill(CGRect(x: 60, y: 44, width: 40, height: 40))
        }?.premultipliedImage())
        let background = PixelColor(red: 255, green: 255, blue: 0)
        let result = try frame(image) { $0.background = background }
        #expect(result.color(x: 5, y: 5).isClose(to: background))
        #expect(result.color(x: 80, y: 64).isClose(to: .black))
        #expect(try frame(image).color(x: 5, y: 5) == .white) // white is the default
    }

    @Test func aHairlineSurvivesTheDownscale() throws {
        // One source pixel wide at the canvas's own 4x size: a quarter of a projector pixel.
        let hairline = TestImages.image(width: Frame.width * 4, height: Frame.height * 4) { x, _ in x == 322 ? .black : .white }
        let result = try frame(hairline)
        #expect(result.color(x: 80, y: 64).luma < 40)
        #expect(result.color(x: 79, y: 64) == .white && result.color(x: 81, y: 64) == .white)
    }

    @Test func invertSwapsLightAndDarkIncludingTheBackground() throws {
        let result = try frame(TestImages.solid(.black, width: 200, height: 50)) { $0.invert = true }
        #expect(result.color(x: 80, y: 64) == .white)
        #expect(result.color(x: 80, y: 3) == .black)
    }

    @Test func brightnessAndContrastChangeTheContent() throws {
        let grey = TestImages.solid(PixelColor(red: 100, green: 100, blue: 100), width: Frame.width, height: Frame.height)
        let base = try frame(grey).color(x: 80, y: 64).luma
        #expect(try frame(grey) { $0.brightness = 0.3 }.color(x: 80, y: 64).luma > base + 50)
        #expect(try frame(grey) { $0.contrast = 0.5 }.color(x: 80, y: 64).luma < base - 20)
    }

    @Test func lineThicknessGrowsAndShrinksStrokes() throws {
        let bar = TestImages.image(width: Frame.width, height: Frame.height) { x, _ in (76..<84).contains(x) ? .black : .white }
        func width(_ frame: Frame) -> Int { (0..<Frame.width).filter { frame.color(x: $0, y: 64).luma < 128 }.count }
        let plain = width(try frame(bar))
        #expect(width(try frame(bar) { $0.lineThickness = 4 }) > plain)
        #expect(width(try frame(bar) { $0.lineThickness = -4 }) < plain)
        // Out-of-range values are clamped, not trusted.
        #expect(try frame(bar) { $0.lineThickness = 400 } == frame(bar) { $0.lineThickness = 4 })
    }

    @Test func traceTurnsAPhotoIntoDarkLinesOnWhite() throws {
        let photo = TestImages.photo()
        let traced = try frame(photo) { $0.trace = true }
        // Only black and white, mostly white, with a real amount of line.
        var colours = Set<PixelColor>()
        for y in 0..<Frame.height { for x in 0..<Frame.width { colours.insert(traced.color(x: x, y: y)) } }
        #expect(colours == [.black, .white])
        #expect((300...6000).contains(traced.darkPixelCount))
        // The middle of the flat dark disc has no edges, so no lines.
        #expect(traced.color(x: 48, y: 64) == .white)
        // More detail keeps more lines.
        let fine = try frame(photo) { $0.trace = true; $0.traceDetail = 1 }
        let coarse = try frame(photo) { $0.trace = true; $0.traceDetail = 0 }
        #expect(fine.darkPixelCount >= traced.darkPixelCount)
        #expect(coarse.darkPixelCount <= traced.darkPixelCount)
    }

    @Test func tracingDoesNotOutlineTheLetterbox() throws {
        // A flat grey picture has no edges of its own; its border must not become one.
        let flat = TestImages.solid(PixelColor(red: 90, green: 90, blue: 90), width: 200, height: 50)
        #expect(try frame(flat) { $0.trace = true } == .white)
    }

    @Test func previewsComeFromTheSamePass() throws {
        let result = try RenderPipeline.render(.image(TestImages.photo()))
        #expect(result.preview.width == Frame.width * RenderPipeline.supersample)
        #expect(result.preview.height == Frame.height * RenderPipeline.supersample)
        // "As projected" is the frame, decoded: exactly what a projector would show.
        #expect(PixelBuffer(cgImage: result.projected)?.bytes == result.frame.rgba())
        #expect(result.projected.width == Frame.width && result.projected.height == Frame.height)
        // The frame is the line-preserving downsample of the preview, nothing else.
        let preview = try #require(PixelBuffer(cgImage: result.preview))
        let small = Downsample.linePreserving(preview, factor: RenderPipeline.supersample)
        #expect(Frame(rgba: small.bytes) == result.frame)
    }

    @Test func exportIsTheSamePictureAtAChosenSize() throws {
        let image = try RenderPipeline.export(.image(TestImages.quadrants()), scale: 8)
        #expect(image.width == Frame.width * 8 && image.height == Frame.height * 8)
        let pixels = try #require(PixelBuffer(cgImage: image))
        #expect(pixels.color(x: 10, y: 10).isClose(to: red))
        #expect(pixels.color(x: image.width - 10, y: image.height - 10).isClose(to: yellow))
    }

    @Test func renderingIsRepeatable() throws {
        var recipe = EditRecipe(fit: .fill)
        recipe.trace = true
        let first = try RenderPipeline.render(.image(TestImages.photo()), recipe: recipe).frame
        let second = try RenderPipeline.render(.image(TestImages.photo()), recipe: recipe).frame
        #expect(first == second)
    }
}
