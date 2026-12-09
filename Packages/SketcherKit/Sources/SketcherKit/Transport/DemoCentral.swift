import Foundation

/// A `ProjectorCentral` with exactly one projector: a `VirtualProjector`. Demo mode,
/// previews and UI tests use it, so they exercise the same code path as real
/// hardware from scanning onwards.
public final class DemoCentral: ProjectorCentral {
    /// Fixed identity, so a remembered demo projector is recognised across launches.
    public static let projectorID = ProjectorID(UUID(uuidString: "00000000-0000-4000-8000-0000000DE300")!)

    public let projector: VirtualProjector
    public let discovered: DiscoveredProjector
    private let state: CentralState

    public init(
        projector: VirtualProjector = VirtualProjector(),
        name: String = "Demo Projector",
        state: CentralState = .poweredOn
    ) {
        self.projector = projector
        self.state = state
        discovered = DiscoveredProjector(id: Self.projectorID, name: name)
    }

    public func stateUpdates() -> AsyncStream<CentralState> {
        let (stream, continuation) = AsyncStream.makeStream(of: CentralState.self)
        continuation.yield(state)
        return stream
    }

    public func scan() -> AsyncStream<DiscoveredProjector> {
        let (stream, continuation) = AsyncStream.makeStream(of: DiscoveredProjector.self)
        if state == .poweredOn { continuation.yield(discovered) }
        return stream
    }

    public func transport(for id: ProjectorID) -> any SketcherTransport {
        id == Self.projectorID ? projector : UnreachableTransport()
    }
}

/// A transport to a projector that is not there.
struct UnreachableTransport: SketcherTransport {
    let notifications = AsyncStream<[UInt8]> { $0.finish() }
    let unexpectedDisconnections = AsyncStream<Void> { $0.finish() }
    var maximumWriteLength: Int { 20 }
    func connect() async throws { throw SketcherError.projectorNotFound }
    func disconnect() async {}
    func write(_ bytes: [UInt8]) async throws { throw SketcherError.notConnected }
}
