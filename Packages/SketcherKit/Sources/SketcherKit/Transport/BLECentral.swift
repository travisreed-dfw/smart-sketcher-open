#if canImport(CoreBluetooth)
@preconcurrency import CoreBluetooth
import Foundation

/// The real Bluetooth side: finds projectors and hands out `BLETransport`s.
///
/// UNTESTED ON HARDWARE (SPEC §4.1): this follows the documented protocol and the
/// reference implementations, but whether CoreBluetooth can connect, discover the
/// characteristic and write to a real projector is the first thing M0 must confirm.
///
/// All mutable state is confined to `queue`, which is also the CoreBluetooth
/// delegate queue; that is what makes the `@unchecked Sendable` sound.
public final class BLECentral: NSObject, ProjectorCentral, @unchecked Sendable {
    let queue = DispatchQueue(label: "opensketcher.bluetooth")

    private var storedManager: CBCentralManager?
    private var transports: [UUID: BLETransport] = [:]
    private var stateContinuations: [UUID: AsyncStream<CentralState>.Continuation] = [:]
    private var scanContinuations: [UUID: AsyncStream<DiscoveredProjector>.Continuation] = [:]
    /// Peripherals seen while scanning, retained so they stay valid for connecting.
    private var seen: [UUID: CBPeripheral] = [:]
    /// Transports waiting for a particular peripheral to appear.
    private var seekers: [UUID: @Sendable () -> Void] = [:]
    private var readyWaiters: [UUID: CheckedContinuation<Void, Error>] = [:]

    override public init() { super.init() }

    /// Created on first use, because creating it is what triggers the system's
    /// Bluetooth permission prompt. Call on `queue` only.
    var manager: CBCentralManager {
        if let storedManager { return storedManager }
        let created = CBCentralManager(delegate: self, queue: queue)
        storedManager = created
        return created
    }

    // MARK: ProjectorCentral

    public func stateUpdates() -> AsyncStream<CentralState> {
        let (stream, continuation) = AsyncStream.makeStream(of: CentralState.self)
        let id = UUID()
        queue.async {
            self.stateContinuations[id] = continuation
            continuation.yield(Self.centralState(self.manager.state))
        }
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            self.queue.async { self.stateContinuations[id] = nil }
        }
        return stream
    }

    public func scan() -> AsyncStream<DiscoveredProjector> {
        let (stream, continuation) = AsyncStream.makeStream(of: DiscoveredProjector.self)
        let id = UUID()
        queue.async {
            self.scanContinuations[id] = continuation
            self.updateScanning()
        }
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            self.queue.async {
                self.scanContinuations[id] = nil
                self.updateScanning()
            }
        }
        return stream
    }

    public func transport(for id: ProjectorID) -> any SketcherTransport {
        queue.sync {
            if let existing = transports[id.rawValue] { return existing }
            let created = BLETransport(id: id.rawValue, central: self)
            transports[id.rawValue] = created
            return created
        }
    }

    // MARK: Used by BLETransport (always on `queue`)

    /// Resumes when Bluetooth is powered on, or throws the reason it cannot be.
    func waitUntilReady() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                let state = Self.centralState(self.manager.state)
                if state == .poweredOn { return continuation.resume() }
                if let error = state.blockingError { return continuation.resume(throwing: error) }
                let id = UUID()
                self.readyWaiters[id] = continuation
                self.queue.asyncAfter(deadline: .now() + 5) {
                    self.readyWaiters.removeValue(forKey: id)?.resume(throwing: SketcherError.bluetoothOff)
                }
            }
        }
    }

    /// A peripheral we can connect to right now, if the system knows it.
    func knownPeripheral(_ id: UUID) -> CBPeripheral? {
        seen[id] ?? manager.retrievePeripherals(withIdentifiers: [id]).first
    }

    /// Scans until the peripheral with this id shows up, then calls `found` once.
    func seek(_ id: UUID, found: @escaping @Sendable () -> Void) {
        seekers[id] = found
        updateScanning()
    }

    func stopSeeking(_ id: UUID) {
        seekers[id] = nil
        updateScanning()
    }

    private func updateScanning() {
        guard let storedManager, storedManager.state == .poweredOn else {
            _ = manager // make sure a state update will arrive
            return
        }
        let wanted = !scanContinuations.isEmpty || !seekers.isEmpty
        if wanted, !storedManager.isScanning {
            // Unfiltered: it is not known whether the toy advertises its service (SPEC §4.1).
            storedManager.scanForPeripherals(withServices: nil)
        } else if !wanted, storedManager.isScanning {
            storedManager.stopScan()
        }
    }

    static func centralState(_ state: CBManagerState) -> CentralState {
        switch state {
        case .poweredOn: .poweredOn
        case .poweredOff: .poweredOff
        case .unauthorized: .unauthorized
        case .unsupported: .unsupported
        case .unknown, .resetting: .unknown
        @unknown default: .unknown
        }
    }
}

extension BLECentral: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = Self.centralState(central.state)
        for continuation in stateContinuations.values { continuation.yield(state) }
        if state == .poweredOn {
            for waiter in readyWaiters.values { waiter.resume() }
            readyWaiters.removeAll()
        } else if let error = state.blockingError {
            for waiter in readyWaiters.values { waiter.resume(throwing: error) }
            readyWaiters.removeAll()
            for transport in transports.values { transport.linkLost() }
        }
        updateScanning()
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let id = peripheral.identifier
        if let found = seekers.removeValue(forKey: id) {
            seen[id] = peripheral
            found()
            updateScanning()
        }
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        guard SketcherProtocol.isProjectorName(name), let name else { return }
        seen[id] = peripheral
        let projector = DiscoveredProjector(id: ProjectorID(id), name: name)
        for continuation in scanContinuations.values { continuation.yield(projector) }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        transports[peripheral.identifier]?.didConnect()
    }

    public func centralManager(
        _ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?
    ) {
        transports[peripheral.identifier]?.didFailToConnect()
    }

    public func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?
    ) {
        transports[peripheral.identifier]?.linkLost()
    }
}
#endif
