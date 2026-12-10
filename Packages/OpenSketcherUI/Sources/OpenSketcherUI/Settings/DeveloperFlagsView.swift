import OpenSketcherCore
import SwiftUI

/// The hidden Developer screen (SPEC §11.3): switch any feature off on this device.
/// Only reachable in builds whose configuration allows runtime overrides.
struct DeveloperFlagsView: View {
    let flags: FeatureFlags

    var body: some View {
        Form {
            if let forcing = flags.forcing {
                Section {
                    Label(
                        forcing == .allOn ? tr("Every flag is forced on by the environment.")
                            : tr("Every flag is forced off by the environment."),
                        systemImage: "lock"
                    )
                }
            }
            Section {
                ForEach(FeatureFlag.allCases) { flag in
                    Toggle(isOn: binding(for: flag)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: flag.rawValue).font(.body.monospaced())
                            Text(verbatim: detail(for: flag)).font(.caption).foregroundStyle(Palette.secondaryText)
                        }
                    }
                    .disabled(flags.forcing != nil)
                }
            } footer: {
                Text(tr("Changes apply to this device only and are not available in App Store builds.")).footnoteStyle()
            }
            Section {
                Button(tr("Reset All to Defaults"), role: .destructive) { flags.clearAllOverrides() }
                    .disabled(flags.forcing != nil)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(tr("Feature Flags"))
    }

    private func binding(for flag: FeatureFlag) -> Binding<Bool> {
        Binding(get: { flags.isEnabled(flag) }, set: { flags.setOverride($0, for: flag) })
    }

    private func detail(for flag: FeatureFlag) -> String {
        var parts = [flag.summary]
        if flags.override(for: flag) != nil { parts.append("overridden") }
        if let parent = flag.requires { parts.append("needs \(parent.rawValue)") }
        return parts.joined(separator: " · ")
    }
}
