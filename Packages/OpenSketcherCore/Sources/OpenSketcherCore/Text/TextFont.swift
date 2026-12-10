import Foundation

/// A font the Text tool can use (SPEC §3.5): one of the seven built-in styles, a
/// font that ships with the app, or a font family installed on the device.
public struct TextFont: Hashable, Sendable, Identifiable, CaseIterable {
    public enum Source: String, Sendable {
        /// A built-in style drawn with system fonts.
        case style
        /// A font file that ships with the app (`FontCatalog.included`).
        case included
        /// A font family installed on this device.
        case device
    }

    /// The seven built-in styles.
    public enum Style: String, CaseIterable, Sendable {
        case system, rounded, serif, monospaced, handwriting, chalkboard, marker
    }

    public let source: Source
    /// The style's name, or the font family's name.
    public let name: String

    public var id: String { "\(source.rawValue):\(name)" }

    public init(source: Source, name: String) {
        self.source = source
        self.name = name
    }

    public init(_ style: Style) {
        self.init(source: .style, name: style.rawValue)
    }

    /// From a stored id. A bare name is one of the styles.
    public init(id: String) {
        let parts = id.split(separator: ":", maxSplits: 1).map(String.init)
        if parts.count == 2, let source = Source(rawValue: parts[0]) {
            self.init(source: source, name: parts[1])
        } else {
            self.init(source: .style, name: Style(rawValue: id)?.rawValue ?? Style.rounded.rawValue)
        }
    }

    public var style: Style? { source == .style ? Style(rawValue: name) : nil }

    public static let system = TextFont(.system)
    public static let rounded = TextFont(.rounded)
    public static let serif = TextFont(.serif)
    public static let monospaced = TextFont(.monospaced)
    public static let handwriting = TextFont(.handwriting)
    public static let chalkboard = TextFont(.chalkboard)
    public static let marker = TextFont(.marker)

    /// The built-in styles: what the Text tool offers when the font library is off.
    public static let allCases = Style.allCases.map(TextFont.init)

    public static func included(_ family: String) -> TextFont { TextFont(source: .included, name: family) }
    public static func device(_ family: String) -> TextFont { TextFont(source: .device, name: family) }
}

extension TextFont: Codable {
    public init(from decoder: any Decoder) throws {
        self.init(id: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }
}
