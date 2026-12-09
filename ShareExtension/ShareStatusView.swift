import Observation
import SwiftUI

@MainActor
@Observable
final class ShareStatusModel {
    var outcome: ShareIngestor.Outcome?
}

/// The extension's whole interface: a brief confirmation, or a plain reason
/// when nothing could be added.
struct ShareStatusView: View {
    let model: ShareStatusModel

    var body: some View {
        VStack(spacing: 12) {
            switch model.outcome {
            case nil:
                ProgressView()
                Text("Adding to Open Sketcher…")
            case .added:
                Image(systemName: "checkmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.green)
                    .accessibilityHidden(true)
                Text("Added to Open Sketcher")
            case .tooLarge:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("This image is too large to add.")
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("This image couldn’t be added.")
            }
        }
        .font(.headline)
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(minWidth: 260, minHeight: 140)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
