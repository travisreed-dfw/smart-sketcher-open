import Testing
@testable import SketcherKit

/// The cartridge lesson commands, against a virtual projector that answers the way
/// the real one was seen to (docs/TINKERING.md, "The built-in lessons").
@Suite struct LessonTests {
    private func connected(_ cartridge: VirtualCartridge? = .demo) async throws -> (SketcherSession, VirtualProjector) {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.cartridge = cartridge
        let projector = VirtualProjector(behaviour: behaviour)
        let session = SketcherSession(transport: projector)
        try await session.connect()
        return (session, projector)
    }

    @Test func commandBytesMatchWhatWasSentToTheRealProjector() {
        #expect(Command.startLesson(1).bytes == [0x02, 0, 0, 0, 0, 0, 0x01, 0])
        #expect(Command.startLesson(999).bytes == [0x02, 0, 0, 0, 0, 0, 0xE7, 0x03])
        #expect(Command.nextStep.bytes == [0x05, 0, 0, 0, 0, 0, 0, 0])
        #expect(Command.previousStep.bytes == [0x06, 0, 0, 0, 0, 0, 0, 0])
        #expect(Command.replaySteps.bytes == [0x07, 0, 0, 0, 0, 0, 0, 0])
        #expect(Command.getCartridgeID.bytes == [0x08, 0, 0, 0, 0, 0, 0, 0])
        #expect(Command.getLessonPosition.bytes == [0x0C, 0, 0, 0, 0, 0, 0, 0])
    }

    @Test func noLessonCommandIsTheForbiddenReset() {
        let commands: [Command] = [
            .startLesson(0x15), .nextStep, .previousStep, .replaySteps, .getCartridgeID, .getLessonPosition,
        ]
        #expect(commands.allSatisfy { $0.id != Command.forbiddenResetID })
    }

    @Test func theCartridgeIsIdentifiedAndAnEmptySlotIsNone() async throws {
        let (session, projector) = try await connected(VirtualCartridge(id: CartridgeID(first: 0, second: 41), steps: [3]))
        let id = try await session.cartridgeID(timing: .immediate)
        #expect(id == CartridgeID(first: 0, second: 41))
        #expect(id.description == "00-41")
        // Swapped with the projector on.
        await projector.insert(nil)
        #expect(try await session.cartridgeID(timing: .immediate) == .none)
        #expect(CartridgeID.none.isNone && !id.isNone)
    }

    @Test func aLessonStartsAtItsFirstStepAndStepsBothWays() async throws {
        let (session, _) = try await connected(VirtualCartridge(id: CartridgeID(first: 0, second: 41), steps: [3, 5]))
        #expect(try await session.lesson(.startLesson(2), timing: .immediate) == LessonPosition(lesson: 2, step: 1))
        #expect(try await session.lesson(.nextStep, timing: .immediate) == LessonPosition(lesson: 2, step: 2))
        #expect(try await session.lesson(.replaySteps, timing: .immediate) == LessonPosition(lesson: 2, step: 2))
        #expect(try await session.lesson(.previousStep, timing: .immediate) == LessonPosition(lesson: 2, step: 1))
        #expect(try await session.lesson(.getLessonPosition, timing: .immediate) == LessonPosition(lesson: 2, step: 1))
    }

    @Test func stepsWrapAtBothEndsWhichIsHowALessonIsMeasured() async throws {
        let (session, _) = try await connected(VirtualCartridge(id: CartridgeID(first: 0, second: 41), steps: [3, 5]))
        _ = try await session.lesson(.startLesson(2), timing: .immediate)
        // Previous from the first step lands on the last: the step count.
        #expect(try await session.lesson(.previousStep, timing: .immediate).step == 5)
        #expect(try await session.lesson(.nextStep, timing: .immediate).step == 1)
    }

    @Test func lessonNumbersWrapAtTheCountAndZeroIsTheLast() async throws {
        let steps = [Int](repeating: 4, count: 66)
        let (session, _) = try await connected(VirtualCartridge(id: CartridgeID(first: 0, second: 41), steps: steps))
        #expect(try await session.lesson(.startLesson(100), timing: .immediate).lesson == 34)
        #expect(try await session.lesson(.startLesson(999), timing: .immediate).lesson == 9)
        #expect(try await session.lesson(.startLesson(0), timing: .immediate).lesson == 66)
    }

    @Test func withNoCartridgeALessonHasOneStep() async throws {
        let (session, _) = try await connected(nil)
        #expect(try await session.lesson(.startLesson(1), timing: .immediate) == LessonPosition(lesson: 1, step: 1))
        #expect(try await session.lesson(.nextStep, timing: .immediate) == LessonPosition(lesson: 1, step: 1))
    }

    @Test func lessonCommandsNeedAConnection() async {
        let session = SketcherSession(transport: VirtualProjector())
        await #expect(throws: SketcherError.notConnected) {
            _ = try await session.lesson(.nextStep, timing: .immediate)
        }
    }
}
