import CoreGraphics
import Foundation
import ImageIO
import Network
import os
import SketcherKit
import Testing
@testable import OpenSketcherCore

enum TestSVG {
    /// Red square on the left, a black ring on the right, 2:1.
    static let shapes = Data("""
    <?xml version="1.0" encoding="UTF-8"?>
    <svg xmlns="http://www.w3.org/2000/svg" width="200" height="100" viewBox="0 0 200 100">
      <rect x="0" y="0" width="100" height="100" fill="#ff0000"/>
      <circle cx="150" cy="50" r="40" fill="none" stroke="black" stroke-width="6"/>
    </svg>
    """.utf8)
}

@Suite struct SVGDocumentTests {
    private func size(_ root: String) throws -> CGSize {
        try SVGDocument.naturalSize(of: Data("\(root)<g/></svg>".utf8))
    }

    @Test func readsWidthAndHeight() throws {
        #expect(try size(#"<svg width="200" height="100">"#) == CGSize(width: 200, height: 100))
        #expect(try size(#"<svg width="2in" height="96px">"#) == CGSize(width: 192, height: 96))
    }

    @Test func fallsBackToTheViewBox() throws {
        #expect(try size(#"<svg viewBox="0 0 30 40">"#) == CGSize(width: 30, height: 40))
        #expect(try size(#"<svg width="100%" height="100%" viewBox="0,0,30,40">"#) == CGSize(width: 30, height: 40))
        #expect(try size(#"<svg width="60" viewBox="0 0 30 40">"#) == CGSize(width: 60, height: 80))
        #expect(try size(#"<svg height="20" viewBox="0 0 30 40">"#) == CGSize(width: 15, height: 20))
    }

    @Test func usesADefaultWhenNoSizeIsDeclared() throws {
        #expect(try size("<svg>") == SVGDocument.fallbackSize)
        #expect(try size(#"<svg width="-5" height="abc" viewBox="0 0 0 0">"#) == SVGDocument.fallbackSize)
    }

    @Test func acceptsANamespacePrefixedRoot() throws {
        let data = Data(#"<s:svg xmlns:s="http://www.w3.org/2000/svg" width="10" height="20"></s:svg>"#.utf8)
        #expect(try SVGDocument.naturalSize(of: data) == CGSize(width: 10, height: 20))
    }

    @Test func refusesNonSVGAndMalformedXML() {
        #expect(throws: ImportError.svgInvalid) { try SVGDocument.naturalSize(of: Data("<html><svg/></html>".utf8)) }
        #expect(throws: ImportError.svgInvalid) { try SVGDocument.naturalSize(of: Data("not xml <svg".utf8)) }
    }

    @Test func refusesEntityDeclarations() {
        let bomb = #"<!DOCTYPE svg [<!ENTITY a "aaaaaaaaaa"><!ENTITY b "&a;&a;&a;&a;">]><svg width="10" height="10"><text>&b;</text></svg>"#
        #expect(throws: ImportError.svgInvalid) { try SVGDocument.naturalSize(of: Data(bomb.utf8)) }
    }
}

/// Every engine this platform has is held to the same behaviour. These drive the real
/// thing: an offscreen WebKit view, and on the Mac also AppKit's SVG reader.
@MainActor
@Suite struct SVGRasteriserTests {
    #if canImport(AppKit) && !targetEnvironment(macCatalyst)
    nonisolated static let engines: [SVGRasteriser.Engine] = [.webKit, .appKit]
    #else
    nonisolated static let engines: [SVGRasteriser.Engine] = [.webKit]
    #endif

    @Test func theDefaultEngineIsTheOneThatWorksInTheShippedApp() {
        #if canImport(AppKit) && !targetEnvironment(macCatalyst)
        // WebKit cannot start inside the Mac App Sandbox without the network entitlement.
        #expect(SVGRasteriser.Engine.platformDefault == .appKit)
        #else
        #expect(SVGRasteriser.Engine.platformDefault == .webKit)
        #endif
    }

    private func pixels(_ png: Data) throws -> PixelBuffer {
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return try #require(PixelBuffer(cgImage: image))
    }

    @Test(arguments: engines)
    func drawsTheSVGAtTheStoredSizeOnWhite(_ engine: SVGRasteriser.Engine) async throws {
        let image = try pixels(try await SVGRasteriser.rasterise(TestSVG.shapes, engine: engine))
        #expect(Double(image.width) / Double(image.height) == 2)
        #expect(image.width <= ImageImporter.maxStoredDimension && image.width >= ImageImporter.maxStoredDimension / 2)
        #expect(image.color(x: image.width / 4, y: image.height / 2).isClose(to: TestImages.red))
        // Transparent areas come out white; the ring is black.
        #expect(image.color(x: image.width * 3 / 4, y: image.height / 2).isClose(to: .white))
        #expect(image.color(x: image.width * 19 / 20, y: image.height / 2).isClose(to: .black, tolerance: 40))
    }

    @Test(arguments: engines)
    func respectsASmallerLimit(_ engine: SVGRasteriser.Engine) async throws {
        let image = try pixels(try await SVGRasteriser.rasterise(TestSVG.shapes, maxDimension: 400, engine: engine))
        #expect(image.width <= 400 && image.height <= 200)
    }

    @Test(arguments: engines)
    func scriptsInTheFileDoNotRun(_ engine: SVGRasteriser.Engine) async throws {
        // If either script ran, the green square would turn red.
        let svg = Data("""
        <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"
             onload="document.getElementById('r').setAttribute('fill', '#ff0000')">
          <rect id="r" width="100" height="100" fill="#00ff00"/>
          <script>document.getElementById('r').setAttribute('fill', '#ff0000')</script>
        </svg>
        """.utf8)
        let image = try pixels(try await SVGRasteriser.rasterise(svg, maxDimension: 200, engine: engine))
        #expect(image.color(x: image.width / 2, y: image.height / 2).isClose(to: TestImages.green))
    }

    @Test(arguments: engines)
    func externalReferencesAreNeverFetched(_ engine: SVGRasteriser.Engine) async throws {
        // A local listener stands in for "the internet": nothing may connect to it.
        let listener = try NWListener(using: .tcp, on: .any)
        let connections = ConnectionCounter()
        listener.newConnectionHandler = { connection in
            connections.increment()
            connection.cancel()
        }
        let ready = AsyncStream<Void> { continuation in
            listener.stateUpdateHandler = { state in
                if case .ready = state { continuation.yield() }
            }
        }
        listener.start(queue: .global())
        for await _ in ready { break }
        defer { listener.cancel() }
        let port = try #require(listener.port?.rawValue)

        let base = "http://127.0.0.1:\(port)"
        let svg = Data("""
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="100" height="100">
          <style>@import url("\(base)/style.css"); rect { fill: url("\(base)/paint.svg#p") #00ff00; }</style>
          <rect width="100" height="100" fill="#00ff00"/>
          <image href="\(base)/a.png" width="50" height="50"/>
          <image xlink:href="\(base)/b.png" width="50" height="50"/>
          <use href="\(base)/c.svg#shape"/>
        </svg>
        """.utf8)
        let image = try pixels(try await SVGRasteriser.rasterise(svg, maxDimension: 200, engine: engine))
        try await Task.sleep(for: .milliseconds(300))
        #expect(connections.count == 0)
        // The local parts of the picture are still drawn.
        #expect(image.color(x: image.width * 3 / 4, y: image.height * 3 / 4).isClose(to: TestImages.green))
    }

    @Test(arguments: engines)
    func refusesOversizedAndInvalidFiles(_ engine: SVGRasteriser.Engine) async {
        await #expect(throws: ImportError.svgTooLarge) {
            _ = try await SVGRasteriser.rasterise(Data(count: SVGRasteriser.maxByteCount + 1), engine: engine)
        }
        await #expect(throws: ImportError.svgInvalid) {
            _ = try await SVGRasteriser.rasterise(Data("<svg".utf8), engine: engine)
        }
        await #expect(throws: ImportError.svgInvalid) {
            _ = try await SVGRasteriser.rasterise(Data("<html><body><svg/></body></html>".utf8), engine: engine)
        }
    }

    @Test func blocksEverythingExceptInlineData() throws {
        let rules = try #require(
            try JSONSerialization.jsonObject(with: Data(SVGRasteriser.rules.utf8)) as? [[String: [String: String]]]
        )
        #expect(rules.first?["trigger"]?["url-filter"] == ".*")
        #expect(rules.first?["action"]?["type"] == "block")
        let exceptions = rules.dropFirst().compactMap { $0["trigger"]?["url-filter"] }
        #expect(exceptions == ["^data:", "^about:"])
        #expect(SVGRasteriser.page(for: Data("<svg/>".utf8), size: CGSize(width: 10, height: 10)).contains("default-src 'none'"))
    }

    @Test(arguments: engines)
    func goldenFrame(_ engine: SVGRasteriser.Engine) async throws {
        // One reference for every engine: they must agree on what is projected.
        let png = try await SVGRasteriser.rasterise(TestSVG.shapes, engine: engine)
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        try Golden.expect(RenderPipeline.render(.image(image)).frame, matches: "svg-shapes", tolerance: 0.03)
    }
}

final class ConnectionCounter: Sendable {
    private let value = OSAllocatedUnfairLock(initialState: 0)
    var count: Int { value.withLock { $0 } }
    func increment() { value.withLock { $0 += 1 } }
}
