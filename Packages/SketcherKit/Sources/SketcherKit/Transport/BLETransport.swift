#if canImport(CoreBluetooth)
@preconcurrency import CoreBluetooth
import Foundation

/// The link to one real projector. UNTESTED ON HARDWARE — see `BLECentral`.
///
/// State is confined to the central's queue (also the delegate queue).
public final class BLETransport: NSObject, SketcherTransport, @unchecked Sendable {
    /// Seconds allowed for each phase before giving up.
    enum Timeout {
        static let connect: TimeInterval = 15
        static let discovery: TimeInterval = 8
        static let subscribe: TimeInterval = 5
        static let write: TimeInterval = 5
    }

    public let notifications: AsyncStream<[UInt8]>
    private let notify: AsyncStream<[UInt8]>.Continuation
    public let unexpectedDisconnections: AsyncStream<Void>
    private let dropped: AsyncStream<Void>.Continuation

    private let id: UUID
    private unowned let central: BLECentral
    private var queue: DispatchQueue { central.queue }

    private var peripheral: CBPeripheral?
    private var characteristic: CBCharacteristic?
    private var writeType: CBCharacteristicWriteType = .withoutResponse
    private var isLinked = false
    private var expectingDisconnect = false

    /// The one phase in flight (connect, discover, subscribe or write).
    private var operation: Operation?
    /// A write-without-response waiting for the link to have room.
    private var queuedWrite: Data?
    /// Services still to report during characteristic discovery.
    private var servicesOutstanding = 0

    private final class Operation: @unchecked Sendable {
        private var continuation: CheckedContinuation<Void, Error>?
        init(_ continuation: CheckedContinuation<Void, Error>) { self.continuation = continuation }
        func finish(_ result: Result<Void, Error>) {
            continuation?.resume(with: result)
            continuation = nil
        }
    }

    init(id: UUID, central: BLECentral) {
        self.id = id
        self.central = central
        (notifications, notify) = AsyncStream.makeStream(of: [UInt8].self)
        (unexpectedDisconnections, dropped) = AsyncStream.makeStream(of: Void.self)
        super.init()
    }

    // MARK: SketcherTransport

    public var maximumWriteLength: Int {
        get async {
            await withCheckedContinuation { continuation in
                queue.async {
                    // 20 is what a minimum-MTU link carries.
                    continuation.resume(returning: self.peripheral?.maximumWriteValueLength(for: self.writeType) ?? 20)
                }
            }
        }
    }

    public func connect() async throws {
        try await central.waitUntilReady()
        do {
            try await run(timeout: Timeout.connect, timeoutError: .projectorNotFound) { self.beginConnect() }
            try await run(timeout: Timeout.discovery, timeoutError: .characteristicNotFound) {
                self.peripheral?.discoverServices(nil)
            }
            do {
                // Ask for the characteristic by UUID first (SPEC §4.1 discovery caveat)…
                try await discoverCharacteristic(specific: true)
            } catch SketcherError.characteristicNotFound {
                // …and only then fall back to "everything".
                try await discoverCharacteristic(specific: false)
            }
            // Notifications are diagnostics only, so failing to subscribe is not fatal.
            try? await run(timeout: Timeout.subscribe, timeoutError: .timedOut) { self.beginSubscribe() }
        } catch {
            await disconnect()
            throw error
        }
    }

    public func disconnect() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                self.central.stopSeeking(self.id)
                if let peripheral = self.peripheral {
                    self.expectingDisconnect = self.isLinked
                    self.central.manager.cancelPeripheralConnection(peripheral)
                }
                self.reset(failingWith: .disconnected)
                continuation.resume()
            }
        }
    }

    public func write(_ bytes: [UInt8]) async throws {
        try await run(timeout: Timeout.write, timeoutError: .stalled) { self.beginWrite(Data(bytes)) }
    }

    // MARK: Phases (on queue)

    /// Runs one phase: `start` kicks it off, a delegate callback finishes it, and the
    /// timeout guarantees it can never hang.
    private func run(
        timeout: TimeInterval, timeoutError: SketcherError, _ start: @escaping @Sendable () -> Void
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                let operation = Operation(continuation)
                self.operation?.finish(.failure(SketcherError.busy))
                self.operation = operation
                start()
                self.queue.asyncAfter(deadline: .now() + timeout) { [weak operation] in
                    operation?.finish(.failure(timeoutError))
                }
            }
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        operation?.finish(result)
        operation = nil
    }

    private func beginConnect() {
        if let known = central.knownPeripheral(id) {
            attach(known)
        } else {
            central.seek(id) { [weak self] in
                guard let self, let found = self.central.knownPeripheral(self.id) else { return }
                self.attach(found)
            }
        }
    }

    private func attach(_ peripheral: CBPeripheral) {
        self.peripheral = peripheral
        peripheral.delegate = self
        central.manager.connect(peripheral)
    }

    private func discoverCharacteristic(specific: Bool) async throws {
        try await run(timeout: Timeout.discovery, timeoutError: .characteristicNotFound) {
            guard let peripheral = self.peripheral, let services = peripheral.services, !services.isEmpty else {
                return self.finish(.failure(SketcherError.characteristicNotFound))
            }
            let wanted = CBUUID(string: SketcherProtocol.serviceUUID)
            // Prefer the expected service; if it is not there, ask all of them.
            let targets = services.filter { $0.uuid == wanted }.nonEmpty ?? services
            self.servicesOutstanding = targets.count
            let uuids = specific ? [CBUUID(string: SketcherProtocol.characteristicUUID)] : nil
            for service in targets { peripheral.discoverCharacteristics(uuids, for: service) }
        }
    }

    private func beginSubscribe() {
        guard let peripheral, let characteristic,
              !characteristic.properties.isDisjoint(with: [.notify, .indicate])
        else { return finish(.success(())) }
        peripheral.setNotifyValue(true, for: characteristic)
    }

    private func beginWrite(_ data: Data) {
        guard isLinked, let peripheral, let characteristic else {
            return finish(.failure(SketcherError.notConnected))
        }
        switch writeType {
        case .withoutResponse:
            if peripheral.canSendWriteWithoutResponse {
                peripheral.writeValue(data, for: characteristic, type: .withoutResponse)
                finish(.success(()))
            } else {
                queuedWrite = data // sent from peripheralIsReady(toSendWriteWithoutResponse:)
            }
        default:
            peripheral.writeValue(data, for: characteristic, type: .withResponse)
        }
    }

    private func reset(failingWith error: SketcherError) {
        isLinked = false
        characteristic = nil
        queuedWrite = nil
        peripheral?.delegate = nil
        peripheral = nil
        finish(.failure(error))
    }

    // MARK: Called by BLECentral (on queue)

    func didConnect() {
        isLinked = true
        finish(.success(()))
    }

    func didFailToConnect() {
        reset(failingWith: .connectionFailed)
    }

    func linkLost() {
        let wasLinked = isLinked
        let expected = expectingDisconnect
        expectingDisconnect = false
        reset(failingWith: .disconnected)
        if wasLinked, !expected { dropped.yield() }
    }
}

extension BLETransport: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        finish(error == nil ? .success(()) : .failure(SketcherError.characteristicNotFound))
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?
    ) {
        let wanted = CBUUID(string: SketcherProtocol.characteristicUUID)
        if let found = service.characteristics?.first(where: { $0.uuid == wanted }),
           !found.properties.isDisjoint(with: [.write, .writeWithoutResponse]) {
            characteristic = found
            writeType = found.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
            servicesOutstanding = 0
            return finish(.success(()))
        }
        servicesOutstanding -= 1
        if servicesOutstanding <= 0, characteristic == nil {
            finish(.failure(SketcherError.characteristicNotFound))
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?
    ) {
        finish(error == nil ? .success(()) : .failure(SketcherError.timedOut))
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?
    ) {
        finish(error == nil ? .success(()) : .failure(SketcherError.stalled))
    }

    public func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        guard let data = queuedWrite, let characteristic else { return }
        queuedWrite = nil
        peripheral.writeValue(data, for: characteristic, type: .withoutResponse)
        finish(.success(()))
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?
    ) {
        guard error == nil, let value = characteristic.value, !value.isEmpty else { return }
        notify.yield([UInt8](value))
    }
}

private extension Array {
    var nonEmpty: [Element]? { isEmpty ? nil : self }
}
#endif
