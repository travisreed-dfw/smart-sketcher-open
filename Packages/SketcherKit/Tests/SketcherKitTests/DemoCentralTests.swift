import Foundation
import Testing
@testable import SketcherKit

@Suite struct DemoCentralTests {
    @Test func scanningFindsTheDemoProjectorAndItAcceptsAnImage() async throws {
        let central = DemoCentral()
        var found: DiscoveredProjector?
        for await projector in central.scan() {
            found = projector
            break
        }
        let projector = try #require(found)
        #expect(projector.id == DemoCentral.projectorID)

        let session = SketcherSession(transport: central.transport(for: projector.id))
        try await session.connect()
        try await session.send(TestPattern.frame(), timing: .immediate)
        #expect(await central.projector.lastCompleteFrame == TestPattern.frame())
    }

    @Test func anUnknownProjectorCannotBeReached() async {
        let central = DemoCentral()
        let session = SketcherSession(transport: central.transport(for: ProjectorID(UUID())))
        await #expect(throws: SketcherError.projectorNotFound) { try await session.connect() }
    }

    @Test func bluetoothOffFindsNothing() async {
        let central = DemoCentral(state: .poweredOff)
        var states: [CentralState] = []
        for await state in central.stateUpdates() {
            states.append(state)
            break
        }
        #expect(states == [.poweredOff])
    }
}
