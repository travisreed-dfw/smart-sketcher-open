import Foundation

/// A software projector that behaves as the real one is believed to (SPEC §4):
/// it accepts the Send Image command, collects 160 x 128 RGB565 pixels as a byte
/// stream, acknowledges each row with `OK` and the image with `Done`.
///
/// It backs demo mode, previews and the test suite, so every screen works without
/// hardware. Failure behaviours can be scripted for tests.
public actor VirtualProjector: SketcherTransport {
    /// Scripted behaviour. Defaults describe a healthy device on a roomy link.
    public struct Behaviour: Sendable {
        public var maximumWriteLength = 182
        /// Thrown by `connect()` when set.
        public var connectError: SketcherError?
        /// Throw `.stalled` once, when this many image bytes have been received.
        public var stallAtImageByte: Int?
        /// Drop the connection once, when this many image bytes have been received.
        public var disconnectAtImageByte: Int?
        /// Whether `OK` / `Done` notifications are sent at all.
        public var sendsAcknowledgements = true
        /// Deliver row acknowledgements two at a time (`OKOK`), as real devices sometimes do.
        public var coalescesAcknowledgements = false
        /// Version fields, answered the way a real projector was seen to answer
        /// (`OK_09_07_79_02_00_00`).
        public var systemVersion = [7, 79, 2, 0, 0]
        public var lcdVersion = [1, 0]
        /// Status text sent unasked, as a real projector does on connecting
        /// (seen: `UserInterrupted_BR_99OK_SD_1_00_41`). Sent before the first answer.
        public var greeting: String?
        /// How long after the last pixel the projector gives up on an unfinished
        /// picture. Until then, whatever is written is taken as the missing pixels,
        /// even across a disconnect (seen on hardware; the real figure is not known).
        public var forgetsUnfinishedPictureAfter: Duration = Behaviour.defaultForgetsUnfinishedPictureAfter
        public static let defaultForgetsUnfinishedPictureAfter: Duration = .milliseconds(100)
        public init() {}
    }

    public nonisolated let notifications: AsyncStream<[UInt8]>
    private let notify: AsyncStream<[UInt8]>.Continuation
    public nonisolated let unexpectedDisconnections: AsyncStream<Void>
    private let dropped: AsyncStream<Void>.Continuation

    public private(set) var behaviour: Behaviour
    public private(set) var isConnected = false
    /// Every packet written, in order (commands and image data).
    public private(set) var writes: [[UInt8]] = []
    /// What the projector is showing: updated row by row as an image arrives.
    public private(set) var display: Frame = .white
    /// The last image that arrived completely.
    public private(set) var lastCompleteFrame: Frame?
    public private(set) var completedFrameCount = 0
    public private(set) var brightness: UInt16 = 50
    public private(set) var connectCount = 0

    private var incoming: [UInt8]?
    private var lastImageByteAt: ContinuousClock.Instant = .now
    private var pendingRowAck = false
    private var displayContinuations: [UUID: AsyncStream<Frame>.Continuation] = [:]

    public init(behaviour: Behaviour = Behaviour()) {
        self.behaviour = behaviour
        (notifications, notify) = AsyncStream.makeStream(of: [UInt8].self)
        (unexpectedDisconnections, dropped) = AsyncStream.makeStream(of: Void.self)
    }

    public func setBehaviour(_ behaviour: Behaviour) { self.behaviour = behaviour }

    /// The display now, then every change (once per received row).
    public func displayUpdates() -> AsyncStream<Frame> {
        let (stream, continuation) = AsyncStream.makeStream(of: Frame.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        displayContinuations[id] = continuation
        continuation.yield(display)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeDisplayContinuation(id) }
        }
        return stream
    }

    private func removeDisplayContinuation(_ id: UUID) { displayContinuations[id] = nil }

    // MARK: SketcherTransport

    public var maximumWriteLength: Int { behaviour.maximumWriteLength }

    public func connect() async throws {
        if let error = behaviour.connectError { throw error }
        isConnected = true
        connectCount += 1
    }

    /// Disconnecting does not make the projector forget a half-received picture: for
    /// a moment it goes on waiting for the rest, and takes whatever is written next
    /// as pixels (seen on hardware: a new picture sent straight after a cancelled one
    /// started drawing where the old one stopped; sent a moment later, it was fine).
    public func disconnect() async {
        isConnected = false
    }

    public func write(_ bytes: [UInt8]) async throws {
        guard isConnected else { throw SketcherError.notConnected }
        guard bytes.count <= behaviour.maximumWriteLength else { throw SketcherError.stalled }
        writes.append(bytes)
        if incoming != nil, ContinuousClock.now - lastImageByteAt > behaviour.forgetsUnfinishedPictureAfter {
            incoming = nil
            pendingRowAck = false
        }
        if incoming != nil {
            try receiveImageBytes(bytes)
        } else {
            receiveCommand(bytes)
        }
    }

    /// Simulates the toy being switched off or walking out of range.
    public func dropConnection() {
        guard isConnected else { return }
        isConnected = false
        dropped.yield()
    }

    // MARK: Device behaviour

    private func receiveCommand(_ bytes: [UInt8]) {
        guard bytes.count == SketcherProtocol.commandLength else { return }
        let id = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        if let greeting = behaviour.greeting {
            behaviour.greeting = nil
            acknowledge(greeting)
        }
        switch id {
        case Command.sendImage.id:
            incoming = []
            lastImageByteAt = .now
            incoming?.reserveCapacity(SketcherProtocol.frameByteCount)
            acknowledge("OK")
        case Command.setBrightness(0).id:
            brightness = UInt16(bytes[6]) | (UInt16(bytes[7]) << 8)
            acknowledge("OK_\(id)")
        case Command.getBrightness.id:
            acknowledge("OK_\(id)_\(brightness)")
        case Command.getSystemVersion.id:
            acknowledge(Self.versionReply(id, behaviour.systemVersion))
        case Command.getLCDVersion.id:
            acknowledge(Self.versionReply(id, behaviour.lcdVersion))
        default:
            break // unknown commands are ignored
        }
    }

    private func receiveImageBytes(_ bytes: [UInt8]) throws {
        guard var buffer = incoming else { return }
        let before = buffer.count
        // A stalled write never arrives.
        if let limit = behaviour.stallAtImageByte, before < limit, before + bytes.count >= limit {
            behaviour.stallAtImageByte = nil
            throw SketcherError.stalled
        }
        lastImageByteAt = .now
        buffer.append(contentsOf: bytes)
        if buffer.count > SketcherProtocol.frameByteCount {
            buffer.removeLast(buffer.count - SketcherProtocol.frameByteCount)
        }
        incoming = buffer

        if let limit = behaviour.disconnectAtImageByte, before < limit, buffer.count >= limit {
            behaviour.disconnectAtImageByte = nil
            dropConnection()
            throw SketcherError.disconnected
        }

        let rowSize = SketcherProtocol.rowByteCount
        let rowsBefore = before / rowSize
        let rowsNow = buffer.count / rowSize
        guard rowsNow > rowsBefore else { return }

        var shown = display.bytes
        shown.replaceSubrange(0..<(rowsNow * rowSize), with: buffer[0..<(rowsNow * rowSize)])
        display = Frame(rgb565: shown)!
        for continuation in displayContinuations.values { continuation.yield(display) }

        for _ in rowsBefore..<rowsNow { acknowledgeRow() }
        if buffer.count == SketcherProtocol.frameByteCount {
            flushRowAck()
            lastCompleteFrame = display
            completedFrameCount += 1
            incoming = nil
            acknowledge("Done")
        }
    }

    private func acknowledgeRow() {
        guard behaviour.coalescesAcknowledgements else { return acknowledge("OK") }
        if pendingRowAck {
            pendingRowAck = false
            acknowledge("OKOK")
        } else {
            pendingRowAck = true
        }
    }

    private func flushRowAck() {
        if pendingRowAck {
            pendingRowAck = false
            acknowledge("OK")
        }
    }

    private static func versionReply(_ id: UInt16, _ fields: [Int]) -> String {
        ([Int(id)] + fields).reduce("OK") { $0 + String(format: "_%02d", $1) }
    }

    private func acknowledge(_ text: String) {
        guard behaviour.sendsAcknowledgements else { return }
        notify.yield(Array(text.utf8))
    }
}
