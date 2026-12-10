/// How patiently an image is sent (SPEC §4.3 step 5). "Normal" and "Careful" are the
/// two user-facing speeds; `immediate` exists for tests and the virtual projector.
public struct TransferTiming: Equatable, Sendable {
    /// Pause after the Send Image command before the first row.
    public var commandSettle: Duration
    /// Pause between rows.
    public var rowDelay: Duration
    /// How long to wait for a reply to a query.
    public var replyTimeout: Duration
    /// How long to leave the projector alone after a picture was cut short, so it
    /// gives up waiting for the rest (see `SketcherSession.unfinishedPictureClearsAt`).
    public var abandonedPictureWait: Duration

    public init(
        commandSettle: Duration, rowDelay: Duration, replyTimeout: Duration,
        abandonedPictureWait: Duration = TransferTiming.assumedAbandonedPictureWait
    ) {
        self.commandSettle = commandSettle
        self.rowDelay = rowDelay
        self.replyTimeout = replyTimeout
        self.abandonedPictureWait = abandonedPictureWait
    }

    /// A guess, on the safe side. On hardware, "a moment" was enough and sending
    /// "quite quickly" was not; the real figure has not been timed.
    public static let assumedAbandonedPictureWait: Duration = .seconds(8)

    public static let normal = TransferTiming(
        commandSettle: .milliseconds(50), rowDelay: .milliseconds(50), replyTimeout: .seconds(3)
    )
    public static let careful = TransferTiming(
        commandSettle: .milliseconds(150), rowDelay: .milliseconds(150), replyTimeout: .seconds(5)
    )
    public static let immediate = TransferTiming(
        commandSettle: .zero, rowDelay: .zero, replyTimeout: .milliseconds(250),
        abandonedPictureWait: VirtualProjector.Behaviour.defaultForgetsUnfinishedPictureAfter + .milliseconds(50)
    )

    /// Roughly how long one image takes, for progress estimates.
    public var estimatedDuration: Duration {
        commandSettle + rowDelay * (SketcherProtocol.frameHeight - 1)
    }
}
