import Foundation

/// The curated fonts of the Text tool (SPEC §3.5). All are system fonts.
public enum TextFont: String, Codable, CaseIterable, Sendable {
    case system
    case rounded
    case serif
    case monospaced
    /// A handwriting-style face.
    case handwriting
    case chalkboard
    case marker
}

public enum TextWeight: String, Codable, CaseIterable, Sendable {
    case regular, medium, semibold, bold, heavy
}

public enum TextAlignment: String, Codable, CaseIterable, Sendable {
    case leading, center, trailing
}

public enum TextStyle: String, Codable, CaseIterable, Sendable {
    /// Letter outlines only: the tracing-friendly default.
    case outline
    case filled
}

/// An editable text item: what to write and how. Rendered through `RenderPipeline`.
public struct TextSpec: Codable, Equatable, Hashable, Sendable {
    /// Font size in projector pixels.
    public static let sizeRange = 8.0...120.0
    public static let defaultSize = 44.0

    /// May contain line breaks; long lines also wrap to the frame's width.
    public var string: String
    public var font: TextFont
    public var size: Double
    public var weight: TextWeight
    public var alignment: TextAlignment
    public var style: TextStyle

    public init(
        string: String = "",
        font: TextFont = .rounded,
        size: Double = TextSpec.defaultSize,
        weight: TextWeight = .bold,
        alignment: TextAlignment = .center,
        style: TextStyle = .outline
    ) {
        self.string = string
        self.font = font
        self.size = size
        self.weight = weight
        self.alignment = alignment
        self.style = style
    }

    var clampedSize: Double { min(max(size, Self.sizeRange.lowerBound), Self.sizeRange.upperBound) }

    /// Whether this text will be readable on the projector.
    public var legibility: TextLegibility { TextRenderer.legibility(of: self) }
}

/// The Text tool's "too small to read at projector resolution" check.
public struct TextLegibility: Equatable, Sendable {
    /// Capital-letter height in projector pixels.
    public let capHeight: Double
    /// Letters are too small for their shapes to survive at the projector's resolution.
    public let isTooSmall: Bool
    /// The text does not fit inside the frame and will be cut off.
    public let isClipped: Bool

    /// The smallest capital-letter height, in projector pixels, that stays readable.
    /// Outlined letters need room for two strokes and a gap between them.
    public static func minimumCapHeight(for style: TextStyle) -> Double {
        switch style {
        case .filled: 7
        case .outline: 12
        }
    }
}
