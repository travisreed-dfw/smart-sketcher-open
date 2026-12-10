import Foundation
import Observation
import SwiftData

/// The Library: every change to items, tags and sequences goes through here, so the
/// database, the files on disk and the thumbnails cannot drift apart.
///
/// SwiftData holds metadata only; pixels live under `files` (SPEC §5). Only the app
/// creates one of these — the Share extension never opens the database.
@MainActor
@Observable
public final class LibraryStore {
    public let container: ModelContainer
    public let files: LibraryFiles
    public let renderer: ItemRenderer
    @ObservationIgnored let flags: FeatureFlags
    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let rasteriseSVG: @MainActor (Data) async throws -> Data
    /// Bumped on every saved change, for views that do not use `@Query`.
    public private(set) var revision = 0

    public var context: ModelContext { container.mainContext }

    /// - Parameters:
    ///   - container: from `makeContainer(files:)`, or `makeContainer(inMemory: true)` in tests.
    ///   - rasteriseSVG: replaceable in tests; the default draws with WebKit.
    public init(
        container: ModelContainer,
        files: LibraryFiles = LibraryFiles(),
        flags: FeatureFlags,
        settings: AppSettings,
        rasteriseSVG: @escaping @MainActor (Data) async throws -> Data = { try await SVGRasteriser.rasterise($0) }
    ) {
        self.container = container
        self.files = files
        self.flags = flags
        self.settings = settings
        self.rasteriseSVG = rasteriseSVG
        renderer = ItemRenderer(files: files, flags: flags)
    }

    public static let schema = Schema([Item.self, Tag.self, StepSequence.self, SequenceStep.self])

    /// The on-disk store inside `files`, or a throwaway in-memory one.
    public static func makeContainer(files: LibraryFiles = LibraryFiles(), inMemory: Bool = false) throws -> ModelContainer {
        if inMemory {
            let configuration = ModelConfiguration(UUID().uuidString, schema: schema, isStoredInMemoryOnly: true)
            return try ModelContainer(for: schema, configurations: configuration)
        }
        try FileManager.default.createDirectory(at: files.libraryDirectory, withIntermediateDirectories: true)
        let configuration = ModelConfiguration(schema: schema, url: files.storeURL)
        return try ModelContainer(for: schema, configurations: configuration)
    }

    func save() throws {
        try context.save()
        revision += 1
    }

    // MARK: Reading

    /// Items newest first, narrowed by scope and search text.
    public func items(matching query: LibraryQuery = LibraryQuery()) -> [Item] {
        let descriptor = FetchDescriptor<Item>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        return ((try? context.fetch(descriptor)) ?? []).filter(query.matches)
    }

    public func item(id: UUID) -> Item? {
        var descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    // MARK: Creating

    @discardableResult
    public func addText(_ spec: TextSpec, name: String? = nil) async throws -> Item {
        let item = Item(kind: .text, name: Self.cleaned(name) ?? Self.defaultName(for: spec))
        item.textSpec = spec
        return try await insert(item)
    }

    @discardableResult
    public func addDrawing(
        _ spec: DrawingSpec, name: String? = nil, recipe: EditRecipe = EditRecipe()
    ) async throws -> Item {
        let item = Item(kind: .drawing, name: Self.cleaned(name) ?? Strings.defaultDrawingName)
        item.drawing = spec
        item.recipe = recipe
        return try await insert(item)
    }

    func insert(_ item: Item) async throws -> Item {
        context.insert(item)
        try save()
        await refreshThumbnail(for: item)
        return item
    }

    // MARK: Editing

    public func rename(_ item: Item, to name: String) throws {
        guard let name = Self.cleaned(name) else { throw LibraryError.emptyName }
        item.name = name
        try touch(item)
    }

    public func setFavourite(_ favourite: Bool, for items: [Item]) throws {
        items.forEach { $0.isFavourite = favourite }
        try save()
    }

    /// Saves the Editor's result. The stored original is untouched.
    public func updateRecipe(_ recipe: EditRecipe, for item: Item) async throws {
        item.recipe = recipe
        try touch(item)
        await refreshThumbnail(for: item)
    }

    public func updateText(_ spec: TextSpec, for item: Item) async throws {
        guard item.kind == .text else { return }
        item.textSpec = spec
        try touch(item)
        await refreshThumbnail(for: item)
    }

    public func updateDrawing(_ spec: DrawingSpec, for item: Item) async throws {
        guard item.kind == .drawing else { return }
        item.drawing = spec
        try touch(item)
        await refreshThumbnail(for: item)
    }

    /// A separate copy with the same content, edits and tags.
    @discardableResult
    public func duplicate(_ item: Item) throws -> Item {
        let copy = Item(kind: item.kind, name: Strings.copyName(of: item.name), source: item.source)
        copy.recipeData = item.recipeData
        copy.textSpecData = item.textSpecData
        copy.drawing = item.drawing
        if let original = files.originalURL(for: item) {
            let name = LibraryFiles.newFileName()
            try files.copy(from: original, to: files.itemURL(name))
            copy.fileName = name
        }
        if let thumbnail = files.thumbnailURL(for: item) {
            let name = LibraryFiles.newFileName()
            if (try? files.copy(from: thumbnail, to: files.thumbnailURL(name))) != nil { copy.thumbnailName = name }
        }
        context.insert(copy)
        copy.tags = item.tags
        try save()
        return copy
    }

    /// Deletes items and their files. Sequences simply lose those steps.
    public func delete(_ items: [Item]) throws {
        var affected: [StepSequence] = []
        for item in items {
            for sequence in item.steps.compactMap(\.sequence) where !affected.contains(where: { $0 === sequence }) {
                affected.append(sequence)
            }
            files.originalURL(for: item).map(files.remove)
            files.thumbnailURL(for: item).map(files.remove)
            item.steps.forEach(context.delete)
            context.delete(item)
        }
        try save()
        affected.forEach(renumber)
        try save()
    }

    /// Settings → Delete All Data: every item, tag, sequence, stored file and anything
    /// still waiting in the Share inbox.
    public func deleteAllData() throws {
        try (context.fetch(FetchDescriptor<StepSequence>())).forEach(context.delete)
        try (context.fetch(FetchDescriptor<Item>())).forEach(context.delete)
        try (context.fetch(FetchDescriptor<Tag>())).forEach(context.delete)
        try save()
        files.removeAllImages()
        SharedInbox.pending(root: files.root).forEach(files.remove)
    }

    // MARK: Thumbnails

    /// Re-renders an item's thumbnail through the one pipeline, so the grid shows
    /// what would be projected. A failure leaves the old thumbnail in place.
    public func refreshThumbnail(for item: Item) async {
        guard let rendered = try? await renderer.render(item),
              let png = ImageImporter.pngData(rendered.preview) else { return }
        let name = LibraryFiles.newFileName()
        guard (try? files.write(png, to: files.thumbnailURL(name))) != nil else { return }
        files.thumbnailURL(for: item).map(files.remove)
        item.thumbnailName = name
        try? save()
    }

    // MARK: Helpers

    func touch(_ item: Item) throws {
        item.modifiedAt = .now
        try save()
    }

    /// A trimmed, non-empty name, or nil.
    static func cleaned(_ name: String?) -> String? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    static func defaultName(for spec: TextSpec) -> String {
        let firstLine = spec.string.split(whereSeparator: \.isNewline).first.map(String.init)
        return cleaned(firstLine).map { String($0.prefix(40)) } ?? Strings.defaultTextName
    }
}
