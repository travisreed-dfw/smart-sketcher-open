import Foundation
import OpenSketcherCore
import PencilKit
import Testing
@testable import OpenSketcherUI

@MainActor
@Suite(.serialized)
struct TextToolModelTests {
    @Test func emptyTextIsNotSaved() async throws {
        let app = try await ToolFixtures.app()
        let model = TextToolModel(app: app, item: nil)
        model.spec.string = "   \n"
        #expect(model.isEmpty)
        #expect(!model.hasChanges)
        #expect(await model.save() == nil)
        #expect(app.library.items().isEmpty)
        #expect(model.warnings.isEmpty)
    }

    @Test func savingCreatesOneEditableItemAndThenUpdatesIt() async throws {
        let app = try await ToolFixtures.app()
        let model = TextToolModel(app: app, item: nil)
        model.spec.string = "Ada"
        #expect(model.hasChanges)
        let item = try #require(await model.save())
        #expect(item.kind == .text)
        #expect(item.textSpec?.string == "Ada")
        #expect(!model.hasChanges)

        model.spec.style = .outline
        #expect(model.hasChanges)
        _ = await model.save()
        #expect(app.library.items().count == 1)
        #expect(item.textSpec?.style == .outline)
    }

    @Test func openingAnItemStartsFromItsText() async throws {
        let app = try await ToolFixtures.app()
        let item = try await app.library.addText(TextSpec(string: "Zoë", font: .serif))
        let model = TextToolModel(app: app, item: item)
        #expect(model.spec.string == "Zoë")
        #expect(model.spec.font == .serif)
        #expect(!model.hasChanges)
    }

    @Test func warnsWhenTextIsTooSmallOrCutOff() async throws {
        let app = try await ToolFixtures.app()
        let model = TextToolModel(app: app, item: nil)
        model.spec = TextSpec(string: "tiny", size: TextSpec.sizeRange.lowerBound, style: .outline)
        #expect(model.legibility?.isTooSmall == true)
        #expect(model.warnings.count >= 1)

        model.spec = TextSpec(string: "Hi", size: TextSpec.defaultSize)
        #expect(model.warnings.isEmpty)

        model.spec = TextSpec(
            string: String(repeating: "WWWWWWWW\n", count: 12), size: TextSpec.sizeRange.upperBound
        )
        #expect(model.legibility?.isClipped == true)
        #expect(!model.warnings.isEmpty)
    }

    @Test func flagOffSavesNothing() async throws {
        let app = try await ToolFixtures.app([.textTool: false])
        let model = TextToolModel(app: app, item: nil)
        model.spec.string = "Ada"
        #expect(!model.isAvailable)
        #expect(await model.save() == nil)
        #expect(app.library.items().isEmpty)
    }

    @Test func sendSavesAndDelivers() async throws {
        let app = try await ToolFixtures.app(demo: true)
        let model = TextToolModel(app: app, item: nil)
        model.spec.string = "Ada"
        #expect(await model.send())
        let item = try #require(model.item)
        #expect(app.projector.lastSentFrame == (try await app.library.renderer.frame(for: item)))
    }
}

@MainActor
@Suite(.serialized)
struct DrawingModelTests {
    @Test func anEmptyDrawingIsNotSaved() async throws {
        let app = try await ToolFixtures.app()
        #expect(ToolFixtures.hasBundleIdentifier)
        let model = DrawingModel(app: app, item: nil)
        #expect(model.isEmpty)
        #expect(await model.save() == nil)
        #expect(app.library.items().isEmpty)
    }

    @Test func savingKeepsTheStrokesEditable() async throws {
        let app = try await ToolFixtures.app()
        let model = DrawingModel(app: app, item: nil)
        model.drawing = ToolFixtures.drawing(strokes: 3)
        #expect(model.hasChanges)
        let item = try #require(await model.save())
        #expect(item.kind == .drawing)
        #expect(item.drawing?.strokeCount == 3)
        #expect(!model.hasChanges)

        let reopened = DrawingModel(app: app, item: item)
        #expect(reopened.strokeCount == 3)
        reopened.drawing = ToolFixtures.drawing(strokes: 5)
        _ = await reopened.save()
        #expect(app.library.items().count == 1)
        #expect(item.drawing?.strokeCount == 5)
    }

    @Test func clearEmptiesTheDrawing() async throws {
        let app = try await ToolFixtures.app()
        let model = DrawingModel(app: app, item: nil)
        model.drawing = ToolFixtures.drawing(strokes: 2)
        model.clear()
        #expect(model.isEmpty)
    }

    @Test func makeStepsBuildsASequenceByStrokeOrder() async throws {
        let app = try await ToolFixtures.app()
        let model = DrawingModel(app: app, item: nil)
        model.drawing = ToolFixtures.drawing(strokes: 6)
        #expect(model.canMakeSteps)
        model.stepCount = 3
        let sequence = try #require(await model.makeSteps())
        #expect(sequence.stepCount == 3)
        #expect(sequence.items.map { $0.drawing?.strokeCount } == [2, 4, 6])
    }

    @Test func stepCountNeverExceedsTheStrokes() async throws {
        let app = try await ToolFixtures.app()
        let model = DrawingModel(app: app, item: nil)
        model.stepCount = 10
        model.drawing = ToolFixtures.drawing(strokes: 3)
        #expect(model.stepCountRange == 2...3)
        #expect(model.stepCount == 3)
        model.drawing = ToolFixtures.drawing(strokes: 1)
        #expect(!model.canMakeSteps)
    }

    @Test(arguments: [FeatureFlag.sequenceBuildUp, .sequences])
    func makeStepsNeedsBothFlags(off flag: FeatureFlag) async throws {
        let app = try await ToolFixtures.app([flag: false])
        let model = DrawingModel(app: app, item: nil)
        model.drawing = ToolFixtures.drawing(strokes: 4)
        #expect(!model.showsMakeSteps)
        #expect(await model.makeSteps() == nil)
        #expect(app.library.sequences().isEmpty)
    }

    @Test func flagOffLeavesASavedDrawingAlone() async throws {
        let app = try await ToolFixtures.app([.drawingCanvas: false])
        let model = DrawingModel(app: app, item: nil)
        model.drawing = ToolFixtures.drawing(strokes: 2)
        #expect(!model.isAvailable)
        #expect(await model.save() == nil)
        #expect(app.library.items().isEmpty)
    }

    @Test func theDrawingScreenStaysAboveTheRestingToolPalette() {
        let allowance = DrawingCanvasView.paletteAllowance
        // A full-height screen gives up the whole allowance.
        #expect(DrawingCanvasView.paletteOverlap(bottomEdge: 744, windowHeight: 744) == allowance)
        // A sheet that ends well above the palette gives up nothing.
        #expect(DrawingCanvasView.paletteOverlap(bottomEdge: 500, windowHeight: 1133) == 0)
        // A sheet that reaches partly into it gives up only the part covered.
        #expect(DrawingCanvasView.paletteOverlap(bottomEdge: 700, windowHeight: 744) == 700 - (744 - allowance))
        // Before the window is known, nothing is reserved.
        #expect(DrawingCanvasView.paletteOverlap(bottomEdge: 700, windowHeight: 0) == 0)
    }
}
