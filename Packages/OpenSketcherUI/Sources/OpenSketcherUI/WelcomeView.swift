import SwiftUI

/// The short first-run welcome (SPEC §3.4). No permissions are asked for here.
struct WelcomeView: View {
    let done: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "videoprojector")
                    .font(.system(.largeTitle, weight: .semibold))
                    .imageScale(.large)
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
                Text(tr("Welcome to Open Sketcher"))
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 20) {
                    point("photo.badge.plus", tr("Bring in a picture, type some words or make a drawing."))
                    point("paperplane", tr("Send it to your smART Sketcher 2.0 projector to trace."))
                    point("lock", tr("Everything stays on this device. No account, no tracking."))
                }
                Text(tr("Open Sketcher is an independent project. It is not affiliated with or endorsed by the maker of the smART Sketcher."))
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
                    .multilineTextAlignment(.center)
                Button(action: done) {
                    Text(tr("Get Started")).frame(maxWidth: .infinity)
                }
                .primaryButton()
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(32)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .interactiveDismissDisabled()
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Palette.accent)
        }
        .font(.body)
    }
}
