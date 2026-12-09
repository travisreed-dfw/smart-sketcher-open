import SwiftUI

#if canImport(UIKit)
    import UIKit

    typealias PlatformViewController = UIViewController
    typealias PlatformHostingController = UIHostingController
#else
    import AppKit

    typealias PlatformViewController = NSViewController
    typealias PlatformHostingController = NSHostingController
#endif

/// Principal class of the Share extension on iOS, iPadOS and macOS. Shows the
/// status view, runs the ingest, then hands control back to the host app.
final class ShareViewController: PlatformViewController {
    private let model = ShareStatusModel()

    #if os(macOS)
        override func loadView() {
            view = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 200))
        }
    #endif

    override func viewDidLoad() {
        super.viewDidLoad()

        let host = PlatformHostingController(rootView: ShareStatusView(model: model))
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        #if canImport(UIKit)
            host.view.backgroundColor = .clear
            host.didMove(toParent: self)
        #endif

        Task { await ingestAndFinish() }
    }

    private func ingestAndFinish() async {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        let outcome = await ShareIngestor.ingest(providers)
        model.outcome = outcome

        // Long enough to read, short enough not to be in the way.
        if case .added = outcome {
            try? await Task.sleep(for: .seconds(1))
            extensionContext?.completeRequest(returningItems: nil)
        } else {
            try? await Task.sleep(for: .seconds(2.5))
            extensionContext?.cancelRequest(withError: CocoaError(.fileReadUnknown))
        }
    }
}
