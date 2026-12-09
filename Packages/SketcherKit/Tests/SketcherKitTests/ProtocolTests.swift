import Testing
@testable import SketcherKit

@Suite struct CommandTests {
    @Test func sendImageMatchesTheReferenceBytes() {
        #expect(Command.sendImage.bytes == [0x01, 0x00, 0x00, 0x00, 0x50, 0x00, 0x01, 0x00])
    }

    @Test func brightnessIsLittleEndianInTheLastTwoBytes() {
        #expect(Command.setBrightness(0x0102).bytes == [0x0F, 0, 0, 0, 0, 0, 0x02, 0x01])
        #expect(Command.getBrightness.bytes == [0x10, 0, 0, 0, 0, 0, 0, 0])
    }

    @Test func queriesCarryOnlyTheirID() {
        #expect(Command.getSystemVersion.bytes == [0x09, 0, 0, 0, 0, 0, 0, 0])
        #expect(Command.getLCDVersion.bytes == [0x20, 0, 0, 0, 0, 0, 0, 0])
    }

    @Test func everyCommandIsEightBytesAndNoneIsTheSDReset() {
        let all: [Command] = [
            .sendImage, .setBrightness(0), .setBrightness(.max), .getBrightness,
            .getSystemVersion, .getLCDVersion,
        ]
        for command in all {
            #expect(command.bytes.count == SketcherProtocol.commandLength)
            #expect(command.id != Command.forbiddenResetID)
            #expect(command.bytes[0] != 0x15)
        }
    }
}

@Suite struct ReplyTests {
    private func parse(_ text: String) -> [Reply] { Reply.parse(Array(text.utf8)) }

    @Test func plainAndNumberedAcknowledgements() {
        #expect(parse("OK") == [.ok(command: nil, parameters: [])])
        #expect(parse("OK_15") == [.ok(command: 15, parameters: [])])
        #expect(parse("OK_12_00_00_00_00_00") == [.ok(command: 12, parameters: [0, 0, 0, 0, 0])])
    }

    @Test func coalescedAcknowledgementsAreSplit() {
        #expect(parse("OKOK") == [.ok(command: nil, parameters: []), .ok(command: nil, parameters: [])])
        #expect(parse("OKOKDone") == [
            .ok(command: nil, parameters: []), .ok(command: nil, parameters: []), .done,
        ])
    }

    @Test func doneIsCaseInsensitive() {
        #expect(parse("Done") == [.done])
        #expect(parse("DONE") == [.done])
    }

    @Test func otherTextIsKept() {
        #expect(parse("V1.2.3") == [.text("V1.2.3")])
        #expect(parse("OK_9V1.2") == [.ok(command: 9, parameters: []), .text("V1.2")])
    }

    @Test func hostileInputIsHarmless() {
        #expect(Reply.parse([]) == [])
        #expect(Reply.parse([0x00, 0xFF, 0x07, 0x80]) == [])
        #expect(parse("OK_") == [.ok(command: nil, parameters: [])])
        #expect(parse("OK_99999999999999999999").first == .ok(command: 999_999, parameters: []))
        let huge = [UInt8](repeating: UInt8(ascii: "A"), count: 100_000)
        #expect(Reply.parse(huge) == [.text(String(repeating: "A", count: Reply.maxInputLength))])
    }
}

@Suite struct PacketizerTests {
    @Test(arguments: [20, 23, 80, 182, 512])
    func packetsRebuildTheRowAndRespectTheLink(maximumWriteLength: Int) {
        let row = (0..<320).map { UInt8($0 % 251) }
        let packets = Packetizer.packets(for: row[...], maximumWriteLength: maximumWriteLength)
        #expect(packets.flatMap { $0 } == row)
        #expect(packets.allSatisfy { $0.count <= min(80, maximumWriteLength) && !$0.isEmpty })
    }

    @Test func usesTheVendorPacketSizeWhenTheLinkAllows() {
        let row = [UInt8](repeating: 7, count: 320)
        #expect(Packetizer.packets(for: row[...], maximumWriteLength: 182).count == 4)
        #expect(Packetizer.packets(for: row[...], maximumWriteLength: 20).count == 16)
    }

    @Test func neverProducesAZeroPacketSize() {
        #expect(Packetizer.packetSize(maximumWriteLength: 0) == 1)
        #expect(Packetizer.packetSize(maximumWriteLength: -5) == 1)
    }
}
