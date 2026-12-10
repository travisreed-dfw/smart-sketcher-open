import CoreText
import Foundation
import SketcherKit
import Testing
@testable import OpenSketcherCore

@Suite struct FontCatalogTests {
    @Test func everyIncludedFontLoadsAsItsOwnFamily() throws {
        #expect(FontCatalog.included.count == 15)
        for included in FontCatalog.included {
            let font = try #require(FontCatalog.font(family: included.family, weight: .regular, size: 20), "\(included.family)")
            #expect(CTFontCopyFamilyName(font) as String == included.family)
        }
    }

    @Test func everyIncludedFontShipsItsLicenceAndCredit() throws {
        for included in FontCatalog.included {
            let text = try #require(FontCatalog.licenceText(for: included), "\(included.family)")
            switch included.licence {
            case .openFontLicence: #expect(text.contains("SIL Open Font License"))
            case .apache: #expect(text.contains("Apache License"))
            }
            #expect(!included.author.isEmpty)
        }
    }

    @Test func everyIncludedFontRendersText() async throws {
        for included in FontCatalog.included {
            let image = try TextRenderer.image(TextSpec(string: "Abc", font: included.font, size: 40, style: .filled), scale: 1)
            let frame = try #require(Frame(cgImage: image))
            let dark = frame.rgba().enumerated().filter { $0.offset % 4 == 0 && $0.element < 128 }.count
            #expect(dark > 20, "\(included.family)")
        }
    }

    @Test func aHeavierWeightIsUsedWhereTheFamilyHasOne() throws {
        let regular = try #require(FontCatalog.font(family: "Lexend", weight: .regular, size: 20))
        let heavy = try #require(FontCatalog.font(family: "Lexend", weight: .heavy, size: 20))
        #expect(CTFontCopyPostScriptName(regular) != CTFontCopyPostScriptName(heavy))
    }

    @Test func aMissingFamilyIsReportedAndFallsBackWhenDrawn() {
        let gone = TextFont.device("No Such Font Family 123")
        #expect(!FontCatalog.isAvailable(gone))
        #expect(FontCatalog.isAvailable(.included("Fredoka")))
        #expect(FontCatalog.isAvailable(.rounded))
        let drawn = TextRenderer.font(TextSpec(string: "a", font: gone), scale: 1)
        let rounded = TextRenderer.font(TextSpec(string: "a", font: .rounded), scale: 1)
        #expect(CTFontCopyPostScriptName(drawn) == CTFontCopyPostScriptName(rounded))
    }

    @Test func deviceFamiliesLeaveOutPrivateAndIncludedOnes() {
        let families = FontCatalog.deviceFamilies()
        #expect(!families.isEmpty)
        #expect(!families.contains { $0.hasPrefix(".") })
        #expect(!families.contains("Fredoka"))
        #expect(families.contains("Helvetica Neue"))
    }

    @Test func fontsSurviveSavingAndOldSavedNamesStillLoad() throws {
        for font in [TextFont.serif, .included("Baloo 2"), .device("Helvetica Neue")] {
            let data = try JSONEncoder().encode(TextSpec(string: "x", font: font))
            #expect(try JSONDecoder().decode(TextSpec.self, from: data).font == font)
        }
        #expect(TextFont(id: "marker") == .marker)
        #expect(TextFont(id: "device:Name: With Colon").name == "Name: With Colon")
        #expect(TextFont(id: "nonsense") == .rounded)
    }
}

@MainActor
@Suite struct FontPreferencesTests {
    private func makeStore() -> UserDefaults {
        let name = "font-tests-\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test func favouritesToggleAndPersist() {
        let store = makeStore()
        let preferences = FontPreferences(store: store)
        preferences.toggleFavourite(.included("Fredoka"))
        preferences.toggleFavourite(.marker)
        #expect(preferences.isFavourite(.marker))
        preferences.toggleFavourite(.marker)
        #expect(!preferences.isFavourite(.marker))
        #expect(FontPreferences(store: store).favourites == [.included("Fredoka")])
    }

    @Test func recentsAreNewestFirstWithoutRepeatsAndCapped() {
        let store = makeStore()
        let preferences = FontPreferences(store: store)
        preferences.noteUsed(.serif)
        preferences.noteUsed(.marker)
        preferences.noteUsed(.serif)
        #expect(preferences.recents == [.serif, .marker])
        for index in 0..<10 { preferences.noteUsed(.device("Family \(index)")) }
        #expect(preferences.recents.count == FontPreferences.recentLimit)
        #expect(preferences.recents.first == .device("Family 9"))
        #expect(FontPreferences(store: store).recents == preferences.recents)
    }

    @Test func resetForgetsBoth() {
        let preferences = FontPreferences(store: makeStore())
        preferences.toggleFavourite(.serif)
        preferences.noteUsed(.serif)
        preferences.reset()
        #expect(preferences.favourites.isEmpty && preferences.recents.isEmpty)
    }
}
