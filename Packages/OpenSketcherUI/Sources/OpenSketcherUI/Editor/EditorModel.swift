import Foundation
import OpenSketcherCore
import SwiftUI

/// The Editor's state (SPEC §3.2): a working copy of the item's recipe with undo and
/// redo, a live preview, Save and Send. The stored original is never touched.
@MainActor
@Observable
final class EditorModel {
    static let zoomRange = 0.25...8.0
    static let panRange = -1.0...1.0
    static let zoomStep = 1.25
    static let panStep = 0.05

    let item: Item
    let preview: LivePreview
    private(set) var recipe: EditRecipe
    private(set) var saved: EditRecipe
    private(set) var undoStack: [EditRecipe] = []
    private(set) var redoStack: [EditRecipe] = []
    private(set) var isSaving = false

    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var source: RenderSource?
    @ObservationIgnored private var lastEditID: String?
    @ObservationIgnored private var lastEditTime = Date.distantPast

    init(app: AppModel, item: Item) {
        self.app = app
        self.item = item
        recipe = item.recipe
        saved = item.recipe
        preview = LivePreview(renderer: app.library.renderer)
    }

    var showsTrace: Bool { app.flags[.traceMode] }
    var hasChanges: Bool { recipe != saved }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// Loads the picture and draws the first preview.
    func load() async {
        do {
            let source = try app.library.renderer.source(for: item)
            self.source = source
            await preview.render(source, recipe: recipe)
        } catch {
            app.report(error)
        }
    }

    // MARK: Editing

    /// Applies one edit. Edits sharing a `coalescing` id made in quick succession
    /// (a slider being dragged, a pinch) count as a single step for Undo.
    func edit(coalescing id: String? = nil, now: Date = .now, _ change: (inout EditRecipe) -> Void) {
        var next = recipe
        change(&next)
        next.zoom = min(max(next.zoom, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        next.panX = min(max(next.panX, Self.panRange.lowerBound), Self.panRange.upperBound)
        next.panY = min(max(next.panY, Self.panRange.lowerBound), Self.panRange.upperBound)
        guard next != recipe else { return }
        let continues = id != nil && id == lastEditID && now.timeIntervalSince(lastEditTime) < 1
        if !continues { undoStack.append(recipe) }
        redoStack.removeAll()
        lastEditID = id
        lastEditTime = now
        recipe = next
        refresh()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(recipe)
        restore(previous)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(recipe)
        restore(next)
    }

    private func restore(_ recipe: EditRecipe) {
        self.recipe = recipe
        lastEditID = nil
        refresh()
    }

    private func refresh() {
        guard let source else { return }
        preview.update(source, recipe: recipe)
    }

    func zoomIn() { edit { $0.zoom *= Self.zoomStep } }
    func zoomOut() { edit { $0.zoom /= Self.zoomStep } }
    func nudge(x: Double, y: Double) { edit { $0.panX += x * Self.panStep; $0.panY += y * Self.panStep } }
    func resetGeometry() { edit { $0.resetGeometry() } }
    func resetAdjustments() {
        edit {
            $0.brightness = 0
            $0.contrast = 0
            $0.invert = false
            $0.trace = false
            $0.traceDetail = 0.5
            $0.lineThickness = 0
        }
    }

    /// A two-way binding to one field of the recipe, for sliders, toggles and pickers.
    func binding<Value: Equatable>(
        _ keyPath: WritableKeyPath<EditRecipe, Value>, coalescing id: String? = nil
    ) -> Binding<Value> {
        Binding(
            get: { self.recipe[keyPath: keyPath] },
            set: { value in self.edit(coalescing: id) { $0[keyPath: keyPath] = value } }
        )
    }

    // MARK: Saving and sending

    /// Saves the recipe if it changed. Returns false if saving failed.
    @discardableResult
    func save() async -> Bool {
        guard hasChanges else { return true }
        isSaving = true
        defer { isSaving = false }
        let recipe = recipe
        do {
            try await app.library.updateRecipe(recipe, for: item)
            saved = recipe
            return true
        } catch {
            app.report(error)
            return false
        }
    }

    /// Saves, then sends what is on screen.
    @discardableResult
    func send() async -> Bool {
        guard await save() else { return false }
        return await app.send(item)
    }
}

extension PixelColor {
    var color: Color {
        Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }

    init(_ resolved: Color.Resolved) {
        func byte(_ value: Float) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        self.init(red: byte(resolved.red), green: byte(resolved.green), blue: byte(resolved.blue))
    }
}
