import OpenSketcherCore
import SwiftUI

/// Keeps an "as projected" preview up to date while something is being edited.
/// Renders through the one pipeline (`ItemRenderer`), a short moment after the last
/// change so dragging a slider does not queue a render per tick.
@MainActor
@Observable
final class LivePreview {
    private(set) var rendered: RenderedImage?
    /// The last render failed; the previous picture (if any) is still shown.
    private(set) var failed = false

    @ObservationIgnored private let renderer: ItemRenderer
    @ObservationIgnored private var task: Task<Void, Never>?

    init(renderer: ItemRenderer) {
        self.renderer = renderer
    }

    /// Schedules a render; a newer call replaces one that has not started.
    func update(_ source: RenderSource, recipe: EditRecipe = EditRecipe(), after delay: Duration = .milliseconds(120)) {
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.render(source, recipe: recipe)
        }
    }

    /// Renders straight away and waits for the result.
    func render(_ source: RenderSource, recipe: EditRecipe = EditRecipe()) async {
        do {
            let result = try await renderer.render(source, recipe: recipe)
            guard !Task.isCancelled else { return }
            rendered = result
            failed = false
        } catch {
            failed = true
        }
    }

    func clear() {
        task?.cancel()
        rendered = nil
        failed = false
    }
}

/// The picture exactly as the projector will show it: real pixels, no smoothing.
struct ProjectedPreview: View {
    let preview: LivePreview
    /// What a screen reader says about the picture, e.g. the item's name.
    let description: String

    var body: some View {
        ZStack {
            if let image = preview.rendered?.projected {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
            } else if preview.failed {
                Color(white: 1)
                Label(tr("Preview unavailable"), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.black)
                    .padding(8)
            } else {
                Color(white: 1)
                ProgressView()
            }
        }
        .aspectRatio(RenderPipeline.frameAspect, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Preview as projected"))
        .accessibilityValue(preview.failed ? tr("Preview unavailable") : description)
        .accessibilityAddTraits(.isImage)
    }
}
