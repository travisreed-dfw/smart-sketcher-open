import Foundation

/// The hand-off folder between the Share extension and the app (SPEC §5). The
/// extension only deposits files here; the app ingests them through the normal
/// import path. Only the app ever opens the Library database.
public enum SharedInbox {
    public static let directoryName = "Inbox"
    /// Files larger than this are refused before anything is written.
    public static let maxByteCount = 20 * 1024 * 1024

    public enum DepositError: Error, Equatable {
        case empty
        case tooLarge
    }

    public static func directory(in root: URL = AppGroup.containerURL()) -> URL {
        root.appendingPathComponent(directoryName, isDirectory: true)
    }

    /// Writes one shared file into the inbox and returns where it landed. The name is
    /// always unique; `suggestedName` only contributes a sanitised file extension.
    @discardableResult
    public static func deposit(
        _ data: Data,
        suggestedName: String? = nil,
        root: URL = AppGroup.containerURL(),
        fileManager: FileManager = .default
    ) throws -> URL {
        guard !data.isEmpty else { throw DepositError.empty }
        guard data.count <= maxByteCount else { throw DepositError.tooLarge }
        let folder = directory(in: root)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        var url = folder.appendingPathComponent(UUID().uuidString)
        if let ext = sanitisedExtension(of: suggestedName) { url.appendPathExtension(ext) }
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Files waiting to be ingested, oldest first.
    public static func pending(
        root: URL = AppGroup.containerURL(),
        fileManager: FileManager = .default
    ) -> [URL] {
        let keys: [URLResourceKey] = [.creationDateKey, .isRegularFileKey]
        let urls = (try? fileManager.contentsOfDirectory(
            at: directory(in: root), includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        )) ?? []
        return urls
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
            .sorted { creationDate($0) < creationDate($1) }
    }

    private static func creationDate(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
    }

    private static func sanitisedExtension(of name: String?) -> String? {
        guard let name else { return nil }
        let ext = (name as NSString).pathExtension.lowercased()
        let allowed = ext.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
        return (!ext.isEmpty && ext.count <= 8 && allowed) ? ext : nil
    }
}
