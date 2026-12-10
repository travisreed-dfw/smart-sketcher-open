import Foundation
import OpenSketcherCore
import SwiftUI

/// The one place the "Find clipart online" link points (SPEC §6), so a fork can
/// send it elsewhere.
public enum ClipartLink {
    public static let url = URL(string: "https://clipart-library.com/")!
}

/// What the Library screen shows and does, kept out of the view so it can be tested.
@MainActor
@Observable
final class LibraryModel {
    enum Layout: String { case grid, albums }

    let app: AppModel
    let scope: LibraryScope
    var searchText = ""
    var favouritesOnly = false
    var isSelecting = false
    var selection: Set<UUID> = []
    private(set) var isImporting = false

    init(app: AppModel, scope: LibraryScope) {
        self.app = app
        self.scope = scope
    }

    // MARK: What is shown

    var items: [Item] {
        _ = app.library.revision
        let effective: LibraryQuery.Scope = (scope == .all && favouritesOnly) ? .favourites : scope.query
        return app.library.items(matching: LibraryQuery(scope: effective, searchText: searchText))
    }

    var tags: [OpenSketcherCore.Tag] {
        _ = app.library.revision
        return app.library.tags()
    }

    var untaggedCount: Int {
        _ = app.library.revision
        return app.library.items(matching: LibraryQuery(scope: .untagged)).count
    }

    var title: String {
        switch scope {
        case .all: tr("Library")
        case .favourites: tr("Favourites")
        case .untagged: tr("Untagged")
        case .tag(let id): tags.first { $0.id == id }?.name ?? tr("Library")
        }
    }

    /// Albums are tags shown another way; with the flag off there is only the grid.
    var offersAlbums: Bool { app.flags[.albumsView] && scope == .all }
    var offersSequences: Bool { app.flags[.sequences] }
    var offersText: Bool { app.flags[.textTool] }
    var offersDrawing: Bool { app.flags[.drawingCanvas] }
    var offersClipartLink: Bool { app.flags[.findClipartLink] }

    var selectedItems: [Item] { items.filter { selection.contains($0.id) } }

    // MARK: Selection

    func toggleSelection(_ item: Item) {
        if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
    }

    func endSelecting() {
        isSelecting = false
        selection = []
    }

    // MARK: Import — every source ends in the one import path

    func importImages(_ batch: [(data: Data, name: String?)], source: ImportSource) async {
        guard !batch.isEmpty else { return }
        isImporting = true
        defer { isImporting = false }
        var added = 0
        var firstError: (any Error)?
        for entry in batch {
            do {
                let item = try await app.library.importImage(entry.data, suggestedName: entry.name, source: source)
                if case .tag(let id) = scope, let tag = tags.first(where: { $0.id == id }) {
                    try app.library.add(tag, to: [item])
                }
                added += 1
            } catch {
                firstError = firstError ?? error
            }
        }
        if let firstError { app.report(firstError) }
        if added > 0 { Announcer.say(tr("Added to your Library: %@", "\(added)")) }
    }

    func importFiles(_ urls: [URL], source: ImportSource = .files) async {
        var batch: [(data: Data, name: String?)] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                batch.append((try Data(contentsOf: url), url.deletingPathExtension().lastPathComponent))
            } catch {
                app.report(ImportError.decodeFailed)
            }
        }
        await importImages(batch, source: source)
    }

    // MARK: Actions on items

    func toggleFavourite(_ items: [Item]) {
        let makeFavourite = !items.allSatisfy(\.isFavourite)
        app.attempt { try app.library.setFavourite(makeFavourite, for: items) }
    }

    /// Gives an item a new name. An empty name is refused and reported.
    func rename(_ item: Item, to name: String) {
        app.attempt { try app.library.rename(item, to: name) }
    }

    func duplicate(_ item: Item) {
        app.attempt { _ = try app.library.duplicate(item) }
    }

    func delete(_ items: [Item]) {
        let count = items.count
        app.attempt { try app.library.delete(items) }
        selection.subtract(items.map(\.id))
        Announcer.say(tr("Deleted: %@", "\(count)"))
    }

    func tag(_ itemID: UUID, withTagID tagID: UUID) {
        guard let item = app.library.item(id: itemID), let tag = tags.first(where: { $0.id == tagID }) else { return }
        app.attempt { try app.library.add(tag, to: [item]) }
    }

    /// What a screen reader says for a cell: name, kind, favourite, tags (SPEC §3.6).
    static func spokenDescription(of item: Item) -> String {
        var parts = [item.name, kindName(item.kind)]
        if item.isFavourite { parts.append(tr("Favourite")) }
        let tagNames = item.tags.map(\.name).sorted()
        if !tagNames.isEmpty { parts.append(tr("Tags: %@", "\(tagNames.formatted(.list(type: .and)))")) }
        return parts.joined(separator: ", ")
    }

    static func kindName(_ kind: ItemKind) -> String {
        switch kind {
        case .image: tr("Image")
        case .text: tr("Text")
        case .drawing: tr("Drawing")
        }
    }

    static func kindSymbol(_ kind: ItemKind) -> String {
        switch kind {
        case .image: "photo"
        case .text: "textformat"
        case .drawing: "scribble.variable"
        }
    }
}
