import Foundation
import Testing
@testable import OpenSketcherCore

@Suite struct UserMessageTests {
    private let importErrors: [ImportError] = [
        .empty, .fileTooLarge, .dimensionsTooLarge, .pdfNotSupported, .unsupportedFormat, .decodeFailed,
        .svgTooLarge, .svgInvalid, .svgRenderFailed,
    ]
    private let libraryErrors: [LibraryError] = [
        .emptyName, .duplicateTagName, .featureUnavailable, .nothingToBuildUp, .stepOutOfRange,
    ]
    private let renderErrors: [RenderError] = [.missingContent, .invalidDrawing, .renderFailed]
    private let purchaseErrors: [PurchaseError] = [.productUnavailable, .unverified, .purchaseFailed, .restoreFailed]

    @Test func everyErrorHasItsOwnPlainMessage() {
        let all: [any Error] = importErrors + libraryErrors + renderErrors + purchaseErrors
        let messages = all.map { UserMessage.text(for: $0) }
        #expect(Set(messages).count == all.count)
        for message in messages {
            #expect(message.count > 10 && message != UserMessage.text(for: CocoaError(.fileNoSuchFile)))
            #expect(!message.contains("Error") && !message.contains("%"))
        }
    }

    @Test func theSharedInboxErrorsAreCovered() {
        #expect(UserMessage.text(for: SharedInbox.DepositError.tooLarge) == UserMessage.text(for: ImportError.fileTooLarge))
        #expect(!UserMessage.text(for: SharedInbox.DepositError.empty).isEmpty)
    }

    @Test func limitsAreSpelledOutFromTheRealConstants() {
        #expect(UserMessage.text(for: ImportError.fileTooLarge).contains("20 MB"))
        #expect(UserMessage.text(for: ImportError.svgTooLarge).contains("5 MB"))
        #expect(UserMessage.text(for: ImportError.pdfNotSupported).contains("PDF"))
    }

    @Test func unknownErrorsGetAGenericMessage() {
        struct Odd: Error {}
        #expect(UserMessage.text(for: Odd()) == "Something went wrong. Please try again.")
    }

    @Test func generatedNamesAreFilledIn() {
        #expect(Strings.copyName(of: "Owl") == "Owl copy")
        #expect(Strings.buildUpStepName(of: "House", step: 2) == "House – step 2")
    }
}
