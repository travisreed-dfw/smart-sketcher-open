import CoreGraphics
import Foundation
import ImageIO
import PencilKit
import SketcherKit
import Testing
import UniformTypeIdentifiers
@testable import OpenSketcherCore

/// Swift Testing also has a `Tag`; in these tests the name means the Library's.
typealias Tag = OpenSketcherCore.Tag

enum TestFlags {
    /// Flags with exact, environment-independent values: defaults plus the overrides.
    @MainActor
    static func make(on: [FeatureFlag] = [], off: [FeatureFlag] = []) -> FeatureFlags {
        let name = "flags-\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        let flags = FeatureFlags(configuration: .debug, store: store, forcing: nil)
        on.forEach { flags.setOverride(true, for: $0) }
        off.forEach { flags.setOverride(false, for: $0) }
        return flags
    }
}

enum TestDefaults {
    static func make() -> UserDefaults {
        let name = "defaults-\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }
}

enum TestFiles {
    static func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("open-sketcher-tests-\(UUID().uuidString)")
    }
}

enum TestImages {
    /// A picture built from arithmetic only, so it is identical on every machine.
    static func buffer(width: Int, height: Int, _ color: (Int, Int) -> PixelColor) -> PixelBuffer {
        var buffer = PixelBuffer(width: width, height: height, fill: .white)
        for y in 0..<height {
            for x in 0..<width { buffer.set(color(x, y), x: x, y: y) }
        }
        return buffer
    }

    static func image(width: Int, height: Int, _ color: (Int, Int) -> PixelColor) -> CGImage {
        buffer(width: width, height: height, color).makeCGImage()!
    }

    static func solid(_ color: PixelColor, width: Int = 64, height: Int = 64) -> CGImage {
        image(width: width, height: height) { _, _ in color }
    }

    static let red = PixelColor(red: 255, green: 0, blue: 0)
    static let green = PixelColor(red: 0, green: 255, blue: 0)
    static let blue = PixelColor(red: 0, green: 0, blue: 255)
    static let yellow = PixelColor(red: 255, green: 255, blue: 0)

    /// Four coloured quarters — red, green / blue, yellow — to tell orientations apart.
    static func quadrants(width: Int = 80, height: Int = 64) -> CGImage {
        image(width: width, height: height) { x, y in
            switch (x < width / 2, y < height / 2) {
            case (true, true): red
            case (false, true): green
            case (true, false): blue
            case (false, false): yellow
            }
        }
    }

    /// A stand-in photo: smooth colour gradients, a dark disc, a pale box and a
    /// diagonal stripe.
    static func photo(width: Int = 400, height: Int = 300) -> CGImage {
        image(width: width, height: height) { x, y in
            let (dx, dy) = (Double(x - width * 3 / 10), Double(y - height / 2))
            if (dx * dx + dy * dy).squareRoot() < Double(height) * 0.3 {
                return PixelColor(red: 40, green: 30, blue: 60)
            }
            if x > width * 6 / 10, x < width * 9 / 10, y > height * 2 / 10, y < height * 6 / 10 {
                return PixelColor(red: 240, green: 235, blue: 200)
            }
            if abs((x + y) % 97) < 6 { return PixelColor(red: 20, green: 90, blue: 40) }
            return PixelColor(
                red: UInt8(60 + 150 * x / width), green: UInt8(120 + 100 * y / height),
                blue: UInt8(200 - 120 * x / width)
            )
        }
    }

    static func encoded(_ image: CGImage, as type: UTType = .png) -> Data {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        precondition(CGImageDestinationFinalize(destination), "could not encode a test image as \(type.identifier)")
        return data as Data
    }
}

/// Renders the way the app does: through the gate that keeps PencilKit to one render
/// at a time. Tests that draw `.drawing` sources must use this, not the pipeline
/// directly, or the parallel test runner can stall PencilKit's first-use set-up.
func gatedFrame(_ source: RenderSource, _ recipe: EditRecipe = EditRecipe()) async throws -> Frame {
    try await RenderGate.shared.render(source, recipe: recipe).frame
}

enum TestProcess {
    /// PencilKit keeps a little state in the preferences of the app's bundle
    /// identifier, and traps when there is none — which is the case for the
    /// `swift test` runner (a bare executable), though never for a real app. Give the
    /// test process an identifier before the first drawing is built.
    static let hasBundleIdentifier: Bool = {
        if Bundle.main.bundleIdentifier == nil, let info = CFBundleGetInfoDictionary(CFBundleGetMainBundle()) {
            CFDictionarySetValue(
                unsafeDowncast(info, to: CFMutableDictionary.self),
                Unmanaged.passUnretained(kCFBundleIdentifierKey).toOpaque(),
                Unmanaged.passUnretained("org.opensketcher.core-tests" as CFString).toOpaque()
            )
        }
        return Bundle.main.bundleIdentifier != nil
    }()
}

enum TestDrawings {
    static func empty() -> DrawingSpec {
        precondition(TestProcess.hasBundleIdentifier)
        return DrawingSpec(drawing: PKDrawing())
    }

    static func drawing(_ strokes: [PKStroke]) -> PKDrawing {
        precondition(TestProcess.hasBundleIdentifier)
        return PKDrawing(strokes: strokes)
    }

    /// A straight pen stroke between two canvas points.
    static func line(from start: CGPoint, to end: CGPoint, width: CGFloat = 8, at time: TimeInterval = 0) -> PKStroke {
        precondition(TestProcess.hasBundleIdentifier)
        let points = (0...8).map { step -> PKStrokePoint in
            let t = CGFloat(step) / 8
            return PKStrokePoint(
                location: CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t),
                timeOffset: TimeInterval(step) * 0.05, size: CGSize(width: width, height: width),
                opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2
            )
        }
        let path = PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSinceReferenceDate: time))
        return PKStroke(ink: PKInk(.pen, color: .black), path: path)
    }

    /// A house: four walls, two roof lines — six strokes on the default canvas.
    static func house(width: CGFloat = 8) -> DrawingSpec {
        let corners: [(CGPoint, CGPoint)] = [
            (CGPoint(x: 200, y: 420), CGPoint(x: 440, y: 420)),
            (CGPoint(x: 440, y: 420), CGPoint(x: 440, y: 240)),
            (CGPoint(x: 440, y: 240), CGPoint(x: 200, y: 240)),
            (CGPoint(x: 200, y: 240), CGPoint(x: 200, y: 420)),
            (CGPoint(x: 200, y: 240), CGPoint(x: 320, y: 100)),
            (CGPoint(x: 320, y: 100), CGPoint(x: 440, y: 240)),
        ]
        let strokes = corners.enumerated().map { index, ends in
            line(from: ends.0, to: ends.1, width: width, at: TimeInterval(index))
        }
        return DrawingSpec(drawing: drawing(strokes))
    }
}

extension Frame {
    func color(x: Int, y: Int) -> PixelColor {
        let index = (y * Frame.width + x) * 2
        let (red, green, blue) = Frame.decode(high: bytes[index], low: bytes[index + 1])
        return PixelColor(red: red, green: green, blue: blue)
    }

    /// How many pixels are darker than mid-grey.
    var darkPixelCount: Int {
        var count = 0
        for y in 0..<Frame.height {
            for x in 0..<Frame.width where color(x: x, y: y).luma < 128 { count += 1 }
        }
        return count
    }

    /// The bounding box of the dark pixels, or nil if there are none.
    var darkBounds: (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
        var bounds: (minX: Int, minY: Int, maxX: Int, maxY: Int)?
        for y in 0..<Frame.height {
            for x in 0..<Frame.width where color(x: x, y: y).luma < 128 {
                let old = bounds ?? (x, y, x, y)
                bounds = (min(old.minX, x), min(old.minY, y), max(old.maxX, x), max(old.maxY, y))
            }
        }
        return bounds
    }
}

extension PixelColor {
    /// True when both colours are within `tolerance` on every channel (RGB565
    /// rounding and resampling make exact comparison too strict).
    func isClose(to other: PixelColor, tolerance: Int = 12) -> Bool {
        abs(Int(red) - Int(other.red)) <= tolerance && abs(Int(green) - Int(other.green)) <= tolerance
            && abs(Int(blue) - Int(other.blue)) <= tolerance
    }
}
