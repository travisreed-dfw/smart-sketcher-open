import Foundation
import SwiftData
import Testing
@testable import OpenSketcherCore

/// A Library on an in-memory database and a throwaway folder.
@MainActor
struct TestLibrary {
    let store: LibraryStore
    let files: LibraryFiles
    let flags: FeatureFlags
    let settings: AppSettings

    init(
        on: [FeatureFlag] = [], off: [FeatureFlag] = [],
        rasteriseSVG: (@MainActor (Data) async throws -> Data)? = nil
    ) throws {
        files = LibraryFiles(root: TestFiles.temporaryRoot())
        flags = TestFlags.make(on: on, off: off)
        settings = AppSettings(store: TestDefaults.make())
        let container = try LibraryStore.makeContainer(files: files, inMemory: true)
        if let rasteriseSVG {
            store = LibraryStore(container: container, files: files, flags: flags, settings: settings, rasteriseSVG: rasteriseSVG)
        } else {
            store = LibraryStore(container: container, files: files, flags: flags, settings: settings)
        }
    }

    static let png = TestImages.encoded(TestImages.quadrants())

    @discardableResult
    func addImage(_ name: String = "Picture.png") async throws -> Item {
        try await store.importImage(Self.png, suggestedName: name, source: .files)
    }

    func fileCount(in directory: URL) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path).count) ?? 0
    }
}
