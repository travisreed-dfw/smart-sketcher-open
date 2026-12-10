import Foundation
import os

/// Owns one connection to one projector: connect, send images, simple queries.
/// The same session drives a real projector and the virtual one.
public actor SketcherSession {
    public enum State: Equatable, Sendable {
        case disconnected
        case connecting
        case connected
        /// 0...1
        case sending(progress: Double)
        case failed(SketcherError)

        public var isConnected: Bool {
            switch self {
            case .connected, .sending: true
            case .disconnected, .connecting, .failed: false
            }
        }
    }

    public private(set) var state: State = .disconnected
    /// The most recent image that was sent completely (for "Resend").
    public private(set) var lastSentFrame: Frame?
    /// Row acknowledgements seen during the current/last send. Diagnostic only.
    public private(set) var acknowledgedRows = 0
    /// Whether the device said `Done` after the last send. Diagnostic only.
    public private(set) var lastSendWasConfirmed = false

    /// Bytes of an unfinished picture the projector is still waiting for. It does not
    /// forget a picture that was cancelled or cut off, even across a disconnect, and
    /// takes whatever is written next as the missing pixels (seen on hardware). So
    /// before anything new is sent, the old picture is finished off.
    public private(set) var owedImageBytes = 0

    /// What an unfinished picture is finished with: white. Every byte is 0xFF, so it
    /// reads the same wherever in a pixel it lands, and if the projector had already
    /// given up on the old picture it is no command at all.
    static let fillerByte: UInt8 = 0xFF

    private let transport: any SketcherTransport
    private var isBusy = false
    private var pump: Task<Void, Never>?
    private var dropPump: Task<Void, Never>?
    private var stateContinuations: [UUID: AsyncStream<State>.Continuation] = [:]
    private var waiters: [UUID: Waiter] = [:]

    private struct Waiter {
        let matches: @Sendable (Reply) -> Bool
        let continuation: CheckedContinuation<Reply, Error>
    }

    public init(transport: any SketcherTransport) {
        self.transport = transport
    }

    deinit {
        pump?.cancel()
        dropPump?.cancel()
    }

    /// The state now, then every change.
    public func stateUpdates() -> AsyncStream<State> {
        let (stream, continuation) = AsyncStream.makeStream(of: State.self)
        let id = UUID()
        stateContinuations[id] = continuation
        continuation.yield(state)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeStateContinuation(id) }
        }
        return stream
    }

    // MARK: Connection

    public func connect() async throws {
        guard !state.isConnected else { return }
        setState(.connecting)
        startPumpIfNeeded()
        do {
            try await transport.connect()
            setState(.connected)
        } catch {
            setState(.failed(Self.sketcherError(from: error)))
            throw error
        }
    }

    public func disconnect() async {
        await transport.disconnect()
        failWaiters(with: SketcherError.disconnected)
        setState(.disconnected)
    }

    // MARK: Sending

    /// Sends one image. If the link stalls, reconnects and tries once more before
    /// failing with `.stalled`. Cancelling the calling task stops the transfer and
    /// drops the connection. The projector is then still waiting for the rest of that
    /// picture; the next send finishes it off first (`owedImageBytes`).
    public func send(_ frame: Frame, timing: TransferTiming = .normal) async throws {
        guard state.isConnected else { throw SketcherError.notConnected }
        guard !isBusy else { throw SketcherError.busy }
        isBusy = true
        defer { isBusy = false }

        do {
            do {
                try await transmit(frame, timing: timing)
            } catch SketcherError.stalled {
                await transport.disconnect()
                try await transport.connect()
                try await transmit(frame, timing: timing)
            }
            lastSentFrame = frame
            setState(.connected)
        } catch is CancellationError {
            await transport.disconnect()
            setState(.disconnected)
            throw CancellationError()
        } catch {
            let failure = Self.sketcherError(from: error)
            await transport.disconnect()
            setState(.failed(failure))
            throw failure
        }
    }

    private func transmit(_ frame: Frame, timing: TransferTiming) async throws {
        setState(.sending(progress: 0))
        let maximumWriteLength = await transport.maximumWriteLength
        let total = Double(owedImageBytes + SketcherProtocol.frameByteCount)
        var written = 0.0
        try await finishUnfinishedPicture(timing: timing, maximumWriteLength: maximumWriteLength) { count in
            written += Double(count)
            self.setState(.sending(progress: written / total))
        }
        acknowledgedRows = 0
        lastSendWasConfirmed = false
        try await transport.write(Command.sendImage.bytes)
        owedImageBytes = SketcherProtocol.frameByteCount
        try await Task.sleep(for: timing.commandSettle)
        for row in 0..<Frame.height {
            try Task.checkCancellation()
            for packet in Packetizer.packets(for: frame.row(row), maximumWriteLength: maximumWriteLength) {
                try await transport.write(packet)
                owedImageBytes -= packet.count
            }
            written += Double(SketcherProtocol.rowByteCount)
            setState(.sending(progress: written / total))
            if row < Frame.height - 1 {
                try await Task.sleep(for: timing.rowDelay)
            }
        }
    }

    /// Writes the rest of a picture the projector is still waiting for, as white,
    /// at the same pace as any other picture.
    private func finishUnfinishedPicture(
        timing: TransferTiming, maximumWriteLength: Int, wrote: (Int) -> Void
    ) async throws {
        guard owedImageBytes > 0 else { return }
        Self.log.info("Finishing an unfinished picture: \(self.owedImageBytes) bytes")
        while owedImageBytes > 0 {
            try Task.checkCancellation()
            // First up to the end of the row that was cut short, then whole rows.
            let partial = owedImageBytes % SketcherProtocol.rowByteCount
            let row = [UInt8](repeating: Self.fillerByte, count: partial > 0 ? partial : SketcherProtocol.rowByteCount)
            for packet in Packetizer.packets(for: row[...], maximumWriteLength: maximumWriteLength) {
                try await transport.write(packet)
                owedImageBytes -= packet.count
            }
            wrote(row.count)
            try await Task.sleep(for: timing.rowDelay)
        }
    }

    /// While a picture is unfinished the projector takes a command as pixels too.
    private func commandWasWritten() {
        owedImageBytes = max(0, owedImageBytes - SketcherProtocol.commandLength)
    }

    // MARK: Commands

    /// Sets brightness. The acknowledgement is not awaited: it is unreliable.
    public func setBrightness(_ value: UInt16) async throws {
        try await sendCommand(.setBrightness(value))
    }

    /// Sends a query and returns the first reply that is not a bare acknowledgement
    /// of some other command, or throws `.timedOut`.
    public func query(_ command: Command, timing: TransferTiming = .normal) async throws -> Reply {
        let id = Int(command.id)
        return try await sendCommand(command, awaiting: { reply in
            switch reply {
            case let .ok(command, _): command == id
            case .text: true
            case .done: false
            }
        }, timeout: timing.replyTimeout)
    }

    /// A version, read from the acknowledgement of a version query. A real projector
    /// answers `OK_09_07_79_02_00_00`: the command id, then the version's fields. Only
    /// that acknowledgement counts; other text the projector sends on its own (its
    /// status line on connecting, say) is not a version. Throws `.timedOut` when the
    /// projector acknowledges without any fields, or not at all.
    public func queryVersion(_ command: Command, timing: TransferTiming = .normal) async throws -> String {
        let id = Int(command.id)
        let reply = try await sendCommand(command, awaiting: { reply in
            if case let .ok(command, _) = reply { command == id } else { false }
        }, timeout: timing.replyTimeout)
        guard case let .ok(_, fields) = reply, let version = Self.versionText(fields) else {
            throw SketcherError.timedOut
        }
        return version
    }

    /// `[7, 79, 2, 0, 0]` reads as "7.79.2": the fields joined with dots, without the
    /// zeros that pad the end. Nil when there is nothing to show.
    static func versionText(_ fields: [Int]) -> String? {
        var fields = fields[...]
        while fields.count > 1, fields.last == 0 { fields = fields.dropLast() }
        return fields.isEmpty ? nil : fields.map(String.init).joined(separator: ".")
    }

    private func sendCommand(_ command: Command) async throws {
        guard state == .connected else {
            throw state.isConnected ? SketcherError.busy : SketcherError.notConnected
        }
        try await transport.write(command.bytes)
        commandWasWritten()
    }

    private func sendCommand(
        _ command: Command,
        awaiting matches: @escaping @Sendable (Reply) -> Bool,
        timeout: Duration
    ) async throws -> Reply {
        guard state == .connected else {
            throw state.isConnected ? SketcherError.busy : SketcherError.notConnected
        }
        Self.log.info("Asking command \(command.id)")
        let id = UUID()
        let timer = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            await self?.expireWaiter(id)
        }
        defer { timer.cancel() }
        return try await withCheckedThrowingContinuation { continuation in
            waiters[id] = Waiter(matches: matches, continuation: continuation)
            Task { await self.writeForWaiter(id, bytes: command.bytes) }
        }
    }

    private func writeForWaiter(_ id: UUID, bytes: [UInt8]) async {
        do {
            try await transport.write(bytes)
            commandWasWritten()
        } catch {
            waiters.removeValue(forKey: id)?.continuation.resume(throwing: Self.sketcherError(from: error))
        }
    }

    private func expireWaiter(_ id: UUID) {
        waiters.removeValue(forKey: id)?.continuation.resume(throwing: SketcherError.timedOut)
    }

    private func failWaiters(with error: SketcherError) {
        for waiter in waiters.values { waiter.continuation.resume(throwing: error) }
        waiters.removeAll()
    }

    // MARK: Notifications

    private func startPumpIfNeeded() {
        guard pump == nil else { return }
        let stream = transport.notifications
        pump = Task { [weak self] in
            for await bytes in stream {
                await self?.ingest(bytes)
            }
        }
        let drops = transport.unexpectedDisconnections
        dropPump = Task { [weak self] in
            for await _ in drops {
                await self?.linkDropped()
            }
        }
    }

    /// The link went away on its own. An idle session just becomes disconnected; a
    /// send in progress fails through its own write error.
    private func linkDropped() {
        failWaiters(with: SketcherError.disconnected)
        if state == .connected { setState(.disconnected) }
    }

    /// The projector's own status text, kept in the device's local log only. It helps
    /// when a reply is not what the write-ups led us to expect; it holds no user data.
    private static let log = Logger(subsystem: "OpenSketcher.SketcherKit", category: "protocol")

    private func ingest(_ bytes: [UInt8]) {
        if case .sending = state {} else {
            let printable = String(decoding: bytes.prefix(Reply.maxInputLength).map { (0x20...0x7E).contains($0) ? $0 : UInt8(ascii: ".") }, as: UTF8.self)
            Self.log.info("Projector said (\(bytes.count) bytes): \(printable, privacy: .public)")
        }
        for reply in Reply.parse(bytes) {
            if case .sending = state {
                switch reply {
                case .ok(command: nil, _): acknowledgedRows += 1
                case .done: lastSendWasConfirmed = true
                default: break
                }
            } else if reply == .done {
                lastSendWasConfirmed = true
            }
            if let (id, waiter) = waiters.first(where: { $0.value.matches(reply) }) {
                waiters[id] = nil
                waiter.continuation.resume(returning: reply)
            }
        }
    }

    // MARK: Helpers

    private func setState(_ new: State) {
        guard new != state else { return }
        state = new
        for continuation in stateContinuations.values { continuation.yield(new) }
    }

    private func removeStateContinuation(_ id: UUID) { stateContinuations[id] = nil }

    private static func sketcherError(from error: Error) -> SketcherError {
        (error as? SketcherError) ?? .connectionFailed
    }
}
