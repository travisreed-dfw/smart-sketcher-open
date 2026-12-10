/// The commands this app is willing to send (SPEC §4.2). The SD-card reset command
/// (0x15) is deliberately absent: it cannot be constructed, so it cannot be sent.
public enum Command: Equatable, Sendable {
    case sendImage
    case setBrightness(UInt16)
    case getBrightness
    case getSystemVersion
    case getLCDVersion
    /// Show a lesson from the cartridge in the projector, at its first step. Numbers
    /// wrap at the cartridge's lesson count; 0 gives the last lesson (seen on hardware).
    case startLesson(UInt16)
    case nextStep
    case previousStep
    case replaySteps
    /// Which cartridge is in the projector.
    case getCartridgeID
    /// The lesson and step the projector is on.
    case getLessonPosition

    /// Command id of the destructive SD-card reset. Never encoded by this type.
    public static let forbiddenResetID: UInt16 = 0x15

    public var id: UInt16 {
        switch self {
        case .sendImage: 0x01
        case .startLesson: 0x02
        case .nextStep: 0x05
        case .previousStep: 0x06
        case .replaySteps: 0x07
        case .getCartridgeID: 0x08
        case .getLessonPosition: 0x0C
        case .getSystemVersion: 0x09
        case .setBrightness: 0x0F
        case .getBrightness: 0x10
        case .getLCDVersion: 0x20
        }
    }

    /// The 8-byte frame: little-endian id, then six parameter bytes.
    public var bytes: [UInt8] {
        var frame = [UInt8](repeating: 0, count: SketcherProtocol.commandLength)
        frame[0] = UInt8(id & 0xFF)
        frame[1] = UInt8(id >> 8)
        switch self {
        case .sendImage:
            frame[4] = UInt8(SketcherProtocol.maxPacketSize) // packet size the device should expect
            frame[6] = 0x01 // transfer mode used by every working reference implementation
        case let .setBrightness(value):
            frame[6] = UInt8(value & 0xFF)
            frame[7] = UInt8(value >> 8)
        case let .startLesson(number):
            frame[6] = UInt8(number & 0xFF)
            frame[7] = UInt8(number >> 8)
        case .getBrightness, .getSystemVersion, .getLCDVersion, .nextStep, .previousStep, .replaySteps,
             .getCartridgeID, .getLessonPosition:
            break
        }
        return frame
    }
}
