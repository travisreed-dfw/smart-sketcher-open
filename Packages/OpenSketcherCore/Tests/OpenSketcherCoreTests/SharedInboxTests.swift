import Foundation
import Testing
@testable import OpenSketcherCore

@Suite struct SharedInboxTests {
    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("inbox-\(UUID().uuidString)")
    }

    @Test func depositWritesAUniqueFileAndKeepsTheExtension() throws {
        let root = makeRoot()
        let first = try SharedInbox.deposit(Data([1, 2, 3]), suggestedName: "Cat Picture.PNG", root: root)
        let second = try SharedInbox.deposit(Data([4]), suggestedName: "Cat Picture.PNG", root: root)
        #expect(first != second)
        #expect(first.pathExtension == "png")
        #expect(try Data(contentsOf: first) == Data([1, 2, 3]))
        #expect(SharedInbox.pending(root: root).count == 2)
    }

    @Test func hostileNamesCannotEscapeTheInbox() throws {
        let root = makeRoot()
        let url = try SharedInbox.deposit(Data([1]), suggestedName: "../../evil.sh/../x", root: root)
        #expect(url.deletingLastPathComponent().standardizedFileURL
            == SharedInbox.directory(in: root).standardizedFileURL)
        #expect(url.pathExtension.isEmpty)
    }

    @Test func refusesEmptyAndOversizedData() {
        let root = makeRoot()
        #expect(throws: SharedInbox.DepositError.empty) {
            try SharedInbox.deposit(Data(), root: root)
        }
        #expect(throws: SharedInbox.DepositError.tooLarge) {
            try SharedInbox.deposit(Data(count: SharedInbox.maxByteCount + 1), root: root)
        }
        #expect(SharedInbox.pending(root: root).isEmpty)
    }
}
