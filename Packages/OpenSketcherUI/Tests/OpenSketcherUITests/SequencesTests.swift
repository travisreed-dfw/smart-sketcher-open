import Foundation
import OpenSketcherCore
import Testing
@testable import OpenSketcherUI

@MainActor
@Suite(.serialized)
struct SequenceBuilderModelTests {
    private func setUp(
        _ overrides: [FeatureFlag: Bool] = [:], names: [String] = ["A", "B", "C"]
    ) async throws -> (AppModel, SequenceBuilderModel, [Item]) {
        let app = try await ToolFixtures.app(overrides)
        var items: [Item] = []
        for name in names { items.append(try await app.library.addText(TextSpec(string: name))) }
        let sequence = try app.library.createSequence(named: "Lesson", items: items)
        return (app, SequenceBuilderModel(app: app, sequence: sequence), items)
    }

    @Test func showsTheStepsInOrder() async throws {
        let (_, model, _) = try await setUp()
        #expect(model.steps.map(\.name) == ["A", "B", "C"])
        #expect(model.canPlay)
    }

    @Test func addAndRemoveSteps() async throws {
        let (app, model, items) = try await setUp()
        model.add([items[0]]) // the same item may appear twice
        #expect(model.steps.map(\.name) == ["A", "B", "C", "A"])
        model.remove(at: 1)
        #expect(model.steps.map(\.name) == ["A", "C", "A"])
        model.remove(atOffsets: [0, 2])
        #expect(model.steps.map(\.name) == ["C"])
        #expect(app.library.items().count == 3) // removing a step keeps the item
    }

    @Test func moveUpAndDownAreTheAlternativeToDragging() async throws {
        let (_, model, _) = try await setUp()
        #expect(!model.canMoveUp(0))
        #expect(!model.canMoveDown(2))
        model.moveDown(0)
        #expect(model.steps.map(\.name) == ["B", "A", "C"])
        model.moveUp(2)
        #expect(model.steps.map(\.name) == ["B", "C", "A"])
        model.moveUp(0) // already first: nothing happens
        #expect(model.steps.map(\.name) == ["B", "C", "A"])
    }

    @Test func draggingUsesTheListsOffsets() async throws {
        let (_, model, _) = try await setUp()
        model.move(fromOffsets: [0], toOffset: 3) // drag the first row to the end
        #expect(model.steps.map(\.name) == ["B", "C", "A"])
        model.move(fromOffsets: [2], toOffset: 0) // and back to the top
        #expect(model.steps.map(\.name) == ["A", "B", "C"])
        model.move(fromOffsets: [1], toOffset: 1) // dropped where it was
        #expect(model.steps.map(\.name) == ["A", "B", "C"])
    }

    @Test func renameKeepsTheOldNameWhenTheNewOneIsEmpty() async throws {
        let (app, model, _) = try await setUp()
        model.name = "Cat lesson"
        model.commitName()
        #expect(model.sequence.name == "Cat lesson")
        model.name = "  "
        model.commitName()
        #expect(model.sequence.name == "Cat lesson")
        #expect(model.name == "Cat lesson")
        #expect(app.notice != nil)
    }

    @Test func flagOffChangesNothing() async throws {
        let (_, model, items) = try await setUp([.sequences: false])
        #expect(!model.isAvailable)
        model.add([items[0]])
        model.remove(at: 0)
        model.moveDown(0)
        #expect(model.sequence.items.map(\.name) == ["A", "B", "C"])
    }
}

@MainActor
@Suite(.serialized)
struct SequencePlayerModelTests {
    private func setUp(
        _ overrides: [FeatureFlag: Bool] = [:], demo: Bool = true, names: [String] = ["A", "B"]
    ) async throws -> (AppModel, SequencePlayerModel, [Item]) {
        let app = try await ToolFixtures.app(overrides, demo: demo)
        var items: [Item] = []
        for name in names { items.append(try await app.library.addText(TextSpec(string: name))) }
        let sequence = try app.library.createSequence(named: "Lesson", items: items)
        return (app, SequencePlayerModel(app: app, sequence: sequence), items)
    }

    @Test func openingThePlayerSendsNothing() async throws {
        let (app, model, _) = try await setUp()
        await model.load()
        #expect(model.stepText.contains("1"))
        #expect(model.sentIndex == nil)
        #expect(app.projector.lastSentFrame == nil)
        #expect(model.preview.rendered != nil)
        #expect(!model.canGoBack)
        #expect(!model.canRestart)
        #expect(model.canGoNext)
    }

    @Test func nextBackAndRestartEachSendTheirStep() async throws {
        let (app, model, items) = try await setUp()
        await model.load()
        #expect(await model.sendCurrent())
        #expect(model.isCurrentStepSent)
        #expect(app.projector.lastSentFrame == (try await app.library.renderer.frame(for: items[0])))

        await model.next()
        #expect(model.player.currentIndex == 1)
        #expect(model.sentIndex == 1)
        #expect(app.projector.lastSentFrame == (try await app.library.renderer.frame(for: items[1])))
        #expect(!model.canGoNext)

        await model.next() // at the end: stays put, sends nothing new
        #expect(model.player.currentIndex == 1)

        await model.back()
        #expect(model.sentIndex == 0)
        await model.next()
        await model.restart()
        #expect(model.player.currentIndex == 0)
        #expect(app.projector.lastSentFrame == (try await app.library.renderer.frame(for: items[0])))
    }

    @Test func aStepThatDoesNotArriveIsNotMarkedSent() async throws {
        let (app, model, _) = try await setUp(demo: false)
        await model.load()
        #expect(await model.sendCurrent() == false)
        #expect(model.sentIndex == nil)
        #expect(app.notice != nil)
    }

    @Test func anEmptySequenceHasNothingToPlay() async throws {
        let (_, model, _) = try await setUp(names: [])
        await model.load()
        #expect(model.isEmpty)
        #expect(!model.canGoNext)
        #expect(await model.sendCurrent() == false)
    }

    @Test func flagOffSendsNothing() async throws {
        let (app, model, _) = try await setUp([.sequences: false])
        #expect(!model.isAvailable)
        #expect(await model.sendCurrent() == false)
        #expect(app.projector.lastSentFrame == nil)
    }
}
