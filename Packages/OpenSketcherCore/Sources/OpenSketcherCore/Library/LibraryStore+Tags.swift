import Foundation
import SwiftData

/// Tags (albums). Creating, renaming or deleting a tag never deletes an item.
extension LibraryStore {
    /// All tags, alphabetical.
    public func tags() -> [Tag] {
        ((try? context.fetch(FetchDescriptor<Tag>())) ?? [])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The tag with this name, ignoring case and surrounding spaces.
    public func tag(named name: String) -> Tag? {
        guard let name = Self.cleaned(name) else { return nil }
        return tags().first { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    @discardableResult
    public func createTag(named name: String) throws -> Tag {
        guard let name = Self.cleaned(name) else { throw LibraryError.emptyName }
        guard tag(named: name) == nil else { throw LibraryError.duplicateTagName }
        let tag = Tag(name: name)
        context.insert(tag)
        try save()
        return tag
    }

    public func rename(_ tag: Tag, to name: String) throws {
        guard let name = Self.cleaned(name) else { throw LibraryError.emptyName }
        if let existing = self.tag(named: name), existing !== tag { throw LibraryError.duplicateTagName }
        tag.name = name
        try save()
    }

    /// Removes the tag from every item; the items stay.
    public func delete(_ tag: Tag) throws {
        tag.items.removeAll()
        context.delete(tag)
        try save()
    }

    /// Adds a tag to many items at once (multi-select, or a drop onto an album).
    public func add(_ tag: Tag, to items: [Item]) throws {
        for item in items where !item.tags.contains(where: { $0 === tag }) {
            item.tags.append(tag)
        }
        try save()
    }

    public func remove(_ tag: Tag, from items: [Item]) throws {
        for item in items {
            item.tags.removeAll { $0 === tag }
        }
        try save()
    }

    /// Items newest first that carry this tag.
    public func items(in tag: Tag) -> [Item] {
        items(matching: LibraryQuery(scope: .tag(tag.id)))
    }
}
