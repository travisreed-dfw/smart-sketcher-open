import Foundation

/// Every user-visible string this package produces, in one place. The English text
/// here is the fallback; translations live in `Resources/Localizable.xcstrings`.
enum Strings {
    private static func text(_ key: StaticString, _ english: String.LocalizationValue) -> String {
        String(localized: key, defaultValue: english, bundle: .module)
    }

    // MARK: Default names

    static var defaultImageName: String { text("name.image", "Image") }
    static var defaultTextName: String { text("name.text", "Text") }
    static var defaultDrawingName: String { text("name.drawing", "Drawing") }
    static var defaultSequenceName: String { text("name.sequence", "Sequence") }

    static func copyName(of name: String) -> String { text("name.copy", "\(name) copy") }
    static func buildUpStepName(of name: String, step: Int) -> String {
        text("name.buildUpStep", "\(name) – step \(step)")
    }
    static func buildUpSequenceName(of name: String) -> String {
        text("name.buildUpSequence", "\(name) – step by step")
    }

    // MARK: Errors (see `UserMessage`)

    static var importEmpty: String { text("error.import.empty", "That file is empty.") }
    static var importFileTooLarge: String {
        text("error.import.fileTooLarge", "That file is too big. Images can be up to \(ImageImporter.maxByteCount / (1024 * 1024)) MB.")
    }
    static var importDimensionsTooLarge: String {
        text("error.import.dimensionsTooLarge", "That image has too many pixels to open safely. Try a smaller version.")
    }
    static var importPDF: String {
        text("error.import.pdf", "PDFs can’t be imported. Save the page as an image first, then import that.")
    }
    static var importUnsupported: String {
        text("error.import.unsupported", "That file isn’t an image Open Sketcher can read.")
    }
    static var importDecodeFailed: String {
        text("error.import.decodeFailed", "That image couldn’t be opened. It may be damaged.")
    }
    static var importSVGTooLarge: String {
        text("error.import.svgTooLarge", "That SVG is too big. SVG files can be up to \(SVGRasteriser.maxByteCount / (1024 * 1024)) MB.")
    }
    static var importSVGInvalid: String {
        text("error.import.svgInvalid", "That SVG couldn’t be read. It may be damaged or use features that aren’t supported.")
    }
    static var importSVGRenderFailed: String {
        text("error.import.svgRenderFailed", "That SVG couldn’t be drawn. Try saving it as a PNG and importing that.")
    }
    static var inboxEmpty: String { text("error.inbox.empty", "There was nothing to share.") }

    static var libraryEmptyName: String { text("error.library.emptyName", "Please enter a name.") }
    static var libraryDuplicateTag: String { text("error.library.duplicateTag", "You already have a tag with that name.") }
    static var libraryFeatureUnavailable: String {
        text("error.library.featureUnavailable", "That feature isn’t available in this version.")
    }
    static var libraryNothingToBuildUp: String {
        text("error.library.nothingToBuildUp", "Step-by-step needs a drawing with at least one stroke.")
    }
    static var libraryStepOutOfRange: String { text("error.library.stepOutOfRange", "That step no longer exists.") }

    static var renderMissingContent: String {
        text("error.render.missingContent", "This item’s picture is missing, so it can’t be shown or sent.")
    }
    static var renderInvalidDrawing: String { text("error.render.invalidDrawing", "This drawing couldn’t be opened.") }
    static var renderFailed: String { text("error.render.failed", "The picture couldn’t be prepared. Please try again.") }

    static var purchaseUnavailable: String {
        text("error.purchase.unavailable", "Open Sketcher Pro isn’t available right now. Please try again later.")
    }
    static var purchaseUnverified: String {
        text("error.purchase.unverified", "The App Store couldn’t confirm that purchase.")
    }
    static var purchaseFailed: String {
        text("error.purchase.failed", "The purchase didn’t go through. You have not been charged.")
    }
    static var restoreFailed: String {
        text("error.purchase.restoreFailed", "Purchases couldn’t be restored. Check that you’re signed in to the App Store.")
    }

    static var cartridgeNone: String { text("error.cartridge.none", "There is no cartridge in the projector.") }
    static var cartridgeUnknown: String { text("error.cartridge.unknown", "That cartridge is no longer in your list.") }
    static var cartridgePhoto: String { text("error.cartridge.photo", "That photo couldn’t be used. Please try another.") }

    static var generic: String { text("error.generic", "Something went wrong. Please try again.") }
}
