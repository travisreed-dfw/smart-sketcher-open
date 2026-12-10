import Foundation

/// The one import path (SPEC §11.1). Photos, Files, the camera, paste, drag-and-drop
/// and the Share inbox all hand their bytes to `importImage`.
extension LibraryStore {
    /// Validates, downscales and stores one image, and adds it to the Library.
    /// Throws `ImportError` when the data is refused.
    @discardableResult
    public func importImage(
        _ data: Data, suggestedName: String? = nil, source: ImportSource
    ) async throws -> Item {
        guard !data.isEmpty else { throw ImportError.empty }
        guard data.count <= ImageImporter.maxByteCount else { throw ImportError.fileTooLarge }

        var raster = data
        switch ImageImporter.format(of: data) {
        case .pdf:
            throw ImportError.pdfNotSupported
        case .svg:
            // With SVG import off an SVG is just a file we cannot read.
            guard flags.isEnabled(.svgImport) else { throw ImportError.unsupportedFormat }
            raster = try await rasteriseSVG(data)
        case .raster:
            break
        }
        let prepared = try await Self.prepareInBackground(raster)

        let fileName = LibraryFiles.newFileName()
        try files.write(prepared.png, to: files.itemURL(fileName))
        let item = Item(kind: .image, name: Self.importName(from: suggestedName), source: source)
        item.fileName = fileName
        item.recipe = EditRecipe(fit: settings.defaultFitMode)
        do {
            return try await insert(item)
        } catch {
            files.remove(files.itemURL(fileName))
            throw error
        }
    }

    /// What happened to the files that were waiting in the Share inbox.
    public struct InboxResult: Sendable {
        public var imported: [UUID] = []
        public var failures: [ImportError] = []
    }

    /// Brings in everything the Share extension left in the inbox, oldest first, and
    /// deletes each file afterwards whether or not it could be imported. Does nothing
    /// (and leaves the files alone) while the `shareExtensionIngest` flag is off.
    @discardableResult
    public func ingestInbox() async -> InboxResult {
        var result = InboxResult()
        guard flags.isEnabled(.shareExtensionIngest) else { return result }
        for url in SharedInbox.pending(root: files.root) {
            defer { files.remove(url) }
            do {
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                guard size <= ImageImporter.maxByteCount else { throw ImportError.fileTooLarge }
                let data = try Data(contentsOf: url)
                result.imported.append(try await importImage(data, source: .shareExtension).id)
            } catch let error as ImportError {
                result.failures.append(error)
            } catch {
                result.failures.append(.decodeFailed)
            }
        }
        return result
    }

    @concurrent
    private nonisolated static func prepareInBackground(_ data: Data) async throws -> ImageImporter.Prepared {
        try ImageImporter.prepare(data)
    }

    /// A display name from a file name: no folder, no extension.
    static func importName(from suggestedName: String?) -> String {
        let base = suggestedName.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension }
        return cleaned(base).map { String($0.prefix(80)) } ?? Strings.defaultImageName
    }
}
