/// Why an import was refused. `UserMessage` turns these into words.
public enum ImportError: Error, Equatable, Sendable {
    case empty
    /// More than `ImageImporter.maxByteCount` bytes.
    case fileTooLarge
    /// More pixels than `ImageImporter` allows.
    case dimensionsTooLarge
    /// PDF is deliberately not supported (SPEC §3.4).
    case pdfNotSupported
    /// Not something ImageIO can decode (or an SVG while SVG import is off).
    case unsupportedFormat
    /// Looked like an image but would not decode.
    case decodeFailed
    /// An SVG larger than `SVGRasteriser.maxByteCount`.
    case svgTooLarge
    /// Not a well-formed SVG, or one that uses features refused for safety.
    case svgInvalid
    /// The system could not draw the SVG.
    case svgRenderFailed
}
