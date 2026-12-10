import OpenSketcherCore
import SwiftUI

/// Opens a Library item in the right tool for its kind. If that tool's feature flag
/// is off the item can still be looked at and sent — sending is never switched off.
struct ItemDetailView: View {
    let app: AppModel
    let item: Item

    var body: some View {
        switch item.kind {
        case .image:
            EditorView(app: app, item: item)
        case .text:
            if app.flags[.textTool] {
                TextToolView(app: app, item: item)
            } else {
                ItemPreviewView(app: app, item: item)
            }
        case .drawing:
            if app.flags[.drawingCanvas] {
                DrawingCanvasView(app: app, item: item)
            } else {
                ItemPreviewView(app: app, item: item)
            }
        }
    }
}

/// A read-only look at an item with a Send button.
struct ItemPreviewView: View {
    let app: AppModel
    let item: Item
    @State private var preview: LivePreview

    init(app: AppModel, item: Item) {
        self.app = app
        self.item = item
        _preview = State(initialValue: LivePreview(renderer: app.library.renderer))
    }

    var body: some View {
        ProjectedPreview(preview: preview, description: item.name)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SendBar(app: app) { await app.send(item) }
            }
            .navigationTitle(item.name)
            .toolbar {
                ShareLink(item: ExportedPNG(app: app, item: item), preview: SharePreview(item.name)) {
                    Label(tr("Share as Image"), systemImage: "square.and.arrow.up")
                }
            }
            .task(id: item.modifiedAt) {
                guard let source = try? app.library.renderer.source(for: item) else { return }
                await preview.render(source, recipe: item.recipe)
            }
    }
}
