/// The commands this app is willing to send (SPEC §4.2). The SD-card reset command
/// (0x15) is deliberately absent: it cannot be constructed, so it cannot be sent.
public enum Command: Equatable, Sendable {
    case sendImage
    case setBrightness(UInt16)
    case getBrightness
    case getSystemVersion
    case getLCDVersion

    /// Command id of the destructive SD-card reset. Never encoded by this type.
    public static let forbiddenResetID: UInt16 = 0x15

    public var id: UInt16 {
        switch self {
        case .sendImage: 0x01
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
        case .getBrightness, .getSystemVersion, .getLCDVersion:
            break
        }
        return frame
    }
}
