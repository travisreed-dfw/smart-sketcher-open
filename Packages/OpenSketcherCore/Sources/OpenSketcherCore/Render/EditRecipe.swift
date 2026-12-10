import Foundation

/// An opaque 8-bit sRGB colour.
public struct PixelColor: Codable, Equatable, Hashable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let white = PixelColor(red: 255, green: 255, blue: 255)
    public static let black = PixelColor(red: 0, green: 0, blue: 0)

    /// Rec. 601 luma, 0...255.
    var luma: Int { (Int(red) * 299 + Int(green) * 587 + Int(blue) * 114) / 1000 }
}

/// How content that is not already the projector's shape is placed in the frame.
public enum FitMode: String, Codable, CaseIterable, Sendable {
    /// Show everything; letterbox with the background colour.
    case fit
    /// Cover the whole frame; crop what overhangs.
    case fill
}

/// A crop expressed in fractions (0...1) of the rotated-and-flipped content, with the
/// origin at the top-left.
public struct CropRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static let full = CropRect(x: 0, y: 0, width: 1, height: 1)

    /// The same rectangle forced inside the unit square with a usable size.
    var clamped: CropRect {
        let minimum = 0.01
        let width = min(max(self.width, minimum), 1)
        let height = min(max(self.height, minimum), 1)
        return CropRect(
            x: min(max(x, 0), 1 - width), y: min(max(y, 0), 1 - height), width: width, height: height
        )
    }
}

/// Every non-destructive edit the Editor offers (SPEC §3.2). The stored original is
/// never changed; a recipe is applied by `RenderPipeline` each time, so any edit can
/// be undone. Out-of-range values are clamped when rendering, not when stored.
public struct EditRecipe: Equatable, Hashable, Sendable {
    public static let zoomRange = 0.1...16.0
    public static let adjustmentRange = -1.0...1.0
    public static let lineThicknessRange = -4...4
    public static let traceDetailRange = 0.0...1.0

    /// Quarter turns clockwise, applied after the flips.
    public var quarterTurns = 0
    public var flipHorizontal = false
    public var flipVertical = false
    /// The part of the turned content to use; nil means all of it.
    public var crop: CropRect?
    public var fit = FitMode.fit
    /// 1 is the plain fit/fill size.
    public var zoom = 1.0
    /// Pan as a fraction of the frame's width and height (+x right, +y down).
    public var panX = 0.0
    public var panY = 0.0
    /// Shown behind letterboxing and transparent areas.
    public var background = PixelColor.white
    /// -1...1, 0 leaves the content alone. Applied to the content, not the background.
    public var brightness = 0.0
    public var contrast = 0.0
    /// Swaps light and dark across the whole frame, background included.
    public var invert = false
    /// Photo to line art (dark lines on white).
    public var trace = false
    /// 0...1: how faint an edge still becomes a line. Higher keeps more lines.
    public var traceDetail = 0.5
    /// Steps to grow (positive) or shrink (negative) dark strokes.
    public var lineThickness = 0

    public init() {}

    public init(fit: FitMode) { self.fit = fit }

    public var isIdentityGeometry: Bool {
        normalisedTurns == 0 && !flipHorizontal && !flipVertical && crop == nil
            && zoom == 1 && panX == 0 && panY == 0
    }

    var normalisedTurns: Int { ((quarterTurns % 4) + 4) % 4 }

    // MARK: Editing helpers — each acts on the picture as the user currently sees it.

    public mutating func rotateClockwise() {
        quarterTurns = (normalisedTurns + 1) % 4
        if let crop {
            self.crop = CropRect(x: 1 - crop.y - crop.height, y: crop.x, width: crop.height, height: crop.width)
        }
        let aspect = RenderPipeline.frameAspect
        (panX, panY) = (-panY / aspect, panX * aspect)
    }

    public mutating func rotateCounterClockwise() {
        for _ in 0..<3 { rotateClockwise() }
    }

    public mutating func flipHorizontally() {
        if normalisedTurns.isMultiple(of: 2) { flipHorizontal.toggle() } else { flipVertical.toggle() }
        if let crop { self.crop = CropRect(x: 1 - crop.x - crop.width, y: crop.y, width: crop.width, height: crop.height) }
        panX = -panX
    }

    public mutating func flipVertically() {
        if normalisedTurns.isMultiple(of: 2) { flipVertical.toggle() } else { flipHorizontal.toggle() }
        if let crop { self.crop = CropRect(x: crop.x, y: 1 - crop.y - crop.height, width: crop.width, height: crop.height) }
        panY = -panY
    }

    /// Back to showing the whole picture, keeping the tone settings.
    public mutating func resetGeometry() {
        quarterTurns = 0
        flipHorizontal = false
        flipVertical = false
        crop = nil
        zoom = 1
        panX = 0
        panY = 0
    }
}

// MARK: - Codable

/// Decoding is lenient: a key missing from older data takes its default, so adding an
/// edit later never invalidates saved recipes.
extension EditRecipe: Codable {
    private enum CodingKeys: String, CodingKey {
        case quarterTurns, flipHorizontal, flipVertical, crop, fit, zoom, panX, panY
        case background, brightness, contrast, invert, trace, traceDetail, lineThickness
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) throws -> T {
            try values.decodeIfPresent(T.self, forKey: key) ?? fallback
        }
        let defaults = EditRecipe()
        quarterTurns = try value(.quarterTurns, defaults.quarterTurns)
        flipHorizontal = try value(.flipHorizontal, defaults.flipHorizontal)
        flipVertical = try value(.flipVertical, defaults.flipVertical)
        crop = try values.decodeIfPresent(CropRect.self, forKey: .crop)
        fit = try value(.fit, defaults.fit)
        zoom = try value(.zoom, defaults.zoom)
        panX = try value(.panX, defaults.panX)
        panY = try value(.panY, defaults.panY)
        background = try value(.background, defaults.background)
        brightness = try value(.brightness, defaults.brightness)
        contrast = try value(.contrast, defaults.contrast)
        invert = try value(.invert, defaults.invert)
        trace = try value(.trace, defaults.trace)
        traceDetail = try value(.traceDetail, defaults.traceDetail)
        lineThickness = try value(.lineThickness, defaults.lineThickness)
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(quarterTurns, forKey: .quarterTurns)
        try values.encode(flipHorizontal, forKey: .flipHorizontal)
        try values.encode(flipVertical, forKey: .flipVertical)
        try values.encodeIfPresent(crop, forKey: .crop)
        try values.encode(fit, forKey: .fit)
        try values.encode(zoom, forKey: .zoom)
        try values.encode(panX, forKey: .panX)
        try values.encode(panY, forKey: .panY)
        try values.encode(background, forKey: .background)
        try values.encode(brightness, forKey: .brightness)
        try values.encode(contrast, forKey: .contrast)
        try values.encode(invert, forKey: .invert)
        try values.encode(trace, forKey: .trace)
        try values.encode(traceDetail, forKey: .traceDetail)
        try values.encode(lineThickness, forKey: .lineThickness)
    }
}
