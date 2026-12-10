import Foundation
import OpenSketcherCore
import Testing
@testable import OpenSketcherUI

@MainActor
@Suite struct FontPickerTests {
    private func makeModel(_ app: AppModel) -> FontPickerModel {
        FontPickerModel(app: app, deviceFamilies: ["Helvetica Neue", "Times New Roman"])
    }

    @Test func rowsPreviewWhatThePersonTyped() throws {
        let model = FontPickerModel(app: try makeApp(), sample: "  Test for\nthe test gods! ", deviceFamilies: [])
        #expect(model.previewText(for: .serif) == "Test for the test gods!")
    }

    @Test func withNothingTypedRowsPreviewTheFontName() throws {
        let model = FontPickerModel(app: try makeApp(), sample: " \n", deviceFamilies: [])
        #expect(model.previewText(for: .included("Fredoka")) == "Fredoka")
    }

    @Test func aLongTextIsCutShortInThePreview() throws {
        let model = FontPickerModel(app: try makeApp(), sample: String(repeating: "word ", count: 50), deviceFamilies: [])
        #expect(model.previewText(for: .serif).count == FontPickerModel.previewLength)
    }

    @Test func aNewInstallListsStylesIncludedFontsAndDeviceFonts() throws {
        let model = makeModel(try makeApp())
        let ids = model.groups.map(\.id)
        #expect(ids == [
            "styles", "included.handwriting", "included.dotted", "included.friendly", "included.readable", "device",
        ])
        #expect(model.groups.flatMap(\.fonts).contains(.included("OpenDyslexic")))
    }

    @Test func favouritesAndRecentsComeFirst() throws {
        let app = try makeApp()
        let model = makeModel(app)
        model.toggleFavourite(.included("Fredoka"))
        app.fonts.noteUsed(.serif)
        #expect(model.groups.prefix(2).map(\.id) == ["favourites", "recents"])
        #expect(model.groups[0].fonts == [.included("Fredoka")])
        #expect(model.isFavourite(.included("Fredoka")))
        model.toggleFavourite(.included("Fredoka"))
        #expect(model.groups.first?.id == "recents")
    }

    @Test func aFavouriteThatIsNoLongerInstalledIsNotListed() throws {
        let app = try makeApp()
        app.fonts.toggleFavourite(.device("No Such Font Family 123"))
        #expect(makeModel(app).groups.first?.id == "styles")
    }

    @Test func searchNarrowsEveryGroup() throws {
        let model = makeModel(try makeApp())
        model.searchText = "play"
        #expect(model.groups.map(\.id) == ["included.handwriting"])
        #expect(model.groups[0].fonts.count == 6)
        model.searchText = "zzzz"
        #expect(model.groups.isEmpty)
    }

    @Test func savingTextRemembersItsFontAsRecentlyUsed() async throws {
        let app = try makeApp([.fontLibrary: true])
        let model = TextToolModel(app: app, item: nil)
        model.spec.string = "Hi"
        model.spec.font = .included("Lexend")
        await model.save()
        #expect(app.fonts.recents == [.included("Lexend")])
        #expect(model.offersFontLibrary)
    }

    @Test func withTheFontLibraryOffNothingIsRemembered() async throws {
        let app = try makeApp([.fontLibrary: false])
        let model = TextToolModel(app: app, item: nil)
        model.spec.string = "Hi"
        await model.save()
        #expect(app.fonts.recents.isEmpty)
        #expect(!model.offersFontLibrary)
    }

    @Test func stylesHaveTranslatedNamesAndOtherFontsUseTheirOwn() {
        #expect(TextFont.monospaced.title == "Typewriter")
        #expect(TextFont.included("Baloo 2").title == "Baloo 2")
    }
}
