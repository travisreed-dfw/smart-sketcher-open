import CoreGraphics
import Foundation
import PencilKit
import SketcherKit
import Testing
@testable import OpenSketcherCore

@Suite struct DrawingTests {
    private func frame(_ spec: DrawingSpec) async throws -> Frame {
        try await gatedFrame(.drawing(spec))
    }

    @Test func aDrawingRendersWhereItWasDrawn() async throws {
        // The house spans x 200...440, y 100...420 on the 640 x 512 canvas: a quarter of that in the frame.
        let bounds = try #require(try await frame(TestDrawings.house()).darkBounds)
        #expect(abs(bounds.minX - 50) <= 2 && abs(bounds.maxX - 110) <= 2)
        #expect(abs(bounds.minY - 25) <= 2 && abs(bounds.maxY - 105) <= 2)
    }

    @Test func inkIsDarkOnWhiteWhateverTheSystemAppearance() async throws {
        let result = try await frame(TestDrawings.house())
        #expect(result.color(x: 2, y: 2) == .white)
        #expect(result.color(x: 80, y: 105).luma < 60) // the floor line
    }

    @Test func hairlineStrokesAreThickenedToSurvive() async throws {
        // Half a canvas point wide: an eighth of a projector pixel.
        let thin = try await frame(TestDrawings.house(width: 0.5))
        let floor = (50...110).filter { thin.color(x: $0, y: 105).luma < 128 }.count
        #expect(floor >= 55, "the floor line should be unbroken, got \(floor) dark pixels of 61")
    }

    @Test func aThinPenLineStaysThinOnTheProjector() async throws {
        // Found on hardware: a fine pen line came out about three pixels thick,
        // because the darkest-point downsample blackens every pixel a stroke touches.
        // A line 1.5 projector pixels wide that does not sit neatly on the pixel grid.
        let line = TestDrawings.drawing([
            TestDrawings.line(from: CGPoint(x: 200, y: 418), to: CGPoint(x: 440, y: 418), width: 6),
        ])
        let thin = try await frame(DrawingSpec(drawing: line))
        let rows = (98...112).filter { thin.color(x: 80, y: $0).luma < 100 }.count
        #expect(rows >= 1 && rows <= 2, "the line is \(rows) pixels thick")
    }

    @Test func thickeningLeavesWideStrokesAlone() throws {
        let drawing = try TestDrawings.house(width: 8).drawing()
        let same = drawing.thickened(minimumWidth: 6)
        #expect(same.strokes.map { $0.path.first?.size } == drawing.strokes.map { $0.path.first?.size })
        let wider = drawing.thickened(minimumWidth: 16)
        #expect(wider.strokes.allSatisfy { $0.path.allSatisfy { abs($0.size.width - 16) < 0.01 } })
        #expect(wider.strokes.count == drawing.strokes.count)
    }

    @Test func aCanvasOfAnotherSizeScalesToTheFrame() async throws {
        // The same picture drawn on a canvas twice as large lands in the same place.
        let big = TestDrawings.drawing([
            TestDrawings.line(from: CGPoint(x: 400, y: 840), to: CGPoint(x: 880, y: 840), width: 16),
        ])
        let spec = DrawingSpec(drawing: big, canvasSize: CGSize(width: 1280, height: 1024))
        let bounds = try #require(try await frame(spec).darkBounds)
        #expect(abs(bounds.minX - 50) <= 2 && abs(bounds.maxX - 110) <= 2 && abs(bounds.minY - 104) <= 2)
    }

    @Test func unreadableDataIsAnError() async {
        #expect(TestProcess.hasBundleIdentifier)
        let spec = DrawingSpec(data: Data([1, 2, 3]))
        await #expect(throws: RenderError.invalidDrawing) { _ = try await gatedFrame(.drawing(spec)) }
        #expect(spec.strokeCount == 0)
    }

    @Test func anEmptyDrawingIsABlankFrame() async throws {
        #expect(try await frame(TestDrawings.empty()) == .white)
    }

    @Test func specKeepsItsDrawingAndCanvas() throws {
        let spec = TestDrawings.house()
        #expect(spec.strokeCount == 6)
        #expect(spec.canvasSize == DrawingSpec.defaultCanvasSize)
        #expect(spec.canvasWidth / spec.canvasHeight == RenderPipeline.frameAspect)
        #expect(try JSONDecoder().decode(DrawingSpec.self, from: JSONEncoder().encode(spec)) == spec)
    }
}

@Suite struct DrawingBuildUpTests {
    @Test func stepsAddStrokesInTheOrderDrawn() throws {
        let house = TestDrawings.house()
        let steps = try DrawingBuildUp.steps(of: house, count: 3)
        #expect(steps.map(\.strokeCount) == [2, 4, 6])
        let original = try house.drawing().strokes
        for step in steps {
            let strokes = try step.drawing().strokes
            #expect(strokes.map(\.path.creationDate) == original.prefix(strokes.count).map(\.path.creationDate))
            #expect(step.canvasSize == house.canvasSize)
        }
    }

    @Test func unevenCountsStillEndWithTheWholeDrawing() throws {
        #expect(try DrawingBuildUp.steps(of: TestDrawings.house(), count: 4).map(\.strokeCount) == [2, 3, 5, 6])
    }

    @Test func neverMoreStepsThanStrokes() throws {
        #expect(try DrawingBuildUp.steps(of: TestDrawings.house(), count: 50).map(\.strokeCount) == [1, 2, 3, 4, 5, 6])
        #expect(try DrawingBuildUp.steps(of: TestDrawings.house(), count: 0).map(\.strokeCount) == [6])
    }

    @Test func anEmptyDrawingHasNoSteps() throws {
        #expect(try DrawingBuildUp.steps(of: TestDrawings.empty(), count: 3).isEmpty)
    }

    @Test func eachStepShowsMoreInk() async throws {
        var frames: [Int] = []
        for step in try DrawingBuildUp.steps(of: TestDrawings.house(), count: 3) {
            frames.append(try await gatedFrame(.drawing(step)).darkPixelCount)
        }
        #expect(frames[0] < frames[1] && frames[1] < frames[2])
    }
}
