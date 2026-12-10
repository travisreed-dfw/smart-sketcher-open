import CoreText
import Foundation

/// A font that ships with the app. Each is open-licensed; its licence file ships
/// beside it and is shown in Settings (SPEC §3.5).
public struct IncludedFont: Hashable, Identifiable, Sendable {
    /// What the font is good for; the picker groups by this.
    public enum Purpose: String, CaseIterable, Sendable {
        case handwriting, dotted, friendly, readable
    }

    public enum Licence: String, Sendable {
        case openFontLicence = "SIL Open Font License 1.1"
        case apache = "Apache License 2.0"
    }

    public let family: String
    /// Who made it, as credited in its licence.
    public let author: String
    public let purpose: Purpose
    public let licence: Licence
    /// Font files in the bundle, with extensions.
    public let files: [String]
    /// The bundled licence file's name, without its `.txt` extension.
    public let licenceFile: String

    public var id: String { family }
    public var font: TextFont { .included(family) }
}

/// The fonts beyond the built-in styles: the ones that ship with the app and the
/// ones installed on the device. The one place font files are named and loaded.
public enum FontCatalog {
    public static let included: [IncludedFont] = [
        playwrite("Playwrite US Trad", "PlaywriteUSTrad"),
        playwrite("Playwrite US Modern", "PlaywriteUSModern"),
        playwrite("Playwrite GB S", "PlaywriteGBS"),
        playwrite("Playwrite ES", "PlaywriteES"),
        playwrite("Playwrite FR Trad", "PlaywriteFRTrad"),
        playwrite("Playwrite DE Grund", "PlaywriteDEGrund"),
        IncludedFont(
            family: "Raleway Dots", author: "Matt McInerney, Pablo Impallari and Brenda Gallo", purpose: .dotted, licence: .openFontLicence,
            files: ["RalewayDots-Regular.ttf"], licenceFile: "RalewayDots-LICENSE"
        ),
        IncludedFont(
            family: "Codystar", author: "Font Diner", purpose: .dotted, licence: .openFontLicence,
            files: ["Codystar-Regular.ttf"], licenceFile: "Codystar-LICENSE"
        ),
        IncludedFont(
            family: "Patrick Hand", author: "Patrick Wagesreiter", purpose: .friendly, licence: .openFontLicence,
            files: ["PatrickHand-Regular.ttf"], licenceFile: "PatrickHand-LICENSE"
        ),
        IncludedFont(
            family: "Schoolbell", author: "Font Diner", purpose: .friendly, licence: .apache,
            files: ["Schoolbell-Regular.ttf"], licenceFile: "Schoolbell-LICENSE"
        ),
        IncludedFont(
            family: "Fredoka", author: "The Fredoka Project Authors", purpose: .friendly, licence: .openFontLicence,
            files: ["Fredoka.ttf"], licenceFile: "Fredoka-LICENSE"
        ),
        IncludedFont(
            family: "Baloo 2", author: "The Baloo 2 Project Authors (Ek Type)", purpose: .friendly, licence: .openFontLicence,
            files: ["Baloo2.ttf"], licenceFile: "Baloo2-LICENSE"
        ),
        IncludedFont(
            family: "Atkinson Hyperlegible", author: "Braille Institute of America", purpose: .readable, licence: .openFontLicence,
            files: ["AtkinsonHyperlegible-Regular.ttf", "AtkinsonHyperlegible-Bold.ttf"],
            licenceFile: "AtkinsonHyperlegible-LICENSE"
        ),
        IncludedFont(
            family: "Lexend", author: "The Lexend Project Authors", purpose: .readable, licence: .openFontLicence,
            files: ["Lexend.ttf"], licenceFile: "Lexend-LICENSE"
        ),
        IncludedFont(
            family: "OpenDyslexic", author: "Abbie Gonzalez", purpose: .readable, licence: .openFontLicence,
            files: ["OpenDyslexic-Regular.otf", "OpenDyslexic-Bold.otf"], licenceFile: "OpenDyslexic-LICENSE"
        ),
    ]

    private static func playwrite(_ family: String, _ file: String) -> IncludedFont {
        IncludedFont(
            family: family, author: "The Playwrite Project Authors (TypeTogether)", purpose: .handwriting, licence: .openFontLicence,
            files: [file + ".ttf"], licenceFile: file + "-LICENSE"
        )
    }

    public static func included(in purpose: IncludedFont.Purpose) -> [IncludedFont] {
        included.filter { $0.purpose == purpose }
    }

    // MARK: Loading

    /// Makes the included fonts usable in this process, for rendering and for
    /// showing them on screen. Safe to call any number of times, from any thread.
    public static func registerIncluded() {
        _ = registration
    }

    private static let registration: Void = {
        for file in included.flatMap(\.files) {
            guard let url = resourceURL(file) else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    private static func resourceURL(_ file: String) -> URL? {
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        return Bundle.module.url(forResource: name, withExtension: ext)
            ?? Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fonts")
    }

    /// The full licence text for an included font.
    public static func licenceText(for font: IncludedFont) -> String? {
        resourceURL(font.licenceFile + ".txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    // MARK: Device fonts

    /// Font families installed on this device, A to Z, without the system's private
    /// families and without the ones this app ships.
    public static func deviceFamilies() -> [String] {
        let shipped = Set(included.map(\.family))
        let all = CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []
        return all
            .filter { !$0.hasPrefix(".") && !shipped.contains($0) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Whether a font can be drawn right now. A device font can disappear if the
    /// person removes it; the renderer then falls back to the Rounded style.
    public static func isAvailable(_ font: TextFont) -> Bool {
        switch font.source {
        case .style: true
        case .included, .device: self.font(family: font.name, weight: .regular, size: 12) != nil
        }
    }

    // MARK: Drawing

    /// The family at the nearest weight it has, or nil if the family is not here.
    static func font(family: String, weight: TextWeight, size: CGFloat) -> CTFont? {
        registerIncluded()
        let attributes: [CFString: Any] = [
            kCTFontFamilyNameAttribute: family,
            kCTFontTraitsAttribute: [kCTFontWeightTrait: weight.coreTextWeight],
        ]
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        // Matching against the family alone tells us whether it exists; Core Text
        // would otherwise hand back a substitute without saying so.
        let mandatory: Set<CFString> = [kCTFontFamilyNameAttribute]
        guard let matched = CTFontDescriptorCreateMatchingFontDescriptor(descriptor, mandatory as CFSet) else {
            return nil
        }
        return CTFontCreateWithFontDescriptor(matched, size, nil)
    }
}

extension TextWeight {
    /// Core Text's weight scale runs from -1 to 1 with regular at 0.
    var coreTextWeight: Double {
        switch self {
        case .regular: 0
        case .medium: 0.23
        case .semibold: 0.3
        case .bold: 0.4
        case .heavy: 0.56
        }
    }
}
