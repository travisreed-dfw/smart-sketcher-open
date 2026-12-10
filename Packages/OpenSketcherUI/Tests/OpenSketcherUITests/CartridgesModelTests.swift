import Foundation
import OpenSketcherCore
import SketcherKit
import Testing
@testable import OpenSketcherUI

@MainActor
@Suite struct CartridgesModelTests {
    private let animals = VirtualCartridge(id: CartridgeID(first: 0, second: 41), steps: [3, 5, 4, 6])

    /// A model whose projector is a virtual one with the given cartridge in.
    private func makeModel(
        _ cartridge: VirtualCartridge?, chosen: Bool = true
    ) -> (CartridgesModel, VirtualProjector) {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.cartridge = cartridge
        let projector = VirtualProjector(behaviour: behaviour)
        let memory = FakeProjectorMemory()
        if chosen { memory.activate(id: DemoCentral.projectorID.rawValue, name: "Mine") }
        let model = ProjectorModel(
            central: DemoCentral(projector: projector), memory: memory, flags: makeFlags(), timing: { .immediate }
        )
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        return (CartridgesModel(store: CartridgeStore(root: root), projector: model), projector)
    }

    @Test func itLearnsWhichCartridgeIsInAndFollowsASwap() async {
        let (model, projector) = makeModel(animals)
        #expect(model.slot == .unknown)
        await model.refresh()
        #expect(model.slot == .cartridge(animals.id))
        #expect(model.newCartridge == animals.id)
        // Swapped with the projector on.
        await projector.insert(nil)
        await model.refresh()
        #expect(model.slot == .empty)
        #expect(model.newCartridge == nil)
        #expect(model.failure == nil)
    }

    @Test func withNoProjectorChosenItSaysSoAndKnowsNothing() async {
        let (model, _) = makeModel(animals, chosen: false)
        #expect(!model.hasProjector)
        await model.refresh()
        #expect(model.slot == .unknown)
        #expect(model.failure != nil)
    }

    @Test func addingTheCartridgeMakesAFolderAndCountsItsLessons() async {
        let (model, _) = makeModel(animals)
        await model.refresh()
        #expect(await model.addInserted(name: "Animals") == animals.id)
        let folder = model.store.folder(animals.id)
        #expect(folder?.name == "Animals")
        #expect(folder?.lessonCount == 4)
        #expect(model.newCartridge == nil)
        // Nothing to add when the slot is empty or the cartridge is already known.
        #expect(await model.addInserted(name: "Again") == nil)
    }

    @Test func openingALessonStartsItAndMeasuresItOnce() async {
        let (model, projector) = makeModel(animals)
        await model.refresh()
        await model.addInserted(name: "Animals")
        await model.open(lesson: 2, in: animals.id)
        #expect(model.position == LessonPosition(lesson: 2, step: 1))
        #expect(model.store.folder(animals.id)?.lesson(2).stepCount == 5)
        #expect(await projector.lessonPosition == LessonPosition(lesson: 2, step: 1))

        // The second time it is not measured again: one command, not three.
        let before = await projector.writes.count
        await model.open(lesson: 2, in: animals.id)
        #expect(await projector.writes.count == before + 1)
    }

    @Test func steppingMovesTheProjectorAndReportsWhereItIs() async {
        let (model, _) = makeModel(animals)
        await model.refresh()
        await model.addInserted(name: "Animals")
        await model.open(lesson: 1, in: animals.id)
        await model.next()
        #expect(model.position?.step == 2)
        await model.replay()
        #expect(model.position?.step == 2)
        await model.previous()
        #expect(model.position?.step == 1)
        await model.jump(to: 3, of: 3)
        #expect(model.position?.step == 3)
    }

    @Test func jumpingTakesTheShortWayRound() {
        #expect(CartridgesModel.moves(from: 2, to: 5, count: 20) == (.nextStep, 3))
        #expect(CartridgesModel.moves(from: 2, to: 19, count: 20) == (.previousStep, 3))
        #expect(CartridgesModel.moves(from: 1, to: 20, count: 20) == (.previousStep, 1))
        #expect(CartridgesModel.moves(from: 7, to: 7, count: 20).times == 0)
        #expect(CartridgesModel.moves(from: 0, to: 30, count: 20).times == 0)
    }

    @Test func lessonsOfACartridgeThatIsNotInAreLeftAlone() async {
        let (model, projector) = makeModel(animals)
        await model.refresh()
        await model.addInserted(name: "Animals")
        await projector.insert(VirtualCartridge(id: CartridgeID(first: 0, second: 7), steps: [2]))
        await model.refresh()
        #expect(!model.isInserted(animals.id))
        #expect(model.position == nil)
        let before = await projector.writes.count
        await model.open(lesson: 1, in: animals.id)
        #expect(await projector.writes.count == before)
        #expect(model.position == nil)
    }

    @Test func aWholeCartridgeCanBeMeasuredInOneGo() async {
        let (model, _) = makeModel(animals)
        await model.refresh()
        await model.addInserted(name: "Animals")
        await model.open(lesson: 2, in: animals.id)
        model.scanAll(in: animals.id)
        #expect(model.scan == CartridgesModel.ScanProgress(done: 0, total: 3))
        #expect(model.isWorking)
        await model.scanFinished()
        #expect(model.scan == nil && !model.isWorking)
        let folder = model.store.folder(animals.id)
        #expect((1...4).map { folder?.lesson($0).stepCount } == [3, 5, 4, 6])
        #expect(folder?.unmeasuredLessons == [])
    }

    @Test func aProjectorThatGoesAwayLeavesAMessageNotACrash() async {
        let (model, projector) = makeModel(animals)
        await model.refresh()
        await model.addInserted(name: "Animals")
        var silent = VirtualProjector.Behaviour()
        silent.sendsAcknowledgements = false
        await projector.setBehaviour(silent)
        await model.open(lesson: 1, in: animals.id)
        #expect(model.failure != nil)
        #expect(!model.isWorking)
    }
}

@MainActor
@Suite struct CartridgesFlagTests {
    @Test func theCartridgesScreenExistsOnlyWhileItsFlagIsOn() throws {
        #expect(try makeApp([.cartridges: true]).offersCartridges)
        #expect(try !makeApp([.cartridges: false]).offersCartridges)
    }

    @Test func itIsOnInEveryBuildNowThatItHasBeenUsedOnHardware() {
        #expect(FeatureFlag.cartridges.defaultValue(in: .debug))
        #expect(FeatureFlag.cartridges.defaultValue(in: .testFlight))
        #expect(FeatureFlag.cartridges.defaultValue(in: .release))
    }
}
