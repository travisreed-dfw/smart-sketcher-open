import CoreGraphics
import Foundation
import OpenSketcherCore
import PencilKit
import SketcherKit
import Testing
@testable import OpenSketcherUI

@MainActor
enum ToolFixtures {
    /// An in-memory app. `demo` connects it to the virtual projector so sends arrive.
    static func app(_ overrides: [FeatureFlag: Bool] = [:], demo: Bool = false) async throws -> AppModel {
        let app = try makeApp(overrides)
        if demo { await app.projector.startDemo() }
        return app
    }

    /// A small two-colour picture as PNG data.
    static func png(width: Int = 80, height: Int = 40) -> Data {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        return ImageImporter.pngData(context.makeImage()!)!
    }

    static func image(in app: AppModel, named name: String = "Picture") async throws -> Item {
        try await app.library.importImage(png(), suggestedName: name, source: .files)
    }

    /// PencilKit traps without a bundle identifier, which the `swift test` runner
    /// lacks (a real app always has one). Give the process one before first use.
    static let hasBundleIdentifier: Bool = {
        if Bundle.main.bundleIdentifier == nil, let info = CFBundleGetInfoDictionary(CFBundleGetMainBundle()) {
            CFDictionarySetValue(
                unsafeDowncast(info, to: CFMutableDictionary.self),
                Unmanaged.passUnretained(kCFBundleIdentifierKey).toOpaque(),
                Unmanaged.passUnretained("org.opensketcher.ui-tests" as CFString).toOpaque()
            )
        }
        return Bundle.main.bundleIdentifier != nil
    }()

    /// A drawing of `count` separate pen lines on the default canvas.
    static func drawing(strokes count: Int) -> PKDrawing {
        precondition(hasBundleIdentifier)
        return PKDrawing(strokes: (0..<count).map { index in
            let y = CGFloat(60 + index * 40)
            let points = (0...8).map { step in
                PKStrokePoint(
                    location: CGPoint(x: 80 + CGFloat(step) * 60, y: y), timeOffset: TimeInterval(step) * 0.05,
                    size: CGSize(width: 8, height: 8), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2
                )
            }
            return PKStroke(
                ink: PKInk(.pen, color: .black),
                path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSinceReferenceDate: Double(index)))
            )
        })
    }
}

@MainActor
@Suite(.serialized)
struct EditorSupportTests {
    @Test func livePreviewRendersAtTheProjectorsSize() async throws {
        let app = try await ToolFixtures.app()
        let preview = LivePreview(renderer: app.library.renderer)
        #expect(preview.rendered == nil)
        await preview.render(.text(TextSpec(string: "Hi")))
        #expect(preview.rendered?.projected.width == Frame.width)
        #expect(preview.rendered?.projected.height == Frame.height)
        #expect(!preview.failed)
    }

    @Test func pixelColourSurvivesARoundTripThroughSwiftUI() {
        let colour = PixelColor(red: 255, green: 128, blue: 0)
        let resolved = colour.color.resolve(in: .init())
        #expect(PixelColor(resolved) == colour)
    }
}

@Suite struct ToolArrangementTests {
    @Test func aNarrowRegularScreenStacksInsteadOfShrinkingThePreview() {
        // iPad mini beside the sidebar: about 440 points in portrait, 820 in landscape.
        #expect(ToolArrangement(width: 440, largeText: false) == .stacked)
        #expect(ToolArrangement(width: 820, largeText: false) == .sideBySide)
        #expect(ToolArrangement(width: 390, largeText: false) == .stacked)
        #expect(ToolArrangement(width: 639, largeText: false) == .stacked)
        #expect(ToolArrangement(width: 640, largeText: false) == .sideBySide)
    }

    @Test func theLargestTextSizesAlwaysGetOneColumn() {
        #expect(ToolArrangement(width: 1200, largeText: true) == .oneColumn)
        #expect(ToolArrangement(width: 390, largeText: true) == .oneColumn)
    }

    @Test func sideBySideLeavesThePreviewAtLeastItsMinimum() {
        for width in stride(from: 640.0, through: 1400, by: 20) {
            let controls = ToolArrangement.controlsWidth(in: width)
            #expect(controls >= ToolArrangement.minimumControlsWidth && controls <= 440)
            #expect(width - controls >= ToolArrangement.minimumPreviewWidth)
        }
    }

    @Test func aStackedPreviewGrowsWithTheScreenWithinLimits() {
        #expect(ToolArrangement.stackedPreviewHeight(in: 500) == 220)
        #expect(ToolArrangement.stackedPreviewHeight(in: 1000) == 340)
        #expect(ToolArrangement.stackedPreviewHeight(in: 2000) == 380)
    }
}
