/// One full projector image: 160 x 128 pixels, RGB565, high byte first, top row
/// first (SPEC §4.3). This is the only type that is ever sent to a projector, real
/// or virtual, so the preview, demo mode and the real send cannot disagree.
public struct Frame: Equatable, Hashable, Sendable {
    public static let width = SketcherProtocol.frameWidth
    public static let height = SketcherProtocol.frameHeight

    /// Exactly `SketcherProtocol.frameByteCount` bytes.
    public let bytes: [UInt8]

    /// Wraps already-encoded RGB565 bytes. Returns nil if the length is wrong.
    public init?(rgb565 bytes: [UInt8]) {
        guard bytes.count == SketcherProtocol.frameByteCount else { return nil }
        self.bytes = bytes
    }

    /// Encodes an RGBA8888 buffer (row-major, top row first, alpha ignored).
    /// Returns nil unless the buffer is exactly 160 x 128 x 4 bytes.
    public init?(rgba: [UInt8]) {
        let pixelCount = Frame.width * Frame.height
        guard rgba.count == pixelCount * 4 else { return nil }
        var out = [UInt8](repeating: 0, count: SketcherProtocol.frameByteCount)
        for pixel in 0..<pixelCount {
            let (high, low) = Frame.encode(
                red: rgba[pixel * 4], green: rgba[pixel * 4 + 1], blue: rgba[pixel * 4 + 2]
            )
            out[pixel * 2] = high
            out[pixel * 2 + 1] = low
        }
        bytes = out
    }

    /// A frame filled with one colour (used for "Clear projector").
    public static func solid(red: UInt8, green: UInt8, blue: UInt8) -> Frame {
        let (high, low) = encode(red: red, green: green, blue: blue)
        var out = [UInt8](repeating: 0, count: SketcherProtocol.frameByteCount)
        for index in stride(from: 0, to: out.count, by: 2) {
            out[index] = high
            out[index + 1] = low
        }
        return Frame(rgb565: out)!
    }

    public static let white = solid(red: 255, green: 255, blue: 255)
    public static let black = solid(red: 0, green: 0, blue: 0)

    /// RGB888 -> RGB565, high byte first. Note the low byte uses *blue*.
    public static func encode(red: UInt8, green: UInt8, blue: UInt8) -> (high: UInt8, low: UInt8) {
        let high = (red & 0xF8) | (green >> 5)
        let low = ((green & 0x1C) << 3) | (blue >> 3)
        return (high, low)
    }

    /// RGB565 -> RGB888, replicating high bits into the low bits so white stays white.
    public static func decode(high: UInt8, low: UInt8) -> (red: UInt8, green: UInt8, blue: UInt8) {
        let red5 = high >> 3
        let green6 = ((high & 0x07) << 3) | (low >> 5)
        let blue5 = low & 0x1F
        return ((red5 << 3) | (red5 >> 2), (green6 << 2) | (green6 >> 4), (blue5 << 3) | (blue5 >> 2))
    }

    /// The bytes of one row (0 = top).
    public func row(_ index: Int) -> ArraySlice<UInt8> {
        precondition((0..<Frame.height).contains(index), "row out of range")
        let start = index * SketcherProtocol.rowByteCount
        return bytes[start..<(start + SketcherProtocol.rowByteCount)]
    }

    /// Decodes back to RGBA8888 (alpha 255): what the projector will actually show.
    public func rgba() -> [UInt8] {
        let pixelCount = Frame.width * Frame.height
        var out = [UInt8](repeating: 255, count: pixelCount * 4)
        for pixel in 0..<pixelCount {
            let (red, green, blue) = Frame.decode(high: bytes[pixel * 2], low: bytes[pixel * 2 + 1])
            out[pixel * 4] = red
            out[pixel * 4 + 1] = green
            out[pixel * 4 + 2] = blue
        }
        return out
    }
}
