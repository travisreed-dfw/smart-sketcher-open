import Foundation
import OpenSketcherCore
import SketcherKit
import Testing
@testable import OpenSketcherUI

@MainActor
@Suite(.serialized)
struct EditorModelTests {
    @Test func startsFromTheSavedRecipeWithNothingToUndo() async throws {
        let app = try await ToolFixtures.app()
        let item = try await ToolFixtures.image(in: app)
        let model = EditorModel(app: app, item: item)
        await model.load()
        #expect(model.recipe == item.recipe)
        #expect(!model.hasChanges)
        #expect(!model.canUndo)
        #expect(!model.canRedo)
        #expect(model.preview.rendered != nil)
    }

    @Test func undoAndRedoStepThroughEdits() async throws {
        let app = try await ToolFixtures.app()
        let model = EditorModel(app: app, item: try await ToolFixtures.image(in: app))
        model.edit { $0.invert = true }
        model.edit { $0.rotateClockwise() }
        #expect(model.undoStack.count == 2)

        model.undo()
        #expect(model.recipe.invert)
        #expect(model.recipe.quarterTurns == 0)
        #expect(model.canRedo)
        model.redo()
        #expect(model.recipe.quarterTurns == 1)

        model.undo()
        model.edit { $0.fit = .fill }
        #expect(!model.canRedo) // a new edit drops the redo history
    }

    @Test func anEditThatChangesNothingIsNotAnUndoStep() async throws {
        let app = try await ToolFixtures.app()
        let model = EditorModel(app: app, item: try await ToolFixtures.image(in: app))
        model.edit { $0.invert = false }
        #expect(!model.canUndo)
    }

    @Test func aDraggedSliderIsOneUndoStep() async throws {
        let app = try await ToolFixtures.app()
        let model = EditorModel(app: app, item: try await ToolFixtures.image(in: app))
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        model.edit(coalescing: "brightness", now: start) { $0.brightness = 0.1 }
        model.edit(coalescing: "brightness", now: start.addingTimeInterval(0.2)) { $0.brightness = 0.2 }
        model.edit(coalescing: "brightness", now: start.addingTimeInterval(0.4)) { $0.brightness = 0.3 }
        #expect(model.undoStack.count == 1)

        // A different control, or the same one after a pause, starts a new step.
        model.edit(coalescing: "contrast", now: start.addingTimeInterval(0.5)) { $0.contrast = 0.5 }
        model.edit(coalescing: "contrast", now: start.addingTimeInterval(5)) { $0.contrast = 0.6 }
        #expect(model.undoStack.count == 3)

        model.undo()
        model.undo()
        model.undo()
        #expect(model.recipe.brightness == 0)
        #expect(model.recipe.contrast == 0)
    }

    @Test func zoomAndPanHaveButtonsAndStayInRange() async throws {
        let app = try await ToolFixtures.app()
        let model = EditorModel(app: app, item: try await ToolFixtures.image(in: app))
        model.zoomIn()
        #expect(model.recipe.zoom == EditorModel.zoomStep)
        model.zoomOut()
        #expect(abs(model.recipe.zoom - 1) < 1e-9)
        for _ in 0..<40 { model.zoomIn() }
        #expect(model.recipe.zoom == EditorModel.zoomRange.upperBound)

        model.nudge(x: 1, y: -1)
        #expect(model.recipe.panX == EditorModel.panStep)
        #expect(model.recipe.panY == -EditorModel.panStep)
        for _ in 0..<60 { model.nudge(x: -1, y: 0) }
        #expect(model.recipe.panX == EditorModel.panRange.lowerBound)

        model.resetGeometry()
        #expect(model.recipe.isIdentityGeometry)
    }

    @Test func bindingsEditTheRecipe() async throws {
        let app = try await ToolFixtures.app()
        let model = EditorModel(app: app, item: try await ToolFixtures.image(in: app))
        model.binding(\.fit).wrappedValue = .fill
        #expect(model.recipe.fit == .fill)
        #expect(model.canUndo)
    }

    @Test func saveStoresTheRecipeOnTheItem() async throws {
        let app = try await ToolFixtures.app()
        let item = try await ToolFixtures.image(in: app)
        let model = EditorModel(app: app, item: item)
        model.edit { $0.invert = true }
        #expect(model.hasChanges)
        #expect(await model.save())
        #expect(!model.hasChanges)
        #expect(item.recipe.invert)
        #expect(app.library.item(id: item.id)?.recipe.invert == true)
    }

    @Test(arguments: [true, false])
    func traceControlsFollowTheirFlag(isOn: Bool) async throws {
        let app = try await ToolFixtures.app([.traceMode: isOn])
        let model = EditorModel(app: app, item: try await ToolFixtures.image(in: app))
        #expect(model.showsTrace == isOn)
    }

    @Test func sendSavesFirstAndDeliversTheEditedPicture() async throws {
        let app = try await ToolFixtures.app(demo: true)
        let item = try await ToolFixtures.image(in: app)
        let model = EditorModel(app: app, item: item)
        model.edit { $0.invert = true }
        #expect(await model.send())
        #expect(item.recipe.invert)
        let expected = try await app.library.renderer.frame(for: item)
        #expect(app.projector.lastSentFrame == expected)
    }

    @Test func sendWithNoProjectorSaysWhatToDo() async throws {
        let app = try await ToolFixtures.app()
        let model = EditorModel(app: app, item: try await ToolFixtures.image(in: app))
        #expect(await model.send() == false)
        #expect(app.notice != nil)
    }
}
