import OpenSketcherCore
import SwiftUI

/// What the font picker lists, kept apart from the view so it can be tested.
@MainActor
@Observable
final class FontPickerModel {
    struct Group: Identifiable {
        let id: String
        let title: String
        let fonts: [TextFont]
    }

    let app: AppModel
    /// What the person has typed in the Text tool so far.
    let sample: String
    var searchText = ""
    @ObservationIgnored private let deviceFamilies: [String]

    init(app: AppModel, sample: String = "", deviceFamilies: [String] = FontCatalog.deviceFamilies()) {
        self.app = app
        self.sample = sample
        self.deviceFamilies = deviceFamilies
        FontCatalog.registerIncluded()
    }

    /// Favourites and recents first, then everything else by where it comes from.
    /// Searching narrows every group; empty groups are left out.
    var groups: [Group] {
        let preferences = app.fonts
        var groups = [
            Group(id: "favourites", title: tr("Favourites"), fonts: preferences.favourites.filter(FontCatalog.isAvailable)),
            Group(id: "recents", title: tr("Recently Used"), fonts: preferences.recents.filter(FontCatalog.isAvailable)),
            Group(id: "styles", title: tr("Styles"), fonts: TextFont.allCases),
        ]
        for purpose in IncludedFont.Purpose.allCases {
            groups.append(Group(
                id: "included." + purpose.rawValue, title: Self.title(for: purpose),
                fonts: FontCatalog.included(in: purpose).map(\.font)
            ))
        }
        groups.append(Group(id: "device", title: tr("On This Device"), fonts: deviceFamilies.map(TextFont.device)))

        let query = searchText.trimmingCharacters(in: .whitespaces)
        return groups
            .map { group in
                query.isEmpty ? group : Group(
                    id: group.id, title: group.title,
                    fonts: group.fonts.filter { $0.title.localizedCaseInsensitiveContains(query) }
                )
            }
            .filter { !$0.fonts.isEmpty }
    }

    static func title(for purpose: IncludedFont.Purpose) -> String {
        switch purpose {
        case .handwriting: tr("Handwriting Practice")
        case .dotted: tr("Dotted, for Tracing Over")
        case .friendly: tr("Friendly")
        case .readable: tr("Easy to Read")
        }
    }

    /// The words each row shows in its font: the person's own text on one line, or
    /// the font's name while nothing has been typed.
    func previewText(for font: TextFont) -> String {
        let words = sample.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.isEmpty ? font.title : String(words.prefix(Self.previewLength))
    }

    static let previewLength = 60

    func isFavourite(_ font: TextFont) -> Bool { app.fonts.isFavourite(font) }

    func toggleFavourite(_ font: TextFont) {
        app.fonts.toggleFavourite(font)
        Announcer.say(isFavourite(font) ? tr("Added to Favourites") : tr("Removed from Favourites"))
    }
}

/// The Text tool's font list (SPEC §3.5): every row shows the person's own text in
/// that font under the font's name, with favourites and recently used at the top.
struct FontPickerView: View {
    @Binding var selection: TextFont
    @State private var model: FontPickerModel
    @Environment(\.dismiss) private var dismiss

    init(app: AppModel, selection: Binding<TextFont>, sample: String) {
        _selection = selection
        _model = State(initialValue: FontPickerModel(app: app, sample: sample))
    }

    var body: some View {
        @Bindable var model = model
        let groups = model.groups
        return List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.fonts) { font in
                        row(font)
                    }
                } header: {
                    Text(group.title)
                }
            }
        }
        .overlay {
            if groups.isEmpty {
                EmptyState(
                    tr("No Results"), systemImage: "magnifyingglass",
                    description: Text(tr("Try a different name."))
                )
            }
        }
        .searchable(text: $model.searchText, prompt: tr("Search fonts"))
        .navigationTitle(tr("Font"))
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func row(_ font: TextFont) -> some View {
        let isSelected = font == selection
        let isFavourite = model.isFavourite(font)
        return HStack(spacing: 12) {
            Button {
                selection = font
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        // The name is always in the system font: decorative faces
                        // can be hard to read.
                        Text(font.title)
                            .font(.caption)
                            .foregroundStyle(Palette.secondaryText)
                        Text(model.previewText(for: font))
                            .font(font.previewFont)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 8)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .fontWeight(.semibold)
                            .foregroundStyle(Palette.accent)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(font.title)
            .accessibilityValue(isFavourite ? tr("Favourite") : "")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityHint(tr("Uses this font"))
            .accessibilityAction(named: isFavourite ? tr("Remove from Favourites") : tr("Add to Favourites")) {
                model.toggleFavourite(font)
            }

            Button {
                model.toggleFavourite(font)
            } label: {
                Image(systemName: isFavourite ? "star.fill" : "star")
                    .foregroundStyle(isFavourite ? Palette.accent : Palette.secondaryText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isFavourite ? tr("Remove from Favourites") : tr("Add to Favourites"))
            .accessibilityValue(font.title)
        }
    }
}

extension TextFont {
    /// The font a row's preview text is drawn in. Scales with Dynamic Type.
    var previewFont: Font {
        switch style {
        case .system: .title2
        case .rounded: .system(.title2, design: .rounded)
        case .serif: .system(.title2, design: .serif)
        case .monospaced: .system(.title2, design: .monospaced)
        case .handwriting: .custom("Bradley Hand", size: 24, relativeTo: .title2)
        case .chalkboard: .custom("Chalkboard SE", size: 24, relativeTo: .title2)
        case .marker: .custom("Marker Felt", size: 24, relativeTo: .title2)
        case nil: .custom(name, size: 24, relativeTo: .title2)
        }
    }
}
