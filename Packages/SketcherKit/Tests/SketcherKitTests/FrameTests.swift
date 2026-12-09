import Testing
@testable import SketcherKit

@Suite struct FrameTests {
    @Test func geometryMatchesSpec() {
        #expect(SketcherProtocol.frameWidth == 160)
        #expect(SketcherProtocol.frameHeight == 128)
        #expect(SketcherProtocol.rowByteCount == 320)
        #expect(SketcherProtocol.frameByteCount == 40_960)
    }

    @Test func encodesGoldenColours() {
        #expect(Frame.encode(red: 255, green: 255, blue: 255) == (0xFF, 0xFF))
        #expect(Frame.encode(red: 0, green: 0, blue: 0) == (0x00, 0x00))
        #expect(Frame.encode(red: 255, green: 0, blue: 0) == (0xF8, 0x00))
        #expect(Frame.encode(red: 0, green: 255, blue: 0) == (0x07, 0xE0))
        // Pure blue must land in the low byte: guards against the sketcher.py bug.
        #expect(Frame.encode(red: 0, green: 0, blue: 255) == (0x00, 0x1F))
    }

    @Test func rejectsWrongSizes() {
        #expect(Frame(rgb565: [0, 1, 2]) == nil)
        #expect(Frame(rgba: [UInt8](repeating: 0, count: 10)) == nil)
    }

    @Test func rgbaRoundTripKeepsPrimaries() throws {
        var rgba = [UInt8](repeating: 255, count: 160 * 128 * 4)
        rgba[0] = 255; rgba[1] = 0; rgba[2] = 0 // first pixel red
        let frame = try #require(Frame(rgba: rgba))
        let decoded = frame.rgba()
        #expect(Array(decoded[0..<4]) == [255, 0, 0, 255])
        #expect(Array(decoded[4..<8]) == [255, 255, 255, 255])
    }

    @Test func rowsAreTopFirst() throws {
        var rgba = [UInt8](repeating: 0, count: 160 * 128 * 4)
        for index in 0..<(160 * 4) { rgba[index] = 255 } // top row white
        let frame = try #require(Frame(rgba: rgba))
        #expect(frame.row(0).allSatisfy { $0 == 0xFF })
        #expect(frame.row(1).allSatisfy { $0 == 0x00 })
        #expect(frame.row(0).count == 320)
    }

    @Test func solidFrames() {
        #expect(Frame.white.bytes.allSatisfy { $0 == 0xFF })
        #expect(Frame.black.bytes.allSatisfy { $0 == 0x00 })
    }

    @Test func recognisesProjectorNames() {
        #expect(SketcherProtocol.isProjectorName("smART_sketcher2.0"))
        #expect(SketcherProtocol.isProjectorName("smART_Sketcher2.0"))
        #expect(!SketcherProtocol.isProjectorName("AirPods"))
        #expect(!SketcherProtocol.isProjectorName(nil))
    }
}
