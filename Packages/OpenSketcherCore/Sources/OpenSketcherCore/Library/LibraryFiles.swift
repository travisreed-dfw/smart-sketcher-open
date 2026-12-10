import Foundation

/// The Library's folder layout. Everything hangs off one root — the app-group
/// container in the app, a temporary folder in tests.
public struct LibraryFiles: Sendable {
    public let root: URL

    public init(root: URL = AppGroup.containerURL()) {
        self.root = root
    }

    public var libraryDirectory: URL { root.appendingPathComponent("Library", isDirectory: true) }
    /// Stored originals (PNG, at most `ImageImporter.maxStoredDimension` on the long side).
    public var itemsDirectory: URL { libraryDirectory.appendingPathComponent("Items", isDirectory: true) }
    public var thumbnailsDirectory: URL { libraryDirectory.appendingPathComponent("Thumbnails", isDirectory: true) }
    /// The SwiftData store. Only the app opens it, never the Share extension.
    public var storeURL: URL { libraryDirectory.appendingPathComponent("Library.store") }

    public func itemURL(_ fileName: String) -> URL { itemsDirectory.appendingPathComponent(fileName) }
    public func thumbnailURL(_ fileName: String) -> URL { thumbnailsDirectory.appendingPathComponent(fileName) }

    /// The stored original of an image item, if it has one.
    public func originalURL(for item: Item) -> URL? { item.fileName.map(itemURL) }
    public func thumbnailURL(for item: Item) -> URL? { item.thumbnailName.map(thumbnailURL) }

    static func newFileName() -> String { UUID().uuidString + ".png" }

    func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }

    func copy(from source: URL, to destination: URL) throws {
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try FileManager.default.copyItem(at: source, to: destination)
    }

    /// Removing a file that is already gone is not an error.
    func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    /// Deletes every stored original and thumbnail, leaving the database file alone.
    func removeAllImages() {
        remove(itemsDirectory)
        remove(thumbnailsDirectory)
    }
}
