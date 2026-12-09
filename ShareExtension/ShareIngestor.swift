import Foundation
import OpenSketcherCore
import UniformTypeIdentifiers

/// Takes what the share sheet handed over and deposits each image in the
/// app-group inbox (SPEC §5). That is all the extension does: the app ingests
/// the inbox later through the one import path, and only the app opens the
/// Library database.
///
/// Item providers are not `Sendable`, so they stay on the main actor; reading
/// and writing the bytes happens off it.
@MainActor
enum ShareIngestor {
    enum Outcome: Equatable, Sendable {
        case added(Int)
        case tooLarge
        case failed
    }

    static func ingest(_ providers: [NSItemProvider]) async -> Outcome {
        var added = 0
        var sawTooLarge = false
        for provider in providers {
            do {
                guard let image = try await load(provider) else { continue }
                // SharedInbox owns the size cap and the empty-file check.
                try await deposit(image)
                added += 1
            } catch SharedInbox.DepositError.tooLarge {
                sawTooLarge = true
            } catch {
                continue
            }
        }
        if added > 0 { return .added(added) }
        return sawTooLarge ? .tooLarge : .failed
    }

    private struct LoadedImage: Sendable {
        let data: Data
        let name: String?
    }

    @concurrent
    private static func deposit(_ image: LoadedImage) async throws {
        try SharedInbox.deposit(image.data, suggestedName: image.name)
    }

    @concurrent
    private static func read(_ url: URL) async throws -> LoadedImage {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try LoadedImage(data: Data(contentsOf: url, options: .mappedIfSafe), name: url.lastPathComponent)
    }

    /// Image data when the provider offers it; otherwise an image file URL.
    private static func load(_ provider: NSItemProvider) async throws -> LoadedImage? {
        if let type = imageType(of: provider) {
            let data = try await loadData(from: provider, type: type)
            let ext = type.preferredFilenameExtension
            return LoadedImage(data: data, name: provider.suggestedName ?? ext.map { "image.\($0)" })
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            let url = try await loadURL(from: provider)
            guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true else {
                return nil
            }
            return try await read(url)
        }
        return nil
    }

    /// The most specific image type the provider registered (e.g. `public.png`).
    private static func imageType(of provider: NSItemProvider) -> UTType? {
        provider.registeredTypeIdentifiers
            .compactMap { UTType($0) }
            .first { $0.conforms(to: .image) }
    }

    private static func loadData(from provider: NSItemProvider, type: UTType) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, error in
                if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown))
                }
            }
        }
    }

    private static func loadURL(from provider: NSItemProvider) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, error in
                if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown))
                }
            }
        }
    }
}
