import CoreGraphics
import Testing
@testable import SketcherKit

@Suite struct TestPatternTests {
    private func pixel(_ frame: Frame, _ x: Int, _ y: Int) -> [UInt8] {
        let index = (y * Frame.width + x) * 4
        return Array(frame.rgba()[index..<(index + 3)])
    }

    @Test func cornersIdentifyOrientation() {
        let frame = TestPattern.frame()
        #expect(pixel(frame, 5, 5) == [255, 0, 0]) // top-left red
        #expect(pixel(frame, 154, 5) == [0, 255, 0]) // top-right green
        #expect(pixel(frame, 5, 122) == [0, 0, 255]) // bottom-left blue
        #expect(pixel(frame, 154, 122) == [255, 255, 0]) // bottom-right yellow: black cannot be seen when projected
    }

    @Test func borderCoversEveryEdge() {
        let frame = TestPattern.frame()
        for x in 0..<Frame.width {
            #expect(pixel(frame, x, 0) == [255, 0, 255])
            #expect(pixel(frame, x, Frame.height - 1) == [255, 0, 255])
        }
        for y in 0..<Frame.height {
            #expect(pixel(frame, 0, y) == [255, 0, 255])
            #expect(pixel(frame, Frame.width - 1, y) == [255, 0, 255])
        }
    }

    @Test func isNotSymmetric() {
        // A flipped or rotated pattern must differ from the original.
        let bytes = TestPattern.frame().rgba()
        var mirrored = bytes
        for y in 0..<Frame.height {
            for x in 0..<Frame.width {
                let from = (y * Frame.width + (Frame.width - 1 - x)) * 4
                let to = (y * Frame.width + x) * 4
                mirrored.replaceSubrange(to..<(to + 4), with: bytes[from..<(from + 4)])
            }
        }
        #expect(mirrored != bytes)
        #expect(Array(bytes.reversed()) != bytes)
    }
}

@Suite struct FrameCoreGraphicsTests {
    @Test func cgImageRoundTripIsExact() throws {
        let pattern = TestPattern.frame()
        let image = try #require(pattern.cgImage())
        #expect(image.width == Frame.width)
        #expect(image.height == Frame.height)
        #expect(Frame(cgImage: image) == pattern)
    }
}
