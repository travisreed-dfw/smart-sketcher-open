import Foundation

/// The one mapping from this package's errors to words a person can act on
/// (SPEC §11.1). Views show `UserMessage.text(for:)`; nothing else phrases errors.
public enum UserMessage {
    public static func text(for error: any Error) -> String {
        switch error {
        case let error as ImportError: text(for: error)
        case let error as SharedInbox.DepositError: text(for: error)
        case let error as LibraryError: text(for: error)
        case let error as RenderError: text(for: error)
        case let error as PurchaseError: text(for: error)
        case let error as CartridgeError: text(for: error)
        default: Strings.generic
        }
    }

    public static func text(for error: ImportError) -> String {
        switch error {
        case .empty: Strings.importEmpty
        case .fileTooLarge: Strings.importFileTooLarge
        case .dimensionsTooLarge: Strings.importDimensionsTooLarge
        case .pdfNotSupported: Strings.importPDF
        case .unsupportedFormat: Strings.importUnsupported
        case .decodeFailed: Strings.importDecodeFailed
        case .svgTooLarge: Strings.importSVGTooLarge
        case .svgInvalid: Strings.importSVGInvalid
        case .svgRenderFailed: Strings.importSVGRenderFailed
        }
    }

    public static func text(for error: SharedInbox.DepositError) -> String {
        switch error {
        case .empty: Strings.inboxEmpty
        case .tooLarge: Strings.importFileTooLarge
        }
    }

    public static func text(for error: LibraryError) -> String {
        switch error {
        case .emptyName: Strings.libraryEmptyName
        case .duplicateTagName: Strings.libraryDuplicateTag
        case .featureUnavailable: Strings.libraryFeatureUnavailable
        case .nothingToBuildUp: Strings.libraryNothingToBuildUp
        case .stepOutOfRange: Strings.libraryStepOutOfRange
        }
    }

    public static func text(for error: RenderError) -> String {
        switch error {
        case .missingContent: Strings.renderMissingContent
        case .invalidDrawing: Strings.renderInvalidDrawing
        case .renderFailed: Strings.renderFailed
        }
    }

    public static func text(for error: CartridgeError) -> String {
        switch error {
        case .noCartridge: Strings.cartridgeNone
        case .unknownCartridge: Strings.cartridgeUnknown
        case .unreadablePhoto: Strings.cartridgePhoto
        }
    }

    public static func text(for error: PurchaseError) -> String {
        switch error {
        case .productUnavailable: Strings.purchaseUnavailable
        case .unverified: Strings.purchaseUnverified
        case .purchaseFailed: Strings.purchaseFailed
        case .restoreFailed: Strings.restoreFailed
        }
    }
}
