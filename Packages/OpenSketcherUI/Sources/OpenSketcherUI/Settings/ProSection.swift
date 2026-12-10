import OpenSketcherCore
import SwiftUI

/// The Pro card (SPEC §7). Quiet by design: it states what Pro is, never nags, and
/// with the `proPurchase` flag off a free user sees no trace of it.
struct ProSection: View {
    let app: AppModel

    private var entitlements: Entitlements { app.entitlements }

    var body: some View {
        if entitlements.isPro {
            Section(tr("Pro")) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Open Sketcher Pro")).font(.headline)
                        Text(entitlements.isFamilyShared
                            ? tr("Shared with you by a family member")
                            : tr("Thank you for supporting the app."))
                            .font(.subheadline)
                            .foregroundStyle(Palette.secondaryText)
                    }
                } icon: {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.accent)
                }
                .accessibilityElement(children: .combine)
            }
        } else if app.pro.showsProOffer {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Open Sketcher Pro")).font(.headline)
                    Text(tr("A one-time purchase that adds dark mode, a choice of app icons and a Pro badge. Everything that sends pictures to your projector is free, and always will be."))
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondaryText)
                    Label(tr("Includes Family Sharing"), systemImage: "person.2")
                        .font(.subheadline)
                }
                .accessibilityElement(children: .combine)

                if entitlements.isPurchasePending {
                    Label(tr("Waiting for approval"), systemImage: "hourglass")
                } else {
                    Button {
                        Task { await entitlements.purchase() }
                    } label: {
                        HStack {
                            Text(entitlements.displayPrice.map { tr("Get Pro for %@", "\($0)") } ?? tr("Get Pro"))
                            if entitlements.activity == .purchasing {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(entitlements.activity != .idle)
                }
                Button {
                    Task { await entitlements.restore() }
                } label: {
                    HStack {
                        Text(tr("Restore Purchases"))
                        if entitlements.activity == .restoring {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(entitlements.activity != .idle)

                if let error = entitlements.lastError {
                    Label(UserMessage.text(for: error), systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondaryText)
                }
            } header: {
                Text(tr("Pro"))
            }
        }
    }
}
