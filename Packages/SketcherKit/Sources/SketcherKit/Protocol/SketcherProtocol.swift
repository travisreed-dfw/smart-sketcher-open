/// The single source of truth for every fact about the smART Sketcher 2.0 wire
/// protocol (SPEC §4). Nothing else in the project may hard-code these values.
public enum SketcherProtocol {
    // MARK: GATT

    /// Parent service of the data characteristic (inferred; see SPEC §4.1).
    public static let serviceUUID = "0000FFE0-0000-1000-8000-00805F9B34FB"
    /// The one characteristic used for writes and notifications.
    public static let characteristicUUID = "0000FFE3-0000-1000-8000-00805F9B34FB"
    /// Lower-cased fragments that must all appear in the advertised name.
    public static let advertisedNameFragments = ["smart", "sketch"]

    // MARK: Frame geometry

    public static let frameWidth = 160
    public static let frameHeight = 128
    /// RGB565, high byte first.
    public static let bytesPerPixel = 2
    public static let rowByteCount = frameWidth * bytesPerPixel
    public static let frameByteCount = rowByteCount * frameHeight

    // MARK: Transfer

    /// Largest data packet we ever write; matches the vendor app (SPEC §4.3 step 4).
    public static let maxPacketSize = 80
    /// Every command frame is exactly this long.
    public static let commandLength = 8

    /// True when an advertised peripheral name looks like the projector.
    public static func isProjectorName(_ name: String?) -> Bool {
        guard let lowered = name?.lowercased() else { return false }
        return advertisedNameFragments.allSatisfy { lowered.contains($0) }
    }
}
