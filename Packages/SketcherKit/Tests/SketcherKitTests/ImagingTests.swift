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

    @Test func borderCoversEveryEdgeOutsideTheEdgeSteps() {
        let frame = TestPattern.frame()
        let run = TestPattern.edgeStepCount * TestPattern.edgeStepLength
        let stepsX = ((Frame.width - run) / 2)..<((Frame.width + run) / 2)
        let stepsY = ((Frame.height - run) / 2)..<((Frame.height + run) / 2)
        for x in 0..<Frame.width where !stepsX.contains(x) {
            #expect(pixel(frame, x, 0) == [255, 0, 255])
            #expect(pixel(frame, x, Frame.height - 1) == [255, 0, 255])
        }
        for y in 0..<Frame.height where !stepsY.contains(y) {
            #expect(pixel(frame, 0, y) == [255, 0, 255])
            #expect(pixel(frame, Frame.width - 1, y) == [255, 0, 255])
        }
    }

    @Test func edgeStepsGrowFromOneToFourPixelsOnEverySide() {
        let frame = TestPattern.frame()
        let blue: [UInt8] = [0, 0, 255], white: [UInt8] = [255, 255, 255]
        let length = TestPattern.edgeStepLength
        let startX = (Frame.width - TestPattern.edgeStepCount * length) / 2
        let startY = (Frame.height - TestPattern.edgeStepCount * length) / 2
        for step in 0..<TestPattern.edgeStepCount {
            let thickness = step + 1
            let x = startX + step * length + 2, y = startY + step * length + 2
            // The outermost pixels are blue to the step's thickness, then white.
            #expect(pixel(frame, x, thickness - 1) == blue) // top
            #expect(pixel(frame, x, thickness) == white)
            #expect(pixel(frame, x, Frame.height - thickness) == blue) // bottom
            #expect(pixel(frame, x, Frame.height - thickness - 1) == white)
            #expect(pixel(frame, thickness - 1, y) == blue) // left
            #expect(pixel(frame, thickness, y) == white)
            #expect(pixel(frame, Frame.width - thickness, y) == blue) // right
            #expect(pixel(frame, Frame.width - thickness - 1, y) == white)
        }
        // The comparison line: one pixel, a little way in from each edge.
        let inset = TestPattern.edgeReferenceInset
        #expect(pixel(frame, startX + 2, inset) == blue)
        #expect(pixel(frame, startX + 2, Frame.height - 1 - inset) == blue)
        #expect(pixel(frame, inset, startY + 2) == blue)
        #expect(pixel(frame, Frame.width - 1 - inset, startY + 2) == blue)
        #expect(pixel(frame, inset + 1, startY + 2) == white)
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
