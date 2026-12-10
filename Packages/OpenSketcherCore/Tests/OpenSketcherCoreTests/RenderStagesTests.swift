import CoreGraphics
import Foundation
import Testing
@testable import OpenSketcherCore

@Suite struct DownsampleTests {
    @Test func aThinDarkLineSurvivesInsteadOfTurningGrey() {
        // One black sub-pixel column in every 4-wide block of white.
        let source = TestImages.buffer(width: 16, height: 8) { x, _ in x == 5 ? .black : .white }
        let small = Downsample.linePreserving(source, factor: 4)
        #expect(small.width == 4 && small.height == 2)
        #expect(small.color(x: 1, y: 0) == .black)
        #expect(small.color(x: 0, y: 0) == .white)
        #expect(small.color(x: 2, y: 1) == .white)
    }

    @Test func colouredBlocksAreAveragedNotDarkened() {
        // Half red, half blue inside each block: real colour, so a plain average.
        let source = TestImages.buffer(width: 4, height: 4) { x, _ in x < 2 ? TestImages.red : TestImages.blue }
        let small = Downsample.linePreserving(source, factor: 4)
        #expect(small.color(x: 0, y: 0) == PixelColor(red: 128, green: 0, blue: 128))
    }

    @Test func aDarkLineOnAColouredFillIsAveraged() {
        // The neutral rule must not fire for a block that contains colour.
        let source = TestImages.buffer(width: 4, height: 4) { x, _ in x == 0 ? .black : TestImages.yellow }
        let pixel = Downsample.linePreserving(source, factor: 4).color(x: 0, y: 0)
        #expect(pixel == PixelColor(red: 191, green: 191, blue: 0))
    }

    @Test func greysNearTheToleranceStillCountAsNeutral() {
        let tinted = PixelColor(red: 200, green: 200, blue: UInt8(200 - Downsample.neutralTolerance))
        let source = TestImages.buffer(width: 4, height: 4) { x, y in x == 3 && y == 3 ? PixelColor(red: 30, green: 30, blue: 30) : tinted }
        #expect(Downsample.linePreserving(source, factor: 4).color(x: 0, y: 0) == PixelColor(red: 30, green: 30, blue: 30))
    }

    @Test func coverageKeepsAThinLineThinInsteadOfMakingItBlack() {
        // A quarter-pixel line becomes half ink, not a full black pixel; a half-pixel
        // line (and anything thicker) is fully black. Its neighbours stay paper.
        let thin = TestImages.buffer(width: 16, height: 4) { x, _ in x == 5 ? .black : .white }
        let small = Downsample.coverage(thin, factor: 4)
        #expect(small.color(x: 1, y: 0).isClose(to: PixelColor(red: 128, green: 128, blue: 128), tolerance: 2))
        #expect(small.color(x: 0, y: 0) == .white && small.color(x: 2, y: 0) == .white)

        let half = TestImages.buffer(width: 16, height: 4) { x, _ in x == 5 || x == 6 ? .black : .white }
        #expect(Downsample.coverage(half, factor: 4).color(x: 1, y: 0) == .black)
    }

    @Test func coverageTreatsLightInkOnDarkPaperTheSameWay() {
        let thin = TestImages.buffer(width: 16, height: 4) { x, _ in x == 5 ? .white : .black }
        let small = Downsample.coverage(thin, factor: 4, lightInk: true)
        #expect(small.color(x: 1, y: 0).isClose(to: PixelColor(red: 128, green: 128, blue: 128), tolerance: 2))
        #expect(small.color(x: 0, y: 0) == .black)
    }

    @Test func factorOneIsTheIdentity() {
        let source = TestImages.buffer(width: 3, height: 2) { x, y in PixelColor(red: UInt8(x * 40), green: UInt8(y * 90), blue: 7) }
        #expect(Downsample.linePreserving(source, factor: 1) == source)
    }
}

@Suite struct LineThicknessTests {
    private func lineWidth(_ buffer: PixelBuffer, row: Int = 10) -> Int {
        (0..<buffer.width).filter { buffer.color(x: $0, y: row).luma < 128 }.count
    }

    private let line = TestImages.buffer(width: 40, height: 20) { x, _ in (18..<22).contains(x) ? .black : .white }

    @Test func positivePassesGrowDarkStrokes() {
        var buffer = line
        LineThickness.apply(&buffer, passes: 2)
        #expect(lineWidth(buffer) == 8)
    }

    @Test func negativePassesShrinkThem() {
        var buffer = line
        LineThickness.apply(&buffer, passes: -1)
        #expect(lineWidth(buffer) == 2)
    }

    @Test func zeroPassesChangeNothing() {
        var buffer = line
        LineThickness.apply(&buffer, passes: 0)
        #expect(buffer == line)
    }
}

@Suite struct ToneTests {
    @Test func neutralSettingsGiveTheIdentityTable() {
        #expect(Tone.lookupTable(brightness: 0, contrast: 0) == (0..<256).map { UInt8($0) })
    }

    @Test func brightnessShiftsAndClamps() {
        let table = Tone.lookupTable(brightness: 0.5, contrast: 0)
        #expect(table[0] == 128)
        #expect(table[200] == 255)
        #expect(Tone.lookupTable(brightness: -5, contrast: 0) == Tone.lookupTable(brightness: -1, contrast: 0))
    }

    @Test func contrastPivotsOnMidGrey() {
        let more = Tone.lookupTable(brightness: 0, contrast: 1)
        #expect(more[64] == 0 && more[192] == 255)
        let none = Tone.lookupTable(brightness: 0, contrast: -1)
        #expect(Set(none).count == 1)
    }

    @Test func transparencyIsFlattenedOntoTheBackground() {
        // Premultiplied: fully clear, half-black, opaque red.
        let content = PixelBuffer(width: 3, height: 1, bytes: [0, 0, 0, 0, 0, 0, 0, 128, 255, 0, 0, 255])
        var recipe = EditRecipe()
        recipe.background = PixelColor(red: 0, green: 0, blue: 200)
        let flat = Tone.flatten(content, recipe: recipe)
        #expect(flat.color(x: 0, y: 0) == recipe.background)
        #expect(flat.color(x: 1, y: 0).isClose(to: PixelColor(red: 0, green: 0, blue: 100), tolerance: 2))
        #expect(flat.color(x: 2, y: 0) == TestImages.red)
        #expect(flat.bytes[3] == 255 && flat.bytes[7] == 255)
    }

    @Test func brightnessTouchesTheContentButNotTheBackground() {
        let content = PixelBuffer(width: 2, height: 1, bytes: [0, 0, 0, 0, 100, 100, 100, 255])
        var recipe = EditRecipe()
        recipe.brightness = 0.2
        let flat = Tone.flatten(content, recipe: recipe)
        #expect(flat.color(x: 0, y: 0) == .white)
        #expect(flat.color(x: 1, y: 0) == PixelColor(red: 151, green: 151, blue: 151))
    }

    @Test func invertFlipsEveryChannel() {
        var buffer = PixelBuffer(width: 1, height: 1, fill: PixelColor(red: 0, green: 100, blue: 255))
        Tone.invert(&buffer)
        #expect(buffer.color(x: 0, y: 0) == PixelColor(red: 255, green: 155, blue: 0))
        #expect(buffer.bytes[3] == 255)
    }
}

@Suite struct PlacementTests {
    private let canvas = CGSize(width: 640, height: 512)

    private func rect(_ recipe: EditRecipe, source: CGSize = CGSize(width: 400, height: 200)) -> CGRect {
        Placement(sourceSize: source, recipe: recipe, canvasSize: canvas).contentRect
    }

    @Test func fitLetterboxesAndFillCovers() {
        #expect(rect(EditRecipe(fit: .fit)) == CGRect(x: 0, y: 96, width: 640, height: 320))
        #expect(rect(EditRecipe(fit: .fill)) == CGRect(x: -192, y: 0, width: 1024, height: 512))
    }

    @Test func zoomAndPanMoveTheContent() {
        var recipe = EditRecipe()
        recipe.zoom = 2
        recipe.panX = 0.25
        recipe.panY = -0.5
        #expect(rect(recipe) == CGRect(x: -160, y: -320, width: 1280, height: 640))
    }

    @Test func zoomIsClampedToItsRange() {
        var recipe = EditRecipe()
        recipe.zoom = 1000
        #expect(abs(rect(recipe).width - 640 * EditRecipe.zoomRange.upperBound) < 0.001)
    }

    @Test func aQuarterTurnSwapsTheFittedShape() {
        var recipe = EditRecipe()
        recipe.quarterTurns = 1
        #expect(rect(recipe) == CGRect(x: 192, y: 0, width: 256, height: 512))
        recipe.quarterTurns = -3 // the same turn, written the other way round
        #expect(rect(recipe) == CGRect(x: 192, y: 0, width: 256, height: 512))
    }

    @Test func cropFitsTheChosenPartOnly() {
        var recipe = EditRecipe()
        recipe.crop = CropRect(x: 0.5, y: 0, width: 0.5, height: 1) // right half: 200 x 200
        #expect(rect(recipe) == CGRect(x: 64, y: 0, width: 512, height: 512))
        let placement = Placement(sourceSize: CGSize(width: 400, height: 200), recipe: recipe, canvasSize: canvas)
        // The centre of the right half lands in the middle of the canvas.
        let centre = CGPoint(x: 0.75, y: 0.5).applying(placement.transform)
        #expect(abs(centre.x - 320) < 0.001 && abs(centre.y - 256) < 0.001)
    }

    @Test func orientationMapsCornersAsDocumented() {
        let topLeft = CGPoint.zero
        #expect(topLeft.applying(Placement.orientation(turns: 1, flipH: false, flipV: false)) == CGPoint(x: 1, y: 0))
        #expect(topLeft.applying(Placement.orientation(turns: 2, flipH: false, flipV: false)) == CGPoint(x: 1, y: 1))
        #expect(topLeft.applying(Placement.orientation(turns: 3, flipH: false, flipV: false)) == CGPoint(x: 0, y: 1))
        #expect(topLeft.applying(Placement.orientation(turns: 0, flipH: true, flipV: false)) == CGPoint(x: 1, y: 0))
        #expect(topLeft.applying(Placement.orientation(turns: 0, flipH: false, flipV: true)) == CGPoint(x: 0, y: 1))
    }
}

@Suite struct EditRecipeTests {
    @Test func roundTripsThroughJSON() throws {
        var recipe = EditRecipe(fit: .fill)
        recipe.quarterTurns = 3
        recipe.flipVertical = true
        recipe.crop = CropRect(x: 0.1, y: 0.2, width: 0.5, height: 0.6)
        recipe.zoom = 2.5
        recipe.panX = -0.25
        recipe.background = PixelColor(red: 1, green: 2, blue: 3)
        recipe.brightness = 0.3
        recipe.contrast = -0.4
        recipe.invert = true
        recipe.trace = true
        recipe.traceDetail = 0.8
        recipe.lineThickness = 2
        let decoded = try JSONDecoder().decode(EditRecipe.self, from: JSONEncoder().encode(recipe))
        #expect(decoded == recipe)
    }

    @Test func missingKeysTakeTheirDefaults() throws {
        let decoded = try JSONDecoder().decode(EditRecipe.self, from: Data(#"{"invert":true}"#.utf8))
        var expected = EditRecipe()
        expected.invert = true
        #expect(decoded == expected)
        #expect(decoded.background == .white && decoded.fit == .fit)
    }

    @Test func fourClockwiseTurnsComeBackToTheStart() {
        var recipe = EditRecipe()
        recipe.crop = CropRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
        recipe.panX = 0.2
        recipe.panY = -0.1
        let start = recipe
        for _ in 0..<4 { recipe.rotateClockwise() }
        #expect(recipe.quarterTurns == start.quarterTurns)
        #expect(abs(recipe.panX - start.panX) < 1e-9 && abs(recipe.panY - start.panY) < 1e-9)
        #expect(abs(recipe.crop!.x - 0.1) < 1e-9 && abs(recipe.crop!.height - 0.4) < 1e-9)
        recipe.rotateClockwise()
        recipe.rotateCounterClockwise()
        #expect(recipe.quarterTurns == 0)
    }

    @Test func flipsActOnThePictureAsShown() {
        var recipe = EditRecipe()
        recipe.rotateClockwise()
        recipe.flipHorizontally()
        // After a quarter turn, a left-right flip on screen is a top-bottom flip of the original.
        #expect(recipe.flipVertical && !recipe.flipHorizontal)
        recipe.flipHorizontally()
        #expect(!recipe.flipVertical)
        recipe.flipVertically()
        #expect(recipe.flipHorizontal)
    }

    @Test func resetGeometryKeepsTone() {
        var recipe = EditRecipe()
        recipe.zoom = 3
        recipe.quarterTurns = 2
        recipe.invert = true
        #expect(!recipe.isIdentityGeometry)
        recipe.resetGeometry()
        #expect(recipe.isIdentityGeometry && recipe.invert)
    }

    @Test func cropIsClampedIntoTheUnitSquare() {
        let crop = CropRect(x: 0.9, y: -1, width: 0.5, height: 0).clamped
        #expect(crop.x == 0.5 && crop.y == 0 && crop.width == 0.5 && crop.height == 0.01)
    }
}
