import Foundation
import ImageIO
import SketcherKit
import Testing
@testable import OpenSketcherCore

@MainActor
@Suite struct CartridgeStoreTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let id = CartridgeID(first: 0, second: 41)

    private func photo(width: Int = 3000, height: Int = 2000) -> Data {
        TestImages.encoded(TestImages.photo(width: width, height: height))
    }

    @Test func aCartridgeIsAddedOnceAndRemembered() throws {
        let store = CartridgeStore(root: root)
        #expect(store.folders.isEmpty)
        try store.add(id, name: "  Animals  ")
        try store.add(id, name: "Something else")
        #expect(store.folders.map(\.name) == ["Animals"])
        // A new store on the same folder reads it back.
        #expect(CartridgeStore(root: root).folder(id)?.name == "Animals")
    }

    @Test func anEmptySlotIsNotACartridge() {
        let store = CartridgeStore(root: root)
        #expect(throws: CartridgeError.noCartridge) { try store.add(.none, name: "Nothing") }
        #expect(store.folders.isEmpty)
    }

    @Test func aFolderWithoutANameTakesItsId() throws {
        let store = CartridgeStore(root: root)
        #expect(try store.add(id, name: "   ").name == "00-41")
        try store.rename(id, to: "Dinosaurs")
        try store.rename(id, to: "  ")
        #expect(store.folder(id)?.name == "Dinosaurs")
    }

    @Test func countsFromTheProjectorAreKeptPerLesson() throws {
        let store = CartridgeStore(root: root)
        try store.add(id, name: "Animals")
        #expect(store.folder(id)?.unmeasuredLessons == [])
        try store.setLessonCount(3, for: id)
        try store.setStepCount(14, lesson: 1, in: id)
        try store.setStepCount(0, lesson: 2, in: id) // nonsense is ignored
        let folder = try #require(CartridgeStore(root: root).folder(id))
        #expect(folder.lessonCount == 3)
        #expect(folder.lesson(1).stepCount == 14)
        #expect(folder.unmeasuredLessons == [2, 3])
    }

    @Test func lessonsCanBeNamedAndUnnamed() throws {
        let store = CartridgeStore(root: root)
        try store.add(id, name: "Animals")
        try store.renameLesson(4, in: id, to: " Giraffe ")
        #expect(store.folder(id)?.lesson(4).name == "Giraffe")
        try store.renameLesson(4, in: id, to: "")
        #expect(store.folder(id)?.lesson(4).name == nil)
    }

    @Test func coverPhotosAreScaledDownAndReplaced() throws {
        let store = CartridgeStore(root: root)
        try store.add(id, name: "Animals")
        try store.setCover(photo(), for: id)
        try store.setLessonCover(photo(), lesson: 2, in: id)
        let folder = try #require(store.folder(id))
        let first = try #require(store.coverURL(lesson: 2, in: folder))
        let source = try #require(CGImageSourceCreateWithURL(first as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(max(image.width, image.height) == CartridgeStore.maxCoverDimension)
        #expect(store.coverURL(for: folder) != nil)

        // Taking the photo again replaces the file under a new name.
        try store.setLessonCover(photo(width: 600, height: 400), lesson: 2, in: id)
        let updated = try #require(store.folder(id))
        let second = try #require(store.coverURL(lesson: 2, in: updated))
        #expect(second != first)
        #expect(!FileManager.default.fileExists(atPath: first.path))
        #expect(FileManager.default.fileExists(atPath: second.path))

        try store.removeLessonCover(2, in: id)
        #expect(store.folder(id)?.lesson(2).coverFile == nil)
        #expect(!FileManager.default.fileExists(atPath: second.path))
    }

    @Test func somethingThatIsNotAPictureIsRefused() throws {
        let store = CartridgeStore(root: root)
        try store.add(id, name: "Animals")
        #expect(throws: CartridgeError.unreadablePhoto) { try store.setCover(Data("hello".utf8), for: id) }
        #expect(store.folder(id)?.coverFile == nil)
    }

    @Test func deletingAFolderDeletesItsPhotos() throws {
        let store = CartridgeStore(root: root)
        try store.add(id, name: "Animals")
        try store.setCover(photo(width: 400, height: 300), for: id)
        let folder = try #require(store.folder(id))
        let cover = try #require(store.coverURL(for: folder))
        try store.delete(id)
        #expect(store.folders.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: cover.path))
        #expect(CartridgeStore(root: root).folders.isEmpty)
        #expect(throws: CartridgeError.unknownCartridge) { try store.rename(id, to: "Gone") }
    }

    @Test func everyCartridgeErrorHasWordsForThePerson() {
        for error in [CartridgeError.noCartridge, .unknownCartridge, .unreadablePhoto] {
            #expect(UserMessage.text(for: error) != UserMessage.text(for: ImportError.empty))
            #expect(!UserMessage.text(for: error as any Error).isEmpty)
        }
    }
}
