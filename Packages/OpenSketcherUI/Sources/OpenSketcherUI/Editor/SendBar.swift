import OpenSketcherCore
import SwiftUI

/// The primary "Send to Projector" button, which becomes determinate progress with
/// Cancel while a transfer runs (SPEC §3.2). Every tool screen uses this one bar.
struct SendBar: View {
    let app: AppModel
    var title = tr("Send to Projector")
    var isDisabled = false
    let action: () async -> Void

    private var progress: Double? { app.projector.sendProgress }

    var body: some View {
        Group {
            if let progress {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { progressView(progress); cancelButton }
                    VStack(spacing: 8) { progressView(progress); cancelButton }
                }
            } else {
                Button {
                    Task { await action() }
                } label: {
                    Label(title, systemImage: "paperplane.fill")
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(isDisabled)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func progressView(_ progress: Double) -> some View {
        ProgressView(value: progress) {
            Text(tr("Sending…"))
        } currentValueLabel: {
            Text(percentText(progress)).monospacedDigit()
        }
        .accessibilityLabel(tr("Sending to projector"))
        .accessibilityValue(percentText(progress))
    }

    private var cancelButton: some View {
        Button(tr("Cancel"), role: .cancel) { app.projector.cancelSend() }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityLabel(tr("Cancel sending"))
    }
}

/// An edited item as a PNG for the share sheet (SPEC §3.4 Export).
struct ExportedPNG: Transferable {
    let name: String
    let make: @Sendable () async throws -> Data

    @MainActor
    init(app: AppModel, item: Item) {
        name = item.name
        let id = item.id
        make = { @MainActor in
            guard let item = app.library.item(id: id) else { throw RenderError.missingContent }
            return try await app.library.renderer.exportPNG(item)
        }
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.make() }
            .suggestedFileName { $0.name + ".png" }
    }
}
