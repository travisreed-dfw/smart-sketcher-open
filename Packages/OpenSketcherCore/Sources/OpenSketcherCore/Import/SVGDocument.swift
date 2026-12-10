import CoreGraphics
import Foundation

/// The little we read from an SVG ourselves: is it one, and what shape is it. The
/// drawing itself is left to WebKit (`SVGRasteriser`). The file is untrusted input.
enum SVGDocument {
    /// Used when the file declares no usable size.
    static let fallbackSize = CGSize(width: 512, height: 512)

    /// A cheap test on the first few kilobytes, for routing an import.
    static func looksLikeSVG(_ data: Data) -> Bool {
        let head = String(decoding: data.prefix(4096), as: UTF8.self)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(["\u{FEFF}"]))
        return head.hasPrefix("<") && head.contains("<svg")
    }

    /// The picture's natural size in pixels. Throws `ImportError.svgInvalid` unless
    /// the data is XML whose root element is `<svg>`.
    static func naturalSize(of data: Data) throws -> CGSize {
        // Entity declarations are how XML bombs are built; no drawing needs them.
        guard data.range(of: Data("<!ENTITY".utf8)) == nil else { throw ImportError.svgInvalid }
        let reader = RootReader()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        // WebKit draws nothing for XML that is not well formed, so insist on it here.
        guard parser.parse(), let attributes = reader.rootAttributes else { throw ImportError.svgInvalid }

        let viewBox = attributes["viewBox"].map { value in
            value.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
        }
        let boxSize: CGSize? = viewBox.flatMap { $0.count == 4 && $0[2] > 0 && $0[3] > 0 ? CGSize(width: $0[2], height: $0[3]) : nil }
        let width = attributes["width"].flatMap(pixels)
        let height = attributes["height"].flatMap(pixels)
        switch (width, height, boxSize) {
        case let (width?, height?, _): return CGSize(width: width, height: height)
        case let (width?, nil, box?): return CGSize(width: width, height: width * box.height / box.width)
        case let (nil, height?, box?): return CGSize(width: height * box.width / box.height, height: height)
        case let (_, _, box?): return box
        default: return fallbackSize
        }
    }

    /// An SVG length in CSS pixels; nil for percentages and anything unreadable.
    static func pixels(_ length: String) -> Double? {
        let trimmed = length.trimmingCharacters(in: .whitespaces).lowercased()
        let units: [(suffix: String, factor: Double)] = [
            ("px", 1), ("pt", 96.0 / 72), ("pc", 16), ("mm", 96 / 25.4), ("cm", 96 / 2.54), ("in", 96), ("", 1),
        ]
        for unit in units where trimmed.hasSuffix(unit.suffix) {
            guard let number = Double(trimmed.dropLast(unit.suffix.count)), number.isFinite, number > 0 else {
                return nil
            }
            return number * unit.factor
        }
        return nil
    }

    private final class RootReader: NSObject, XMLParserDelegate {
        var rootAttributes: [String: String]?
        private var sawRoot = false

        func parser(
            _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
            qualifiedName: String?, attributes: [String: String]
        ) {
            guard !sawRoot else { return }
            sawRoot = true
            if elementName == "svg" || elementName.hasSuffix(":svg") {
                rootAttributes = attributes
            } else {
                parser.abortParsing()
            }
        }
    }
}
