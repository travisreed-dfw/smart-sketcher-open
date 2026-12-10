import Foundation
import SketcherKit
import Testing
@testable import OpenSketcherCore

/// Golden frames (SPEC §11.2): the pipeline's output for fixed inputs, compared with
/// reference frames stored in `Fixtures/` as raw RGB565, exactly as they would be sent.
///
/// To approve a deliberate change, re-record and review the diff:
/// `OPEN_SKETCHER_RECORD_GOLDENS=1 swift test --filter Golden`
enum Golden {
    static let isRecording = ProcessInfo.processInfo.environment["OPEN_SKETCHER_RECORD_GOLDENS"] == "1"
    private static let sourceFixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("Fixtures", isDirectory: true)

    /// - Parameter tolerance: the fraction of pixels allowed to differ noticeably.
    ///   Zero for inputs that never touch a system rasteriser; a little for those
    ///   drawn by Core Graphics, PencilKit or WebKit, whose antialiasing may shift
    ///   between OS releases.
    static func expect(
        _ frame: Frame, matches name: String, tolerance: Double = 0,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let fileName = "\(name).rgb565"
        if isRecording {
            try FileManager.default.createDirectory(at: sourceFixtures, withIntermediateDirectories: true)
            try Data(frame.bytes).write(to: sourceFixtures.appendingPathComponent(fileName))
            return
        }
        let url = try #require(
            Bundle.module.url(forResource: name, withExtension: "rgb565", subdirectory: "Fixtures"),
            "No golden frame named \(fileName); record it first.", sourceLocation: sourceLocation
        )
        let reference = try #require(Frame(rgb565: [UInt8](try Data(contentsOf: url))), sourceLocation: sourceLocation)
        let difference = fractionDiffering(frame, reference)
        if difference > tolerance {
            let actual = FileManager.default.temporaryDirectory.appendingPathComponent("golden-actual-\(name).png")
            try? TestImages.encoded(RenderPipeline.image(of: frame)).write(to: actual)
            Issue.record(
                "\(name): \(difference * 100)% of pixels differ from the golden frame (allowed \(tolerance * 100)%). Actual output: \(actual.path)",
                sourceLocation: sourceLocation
            )
        }
    }

    /// The share of pixels whose colour is visibly different (not just a rounding step).
    static func fractionDiffering(_ first: Frame, _ second: Frame) -> Double {
        var differing = 0
        for y in 0..<Frame.height {
            for x in 0..<Frame.width where !first.color(x: x, y: y).isClose(to: second.color(x: x, y: y), tolerance: 16) {
                differing += 1
            }
        }
        return Double(differing) / Double(Frame.width * Frame.height)
    }
}

@Suite struct GoldenFrameTests {
    /// Core Graphics resamples the photo; allow a sliver of drift.
    private let resampled = 0.005
    /// PencilKit and WebKit draw these; allow a little more.
    private let systemDrawn = 0.03

    private var lineArt: RenderSource {
        // Canvas-sized, so it is copied 1:1 and never resampled: an exact golden.
        .image(TestImages.image(width: Frame.width * 4, height: Frame.height * 4) { x, y in
            let ring = abs(Int((Double((x - 320) * (x - 320) + (y - 256) * (y - 256))).squareRoot()) - 180) < 1
            let grid = x % 80 == 40 || y % 64 == 32
            let diagonal = abs(x - y * 5 / 4) < 1
            return ring || grid || diagonal ? .black : .white
        })
    }

    @Test func lineArtIsExact() throws {
        try Golden.expect(RenderPipeline.render(lineArt).frame, matches: "line-art")
    }

    @Test func lineArtThickenedAndInverted() throws {
        var recipe = EditRecipe()
        recipe.lineThickness = 2
        recipe.invert = true
        try Golden.expect(RenderPipeline.render(lineArt, recipe: recipe).frame, matches: "line-art-thick-inverted")
    }

    @Test func photoFitted() throws {
        let frame = try RenderPipeline.render(.image(TestImages.photo())).frame
        try Golden.expect(frame, matches: "photo-fit", tolerance: resampled)
    }

    @Test func photoEdited() throws {
        var recipe = EditRecipe(fit: .fill)
        recipe.rotateClockwise()
        recipe.flipHorizontally()
        recipe.zoom = 1.5
        recipe.panX = 0.1
        recipe.brightness = 0.1
        recipe.contrast = 0.4
        let frame = try RenderPipeline.render(.image(TestImages.photo()), recipe: recipe).frame
        try Golden.expect(frame, matches: "photo-edited", tolerance: resampled)
    }

    @Test func photoTraced() throws {
        var recipe = EditRecipe()
        recipe.trace = true
        let frame = try RenderPipeline.render(.image(TestImages.photo()), recipe: recipe).frame
        try Golden.expect(frame, matches: "photo-traced", tolerance: systemDrawn)
    }

    @Test func drawing() async throws {
        let frame = try await gatedFrame(.drawing(TestDrawings.house()))
        try Golden.expect(frame, matches: "drawing-house", tolerance: systemDrawn)
    }

    @Test func goldenComparisonNoticesARealChange() throws {
        let frame = try RenderPipeline.render(lineArt).frame
        var recipe = EditRecipe()
        recipe.flipHorizontal = true
        let flipped = try RenderPipeline.render(lineArt, recipe: recipe).frame
        #expect(Golden.fractionDiffering(frame, frame) == 0)
        #expect(Golden.fractionDiffering(frame, flipped) > 0.03)
    }
}
