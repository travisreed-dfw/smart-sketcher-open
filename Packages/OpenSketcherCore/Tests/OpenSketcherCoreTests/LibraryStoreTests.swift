import Foundation
import SketcherKit
import SwiftData
import Testing
@testable import OpenSketcherCore

@MainActor
@Suite struct LibraryStoreTests {
    @Test func importStoresAFileAThumbnailAndAnItem() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage("Holiday Cat.PNG")
        #expect(item.kind == .image && item.name == "Holiday Cat" && item.source == .files)
        #expect(!item.isFavourite && item.tags.isEmpty)
        let original = try #require(library.files.originalURL(for: item))
        let thumbnail = try #require(library.files.thumbnailURL(for: item))
        #expect(FileManager.default.fileExists(atPath: original.path))
        #expect(FileManager.default.fileExists(atPath: thumbnail.path))
        #expect(original.path.hasPrefix(library.files.itemsDirectory.path))
        #expect(library.store.items().map(\.id) == [item.id])
        #expect(library.store.item(id: item.id) === item)
    }

    @Test func importUsesTheDefaultFitModeSetting() async throws {
        let library = try TestLibrary()
        #expect(try await library.addImage().recipe.fit == .fit)
        library.settings.defaultFitMode = .fill
        #expect(try await library.addImage().recipe.fit == .fill)
    }

    @Test func importNamesFallBackSensibly() {
        #expect(LibraryStore.importName(from: nil) == "Image")
        #expect(LibraryStore.importName(from: "   ") == "Image")
        #expect(LibraryStore.importName(from: "/tmp/../a/b/Dog.final.jpeg") == "Dog.final")
    }

    @Test func aRefusedImportLeavesNothingBehind() async throws {
        let library = try TestLibrary()
        await #expect(throws: ImportError.unsupportedFormat) {
            _ = try await library.store.importImage(Data("nope".utf8), source: .paste)
        }
        await #expect(throws: ImportError.pdfNotSupported) {
            _ = try await library.store.importImage(Data("%PDF-1.7 ...".utf8), source: .files)
        }
        await #expect(throws: ImportError.empty) { _ = try await library.store.importImage(Data(), source: .files) }
        await #expect(throws: ImportError.fileTooLarge) {
            _ = try await library.store.importImage(Data(count: ImageImporter.maxByteCount + 1), source: .dragAndDrop)
        }
        #expect(library.store.items().isEmpty)
        #expect(library.fileCount(in: library.files.itemsDirectory) == 0)
    }

    @Test func itemsAreListedNewestFirst() async throws {
        let library = try TestLibrary()
        let first = try await library.addImage("first")
        let second = try await library.addImage("second")
        #expect(library.store.items().map(\.id) == [second.id, first.id])
    }

    @Test func renameTrimsAndRefusesEmptyNames() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage()
        try library.store.rename(item, to: "  Rocket  ")
        #expect(item.name == "Rocket")
        #expect(throws: LibraryError.emptyName) { try library.store.rename(item, to: "   ") }
        #expect(item.name == "Rocket")
    }

    @Test func favouritesCanBeSetInBulkAndFiltered() async throws {
        let library = try TestLibrary()
        let (a, b, c) = (try await library.addImage("a"), try await library.addImage("b"), try await library.addImage("c"))
        try library.store.setFavourite(true, for: [a, c])
        #expect(Set(library.store.items(matching: LibraryQuery(scope: .favourites)).map(\.id)) == [a.id, c.id])
        try library.store.setFavourite(false, for: [a])
        #expect(library.store.items(matching: LibraryQuery(scope: .favourites)).map(\.id) == [c.id])
        #expect(!b.isFavourite)
    }

    @Test func duplicateIsAnIndependentCopy() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage("Owl")
        let tag = try library.store.createTag(named: "Birds")
        try library.store.add(tag, to: [item])
        var recipe = item.recipe
        recipe.invert = true
        try await library.store.updateRecipe(recipe, for: item)

        let copy = try library.store.duplicate(item)
        #expect(copy.id != item.id && copy.name == "Owl copy" && copy.kind == .image)
        #expect(copy.recipe == recipe && copy.tags.map(\.name) == ["Birds"])
        #expect(copy.fileName != item.fileName && copy.thumbnailName != item.thumbnailName)
        #expect(library.fileCount(in: library.files.itemsDirectory) == 2)

        // Deleting the original leaves the copy whole.
        try library.store.delete([item])
        #expect(library.store.items().map(\.id) == [copy.id])
        #expect(try await library.store.renderer.frame(for: copy) != .white)
        #expect(library.fileCount(in: library.files.itemsDirectory) == 1)
        #expect(library.fileCount(in: library.files.thumbnailsDirectory) == 1)
    }

    @Test func deleteRemovesTheItemAndItsFiles() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage()
        let keep = try await library.addImage()
        try library.store.delete([item])
        #expect(library.store.items().map(\.id) == [keep.id])
        #expect(library.fileCount(in: library.files.itemsDirectory) == 1)
        #expect(library.fileCount(in: library.files.thumbnailsDirectory) == 1)
    }

    @Test func updatingTheRecipeKeepsTheOriginalAndRedrawsTheThumbnail() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage()
        let original = try Data(contentsOf: try #require(library.files.originalURL(for: item)))
        let oldThumbnail = try #require(library.files.thumbnailURL(for: item))
        let before = try Data(contentsOf: oldThumbnail)
        let created = item.modifiedAt

        var recipe = item.recipe
        recipe.invert = true
        try await library.store.updateRecipe(recipe, for: item)

        #expect(item.recipe.invert)
        #expect(item.modifiedAt >= created)
        #expect(try Data(contentsOf: try #require(library.files.originalURL(for: item))) == original)
        #expect(try Data(contentsOf: try #require(library.files.thumbnailURL(for: item))) != before)
        #expect(!FileManager.default.fileExists(atPath: oldThumbnail.path))
        #expect(library.fileCount(in: library.files.thumbnailsDirectory) == 1)
        // Edits can always be undone.
        try await library.store.updateRecipe(EditRecipe(), for: item)
        #expect(item.recipe == EditRecipe())
    }

    @Test func textAndDrawingItemsAreEditableNotFlattened() async throws {
        let library = try TestLibrary()
        let text = try await library.store.addText(TextSpec(string: "Mia\nRose"))
        #expect(text.kind == .text && text.name == "Mia" && text.fileName == nil)
        #expect(text.textSpec?.string == "Mia\nRose")
        #expect(library.files.thumbnailURL(for: text) != nil)
        try await library.store.updateText(TextSpec(string: "Sam", style: .filled), for: text)
        #expect(text.textSpec == TextSpec(string: "Sam", style: .filled))

        let house = TestDrawings.house()
        let drawing = try await library.store.addDrawing(house, name: "House")
        #expect(drawing.kind == .drawing && drawing.name == "House")
        #expect(drawing.drawing == house)
        try await library.store.updateDrawing(TestDrawings.empty(), for: drawing)
        #expect(drawing.drawing?.strokeCount == 0)

        #expect(try await library.store.addText(TextSpec(string: "  ")).name == "Text")
        #expect(try await library.store.addDrawing(TestDrawings.house()).name == "Drawing")
        // Kind-specific updates ignore the wrong kind.
        try await library.store.updateText(TextSpec(string: "x"), for: drawing)
        #expect(drawing.textSpec == nil)
    }

    @Test func everyKindRendersThroughTheSamePipeline() async throws {
        let library = try TestLibrary()
        let image = try await library.addImage()
        let text = try await library.store.addText(TextSpec(string: "Hi"))
        let house = TestDrawings.house()
        let drawing = try await library.store.addDrawing(house)
        let renderer = library.store.renderer
        #expect(try await renderer.frame(for: image) == RenderPipeline.render(.image(TestImages.quadrants())).frame)
        #expect(try await renderer.frame(for: text) == RenderPipeline.render(.text(TextSpec(string: "Hi"))).frame)
        #expect(try await renderer.frame(for: drawing) == gatedFrame(.drawing(house)))
        let png = try await renderer.exportPNG(image, scale: 2)
        #expect(try ImageImporter.prepare(png).pixelWidth == Frame.width * 2)
    }

    @Test func aMissingFileIsAClearError() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage()
        try FileManager.default.removeItem(at: try #require(library.files.originalURL(for: item)))
        await #expect(throws: RenderError.missingContent) { try await library.store.renderer.frame(for: item) }
    }

    @Test func deleteAllDataEmptiesEverything() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage()
        try await library.store.addText(TextSpec(string: "Hi"))
        try library.store.add(try library.store.createTag(named: "Animals"), to: [item])
        try library.store.createSequence(named: "Lesson", items: [item])
        try SharedInbox.deposit(TestLibrary.png, suggestedName: "waiting.png", root: library.files.root)

        try library.store.deleteAllData()

        #expect(library.store.items().isEmpty && library.store.tags().isEmpty && library.store.sequences().isEmpty)
        #expect(library.fileCount(in: library.files.itemsDirectory) == 0)
        #expect(library.fileCount(in: library.files.thumbnailsDirectory) == 0)
        #expect(SharedInbox.pending(root: library.files.root).isEmpty)
        // The Library still works afterwards.
        #expect(try await library.addImage().name == "Picture")
    }

    @Test func savedChangesBumpTheRevision() async throws {
        let library = try TestLibrary()
        let start = library.store.revision
        let item = try await library.addImage()
        #expect(library.store.revision > start)
        let afterImport = library.store.revision
        try library.store.rename(item, to: "New")
        #expect(library.store.revision > afterImport)
    }

    @Test func theLibrarySurvivesReopeningOnDisk() async throws {
        let files = LibraryFiles(root: TestFiles.temporaryRoot())
        let flags = TestFlags.make()
        let settings = AppSettings(store: TestDefaults.make())
        var id: UUID?
        do {
            let store = LibraryStore(
                container: try LibraryStore.makeContainer(files: files), files: files, flags: flags, settings: settings
            )
            let item = try await store.importImage(TestLibrary.png, suggestedName: "Kept.png", source: .photos)
            var recipe = EditRecipe(fit: .fill)
            recipe.quarterTurns = 1
            try await store.updateRecipe(recipe, for: item)
            try store.add(try store.createTag(named: "Saved"), to: [item])
            try store.createSequence(named: "Steps", items: [item, item])
            id = item.id
        }
        #expect(FileManager.default.fileExists(atPath: files.storeURL.path))
        let reopened = LibraryStore(
            container: try LibraryStore.makeContainer(files: files), files: files, flags: flags, settings: settings
        )
        let item = try #require(reopened.items().first)
        #expect(item.id == id && item.name == "Kept" && item.source == .photos)
        #expect(item.recipe.fit == .fill && item.recipe.quarterTurns == 1)
        #expect(item.tags.map(\.name) == ["Saved"])
        #expect(reopened.sequences().first?.items.map(\.id) == [item.id, item.id])
        #expect(try await reopened.renderer.frame(for: item) != .white)
        try? FileManager.default.removeItem(at: files.root)
    }
}

@MainActor
@Suite struct LibraryTagTests {
    @Test func tagsAreCreatedTrimmedAndListedAlphabetically() throws {
        let library = try TestLibrary()
        try library.store.createTag(named: " Zebras ")
        try library.store.createTag(named: "animals")
        try library.store.createTag(named: "Birds")
        #expect(library.store.tags().map(\.name) == ["animals", "Birds", "Zebras"])
    }

    @Test func tagNamesAreUniqueIgnoringCase() throws {
        let library = try TestLibrary()
        let tag = try library.store.createTag(named: "Animals")
        #expect(throws: LibraryError.duplicateTagName) { try library.store.createTag(named: "  animals") }
        #expect(throws: LibraryError.emptyName) { try library.store.createTag(named: " ") }
        #expect(library.store.tag(named: "ANIMALS") === tag)
        #expect(library.store.tag(named: "nothing") == nil)
        let other = try library.store.createTag(named: "Birds")
        #expect(throws: LibraryError.duplicateTagName) { try library.store.rename(other, to: "animals") }
        #expect(throws: LibraryError.emptyName) { try library.store.rename(other, to: "") }
        // Changing only the capitalisation of a tag's own name is fine.
        try library.store.rename(tag, to: "ANIMALS")
        #expect(tag.name == "ANIMALS")
    }

    @Test func anItemCanSitInSeveralTagsAndTaggingIsBulk() async throws {
        let library = try TestLibrary()
        let (a, b, c) = (try await library.addImage("a"), try await library.addImage("b"), try await library.addImage("c"))
        let animals = try library.store.createTag(named: "Animals")
        let favourites = try library.store.createTag(named: "Best")
        try library.store.add(animals, to: [a, b])
        try library.store.add(favourites, to: [a])
        try library.store.add(animals, to: [a]) // tagging twice changes nothing
        #expect(a.tags.count == 2 && animals.items.count == 2)
        #expect(Set(library.store.items(in: animals).map(\.id)) == [a.id, b.id])
        #expect(library.store.items(matching: LibraryQuery(scope: .untagged)).map(\.id) == [c.id])

        try library.store.remove(animals, from: [a, b, c])
        #expect(animals.items.isEmpty && a.tags.map(\.name) == ["Best"])
        #expect(Set(library.store.items(matching: LibraryQuery(scope: .untagged)).map(\.id)) == [b.id, c.id])
    }

    @Test func deletingOrRenamingATagNeverDeletesItems() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage()
        let tag = try library.store.createTag(named: "Animals")
        try library.store.add(tag, to: [item])
        try library.store.rename(tag, to: "Creatures")
        #expect(item.tags.map(\.name) == ["Creatures"])
        try library.store.delete(tag)
        #expect(library.store.tags().isEmpty)
        #expect(library.store.items().map(\.id) == [item.id])
        #expect(item.tags.isEmpty)
        #expect(library.fileCount(in: library.files.itemsDirectory) == 1)
    }

    @Test func deletingAnItemLeavesItsTags() async throws {
        let library = try TestLibrary()
        let item = try await library.addImage()
        let tag = try library.store.createTag(named: "Animals")
        try library.store.add(tag, to: [item])
        try library.store.delete([item])
        #expect(library.store.tags().map(\.name) == ["Animals"])
        #expect(tag.items.isEmpty)
    }

    @Test func searchMatchesNamesAndTagNames() async throws {
        let library = try TestLibrary()
        let cat = try await library.addImage("Sleepy Cat")
        let dog = try await library.addImage("Dog")
        let car = try await library.addImage("Racing car")
        try library.store.add(try library.store.createTag(named: "Animals"), to: [cat, dog])
        try library.store.setFavourite(true, for: [dog])

        func find(_ text: String, _ scope: LibraryQuery.Scope = .all) -> Set<UUID> {
            Set(library.store.items(matching: LibraryQuery(scope: scope, searchText: text)).map(\.id))
        }
        #expect(find("cat") == [cat.id])
        #expect(find("CA") == [cat.id, car.id])
        #expect(find("animal") == [cat.id, dog.id])
        #expect(find("  ") == [cat.id, dog.id, car.id])
        #expect(find("zzz").isEmpty)
        // Search narrows within a scope.
        #expect(find("animal", .favourites) == [dog.id])
        #expect(find("c", .untagged) == [car.id])
    }
}
