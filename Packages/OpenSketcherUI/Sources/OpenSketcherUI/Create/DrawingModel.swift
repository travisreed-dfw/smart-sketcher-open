import Foundation
import OpenSketcherCore
import PencilKit
import SwiftUI

/// The Drawing screen's state (SPEC §3.5): the strokes, Save, Send and the build-up
/// helper. Shared by the iPhone/iPad canvas and the Mac's read-only view.
@MainActor
@Observable
final class DrawingModel {
    private(set) var item: Item?
    /// The strokes on the canvas. The canvas view writes here as the user draws.
    var drawing: PKDrawing { didSet { drawingChanged() } }
    private(set) var savedData: Data?
    /// How many steps the build-up helper should make.
    var stepCount = 4
    private(set) var isMakingSteps = false
    let preview: LivePreview
    let canvasSize: CGSize

    @ObservationIgnored private let app: AppModel

    init(app: AppModel, item: Item?) {
        self.app = app
        self.item = item
        let spec = item?.drawing
        canvasSize = spec?.canvasSize ?? DrawingSpec.defaultCanvasSize
        drawing = (try? spec?.drawing()) ?? PKDrawing()
        savedData = spec?.data
        preview = LivePreview(renderer: app.library.renderer)
    }

    var isAvailable: Bool { app.flags[.drawingCanvas] }
    /// The canvas exists only where PencilKit's canvas does (SPEC §3.5).
    static var canEdit: Bool {
        #if canImport(UIKit)
        true
        #else
        false
        #endif
    }

    var spec: DrawingSpec { DrawingSpec(drawing: drawing, canvasSize: canvasSize) }
    var strokeCount: Int { drawing.strokes.count }
    var isEmpty: Bool { drawing.strokes.isEmpty }
    var hasChanges: Bool { !isEmpty && drawing.dataRepresentation() != savedData }

    var showsMakeSteps: Bool { app.flags[.sequenceBuildUp] && app.flags[.sequences] }
    var canMakeSteps: Bool { showsMakeSteps && strokeCount >= 2 }
    /// No more steps than there are strokes.
    var stepCountRange: ClosedRange<Int> {
        let lower = DrawingBuildUp.stepCountRange.lowerBound
        return lower...max(lower, min(DrawingBuildUp.stepCountRange.upperBound, strokeCount))
    }

    func load() async {
        stepCount = min(max(stepCount, stepCountRange.lowerBound), stepCountRange.upperBound)
        await preview.render(.drawing(spec), recipe: item?.recipe ?? EditRecipe())
    }

    private func drawingChanged() {
        stepCount = min(max(stepCount, stepCountRange.lowerBound), stepCountRange.upperBound)
        preview.update(.drawing(spec), recipe: item?.recipe ?? EditRecipe(), after: .milliseconds(300))
    }

    func clear() {
        drawing = PKDrawing()
    }

    @discardableResult
    func save() async -> Item? {
        guard isAvailable else { return item }
        guard !isEmpty else { return nil }
        let spec = spec
        do {
            if let item {
                if spec.data != savedData { try await app.library.updateDrawing(spec, for: item) }
            } else {
                item = try await app.library.addDrawing(spec)
                Announcer.say(tr("Saved to your Library"))
            }
            savedData = spec.data
            return item
        } catch {
            app.report(error)
            return nil
        }
    }

    @discardableResult
    func send() async -> Bool {
        guard let item = await save() else { return false }
        return await app.send(item)
    }

    /// Turns the drawing into a step-by-step sequence by stroke order.
    func makeSteps() async -> StepSequence? {
        guard canMakeSteps, let item = await save() else { return nil }
        isMakingSteps = true
        defer { isMakingSteps = false }
        do {
            let sequence = try await app.library.createBuildUpSequence(from: item, stepCount: stepCount)
            Announcer.say(tr("Made a sequence with %@ steps", "\(sequence.stepCount)"))
            return sequence
        } catch {
            app.report(error)
            return nil
        }
    }
}
