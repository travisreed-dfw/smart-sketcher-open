import Foundation
import ImageIO
import Observation
import SketcherKit
import UniformTypeIdentifiers

/// What the user has recorded about one lesson on a cartridge.
public struct CartridgeLesson: Codable, Equatable, Sendable {
    /// The user's own name for it.
    public var name: String?
    /// Learnt from the projector the first time the lesson is opened.
    public var stepCount: Int?
    /// File name of the user's own photo, inside the cartridge's folder.
    public var coverFile: String?

    public init(name: String? = nil, stepCount: Int? = nil, coverFile: String? = nil) {
        self.name = name
        self.stepCount = stepCount
        self.coverFile = coverFile
    }
}

/// A cartridge the user has added: a folder with their name and photo for it, and
/// what is known about its lessons (SPEC §3.7). Nothing here comes off the
/// cartridge except its id and the counts the projector reports.
public struct CartridgeFolder: Codable, Equatable, Identifiable, Sendable {
    public let id: CartridgeID
    public var name: String
    public var coverFile: String?
    public var lessonCount: Int?
    public var lessons: [Int: CartridgeLesson]

    public init(
        id: CartridgeID, name: String, coverFile: String? = nil, lessonCount: Int? = nil,
        lessons: [Int: CartridgeLesson] = [:]
    ) {
        self.id = id
        self.name = name
        self.coverFile = coverFile
        self.lessonCount = lessonCount
        self.lessons = lessons
    }

    public func lesson(_ number: Int) -> CartridgeLesson { lessons[number] ?? CartridgeLesson() }

    /// Lessons whose step count is not yet known.
    public var unmeasuredLessons: [Int] {
        guard let lessonCount, lessonCount > 0 else { return [] }
        return (1...lessonCount).filter { lessons[$0]?.stepCount == nil }
    }
}

/// The user's cartridge folders, kept on this device only: one JSON file and the
/// photos they took. Every change goes through here.
@MainActor
@Observable
public final class CartridgeStore {
    public private(set) var folders: [CartridgeFolder]
    @ObservationIgnored private let directory: URL

    /// Longest side of a stored cover photo.
    public static let maxCoverDimension = 1024

    public init(root: URL = AppGroup.containerURL()) {
        directory = root.appendingPathComponent("Cartridges", isDirectory: true)
        let saved = (try? Data(contentsOf: directory.appendingPathComponent("Cartridges.json")))
            .flatMap { try? JSONDecoder().decode([CartridgeFolder].self, from: $0) } ?? []
        folders = saved.filter { !$0.id.isNone }
    }

    public func folder(_ id: CartridgeID) -> CartridgeFolder? { folders.first { $0.id == id } }

    // MARK: Folders

    /// Adds a folder for a cartridge, or returns the one already there. An empty
    /// slot (`CartridgeID.none`) is not a cartridge.
    @discardableResult
    public func add(_ id: CartridgeID, name: String) throws -> CartridgeFolder {
        guard !id.isNone else { throw CartridgeError.noCartridge }
        if let existing = folder(id) { return existing }
        let folder = CartridgeFolder(id: id, name: Self.cleaned(name) ?? id.description)
        folders.append(folder)
        try persist()
        return folder
    }

    /// Renames; an empty name is ignored.
    public func rename(_ id: CartridgeID, to name: String) throws {
        guard let name = Self.cleaned(name) else { return }
        try change(id) { $0.name = name }
    }

    /// Deletes a folder and every photo in it.
    public func delete(_ id: CartridgeID) throws {
        folders.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: folderDirectory(id))
        try persist()
    }

    // MARK: What the projector reported

    public func setLessonCount(_ count: Int, for id: CartridgeID) throws {
        guard count > 0 else { return }
        try change(id) { $0.lessonCount = count }
    }

    public func setStepCount(_ count: Int, lesson: Int, in id: CartridgeID) throws {
        guard count > 0, lesson > 0 else { return }
        try change(id) { $0.lessons[lesson, default: CartridgeLesson()].stepCount = count }
    }

    // MARK: The user's own names and photos

    /// Names a lesson; an empty name removes the name.
    public func renameLesson(_ lesson: Int, in id: CartridgeID, to name: String) throws {
        try change(id) { $0.lessons[lesson, default: CartridgeLesson()].name = Self.cleaned(name) }
    }

    /// Stores a photo as the folder's cover, replacing any earlier one.
    public func setCover(_ image: Data, for id: CartridgeID) throws {
        let file = try storeCover(image, in: id, replacing: folder(id)?.coverFile)
        try change(id) { $0.coverFile = file }
    }

    /// Stores a photo as a lesson's cover, replacing any earlier one.
    public func setLessonCover(_ image: Data, lesson: Int, in id: CartridgeID) throws {
        let file = try storeCover(image, in: id, replacing: folder(id)?.lesson(lesson).coverFile)
        try change(id) { $0.lessons[lesson, default: CartridgeLesson()].coverFile = file }
    }

    public func removeLessonCover(_ lesson: Int, in id: CartridgeID) throws {
        if let old = folder(id)?.lesson(lesson).coverFile { remove(old, in: id) }
        try change(id) { $0.lessons[lesson]?.coverFile = nil }
    }

    public func coverURL(for folder: CartridgeFolder) -> URL? {
        folder.coverFile.map { folderDirectory(folder.id).appendingPathComponent($0) }
    }

    public func coverURL(lesson: Int, in folder: CartridgeFolder) -> URL? {
        folder.lesson(lesson).coverFile.map { folderDirectory(folder.id).appendingPathComponent($0) }
    }

    // MARK: Storage

    private func folderDirectory(_ id: CartridgeID) -> URL {
        directory.appendingPathComponent(id.description, isDirectory: true)
    }

    private func change(_ id: CartridgeID, _ edit: (inout CartridgeFolder) -> Void) throws {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { throw CartridgeError.unknownCartridge }
        edit(&folders[index])
        try persist()
    }

    private func persist() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(folders).write(to: directory.appendingPathComponent("Cartridges.json"), options: .atomic)
    }

    /// Scales the photo down, writes it as a JPEG under a fresh name (so views
    /// showing the old one notice the change) and removes the one it replaces.
    private func storeCover(_ image: Data, in id: CartridgeID, replacing old: String?) throws -> String {
        guard folder(id) != nil else { throw CartridgeError.unknownCartridge }
        let jpeg = try Self.cover(from: image)
        let folder = folderDirectory(id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".jpg"
        try jpeg.write(to: folder.appendingPathComponent(name), options: .atomic)
        if let old { remove(old, in: id) }
        return name
    }

    private func remove(_ file: String, in id: CartridgeID) {
        try? FileManager.default.removeItem(at: folderDirectory(id).appendingPathComponent(file))
    }

    /// A JPEG no larger than `maxCoverDimension` on its long side, upright.
    static func cover(from image: Data) throws -> Data {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxCoverDimension,
        ]
        let output = NSMutableData()
        guard let source = CGImageSourceCreateWithData(image as CFData, nil),
              let scaled = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CartridgeError.unreadablePhoto }
        CGImageDestinationAddImage(destination, scaled, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CartridgeError.unreadablePhoto }
        return output as Data
    }

    private static func cleaned(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public enum CartridgeError: Error, Equatable, Sendable {
    /// The projector's slot is empty.
    case noCartridge
    case unknownCartridge
    case unreadablePhoto
}
