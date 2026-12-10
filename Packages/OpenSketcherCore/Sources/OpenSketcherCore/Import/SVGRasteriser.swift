import CoreGraphics
import Foundation
import WebKit

/// Draws an SVG once, at import, into a PNG (SPEC §3.4). After that the picture is an
/// ordinary image. The file is untrusted: it is size-capped, must be well-formed XML
/// with no entity declarations, and whichever engine draws it runs no scripts and
/// fetches nothing.
///
/// Two engines, because the spec's preferred one cannot run everywhere:
///
/// - **WebKit** (iPhone, iPad): an offscreen web view, locked down — the SVG is shown
///   through an `<img>` element (where WebKit runs no scripts and loads no external
///   resources), JavaScript is off, a content rule list blocks every load that is not
///   inline `data:`, a Content-Security-Policy says the same, any navigation away is
///   cancelled and nothing is persisted.
/// - **AppKit** (Mac): `NSImage`'s built-in SVG support, drawn in this process. Used
///   because inside the Mac App Sandbox WebKit's content process only starts when the
///   app holds the `network.client` entitlement, which this app must not have
///   (SPEC §5). AppKit's SVG reader has no script engine and makes no requests.
@MainActor
public enum SVGRasteriser {
    public enum Engine: Sendable {
        case webKit
        #if canImport(AppKit) && !targetEnvironment(macCatalyst)
        case appKit
        #endif

        /// The engine that works in the shipped app on this platform.
        public static var platformDefault: Engine {
            #if canImport(AppKit) && !targetEnvironment(macCatalyst)
            .appKit
            #else
            .webKit
            #endif
        }
    }

    public nonisolated static let maxByteCount = 5 * 1024 * 1024
    static let timeout = Duration.seconds(15)

    /// PNG data of the SVG on a white background, `maxDimension` pixels on the long
    /// side at most. Throws `ImportError`.
    public static func rasterise(
        _ data: Data, maxDimension: Int = ImageImporter.maxStoredDimension, engine: Engine = .platformDefault
    ) async throws -> Data {
        guard data.count <= maxByteCount else { throw ImportError.svgTooLarge }
        let natural = try SVGDocument.naturalSize(of: data)
        let fit = Double(maxDimension) / max(natural.width, natural.height)
        let pixelSize = CGSize(
            width: max(1, (natural.width * fit).rounded()), height: max(1, (natural.height * fit).rounded())
        )
        switch engine {
        case .webKit:
            return try await drawWithWebKit(data, pixelSize: pixelSize)
        #if canImport(AppKit) && !targetEnvironment(macCatalyst)
        case .appKit:
            return try await drawWithAppKit(data, pixelSize: pixelSize)
        #endif
        }
    }

    // MARK: AppKit

    #if canImport(AppKit) && !targetEnvironment(macCatalyst)
    @concurrent
    private nonisolated static func drawWithAppKit(_ data: Data, pixelSize: CGSize) async throws -> Data {
        guard let image = NSImage(data: data) else { throw ImportError.svgInvalid }
        let (width, height) = (Int(pixelSize.width), Int(pixelSize.height))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw ImportError.svgRenderFailed }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(bounds)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: bounds)
        NSGraphicsContext.restoreGraphicsState()
        guard let drawn = context.makeImage(), let png = ImageImporter.pngData(drawn) else {
            throw ImportError.svgRenderFailed
        }
        return png
    }
    #endif

    // MARK: WebKit

    private static func drawWithWebKit(_ data: Data, pixelSize: CGSize) async throws -> Data {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.suppressesIncrementalRendering = true
        configuration.userContentController.add(try await blockEverythingRemote())

        // The view is sized in points; the snapshot comes back in device pixels.
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let scale = displayScale(of: webView)
        let viewSize = CGSize(width: max(1, pixelSize.width / scale), height: max(1, pixelSize.height / scale))
        webView.frame = CGRect(origin: .zero, size: viewSize)
        let loader = Loader()
        webView.navigationDelegate = loader
        try await loader.load(page(for: data, size: viewSize), in: webView, timeout: timeout)

        let snapshot = WKSnapshotConfiguration()
        snapshot.rect = CGRect(origin: .zero, size: viewSize)
        let image: CGImage?
        do {
            #if canImport(UIKit)
            image = try await webView.takeSnapshot(configuration: snapshot).cgImage
            #else
            image = try await webView.takeSnapshot(configuration: snapshot)
                .cgImage(forProposedRect: nil, context: nil, hints: nil)
            #endif
        } catch {
            throw ImportError.svgRenderFailed
        }
        guard let image, let png = ImageImporter.pngData(image) else { throw ImportError.svgRenderFailed }
        return png
    }

    private static func displayScale(of webView: WKWebView) -> CGFloat {
        #if canImport(UIKit)
        max(1, webView.traitCollection.displayScale)
        #else
        max(1, NSScreen.main?.backingScaleFactor ?? 1)
        #endif
    }

    static func page(for svg: Data, size: CGSize) -> String {
        """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
        <meta name="viewport" content="width=\(Int(size.width)), initial-scale=1">
        <style>html,body{margin:0;padding:0;background:#fff;overflow:hidden}
        img{display:block;width:\(size.width)px;height:\(size.height)px}</style></head>
        <body><img src="data:image/svg+xml;base64,\(svg.base64EncodedString())"></body></html>
        """
    }

    // MARK: WebKit content blocking

    static let ruleListIdentifier = "OpenSketcher.svg-block-remote.v1"
    /// Block everything, then let only inline data and the blank page itself through.
    static let rules = """
    [{"trigger":{"url-filter":".*"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^data:"},"action":{"type":"ignore-previous-rules"}},
     {"trigger":{"url-filter":"^about:"},"action":{"type":"ignore-previous-rules"}}]
    """
    private static var compiledRules: WKContentRuleList?

    private static func blockEverythingRemote() async throws -> WKContentRuleList {
        if let compiledRules { return compiledRules }
        do {
            guard let list = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: ruleListIdentifier, encodedContentRuleList: rules
            ) else { throw ImportError.svgRenderFailed }
            compiledRules = list
            return list
        } catch {
            // Without the block list the SVG is not drawn at all.
            throw ImportError.svgRenderFailed
        }
    }

    // MARK: WebKit loading

    /// Waits for the page to finish loading, refusing every other navigation.
    private final class Loader: NSObject, WKNavigationDelegate {
        private var continuation: CheckedContinuation<Void, any Error>?
        private var started = false

        func load(_ html: String, in webView: WKWebView, timeout: Duration) async throws {
            let watchdog = Task { [weak self] in
                try await Task.sleep(for: timeout)
                self?.finish(.failure(ImportError.svgRenderFailed))
            }
            defer { watchdog.cancel() }
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                webView.loadHTMLString(html, baseURL: nil)
            }
        }

        private func finish(_ result: Result<Void, any Error>) {
            continuation?.resume(with: result)
            continuation = nil
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            // Only the first load (our own page) is allowed.
            defer { started = true }
            return started ? .cancel : .allow
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            finish(.success(()))
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            finish(.failure(ImportError.svgRenderFailed))
        }

        func webView(
            _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
        ) {
            finish(.failure(ImportError.svgRenderFailed))
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            finish(.failure(ImportError.svgRenderFailed))
        }
    }
}
