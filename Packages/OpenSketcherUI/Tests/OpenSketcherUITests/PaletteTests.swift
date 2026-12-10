import Testing
@testable import OpenSketcherUI

/// SPEC §3.6: every custom colour is checked against the backgrounds it is drawn on.
/// 4.5:1 for text, 3:1 for the edge of a control.
@Suite struct PaletteTests {
    /// The system backgrounds the app draws on: plain, grouped, and grouped rows.
    static let lightBackgrounds = [Shade(0xFFFFFF), Shade(0xF2F2F7), Shade(0xE5E5EA)]
    static let darkBackgrounds = [Shade(0x000000), Shade(0x1C1C1E), Shade(0x2C2C2E)]
    static let appearances: [(dark: Bool, highContrast: Bool)] = [
        (false, false), (true, false), (false, true), (true, true),
    ]

    static func backgrounds(dark: Bool) -> [Shade] { dark ? darkBackgrounds : lightBackgrounds }

    @Test func contrastArithmeticMatchesKnownValues() {
        #expect(abs(Shade(0x000000).contrast(with: Shade(0xFFFFFF)) - 21) < 0.01)
        #expect(abs(Shade(0x777777).contrast(with: Shade(0xFFFFFF)) - 4.48) < 0.02)
    }

    @Test(arguments: [0, 1, 2, 3]) func accentTextPassesOnEveryBackground(index: Int) {
        let appearance = Self.appearances[index]
        let accent = Palette.accentSwatch.shade(dark: appearance.dark, highContrast: appearance.highContrast)
        for background in Self.backgrounds(dark: appearance.dark) {
            #expect(accent.contrast(with: background) >= 4.5)
            // Tinted rows and bordered buttons: accent text on a wash of itself.
            let wash = accent.over(background, opacity: WideButtonStyle.fillOpacity)
            #expect(accent.contrast(with: wash) >= 4.5)
        }
    }

    @Test(arguments: [0, 1, 2, 3]) func secondaryTextPassesOnEveryBackground(index: Int) {
        let appearance = Self.appearances[index]
        let text = Palette.secondarySwatch.shade(dark: appearance.dark, highContrast: appearance.highContrast)
        for background in Self.backgrounds(dark: appearance.dark) {
            #expect(text.contrast(with: background) >= 4.5)
        }
    }

    @Test(arguments: [0, 1, 2, 3]) func whiteTextPassesOnTheMainButtonAndItsEdgeIsVisible(index: Int) {
        let appearance = Self.appearances[index]
        let fill = Palette.prominentSwatch.shade(dark: appearance.dark, highContrast: appearance.highContrast)
        #expect(Shade(0xFFFFFF).contrast(with: fill) >= 4.5)
        for background in Self.backgrounds(dark: appearance.dark).prefix(2) {
            #expect(fill.contrast(with: background) >= 3)
        }
    }

    @Test func increaseContrastNeverLowersContrast() {
        for swatch in [Palette.accentSwatch, Palette.secondarySwatch] {
            #expect(swatch.lightHighContrast.contrast(with: Shade(0xFFFFFF)) > swatch.light.contrast(with: Shade(0xFFFFFF)))
            #expect(swatch.darkHighContrast.contrast(with: Shade(0x000000)) > swatch.dark.contrast(with: Shade(0x000000)))
        }
    }
}
