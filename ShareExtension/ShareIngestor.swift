import Foundation
import OpenSketcherCore
import os
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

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
                guard let image = await load(provider) else { continue }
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

    /// Tries each way a provider can hand over a picture and returns the first that
    /// yields bytes the app can read. Apps differ: some give image data, some a
    /// temporary file, some only a file URL (sometimes as the "data"), and on the Mac
    /// some only an image object.
    private static func load(_ provider: NSItemProvider) async -> LoadedImage? {
        let types = provider.registeredTypeIdentifiers
        log.info("Shared item offers: \(types.joined(separator: ", "), privacy: .public)")
        let name = provider.suggestedName

        for type in types.compactMap({ UTType($0) }) where type.conforms(to: .image) {
            let fallbackName = name ?? type.preferredFilenameExtension.map { "image.\($0)" }
            if let data = await loadData(from: provider, type: type) {
                if ImageImporter.isReadable(data) {
                    log.info("Read as data: \(type.identifier, privacy: .public)")
                    return LoadedImage(data: data, name: fallbackName)
                }
                // Some apps put a file URL where the picture's bytes should be.
                if let url = fileURL(in: data), let image = await read(url) {
                    log.info("Read through a file URL given as data")
                    return image
                }
            }
            if let data = await loadFile(from: provider, type: type), ImageImporter.isReadable(data) {
                log.info("Read as a file: \(type.identifier, privacy: .public)")
                return LoadedImage(data: data, name: fallbackName)
            }
        }
        if provider.canLoadObject(ofClass: URL.self), let url = await loadURL(from: provider), url.isFileURL,
           let image = await read(url) {
            log.info("Read through a file URL")
            return image
        }
        if let data = await loadImageObject(from: provider), ImageImporter.isReadable(data) {
            log.info("Read as an image object")
            return LoadedImage(data: data, name: name)
        }
        log.error("Nothing readable in the shared item")
        return nil
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "OpenSketcherShare", category: "share")

    private static func fileURL(in data: Data) -> URL? {
        guard data.count < 4096, let text = String(data: data, encoding: .utf8),
              let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.isFileURL
        else { return nil }
        return url
    }

    @concurrent
    private static func read(_ url: URL) async -> LoadedImage? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), ImageImporter.isReadable(data)
        else { return nil }
        return LoadedImage(data: data, name: url.lastPathComponent)
    }

    private static func loadData(from provider: NSItemProvider, type: UTType) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    /// The provider's temporary file exists only inside the callback, so it is read there.
    private static func loadFile(from provider: NSItemProvider, type: UTType) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                continuation.resume(returning: url.flatMap { try? Data(contentsOf: $0) })
            }
        }
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                continuation.resume(returning: url)
            }
        }
    }

    /// A last resort: the picture as a platform image object, re-encoded.
    private static func loadImageObject(from provider: NSItemProvider) async -> Data? {
        #if canImport(AppKit)
        guard provider.canLoadObject(ofClass: NSImage.self) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: NSImage.self) { image, _ in
                continuation.resume(returning: (image as? NSImage)?.tiffRepresentation)
            }
        }
        #else
        guard provider.canLoadObject(ofClass: UIImage.self) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: UIImage.self) { image, _ in
                continuation.resume(returning: (image as? UIImage)?.pngData())
            }
        }
        #endif
    }
}
