/// Splits image rows into packets the Bluetooth link can carry (SPEC §4.3 step 4).
/// CoreBluetooth will not split an oversized write-without-response for us.
public enum Packetizer {
    /// The packet size to use for a link whose largest single write is `maximumWriteLength`.
    public static func packetSize(maximumWriteLength: Int) -> Int {
        max(1, min(SketcherProtocol.maxPacketSize, maximumWriteLength))
    }

    /// One row's bytes, in order, cut into packets no larger than the link allows.
    public static func packets(for row: ArraySlice<UInt8>, maximumWriteLength: Int) -> [[UInt8]] {
        let size = packetSize(maximumWriteLength: maximumWriteLength)
        var packets: [[UInt8]] = []
        packets.reserveCapacity((row.count + size - 1) / size)
        var start = row.startIndex
        while start < row.endIndex {
            let end = min(start + size, row.endIndex)
            packets.append(Array(row[start..<end]))
            start = end
        }
        return packets
    }
}
