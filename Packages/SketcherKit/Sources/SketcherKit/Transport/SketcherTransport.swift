import Foundation

/// Everything that can go wrong talking to a projector. One type, so there is one
/// place to map errors to messages.
public enum SketcherError: Error, Equatable, Sendable {
    case bluetoothOff
    case bluetoothUnauthorized
    case bluetoothUnsupported
    case projectorNotFound
    case connectionFailed
    case characteristicNotFound
    case notConnected
    case disconnected
    case stalled
    case timedOut
    case busy
}

/// A byte pipe to one projector. `BLETransport` is the real one; `VirtualProjector`
/// stands in for tests, previews and demo mode.
public protocol SketcherTransport: Sendable {
    /// Raw notifications from the device. One stream for the transport's lifetime.
    var notifications: AsyncStream<[UInt8]> { get }
    /// Fires each time the link drops without `disconnect()` being called (the toy
    /// was switched off, went out of range, …). One stream for the transport's lifetime.
    var unexpectedDisconnections: AsyncStream<Void> { get }
    /// Largest number of bytes a single `write` may carry on this link.
    var maximumWriteLength: Int { get async }
    func connect() async throws
    func disconnect() async
    /// Writes one packet, waiting for the link to be ready. Throws `.stalled` if the
    /// link never becomes ready.
    func write(_ bytes: [UInt8]) async throws
}

/// Stable identity of a projector on this device (CoreBluetooth's peripheral id).
public struct ProjectorID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: UUID
    public init(_ rawValue: UUID) { self.rawValue = rawValue }
    public var description: String { rawValue.uuidString }
}

public struct DiscoveredProjector: Identifiable, Hashable, Sendable {
    public let id: ProjectorID
    public let name: String
    public init(id: ProjectorID, name: String) {
        self.id = id
        self.name = name
    }
}

public enum CentralState: Equatable, Sendable {
    case unknown, poweredOn, poweredOff, unauthorized, unsupported

    /// The error to show when this state prevents talking to a projector.
    public var blockingError: SketcherError? {
        switch self {
        case .poweredOff: .bluetoothOff
        case .unauthorized: .bluetoothUnauthorized
        case .unsupported: .bluetoothUnsupported
        case .unknown, .poweredOn: nil
        }
    }
}

/// Finds projectors and hands out transports to them.
public protocol ProjectorCentral: Sendable {
    /// Current Bluetooth state, then every change.
    func stateUpdates() -> AsyncStream<CentralState>
    /// Nearby projectors as they are seen. Scanning stops when the stream is cancelled.
    func scan() -> AsyncStream<DiscoveredProjector>
    func transport(for id: ProjectorID) -> any SketcherTransport
}
