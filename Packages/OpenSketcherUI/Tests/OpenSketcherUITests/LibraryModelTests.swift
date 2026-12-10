import Foundation
import OpenSketcherCore
import SketcherKit
import Testing
@testable import OpenSketcherUI

@MainActor
@Suite struct LibraryModelTests {
    @Test func importingAddsItemsThroughTheOneImportPath() async throws {
        let app = try makeApp()
        let model = LibraryModel(app: app, scope: .all)
        await model.importImages([(samplePNG(), "Cat"), (samplePNG(), nil)], source: .files)
        #expect(model.items.count == 2)
        #expect(model.items.contains { $0.name == "Cat" })
        #expect(app.notice == nil)
        #expect(!model.isImporting)
    }

    @Test func aBadFileIsReportedAndTheRestStillArrive() async throws {
        let app = try makeApp()
        let model = LibraryModel(app: app, scope: .all)
        await model.importImages([(Data("not a picture".utf8), nil), (samplePNG(), nil)], source: .paste)
        #expect(model.items.count == 1)
        #expect(app.notice != nil)
    }

    @Test func importingInsideAnAlbumTagsTheNewItem() async throws {
        let app = try makeApp()
        let tag = try app.library.createTag(named: "Animals")
        let model = LibraryModel(app: app, scope: .tag(tag.id))
        await model.importImages([(samplePNG(), nil)], source: .photos)
        #expect(model.items.count == 1)
        #expect(model.title == "Animals")
        #expect(LibraryModel(app: app, scope: .untagged).items.isEmpty)
    }

    @Test func favouritesFilterAndSearchNarrowTheGrid() async throws {
        let app = try makeApp()
        let model = LibraryModel(app: app, scope: .all)
        await model.importImages([(samplePNG(), "Cat"), (samplePNG(), "Dog")], source: .files)
        let cat = try #require(model.items.first { $0.name == "Cat" })
        model.toggleFavourite([cat])
        model.favouritesOnly = true
        #expect(model.items.map(\.name) == ["Cat"])
        model.favouritesOnly = false
        model.searchText = "do"
        #expect(model.items.map(\.name) == ["Dog"])
    }

    @Test func renamingAnItemChangesItsNameAndAnEmptyNameIsRefused() async throws {
        let app = try makeApp()
        let model = LibraryModel(app: app, scope: .all)
        await model.importImages([(samplePNG(), nil)], source: .shareExtension)
        let item = try #require(model.items.first)
        model.rename(item, to: "  Cactus ")
        #expect(model.items.map(\.name) == ["Cactus"])
        model.rename(item, to: "   ")
        #expect(model.items.map(\.name) == ["Cactus"])
        #expect(app.notice != nil)
    }

    @Test func toggleFavouriteOnAMixedSelectionMakesAllFavourite() async throws {
        let app = try makeApp()
        let model = LibraryModel(app: app, scope: .all)
        await model.importImages([(samplePNG(), "A"), (samplePNG(), "B")], source: .files)
        model.toggleFavourite([model.items[0]])
        model.toggleFavourite(model.items)
        #expect(model.items.filter(\.isFavourite).count == 2)
        model.toggleFavourite(model.items)
        #expect(model.items.filter(\.isFavourite).isEmpty)
    }

    @Test func deletingClearsThoseItemsFromTheSelection() async throws {
        let app = try makeApp()
        let model = LibraryModel(app: app, scope: .all)
        await model.importImages([(samplePNG(), "A"), (samplePNG(), "B")], source: .files)
        model.isSelecting = true
        model.items.forEach(model.toggleSelection)
        #expect(model.selectedItems.count == 2)
        model.delete([model.items[0]])
        #expect(model.items.count == 1)
        #expect(model.selection.count == 1)
        model.endSelecting()
        #expect(model.selection.isEmpty && !model.isSelecting)
    }

    @Test func draggingAnItemOntoAnAlbumTagsIt() async throws {
        let app = try makeApp()
        let model = LibraryModel(app: app, scope: .all)
        await model.importImages([(samplePNG(), "A")], source: .files)
        let tag = try app.library.createTag(named: "Shapes")
        model.tag(model.items[0].id, withTagID: tag.id)
        #expect(app.library.items(in: tag).count == 1)
    }

    @Test func aScreenReaderHearsNameKindFavouriteAndTags() async throws {
        let app = try makeApp()
        let model = LibraryModel(app: app, scope: .all)
        await model.importImages([(samplePNG(), "Rocket")], source: .files)
        let item = model.items[0]
        try app.library.add(try app.library.createTag(named: "Space"), to: [item])
        model.toggleFavourite([item])
        let spoken = LibraryModel.spokenDescription(of: item)
        #expect(spoken.contains("Rocket"))
        #expect(spoken.contains("Image"))
        #expect(spoken.contains("Favourite"))
        #expect(spoken.contains("Space"))
    }

    @Test(arguments: [true, false]) func flagsDecideWhatTheAddMenuOffers(isOn: Bool) throws {
        let app = try makeApp([
            .textTool: isOn, .drawingCanvas: isOn, .sequences: isOn, .findClipartLink: isOn, .albumsView: isOn,
        ])
        let model = LibraryModel(app: app, scope: .all)
        #expect(model.offersText == isOn)
        #expect(model.offersDrawing == isOn)
        #expect(model.offersSequences == isOn)
        #expect(model.offersClipartLink == isOn)
        #expect(model.offersAlbums == isOn)
    }

    @Test func albumsAreOnlyOfferedAtTheTopOfTheLibrary() throws {
        let app = try makeApp([.albumsView: true])
        #expect(!LibraryModel(app: app, scope: .favourites).offersAlbums)
    }
}

@MainActor
@Suite struct AppModelTests {
    @Test func sendingWithNoProjectorAsksForTheProjectorScreenAndExplains() async throws {
        let app = try makeApp()
        #expect(app.projectorPrompts == 0)
        let arrived = await app.send(Frame.white)
        #expect(!arrived)
        #expect(app.projectorPrompts == 1)
        #expect(app.noticeTitle != nil)
        #expect(app.notice != nil)
    }

    @Test func anOrdinaryErrorDoesNotAskForTheProjectorScreen() throws {
        let app = try makeApp()
        app.report(CocoaError(.fileReadUnknown))
        #expect(app.projectorPrompts == 0)
        #expect(app.noticeTitle == nil)
        #expect(app.notice != nil)
    }

    @Test func sendingAnItemInDemoModeReachesTheVirtualProjector() async throws {
        let app = try makeApp([.demoMode: true])
        let item = try await app.library.importImage(samplePNG(), source: .files)
        await app.projector.startDemo()
        let arrived = await app.send(item)
        #expect(arrived)
        #expect(app.projector.lastSentFrame != nil)
        #expect(app.sendingItemID == nil)
    }

    @Test func theShareInboxIsLeftAloneWhenItsFlagIsOff() async throws {
        let app = try makeApp([.shareExtensionIngest: false])
        _ = try SharedInbox.deposit(samplePNG(), suggestedName: "Shared", root: app.library.files.root)
        await app.ingestInbox()
        #expect(app.library.items().isEmpty)
    }

    @Test func theShareInboxIsBroughtInWhenItsFlagIsOn() async throws {
        let app = try makeApp([.shareExtensionIngest: true])
        _ = try SharedInbox.deposit(samplePNG(), suggestedName: "Shared", root: app.library.files.root)
        await app.ingestInbox()
        #expect(app.library.items().count == 1)
    }

    @Test func freeUsersGetLightAndProUsersGetTheirChoice() async throws {
        let store = FakeProStore()
        let app = try makeApp([.appearanceLock: true, .proPurchase: true], store: store)
        #expect(app.pro.resolvedAppearance.colorScheme == .light)
        await app.entitlements.purchase()
        app.pro.setAppearance(.dark)
        #expect(app.pro.resolvedAppearance.colorScheme == .dark)
        app.pro.setAppearance(.system)
        #expect(app.pro.resolvedAppearance.colorScheme == nil)
    }

    @Test func withTheLockOffFreeUsersFollowTheDevice() throws {
        let app = try makeApp([.appearanceLock: false])
        #expect(app.pro.resolvedAppearance.colorScheme == nil)
    }

    @Test func iconNamesMapToPreviewAssetsAndTitles() {
        #expect(IconNames.alternates.count == 7)
        #expect(IconNames.previewAsset(nil) == "IconPreview-Default")
        #expect(IconNames.previewAsset("AppIcon-Lagoon") == "IconPreview-Lagoon")
        #expect(IconNames.displayName("AppIcon-Gold") == "Gold")
    }
}

@MainActor
@Suite struct FamilySharingTests {
    @Test func aFamilySharedPurchaseIsProAndSaysSo() async throws {
        let store = FakeProStore()
        store.entitled = true
        store.familyShared = true
        let app = try makeApp(store: store)
        await app.entitlements.refresh()
        #expect(app.entitlements.isPro)
        #expect(app.entitlements.isFamilyShared)
        #expect(!app.pro.showsProOffer)
    }
}
