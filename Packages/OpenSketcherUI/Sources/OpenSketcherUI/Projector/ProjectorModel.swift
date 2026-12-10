import Foundation
import Observation
import OpenSketcherCore
import SketcherKit

/// Where the active projector is remembered between launches.
@MainActor
public protocol ProjectorMemory: AnyObject {
    var activeProjector: RememberedProjector? { get }
    /// Remembers a projector (adding it if new) and makes it the active one.
    func activate(id: UUID, name: String)
}

extension ProjectorRegistry: ProjectorMemory {
    public var activeProjector: RememberedProjector? { active }
    public func activate(id: UUID, name: String) { remember(id: id, name: name) }
}

/// Everything the Projector screen and the Send button need: scanning, the one
/// active projector, connecting, sending, and demo mode. Real and demo projectors
/// go through the same code; only the `ProjectorCentral` differs.
@MainActor
@Observable
public final class ProjectorModel {
    public private(set) var bluetoothState: CentralState = .unknown
    public private(set) var discovered: [DiscoveredProjector] = []
    public private(set) var isScanning = false
    public private(set) var connection: SketcherSession.State = .disconnected
    public private(set) var isDemo = false
    /// What the virtual projector is showing (demo mode only).
    public private(set) var demoDisplay: Frame = .white
    public private(set) var lastSentFrame: Frame?
    public private(set) var systemVersion: String?
    public private(set) var lcdVersion: String?
    public private(set) var brightness: UInt16?
    /// The most recent failure, for the UI to present. Cleared on the next success.
    public var lastError: SketcherError?

    @ObservationIgnored private let realCentral: any ProjectorCentral
    @ObservationIgnored private let demoCentral: DemoCentral
    @ObservationIgnored private let memory: any ProjectorMemory
    @ObservationIgnored private let flags: FeatureFlags
    @ObservationIgnored private let timing: @MainActor () -> TransferTiming

    @ObservationIgnored private var session: SketcherSession?
    @ObservationIgnored private var sessionProjector: ProjectorID?
    @ObservationIgnored private var stateTask: Task<Void, Never>?
    @ObservationIgnored private var bluetoothTask: Task<Void, Never>?
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var demoDisplayTask: Task<Void, Never>?
    @ObservationIgnored private var sendTask: Task<Void, Error>?
    @ObservationIgnored private var shouldReconnectOnForeground = false

    /// Fast enough to feel live, slow enough to watch the image build up.
    static let demoTiming = TransferTiming(
        commandSettle: .zero, rowDelay: .milliseconds(8), replyTimeout: .seconds(1),
        abandonedPictureWait: VirtualProjector.Behaviour.defaultForgetsUnfinishedPictureAfter + .milliseconds(50)
    )

    public init(
        central: any ProjectorCentral,
        demoCentral: DemoCentral = DemoCentral(),
        memory: any ProjectorMemory,
        flags: FeatureFlags,
        timing: @escaping @MainActor () -> TransferTiming = { .normal }
    ) {
        realCentral = central
        self.demoCentral = demoCentral
        self.memory = memory
        self.flags = flags
        self.timing = timing
    }

    // MARK: Derived state

    public var activeProjector: RememberedProjector? {
        isDemo ? RememberedProjector(id: demoCentral.discovered.id.rawValue, name: demoCentral.discovered.name)
            : memory.activeProjector
    }

    public var isConnected: Bool { connection.isConnected }

    public var sendProgress: Double? {
        if case let .sending(progress) = connection { progress } else { nil }
    }

    public var canOfferDemo: Bool { flags[.demoMode] }
    public var showsBrightness: Bool { flags[.brightnessControl] }
    public var offersTestPattern: Bool { flags[.testPattern] }

    private var central: any ProjectorCentral { isDemo ? demoCentral : realCentral }
    private var currentTiming: TransferTiming { isDemo ? Self.demoTiming : timing() }

    // MARK: Bluetooth state and scanning

    /// Starts watching Bluetooth state. On a real device the first call is what makes
    /// the system ask for Bluetooth permission, so call it only after the user acts.
    public func observeBluetooth() {
        guard bluetoothTask == nil else { return }
        let updates = realCentral.stateUpdates()
        bluetoothTask = Task { [weak self] in
            for await state in updates { self?.bluetoothState = state }
        }
    }

    public func startScan() {
        guard scanTask == nil else { return }
        observeBluetooth()
        discovered = []
        isScanning = true
        let found = central.scan()
        scanTask = Task { [weak self] in
            for await projector in found {
                guard let self else { return }
                if !self.discovered.contains(where: { $0.id == projector.id }) {
                    self.discovered.append(projector)
                }
            }
        }
    }

    public func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
    }

    /// Makes a discovered projector the active one and connects to it.
    public func select(_ projector: DiscoveredProjector) async {
        stopScan()
        if !isDemo {
            memory.activate(id: projector.id.rawValue, name: projector.name)
        }
        await disconnect()
        await connect()
    }

    // MARK: Demo mode

    public func startDemo() async {
        guard canOfferDemo, !isDemo else { return }
        stopScan()
        await disconnect()
        isDemo = true
        let updates = await demoCentral.projector.displayUpdates()
        demoDisplayTask = Task { [weak self] in
            for await frame in updates { self?.demoDisplay = frame }
        }
        await connect()
    }

    public func endDemo() async {
        guard isDemo else { return }
        await disconnect()
        demoDisplayTask?.cancel()
        demoDisplayTask = nil
        isDemo = false
        lastSentFrame = nil
    }

    // MARK: Connection

    public func connect() async {
        guard let projector = activeProjector else { return }
        let session = session(for: ProjectorID(projector.id))
        do {
            try await session.connect()
            lastError = nil
            await refreshDeviceInfo()
        } catch {
            lastError = (error as? SketcherError) ?? .connectionFailed
        }
    }

    public func disconnect() async {
        sendTask?.cancel()
        await session?.disconnect()
        shouldReconnectOnForeground = false
    }

    /// Leaving the foreground frees the projector for other devices (SPEC §3.4).
    public func appDidEnterBackground() async {
        let wasConnected = isConnected
        await disconnect()
        shouldReconnectOnForeground = wasConnected
    }

    public func appDidBecomeActive() async {
        guard shouldReconnectOnForeground, flags[.autoReconnect] else { return }
        shouldReconnectOnForeground = false
        await connect()
    }

    private func session(for id: ProjectorID) -> SketcherSession {
        if let session, sessionProjector == id { return session }
        stateTask?.cancel()
        let created = SketcherSession(transport: central.transport(for: id))
        session = created
        sessionProjector = id
        stateTask = Task { [weak self] in
            for await state in await created.stateUpdates() { self?.connection = state }
        }
        return created
    }

    // MARK: Sending

    /// Sends an image, connecting first if needed. Returns true when it arrived.
    @discardableResult
    public func send(_ frame: Frame) async -> Bool {
        guard let projector = activeProjector else {
            lastError = .projectorNotFound
            return false
        }
        let session = session(for: ProjectorID(projector.id))
        let timing = currentTiming
        let task = Task {
            try await session.connect()
            try await session.send(frame, timing: timing)
        }
        sendTask = task
        defer { sendTask = nil }
        do {
            try await task.value
            lastSentFrame = frame
            lastError = nil
            return true
        } catch is CancellationError {
            return false
        } catch {
            lastError = (error as? SketcherError) ?? .connectionFailed
            return false
        }
    }

    public func cancelSend() {
        sendTask?.cancel()
    }

    /// Sends the built-in test pattern (SPEC §3.1): colour bars, corner markers and a
    /// circle, for checking colour, orientation and the picture's edges.
    @discardableResult
    public func sendTestPattern() async -> Bool {
        guard offersTestPattern else { return false }
        return await send(TestPattern.frame())
    }

    @discardableResult
    public func resend() async -> Bool {
        guard let lastSentFrame else { return false }
        return await send(lastSentFrame)
    }

    /// Blanks the projector with a plain frame.
    @discardableResult
    public func clear(to frame: Frame = .white) async -> Bool {
        await send(frame)
    }

    // MARK: Cartridge lessons (SPEC §3.7)

    /// Which cartridge is in the projector, connecting first if needed.
    public func cartridgeID() async throws -> CartridgeID {
        let (session, timing) = try await connectedSession()
        return try await session.cartridgeID(timing: timing)
    }

    /// Sends one lesson command and returns where the projector now is.
    public func lesson(_ command: Command) async throws -> LessonPosition {
        let (session, timing) = try await connectedSession()
        return try await session.lesson(command, timing: timing)
    }

    private func connectedSession() async throws -> (SketcherSession, TransferTiming) {
        guard let projector = activeProjector else { throw SketcherError.projectorNotFound }
        let session = session(for: ProjectorID(projector.id))
        try await session.connect()
        return (session, currentTiming)
    }

    // MARK: Device settings

    public func setBrightness(_ value: UInt16) async {
        guard showsBrightness, let session else { return }
        do {
            try await session.setBrightness(value)
            brightness = value
        } catch {
            lastError = (error as? SketcherError) ?? .connectionFailed
        }
    }

    /// Reads versions and brightness. Best effort: a projector that does not answer
    /// simply leaves these blank.
    private func refreshDeviceInfo() async {
        guard let session else { return }
        let timing = currentTiming
        systemVersion = try? await session.queryVersion(.getSystemVersion, timing: timing)
        lcdVersion = try? await session.queryVersion(.getLCDVersion, timing: timing)
        if showsBrightness, case let .ok(_, parameters)? = try? await session.query(.getBrightness, timing: timing),
           let value = parameters.first, let level = UInt16(exactly: value) {
            brightness = level
        }
    }
}
