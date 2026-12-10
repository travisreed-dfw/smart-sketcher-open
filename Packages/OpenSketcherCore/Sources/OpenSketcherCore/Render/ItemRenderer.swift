import CoreGraphics
import Foundation
import SketcherKit

/// The app's door into the render pipeline: turns a Library item (or an Editor's
/// work in progress) into a `Frame` plus previews, off the main thread. Send, live
/// preview, thumbnails, sequences and Export all come through here.
@MainActor
public final class ItemRenderer {
    public let files: LibraryFiles
    private let flags: FeatureFlags

    public init(files: LibraryFiles = LibraryFiles(), flags: FeatureFlags) {
        self.files = files
        self.flags = flags
    }

    /// What the pipeline needs to draw this item. Throws `RenderError.missingContent`
    /// if the item's file or data is gone.
    public func source(for item: Item) throws -> RenderSource {
        switch item.kind {
        case .image:
            guard let url = files.originalURL(for: item), let image = ImageImporter.decodeStored(url) else {
                throw RenderError.missingContent
            }
            return .image(image)
        case .text:
            guard let spec = item.textSpec else { throw RenderError.missingContent }
            return .text(spec)
        case .drawing:
            guard let spec = item.drawing else { throw RenderError.missingContent }
            return .drawing(spec)
        }
    }

    /// The recipe as it will actually be applied: Trace mode only counts while its
    /// feature flag is on. The saved recipe is not changed.
    public func effectiveRecipe(_ recipe: EditRecipe) -> EditRecipe {
        var recipe = recipe
        if !flags.isEnabled(.traceMode) { recipe.trace = false }
        return recipe
    }

    public func render(_ item: Item) async throws -> RenderedImage {
        try await render(source(for: item), recipe: item.recipe)
    }

    /// For the Editor's live preview: the source it has open and the recipe so far.
    public func render(_ source: RenderSource, recipe: EditRecipe) async throws -> RenderedImage {
        try await RenderGate.shared.render(source, recipe: effectiveRecipe(recipe))
    }

    /// The frame to send for an item.
    public func frame(for item: Item) async throws -> Frame {
        try await render(item).frame
    }

    /// The edited picture as PNG data for Share / Save (SPEC §3.4 Export), `scale`
    /// times the projector's size.
    public func exportPNG(_ item: Item, scale: Int = 16) async throws -> Data {
        try await RenderGate.shared.exportPNG(source(for: item), recipe: effectiveRecipe(item.recipe), scale: scale)
    }
}

/// Runs renders one at a time, off the main thread.
///
/// One at a time is deliberate. PencilKit's image renderer blocks its calling thread
/// while it sets itself up, and several of those at once can tie up every thread
/// Swift's concurrency pool has, after which nothing can finish. Callers wait here by
/// suspending instead, which costs no thread.
actor RenderGate {
    static let shared = RenderGate()

    func render(_ source: RenderSource, recipe: EditRecipe = EditRecipe()) throws -> RenderedImage {
        try RenderPipeline.render(source, recipe: recipe)
    }

    func exportPNG(_ source: RenderSource, recipe: EditRecipe, scale: Int) throws -> Data {
        guard let data = ImageImporter.pngData(try RenderPipeline.export(source, recipe: recipe, scale: scale)) else {
            throw RenderError.renderFailed
        }
        return data
    }
}
