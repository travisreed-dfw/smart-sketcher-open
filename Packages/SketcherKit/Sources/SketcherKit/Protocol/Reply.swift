/// Something the projector said. Everything from the device is untrusted input.
public enum Reply: Equatable, Sendable {
    /// `OK`, or `OK_nn` / `OK_nn_p1_p2…` (decimal command id, then any extra fields).
    case ok(command: Int?, parameters: [Int])
    /// `Done`, sent after a complete image.
    case done
    /// Any other printable text, e.g. a version string.
    case text(String)

    /// Longest notification we will look at; anything beyond is ignored.
    public static let maxInputLength = 512

    /// Splits one notification into replies. Handles coalesced acks such as `OKOK`.
    public static func parse(_ bytes: [UInt8]) -> [Reply] {
        // Keep printable ASCII only; drop everything else.
        let input = bytes.prefix(maxInputLength).filter { (0x20...0x7E).contains($0) }
        var replies: [Reply] = []
        var text: [UInt8] = []
        var index = 0

        func flushText() {
            let string = String(decoding: text, as: UTF8.self)
                .trimmingPrefixAndSuffix(while: { $0 == " " || $0 == "_" })
            if !string.isEmpty { replies.append(.text(string)) }
            text.removeAll()
        }

        while index < input.count {
            if matches(input, at: index, "OK", caseInsensitive: false) {
                flushText()
                index += 2
                var numbers: [Int] = []
                while index < input.count, input[index] == UInt8(ascii: "_") {
                    var cursor = index + 1
                    var value = 0
                    var digits = 0
                    while cursor < input.count, (0x30...0x39).contains(input[cursor]), digits < 6 {
                        value = value * 10 + Int(input[cursor] - 0x30)
                        cursor += 1
                        digits += 1
                    }
                    guard digits > 0 else { break }
                    numbers.append(value)
                    index = cursor
                }
                replies.append(.ok(command: numbers.first, parameters: Array(numbers.dropFirst())))
            } else if matches(input, at: index, "done", caseInsensitive: true) {
                flushText()
                index += 4
                replies.append(.done)
            } else {
                text.append(input[index])
                index += 1
            }
        }
        flushText()
        return replies
    }

    private static func matches(
        _ input: [UInt8], at index: Int, _ token: String, caseInsensitive: Bool
    ) -> Bool {
        let wanted = Array(token.utf8)
        guard index + wanted.count <= input.count else { return false }
        for offset in wanted.indices {
            var byte = input[index + offset]
            if caseInsensitive, (0x41...0x5A).contains(byte) { byte += 0x20 }
            if byte != wanted[offset] { return false }
        }
        return true
    }
}

private extension String {
    func trimmingPrefixAndSuffix(while predicate: (Character) -> Bool) -> String {
        var slice = self[...]
        while let first = slice.first, predicate(first) { slice = slice.dropFirst() }
        while let last = slice.last, predicate(last) { slice = slice.dropLast() }
        return String(slice)
    }
}
