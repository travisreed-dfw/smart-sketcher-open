import Foundation
import SketcherKit
import Testing
@testable import OpenSketcherCore

@MainActor
@Suite struct SequenceTests {
    private func threeItems(_ library: TestLibrary) async throws -> [Item] {
        [try await library.addImage("one"), try await library.store.addText(TextSpec(string: "two")),
         try await library.store.addDrawing(TestDrawings.house(), name: "three")]
    }

    @Test func aSequenceKeepsItsItemsInOrder() async throws {
        let library = try TestLibrary()
        let items = try await threeItems(library)
        let sequence = try library.store.createSequence(named: " Lesson ", items: items)
        #expect(sequence.name == "Lesson" && sequence.stepCount == 3)
        #expect(sequence.items.map(\.name) == ["one", "two", "three"])
        #expect(try library.store.createSequence().name == "Sequence")
        #expect(library.store.sequences().count == 2)
    }

    @Test func stepsCanBeInsertedRemovedAndMoved() async throws {
        let library = try TestLibrary()
        let items = try await threeItems(library)
        let sequence = try library.store.createSequence(items: [items[0]])
        try library.store.insert(items[2], into: sequence)             // one, three
        try library.store.insert(items[1], into: sequence, at: 1)      // one, two, three
        try library.store.insert(items[0], into: sequence, at: 3)      // the same item twice is fine
        #expect(sequence.items.map(\.name) == ["one", "two", "three", "one"])

        try library.store.moveStep(from: 3, to: 0, in: sequence)
        #expect(sequence.items.map(\.name) == ["one", "one", "two", "three"])
        try library.store.moveStep(from: 0, to: 2, in: sequence)
        #expect(sequence.items.map(\.name) == ["one", "two", "one", "three"])

        try library.store.removeStep(at: 1, from: sequence)
        #expect(sequence.items.map(\.name) == ["one", "one", "three"])
        #expect(sequence.orderedSteps.map(\.position) == [0, 1, 2])

        #expect(throws: LibraryError.stepOutOfRange) { try library.store.removeStep(at: 3, from: sequence) }
        #expect(throws: LibraryError.stepOutOfRange) { try library.store.insert(items[0], into: sequence, at: 9) }
        #expect(throws: LibraryError.stepOutOfRange) { try library.store.moveStep(from: 0, to: 3, in: sequence) }
    }

    @Test func deletingAnItemRemovesItsStepsAndClosesTheGap() async throws {
        let library = try TestLibrary()
        let items = try await threeItems(library)
        let sequence = try library.store.createSequence(items: [items[0], items[1], items[2], items[1]])
        try library.store.delete([items[1]])
        #expect(sequence.items.map(\.name) == ["one", "three"])
        #expect(sequence.orderedSteps.map(\.position) == [0, 1])
        #expect(library.store.sequences().count == 1)
    }

    @Test func deletingASequenceKeepsItsItems() async throws {
        let library = try TestLibrary()
        let items = try await threeItems(library)
        let sequence = try library.store.createSequence(items: items)
        try library.store.rename(sequence, to: "Renamed")
        #expect(sequence.name == "Renamed")
        #expect(throws: LibraryError.emptyName) { try library.store.rename(sequence, to: " ") }
        try library.store.delete(sequence)
        #expect(library.store.sequences().isEmpty)
        #expect(library.store.items().count == 3)
    }

    @Test func thePlayerStepsThroughAndYieldsEachFrame() async throws {
        let library = try TestLibrary()
        let items = try await threeItems(library)
        let sequence = try library.store.createSequence(items: items)
        let player = SequencePlayer(sequence: sequence, renderer: library.store.renderer)
        #expect(player.stepCount == 3 && player.stepNumber == 1)
        #expect(!player.canGoBack && player.canGoNext)
        #expect(!player.back())

        var frames: [Frame] = [try await player.currentFrame()]
        #expect(player.next())
        frames.append(try await player.currentFrame())
        #expect(player.currentItem === items[1] && player.stepNumber == 2 && player.canGoBack)
        #expect(player.next())
        frames.append(try await player.currentFrame())
        #expect(!player.canGoNext && !player.next() && player.currentIndex == 2)

        // Each step is exactly what sending that item on its own would send.
        for (frame, item) in zip(frames, items) {
            #expect(try await library.store.renderer.frame(for: item) == frame)
        }
        #expect(Set(frames).count == 3)

        #expect(player.back())
        #expect(player.stepNumber == 2)
        player.restart()
        #expect(player.currentIndex == 0 && player.currentItem === items[0])
    }

    @Test func anEmptyPlayerHasNothingToSend() async throws {
        let library = try TestLibrary()
        let player = SequencePlayer(steps: [], renderer: library.store.renderer)
        #expect(player.stepCount == 0 && player.stepNumber == 0 && player.currentItem == nil)
        #expect(!player.canGoNext && !player.canGoBack)
        await #expect(throws: RenderError.missingContent) { try await player.currentFrame() }
    }
}

@MainActor
@Suite struct BuildUpFlagTests {
    @Test func buildUpCreatesCumulativeStepsWhenTheFlagIsOn() async throws {
        let library = try TestLibrary(on: [.sequences, .sequenceBuildUp])
        var recipe = EditRecipe()
        recipe.lineThickness = 1
        let house = try await library.store.addDrawing(TestDrawings.house(), name: "House", recipe: recipe)
        let sequence = try await library.store.createBuildUpSequence(from: house, stepCount: 3)

        #expect(sequence.name == "House – step by step")
        #expect(sequence.items.map(\.name) == ["House – step 1", "House – step 2", "House – step 3"])
        #expect(sequence.items.map { $0.drawing?.strokeCount } == [2, 4, 6])
        #expect(sequence.items.allSatisfy { $0.kind == .drawing && $0.recipe == recipe })
        // The original drawing is untouched and the steps are ordinary Library items.
        #expect(house.drawing?.strokeCount == 6)
        #expect(library.store.items().count == 4)

        let player = SequencePlayer(sequence: sequence, renderer: library.store.renderer)
        var ink: [Int] = []
        repeat { ink.append(try await player.currentFrame().darkPixelCount) } while player.next()
        #expect(ink.count == 3 && ink[0] < ink[1] && ink[1] < ink[2])
        #expect(try await player.currentFrame() == library.store.renderer.frame(for: house))
    }

    @Test func buildUpIsRefusedWhenTheFlagIsOff() async throws {
        let library = try TestLibrary(on: [.sequences], off: [.sequenceBuildUp])
        let house = try await library.store.addDrawing(TestDrawings.house())
        await #expect(throws: LibraryError.featureUnavailable) {
            _ = try await library.store.createBuildUpSequence(from: house, stepCount: 3)
        }
        #expect(library.store.sequences().isEmpty && library.store.items().count == 1)
    }

    @Test func buildUpFollowsItsParentFlag() async throws {
        // sequenceBuildUp depends on sequences (SPEC §11.3).
        let library = try TestLibrary(on: [.sequenceBuildUp], off: [.sequences])
        let house = try await library.store.addDrawing(TestDrawings.house())
        await #expect(throws: LibraryError.featureUnavailable) {
            _ = try await library.store.createBuildUpSequence(from: house, stepCount: 2)
        }
    }

    @Test func buildUpNeedsADrawingWithStrokes() async throws {
        let library = try TestLibrary(on: [.sequences, .sequenceBuildUp])
        let image = try await library.addImage()
        let blank = try await library.store.addDrawing(TestDrawings.empty())
        await #expect(throws: LibraryError.nothingToBuildUp) {
            _ = try await library.store.createBuildUpSequence(from: image, stepCount: 3)
        }
        await #expect(throws: LibraryError.nothingToBuildUp) {
            _ = try await library.store.createBuildUpSequence(from: blank, stepCount: 3)
        }
    }
}
