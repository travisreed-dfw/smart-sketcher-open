import Foundation
import OpenSketcherCore
import SketcherKit
import Synchronization
import Testing
@testable import OpenSketcherUI

@MainActor
@Suite struct ProjectorModelTests {
    /// A "real" central that is in fact a second virtual projector, so the
    /// non-demo path is exercised without hardware.
    private func makeModel(
        flags: FeatureFlags? = nil,
        memory: FakeProjectorMemory = FakeProjectorMemory()
    ) -> (ProjectorModel, DemoCentral, FakeProjectorMemory, DemoCentral) {
        let real = DemoCentral(name: "smART_sketcher2.0")
        let demo = DemoCentral()
        let model = ProjectorModel(
            central: real, demoCentral: demo, memory: memory, flags: flags ?? makeFlags(),
            timing: { .immediate }
        )
        return (model, real, memory, demo)
    }

    @Test func scanSelectAndSend() async throws {
        let (model, real, memory, _) = makeModel()
        model.startScan()
        #expect(model.isScanning)
        #expect(await eventually { !model.discovered.isEmpty })

        await model.select(model.discovered[0])
        #expect(!model.isScanning)
        #expect(memory.activeProjector?.name == "smART_sketcher2.0")
        #expect(await eventually { model.connection == .connected })

        let pattern = TestPattern.frame()
        #expect(await model.send(pattern))
        #expect(await real.projector.lastCompleteFrame == pattern)
        #expect(model.lastSentFrame == pattern)
        #expect(model.lastError == nil)
    }

    @Test func sendConnectsOnDemandToTheRememberedProjector() async {
        let memory = FakeProjectorMemory()
        memory.activate(id: DemoCentral.projectorID.rawValue, name: "Mine")
        let (model, real, _, _) = makeModel(memory: memory)
        #expect(await model.send(.black))
        #expect(await real.projector.lastCompleteFrame == .black)
    }

    @Test func sendingWithNoProjectorExplainsWhy() async {
        let (model, _, _, _) = makeModel()
        #expect(await model.send(.black) == false)
        #expect(model.lastError == .projectorNotFound)
    }

    @Test func resendAndClear() async {
        let memory = FakeProjectorMemory()
        memory.activate(id: DemoCentral.projectorID.rawValue, name: "Mine")
        let (model, real, _, _) = makeModel(memory: memory)
        #expect(await model.resend() == false) // nothing sent yet
        await model.send(TestPattern.frame())
        await model.clear()
        #expect(await real.projector.lastCompleteFrame == .white)
        await model.send(TestPattern.frame())
        #expect(await model.resend())
        #expect(await real.projector.completedFrameCount == 4)
    }

    @Test func theTestPatternIsSentWhenItsFlagIsOnAndNotWhenOff() async {
        let memory = FakeProjectorMemory()
        memory.activate(id: DemoCentral.projectorID.rawValue, name: "Mine")
        let (on, real, _, _) = makeModel(flags: makeFlags([.testPattern: true]), memory: memory)
        #expect(on.offersTestPattern)
        #expect(await on.sendTestPattern())
        #expect(await real.projector.lastCompleteFrame == TestPattern.frame())

        let (off, otherReal, _, _) = makeModel(flags: makeFlags([.testPattern: false]), memory: memory)
        #expect(!off.offersTestPattern)
        #expect(await off.sendTestPattern() == false)
        #expect(await otherReal.projector.completedFrameCount == 0)
    }

    @Test func demoModeUsesTheVirtualProjectorAndLeavesMemoryAlone() async {
        let (model, real, memory, demo) = makeModel()
        await model.startDemo()
        #expect(model.isDemo)
        #expect(model.activeProjector?.id == DemoCentral.projectorID.rawValue)
        #expect(await eventually { model.connection == .connected })

        let pattern = TestPattern.frame()
        #expect(await model.send(pattern))
        #expect(await eventually { model.demoDisplay == pattern })
        #expect(await demo.projector.lastCompleteFrame == pattern)
        #expect(await real.projector.lastCompleteFrame == nil)
        #expect(memory.activeProjector == nil)

        await model.endDemo()
        #expect(!model.isDemo)
        #expect(model.activeProjector == nil)
        #expect(await eventually { model.connection == .disconnected })
    }

    @Test func demoModeIsUnavailableWhenItsFlagIsOff() async {
        let (model, _, _, _) = makeModel(flags: makeFlags([.demoMode: false]))
        #expect(!model.canOfferDemo)
        await model.startDemo()
        #expect(!model.isDemo)
    }

    @Test func backgroundingFreesTheProjectorAndForegroundingReconnects() async {
        let memory = FakeProjectorMemory()
        memory.activate(id: DemoCentral.projectorID.rawValue, name: "Mine")
        let (model, real, _, _) = makeModel(memory: memory)
        await model.connect()
        #expect(await eventually { model.connection == .connected })

        await model.appDidEnterBackground()
        #expect(await eventually { model.connection == .disconnected })
        #expect(await real.projector.isConnected == false)

        await model.appDidBecomeActive()
        #expect(await eventually { model.connection == .connected })
    }

    @Test func noReconnectWhenAutoReconnectIsOff() async {
        let memory = FakeProjectorMemory()
        memory.activate(id: DemoCentral.projectorID.rawValue, name: "Mine")
        let (model, _, _, _) = makeModel(flags: makeFlags([.autoReconnect: false]), memory: memory)
        await model.connect()
        await model.appDidEnterBackground()
        await model.appDidBecomeActive()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.connection == .disconnected)
    }

    @Test func aFailedConnectionSurfacesAnError() async {
        let memory = FakeProjectorMemory()
        memory.activate(id: UUID(), name: "Gone")
        let (model, _, _, _) = makeModel(memory: memory)
        await model.connect()
        #expect(model.lastError == .projectorNotFound)
        #expect(!SketcherError.projectorNotFound.userMessage.isEmpty)
    }

    @Test func brightnessFollowsItsFlag() async {
        let memory = FakeProjectorMemory()
        memory.activate(id: DemoCentral.projectorID.rawValue, name: "Mine")
        let (on, real, _, _) = makeModel(flags: makeFlags([.brightnessControl: true]), memory: memory)
        await on.connect()
        #expect(on.showsBrightness)
        #expect(on.systemVersion == "7.79.2")
        await on.setBrightness(80)
        #expect(await real.projector.brightness == 80)
        #expect(on.brightness == 80)

        let (off, otherReal, _, _) = makeModel(flags: makeFlags([.brightnessControl: false]), memory: memory)
        await off.connect()
        #expect(!off.showsBrightness)
        await off.setBrightness(10)
        #expect(await otherReal.projector.brightness == 50)
    }

    @Test func launchingDoesNotTouchBluetoothButLookingForAProjectorDoes() throws {
        // Touching Bluetooth is what makes the system ask for permission (SPEC §3.4).
        let central = CountingCentral()
        let name = "ui-tests-launch-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let app = try AppModel.inMemory(
            flags: makeFlags(), proStore: FakeProStore(), defaults: defaults, central: central
        )
        app.start()
        #expect(central.touches == 0)

        app.projector.startScan()
        #expect(central.touches > 0)
        app.projector.stopScan()
    }

    @Test func everyErrorHasAMessage() {
        let all: [SketcherError] = [
            .bluetoothOff, .bluetoothUnauthorized, .bluetoothUnsupported, .projectorNotFound,
            .connectionFailed, .characteristicNotFound, .notConnected, .disconnected, .stalled,
            .timedOut, .busy,
        ]
        for error in all { #expect(!error.userMessage.isEmpty) }
    }
}

/// Counts every use of Bluetooth, standing in for the real central.
private final class CountingCentral: ProjectorCentral {
    private let inner = DemoCentral()
    private let count = Mutex(0)

    var touches: Int { count.withLock { $0 } }

    func stateUpdates() -> AsyncStream<CentralState> {
        count.withLock { $0 += 1 }
        return inner.stateUpdates()
    }

    func scan() -> AsyncStream<DiscoveredProjector> {
        count.withLock { $0 += 1 }
        return inner.scan()
    }

    func transport(for id: ProjectorID) -> any SketcherTransport {
        count.withLock { $0 += 1 }
        return inner.transport(for: id)
    }
}
