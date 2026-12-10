import Foundation
import SketcherKit
import Testing
@testable import OpenSketcherCore

@MainActor
@Suite struct SVGImportFlagTests {
    @Test func svgIsRasterisedOnceAndThenIsAnOrdinaryImage() async throws {
        let library = try TestLibrary(on: [.svgImport])
        let item = try await library.store.importImage(TestSVG.shapes, suggestedName: "shapes.svg", source: .files)
        #expect(item.kind == .image && item.name == "shapes")
        // What is stored is a PNG, capped like every other import.
        let stored = try Data(contentsOf: try #require(library.files.originalURL(for: item)))
        let prepared = try ImageImporter.prepare(stored)
        #expect(prepared.pixelWidth == ImageImporter.maxStoredDimension && prepared.pixelHeight == ImageImporter.maxStoredDimension / 2)
        let frame = try await library.store.renderer.frame(for: item)
        #expect(frame.color(x: Frame.width / 4, y: Frame.height / 2).isClose(to: TestImages.red))
    }

    @Test func svgIsAnUnsupportedFileWhenTheFlagIsOff() async throws {
        var rasteriserCalls = 0
        let library = try TestLibrary(off: [.svgImport]) { data in
            rasteriserCalls += 1
            return data
        }
        await #expect(throws: ImportError.unsupportedFormat) {
            _ = try await library.store.importImage(TestSVG.shapes, suggestedName: "shapes.svg", source: .files)
        }
        #expect(rasteriserCalls == 0)
        #expect(library.store.items().isEmpty)
        // Ordinary images are unaffected.
        #expect(try await library.addImage().kind == .image)
    }

    @Test func theRasteriserOutputGoesThroughTheSameValidation() async throws {
        // Whatever draws the SVG, its result is still checked and capped like any import.
        let big = TestImages.encoded(TestImages.solid(TestImages.blue, width: 3000, height: 3000))
        let library = try TestLibrary(on: [.svgImport]) { _ in big }
        let item = try await library.store.importImage(TestSVG.shapes, source: .paste)
        let stored = try Data(contentsOf: try #require(library.files.originalURL(for: item)))
        #expect(try ImageImporter.prepare(stored).pixelWidth == ImageImporter.maxStoredDimension)

        let broken = try TestLibrary(on: [.svgImport]) { _ in Data("not an image".utf8) }
        await #expect(throws: ImportError.unsupportedFormat) {
            _ = try await broken.store.importImage(TestSVG.shapes, source: .paste)
        }
        let failing = try TestLibrary(on: [.svgImport]) { _ in throw ImportError.svgRenderFailed }
        await #expect(throws: ImportError.svgRenderFailed) {
            _ = try await failing.store.importImage(TestSVG.shapes, source: .paste)
        }
        #expect(failing.store.items().isEmpty)
    }
}

@MainActor
@Suite struct InboxIngestFlagTests {
    private func deposit(_ library: TestLibrary) throws {
        try SharedInbox.deposit(TestLibrary.png, suggestedName: "shared.png", root: library.files.root)
        try SharedInbox.deposit(Data("not an image".utf8), suggestedName: "notes.txt", root: library.files.root)
        try SharedInbox.deposit(TestImages.encoded(TestImages.photo(), as: .jpeg), suggestedName: "photo.jpg", root: library.files.root)
    }

    @Test func theInboxIsDrainedThroughTheNormalImportPath() async throws {
        let library = try TestLibrary(on: [.shareExtensionIngest])
        try deposit(library)
        let result = await library.store.ingestInbox()

        #expect(result.imported.count == 2)
        #expect(result.failures == [.unsupportedFormat])
        let items = library.store.items()
        #expect(Set(items.map(\.id)) == Set(result.imported))
        #expect(items.allSatisfy { $0.source == .shareExtension && $0.kind == .image && $0.name == "Image" })
        // Every file is removed afterwards, the bad one included.
        #expect(SharedInbox.pending(root: library.files.root).isEmpty)
        // Running again finds nothing.
        let again = await library.store.ingestInbox()
        #expect(again.imported.isEmpty && again.failures.isEmpty)
    }

    @Test func theInboxIsLeftAloneWhenTheFlagIsOff() async throws {
        let library = try TestLibrary(off: [.shareExtensionIngest])
        try deposit(library)
        let result = await library.store.ingestInbox()
        #expect(result.imported.isEmpty && result.failures.isEmpty)
        #expect(library.store.items().isEmpty)
        #expect(SharedInbox.pending(root: library.files.root).count == 3)
    }

    @Test func anEmptyOrMissingInboxIsFine() async throws {
        let library = try TestLibrary(on: [.shareExtensionIngest])
        let result = await library.store.ingestInbox()
        #expect(result.imported.isEmpty && result.failures.isEmpty)
    }
}

@MainActor
@Suite struct TraceFlagTests {
    private var traced: EditRecipe {
        var recipe = EditRecipe()
        recipe.trace = true
        return recipe
    }

    @Test func traceIsAppliedWhenTheFlagIsOn() async throws {
        let renderer = ItemRenderer(files: LibraryFiles(root: TestFiles.temporaryRoot()), flags: TestFlags.make(on: [.traceMode]))
        #expect(renderer.effectiveRecipe(traced).trace)
        let result = try await renderer.render(.image(TestImages.photo()), recipe: traced)
        #expect(result.frame == (try RenderPipeline.render(.image(TestImages.photo()), recipe: traced).frame))
    }

    @Test func traceIsIgnoredWhenTheFlagIsOff() async throws {
        let renderer = ItemRenderer(files: LibraryFiles(root: TestFiles.temporaryRoot()), flags: TestFlags.make(off: [.traceMode]))
        #expect(!renderer.effectiveRecipe(traced).trace)
        let result = try await renderer.render(.image(TestImages.photo()), recipe: traced)
        // Exactly the untraced picture; the rest of the recipe still applies.
        #expect(result.frame == (try RenderPipeline.render(.image(TestImages.photo())).frame))
        var inverted = traced
        inverted.invert = true
        #expect(renderer.effectiveRecipe(inverted).invert)
    }

    @Test func aSavedTraceRecipeSurvivesTheFlagBeingOff() async throws {
        let library = try TestLibrary(off: [.traceMode])
        let item = try await library.addImage()
        try await library.store.updateRecipe(traced, for: item)
        #expect(item.recipe.trace) // stored untouched, ready for when the flag returns
        #expect(try await library.store.renderer.frame(for: item) == RenderPipeline.render(.image(TestImages.quadrants())).frame)
    }
}
