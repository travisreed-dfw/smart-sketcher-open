import CoreText
import Foundation
import SketcherKit
import Testing
@testable import OpenSketcherCore

/// Text is checked by its properties rather than byte-for-byte: glyph shapes belong
/// to the system fonts and may change between OS releases.
@Suite struct TextTests {
    private func frame(_ spec: TextSpec) throws -> Frame {
        try RenderPipeline.render(.text(spec)).frame
    }

    @Test func defaultsShowAFontAsItWasDrawn() {
        // Filled and regular: on the projector that is closest to the font itself
        // (owner's choice after seeing both on hardware).
        let spec = TextSpec(string: "Mia")
        #expect(spec.style == .filled)
        #expect(spec.weight == .regular)
        #expect(TextStyle.allCases.first == .filled)
        #expect(spec.alignment == .center)
    }

    @Test func textAppearsOnAWhiteFrame() throws {
        let result = try frame(TextSpec(string: "Hello"))
        #expect(result.darkPixelCount > 100)
        #expect(result.color(x: 1, y: 1) == .white)
        #expect(try frame(TextSpec(string: "")) == .white)
    }

    @Test func shrinkingToTheProjectorDoesNotFattenLetters() throws {
        // Found on hardware: every font looked chunky, and dotted fonts lost their
        // dots, because the darkest-point downsample made for photos and line art
        // turns any pixel a stroke touches fully black.
        let spec = TextSpec(
            string: "Testing", font: TextFont(source: .included, name: "Codystar"), size: 44,
            weight: .regular, style: .filled
        )
        let result = try RenderPipeline.render(.text(spec))
        let preview = try #require(PixelBuffer(cgImage: result.preview))
        let fattened = try #require(
            Frame(rgba: Downsample.linePreserving(preview, factor: RenderPipeline.supersample).bytes)
        )
        #expect(result.frame.darkPixelCount > 0)
        #expect(Double(result.frame.darkPixelCount) < Double(fattened.darkPixelCount) * 0.7)
        // Text takes the coverage downsample of its preview, nothing else.
        #expect(Frame(rgba: Downsample.coverage(preview, factor: RenderPipeline.supersample).bytes) == result.frame)
    }

    @Test func outlineUsesLessInkThanFilled() throws {
        let outline = try frame(TextSpec(string: "HELLO", style: .outline)).darkPixelCount
        let filled = try frame(TextSpec(string: "HELLO", style: .filled)).darkPixelCount
        #expect(outline > 0 && outline < filled)
    }

    @Test func outlinedLettersAreHollow() throws {
        // The middle of a big filled "I" is ink; outlined, it is paper.
        let filled = try frame(TextSpec(string: "I", font: .system, size: 110, weight: .heavy, style: .filled))
        let outline = try frame(TextSpec(string: "I", font: .system, size: 110, weight: .heavy, style: .outline))
        #expect(filled.color(x: Frame.width / 2, y: Frame.height / 2) == .black)
        #expect(outline.color(x: Frame.width / 2, y: Frame.height / 2) == .white)
    }

    @Test func alignmentMovesTheText() throws {
        func bounds(_ alignment: TextAlignment) throws -> (minX: Int, minY: Int, maxX: Int, maxY: Int) {
            try #require(try frame(TextSpec(string: "Hi", size: 30, alignment: alignment)).darkBounds)
        }
        let (leading, centre, trailing) = (try bounds(.leading), try bounds(.center), try bounds(.trailing))
        #expect(leading.minX < 8)
        #expect(trailing.maxX > Frame.width - 8)
        #expect(abs((centre.minX + centre.maxX) / 2 - Frame.width / 2) <= 3)
        #expect(leading.maxX < trailing.minX)
    }

    @Test func textIsCentredVertically() throws {
        let bounds = try #require(try frame(TextSpec(string: "HOH", size: 40, style: .filled)).darkBounds)
        #expect(abs((bounds.minY + bounds.maxY) / 2 - Frame.height / 2) <= 6)
    }

    @Test func lineBreaksAndWrappingMakeMoreLines() throws {
        func height(_ string: String) throws -> Int {
            let bounds = try #require(try frame(TextSpec(string: string, size: 30)).darkBounds)
            return bounds.maxY - bounds.minY
        }
        let one = try height("Hello")
        #expect(try height("Hello\nHello") > one * 3 / 2)
        #expect(try height("Hello Hello Hello Hello") > one * 3 / 2) // too long for one line
    }

    @Test func sizeAndWeightChangeTheResult() throws {
        let small = try frame(TextSpec(string: "Abc", size: 24, style: .filled)).darkPixelCount
        let large = try frame(TextSpec(string: "Abc", size: 48, style: .filled)).darkPixelCount
        #expect(large > small * 2)
        let regular = try frame(TextSpec(string: "Abc", font: .system, weight: .regular, style: .filled)).darkPixelCount
        let heavy = try frame(TextSpec(string: "Abc", font: .system, weight: .heavy, style: .filled)).darkPixelCount
        #expect(heavy > regular)
    }

    @Test func everyCuratedFontResolvesToADistinctFace() {
        var names = Set<String>()
        for font in TextFont.allCases {
            let resolved = TextRenderer.font(TextSpec(string: "a", font: font, weight: .regular), scale: 1)
            names.insert(CTFontCopyPostScriptName(resolved) as String)
        }
        #expect(names.count == TextFont.allCases.count)
    }

    @Test func namedFacesAreTheOnesAskedFor() {
        func name(_ font: TextFont) -> String {
            CTFontCopyPostScriptName(TextRenderer.font(TextSpec(string: "a", font: font), scale: 1)) as String
        }
        #expect(name(.handwriting).contains("BradleyHand"))
        #expect(name(.chalkboard).contains("Chalkboard"))
        #expect(name(.marker).contains("MarkerFelt"))
        #expect(name(.rounded).contains("Rounded"))
    }

    @Test func everyFontRenders() throws {
        for font in TextFont.allCases {
            #expect(try frame(TextSpec(string: "Abc", font: font)).darkPixelCount > 50, "\(font)")
        }
    }

    @Test func renderingIsRepeatable() throws {
        let spec = TextSpec(string: "Same\nagain", font: .handwriting)
        #expect(try frame(spec) == frame(spec))
    }

    @Test func tooSmallToReadIsFlagged() {
        #expect(TextSpec(string: "Hello", size: 44).legibility.isTooSmall == false)
        #expect(TextSpec(string: "Hello", size: 10, style: .outline).legibility.isTooSmall)
        #expect(TextSpec(string: "Hello", size: 8, style: .filled).legibility.isTooSmall)
        // Filled letters stay readable at sizes where outlines have closed up.
        let borderline = TextSpec(string: "Hello", font: .system, size: 14, style: .outline)
        var filled = borderline
        filled.style = .filled
        #expect(borderline.legibility.isTooSmall && !filled.legibility.isTooSmall)
        #expect(borderline.legibility.capHeight < TextLegibility.minimumCapHeight(for: .outline))
        // Nothing to read, nothing to warn about.
        #expect(!TextSpec(string: "  ", size: 8).legibility.isTooSmall)
    }

    @Test func textThatDoesNotFitIsFlaggedAsClipped() {
        #expect(!TextSpec(string: "Hi", size: 40).legibility.isClipped)
        #expect(TextSpec(string: "One\nTwo\nThree\nFour\nFive", size: 60).legibility.isClipped)
    }

    @Test func sizeIsClampedToItsRange() throws {
        #expect(try frame(TextSpec(string: "A", size: 5000)) == frame(TextSpec(string: "A", size: TextSpec.sizeRange.upperBound)))
    }

    @Test func specRoundTripsThroughJSON() throws {
        let spec = TextSpec(string: "Zoë\nSam", font: .marker, size: 33, weight: .heavy, alignment: .trailing, style: .filled)
        #expect(try JSONDecoder().decode(TextSpec.self, from: JSONEncoder().encode(spec)) == spec)
    }
}
