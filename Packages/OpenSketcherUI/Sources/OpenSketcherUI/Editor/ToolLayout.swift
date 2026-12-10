import SwiftUI

/// The shared shape of the Editor, Text tool and Drawing screens: a preview that
/// stays in view and a form of controls. Side by side when there is room; stacked on
/// a phone; and one scrolling column at the largest text sizes, where a pinned
/// preview would leave no room for the controls (SPEC §3.6).
struct ToolLayout<Preview: View, Controls: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var preview: Preview
    /// Form sections.
    @ViewBuilder var controls: Controls

    var body: some View {
        if typeSize.isAccessibilitySize {
            Form {
                Section { preview.frame(maxWidth: .infinity) }
                controls
            }
            .formStyle(.grouped)
        } else if sizeClass == .regular {
            HStack(spacing: 0) {
                preview
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Form { controls }
                    .formStyle(.grouped)
                    .frame(minWidth: 320, idealWidth: 380, maxWidth: 440)
            }
        } else {
            Form { controls }
                .formStyle(.grouped)
                .safeAreaInset(edge: .top, spacing: 0) {
                    preview
                        .frame(maxHeight: 220)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(.bar)
                }
        }
    }
}

/// A slider row with a visible title and value, read as one adjustable control.
struct LabelledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 0.05
    /// How the value is shown and spoken.
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(title)
                    Spacer()
                    Text(format(value)).foregroundStyle(Palette.secondaryText).monospacedDigit()
                }
                VStack(alignment: .leading) {
                    Text(title)
                    Text(format(value)).foregroundStyle(Palette.secondaryText).monospacedDigit()
                }
            }
            .accessibilityHidden(true)
            Slider(value: $value, in: range, step: step)
                .accessibilityLabel(title)
                .accessibilityValue(format(value))
        }
    }
}

func percentText(_ value: Double) -> String {
    value.formatted(.percent.precision(.fractionLength(0)))
}

func signedPercentText(_ value: Double) -> String {
    value.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)))
}
