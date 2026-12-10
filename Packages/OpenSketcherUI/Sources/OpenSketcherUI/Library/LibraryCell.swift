import OpenSketcherCore
import SwiftUI

/// One Library item: thumbnail, name, and the marks that say what it is. To a
/// screen reader it is a single stop with the item's actions attached.
struct LibraryCell: View {
    let app: AppModel
    let item: Item
    let isSelecting: Bool
    let isSelected: Bool
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColour

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Thumbnail(app: app, item: item)
                .overlay(alignment: .topTrailing) {
                    if item.isFavourite {
                        badge("star.fill")
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if item.kind != .image {
                        badge(LibraryModel.kindSymbol(item.kind))
                    }
                }
                .overlay(alignment: .topLeading) {
                    if isSelecting {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary),
                                             isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
                            .background(.regularMaterial, in: .circle)
                            .padding(6)
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(.tint, lineWidth: differentiateWithoutColour ? 5 : 3)
                    }
                }
            Text(item.name)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LibraryModel.spokenDescription(of: item))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(5)
            .background(.regularMaterial, in: .circle)
            .padding(6)
    }
}
