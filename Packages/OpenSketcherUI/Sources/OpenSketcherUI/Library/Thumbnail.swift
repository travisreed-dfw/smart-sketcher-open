import ImageIO
import OpenSketcherCore
import SwiftUI

/// An item's stored thumbnail. Decorative: the cell around it carries the label.
struct Thumbnail: View {
    let app: AppModel
    let item: Item
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.background.secondary)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.medium)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: LibraryModel.kindSymbol(item.kind))
                    .font(.title)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
        .aspectRatio(RenderPipeline.frameAspect, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.separator) }
        .accessibilityHidden(true)
        .task(id: item.thumbnailName) {
            guard let url = app.library.files.thumbnailURL(for: item) else {
                image = nil
                return
            }
            image = await Self.load(url)
        }
    }

    private static func load(_ url: URL) async -> CGImage? {
        await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }.value
    }
}
