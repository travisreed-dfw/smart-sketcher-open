import Foundation

/// What the Library grid is showing (SPEC §3.2).
public struct LibraryQuery: Equatable, Sendable {
    public enum Scope: Equatable, Sendable {
        case all
        case favourites
        /// One album: the tag with this id.
        case tag(UUID)
        /// Items with no tags.
        case untagged
    }

    public var scope: Scope
    /// Matches an item's name or any of its tags' names.
    public var searchText: String

    public init(scope: Scope = .all, searchText: String = "") {
        self.scope = scope
        self.searchText = searchText
    }

    func matches(_ item: Item) -> Bool {
        let inScope = switch scope {
        case .all: true
        case .favourites: item.isFavourite
        case .tag(let id): item.tags.contains { $0.id == id }
        case .untagged: item.tags.isEmpty
        }
        guard inScope else { return false }
        let text = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return true }
        return item.name.localizedStandardContains(text)
            || item.tags.contains { $0.name.localizedStandardContains(text) }
    }
}
