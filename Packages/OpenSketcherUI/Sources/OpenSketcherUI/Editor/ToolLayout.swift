import SwiftUI

/// The shared shape of the Editor, Text tool and Drawing screens: a preview that
/// stays in view and a form of controls. Side by side when there is room; stacked
/// when there is not; and one scrolling column at the largest text sizes, where a
/// pinned preview would leave no room for the controls (SPEC §3.6).
struct ToolLayout<Preview: View, Controls: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var preview: Preview
    /// Form sections.
    @ViewBuilder var controls: Controls

    var body: some View {
        GeometryReader { proxy in
            switch ToolArrangement(width: proxy.size.width, largeText: typeSize.isAccessibilitySize) {
            case .oneColumn:
                Form {
                    Section { preview.frame(maxWidth: .infinity) }
                    controls
                }
                .formStyle(.grouped)
            case .sideBySide:
                HStack(spacing: 0) {
                    preview
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Form { controls }
                        .formStyle(.grouped)
                        .frame(width: ToolArrangement.controlsWidth(in: proxy.size.width))
                }
            case .stacked:
                Form { controls }
                    .formStyle(.grouped)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        preview
                            .frame(maxHeight: ToolArrangement.stackedPreviewHeight(in: proxy.size.height))
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(.bar)
                    }
            }
        }
    }
}

/// How a tool screen is arranged, decided by the room it actually has. The size
/// class is not enough: an iPad mini in portrait, beside the sidebar, is "regular"
/// yet too narrow for a preview and controls side by side (found on hardware, where
/// the preview shrank to a thumbnail).
enum ToolArrangement: Equatable {
    case oneColumn, sideBySide, stacked

    /// The narrowest the controls and the preview may each be when side by side.
    static let minimumControlsWidth = 320.0
    static let minimumPreviewWidth = 320.0

    init(width: Double, largeText: Bool) {
        if largeText {
            self = .oneColumn
        } else if width >= Self.minimumControlsWidth + Self.minimumPreviewWidth {
            self = .sideBySide
        } else {
            self = .stacked
        }
    }

    /// Side by side, the controls take 45% of the width, within sensible limits.
    static func controlsWidth(in width: Double) -> Double {
        min(max(width * 0.45, minimumControlsWidth), 440)
    }

    /// Stacked, the preview takes about a third of the height: at least what a phone
    /// had before, more on a tall screen.
    static func stackedPreviewHeight(in height: Double) -> Double {
        min(max(height * 0.34, 220), 380)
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
