import Testing
@testable import SketcherKit

@Suite struct SessionTests {
    /// A frame whose every row is different, so ordering mistakes are caught.
    private func gradientFrame() -> Frame {
        var bytes = [UInt8](repeating: 0, count: SketcherProtocol.frameByteCount)
        for index in bytes.indices { bytes[index] = UInt8((index / 320 + index % 320) % 256) }
        return Frame(rgb565: bytes)!
    }

    private func connected(
        _ behaviour: VirtualProjector.Behaviour = .init()
    ) async throws -> (SketcherSession, VirtualProjector) {
        let projector = VirtualProjector(behaviour: behaviour)
        let session = SketcherSession(transport: projector)
        try await session.connect()
        return (session, projector)
    }

    @Test(arguments: [20, 80, 182])
    func sendDeliversTheExactFrame(maximumWriteLength: Int) async throws {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.maximumWriteLength = maximumWriteLength
        let (session, projector) = try await connected(behaviour)
        let frame = gradientFrame()

        try await session.send(frame, timing: .immediate)

        #expect(await projector.lastCompleteFrame == frame)
        #expect(await projector.display == frame)
        #expect(await session.lastSentFrame == frame)
        #expect(await session.state == .connected)
        let writes = await projector.writes
        #expect(writes.first == Command.sendImage.bytes)
        #expect(writes.dropFirst().allSatisfy { $0.count <= min(80, maximumWriteLength) })
        #expect(writes.dropFirst().reduce(0) { $0 + $1.count } == SketcherProtocol.frameByteCount)
    }

    @Test func sendWorksWhenTheDeviceNeverAcknowledges() async throws {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.sendsAcknowledgements = false
        let (session, projector) = try await connected(behaviour)
        try await session.send(.black, timing: .immediate)
        #expect(await projector.lastCompleteFrame == .black)
    }

    @Test func coalescedAcknowledgementsAreCounted() async throws {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.coalescesAcknowledgements = true
        let (session, _) = try await connected(behaviour)
        try await session.send(.black, timing: .immediate)
        try await Task.sleep(for: .milliseconds(100)) // let the notification pump drain
        #expect(await session.acknowledgedRows >= Frame.height - 1)
        #expect(await session.lastSendWasConfirmed)
    }

    @Test func sendingRequiresAConnection() async {
        let session = SketcherSession(transport: VirtualProjector())
        await #expect(throws: SketcherError.notConnected) {
            try await session.send(.white, timing: .immediate)
        }
    }

    @Test func connectFailureIsReported() async {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.connectError = .projectorNotFound
        let session = SketcherSession(transport: VirtualProjector(behaviour: behaviour))
        await #expect(throws: SketcherError.projectorNotFound) { try await session.connect() }
        #expect(await session.state == .failed(.projectorNotFound))
    }

    @Test func aStallIsRetriedOnceAfterReconnecting() async throws {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.stallAtImageByte = 10_000
        let (session, projector) = try await connected(behaviour)
        let frame = gradientFrame()

        try await session.send(frame, timing: .immediate)

        #expect(await projector.lastCompleteFrame == frame)
        #expect(await projector.connectCount == 2)
        // The projector was left to give up on the stalled picture; one arrives whole.
        #expect(await projector.completedFrameCount == 1)
    }

    @Test func aDroppedConnectionFailsTheSend() async throws {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.disconnectAtImageByte = 5_000
        let (session, projector) = try await connected(behaviour)

        await #expect(throws: SketcherError.disconnected) {
            try await session.send(.black, timing: .immediate)
        }
        #expect(await session.state == .failed(.disconnected))
        #expect(await projector.lastCompleteFrame == nil)
        #expect(await session.lastSentFrame == nil)
    }

    @Test func cancellingStopsTheTransferAndDisconnects() async throws {
        let (session, projector) = try await connected()
        let slow = TransferTiming(
            commandSettle: .zero, rowDelay: .milliseconds(20), replyTimeout: .seconds(1),
            abandonedPictureWait: .milliseconds(150)
        )
        let task = Task { try await session.send(.black, timing: slow) }
        try await Task.sleep(for: .milliseconds(150))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await session.state == .disconnected)
        #expect(await projector.lastCompleteFrame == nil)
        #expect(await projector.isConnected == false)

        // The projector is usable again afterwards.
        try await session.connect()
        try await session.send(.white, timing: .immediate)
        #expect(await projector.lastCompleteFrame == .white)
    }

    /// Starts a slow send of a black picture and cancels it partway.
    private func cancelASend(on session: SketcherSession, wait: Duration) async {
        let slow = TransferTiming(
            commandSettle: .zero, rowDelay: .milliseconds(20), replyTimeout: .seconds(1), abandonedPictureWait: wait
        )
        let task = Task { try await session.send(.black, timing: slow) }
        try? await Task.sleep(for: .milliseconds(150))
        task.cancel()
        _ = try? await task.value
    }

    @Test func aPictureSentStraightAfterACancelStillStartsAtTheTop() async throws {
        // Found on hardware: for a moment after a cancel the projector is still
        // waiting for the rest of the old picture, even across a disconnect, and a
        // new one sent at once began drawing where the old one stopped.
        let (session, projector) = try await connected()
        await cancelASend(on: session, wait: .milliseconds(150))
        #expect(await session.unfinishedPictureClearsAt != nil)

        let frame = gradientFrame()
        try await session.connect()
        try await session.send(frame, timing: .immediate)
        #expect(await projector.lastCompleteFrame == frame)
        #expect(await projector.completedFrameCount == 1)
        #expect(await session.unfinishedPictureClearsAt == nil)
        #expect(await session.state == .connected)
    }

    @Test func withoutTheWaitTheNextPictureWouldBeMisplaced() async throws {
        // The fault itself, to show the virtual projector behaves like the real one.
        var behaviour = VirtualProjector.Behaviour()
        behaviour.forgetsUnfinishedPictureAfter = .seconds(60)
        let (session, projector) = try await connected(behaviour)
        await cancelASend(on: session, wait: .zero)

        let frame = gradientFrame()
        try await session.connect()
        try await session.send(frame, timing: .immediate)
        #expect(await projector.lastCompleteFrame != frame)
    }

    @Test func aCommandSentStraightAfterACancelWaitsItsTurnToo() async throws {
        // Until the projector gives up, it would take a command as pixels.
        let (session, projector) = try await connected()
        await cancelASend(on: session, wait: .milliseconds(150))

        try await session.connect()
        try await session.setBrightness(40)
        #expect(await projector.brightness == 40)
        let frame = gradientFrame()
        try await session.send(frame, timing: .immediate)
        #expect(await projector.lastCompleteFrame == frame)
    }

    @Test func progressRisesToOne() async throws {
        let (session, _) = try await connected()
        let updates = await session.stateUpdates()
        let collector = Task {
            var values: [Double] = []
            for await state in updates {
                if case let .sending(progress) = state { values.append(progress) }
                if state == .connected, !values.isEmpty { break }
            }
            return values
        }
        try await session.send(.white, timing: .immediate)
        let values = await collector.value
        #expect(values.last == 1)
        #expect(values == values.sorted())
    }

    @Test func brightnessAndQueries() async throws {
        let (session, projector) = try await connected()
        try await session.setBrightness(77)
        #expect(await projector.brightness == 77)
        #expect(try await session.query(.getBrightness, timing: .immediate)
            == .ok(command: 16, parameters: [77]))
        #expect(try await session.queryVersion(.getSystemVersion, timing: .immediate) == "7.79.2")
        #expect(try await session.queryVersion(.getLCDVersion, timing: .immediate) == "1")
    }

    @Test func theProjectorsStatusLineIsNotMistakenForAVersion() async throws {
        // Seen on hardware: the status line arrives around the first question.
        var behaviour = VirtualProjector.Behaviour()
        behaviour.greeting = "UserInterrupted_BR_99OK_SD_1_00_41"
        let (session, _) = try await connected(behaviour)
        #expect(try await session.queryVersion(.getSystemVersion, timing: .immediate) == "7.79.2")
    }

    @Test func versionFieldsAreJoinedWithoutTheirPadding() {
        #expect(SketcherSession.versionText([7, 79, 2, 0, 0]) == "7.79.2")
        #expect(SketcherSession.versionText([1, 0, 3]) == "1.0.3")
        #expect(SketcherSession.versionText([0, 0]) == "0")
        #expect(SketcherSession.versionText([]) == nil)
    }

    @Test func aQueryWithNoAnswerTimesOut() async throws {
        var behaviour = VirtualProjector.Behaviour()
        behaviour.sendsAcknowledgements = false
        let (session, _) = try await connected(behaviour)
        await #expect(throws: SketcherError.timedOut) {
            _ = try await session.query(.getBrightness, timing: .immediate)
        }
    }

    @Test func disconnectReturnsToDisconnected() async throws {
        let (session, projector) = try await connected()
        await session.disconnect()
        #expect(await session.state == .disconnected)
        #expect(await projector.isConnected == false)
    }
}

@Suite struct LinkDropTests {
    @Test func anIdleSessionNoticesTheProjectorGoingAway() async throws {
        let projector = VirtualProjector()
        let session = SketcherSession(transport: projector)
        try await session.connect()
        await projector.dropConnection()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await session.state == .disconnected)
        await #expect(throws: SketcherError.notConnected) {
            try await session.send(.white, timing: .immediate)
        }
    }
}
