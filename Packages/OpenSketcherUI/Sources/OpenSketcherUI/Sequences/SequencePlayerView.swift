import OpenSketcherCore
import SwiftUI

/// The step player (SPEC §3.5): big Back, Next and Restart controls and a step
/// counter. Each step is a full send, so it takes a few seconds.
struct SequencePlayerView: View {
    let app: AppModel
    @State private var model: SequencePlayerModel
    @Environment(\.dynamicTypeSize) private var typeSize

    init(app: AppModel, sequence: StepSequence) {
        self.app = app
        _model = State(initialValue: SequencePlayerModel(app: app, sequence: sequence))
    }

    var body: some View {
        if model.isAvailable {
            content
        }
    }

    private var content: some View {
        Group {
            if model.isEmpty {
                ContentUnavailableView(
                    tr("No Steps"), systemImage: "list.number",
                    description: Text(tr("Add some steps to this sequence first."))
                )
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        Text(model.stepText)
                            .font(.title2.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        ProjectedPreview(
                            preview: model.preview, description: model.player.currentItem?.name ?? ""
                        )
                        .frame(maxHeight: typeSize.isAccessibilitySize ? 240 : 420)
                        if let item = model.player.currentItem {
                            Text(item.name).foregroundStyle(.secondary)
                        }
                        status
                        controls
                    }
                    .padding()
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    SendBar(
                        app: app,
                        title: model.isCurrentStepSent ? tr("Send This Step Again") : tr("Send This Step"),
                        isDisabled: model.isBusy
                    ) { await model.sendCurrent() }
                }
            }
        }
        .navigationTitle(model.name)
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await model.load() }
    }

    private var status: some View {
        Group {
            if model.isCurrentStepSent {
                Label(tr("On the projector"), systemImage: "checkmark.circle.fill")
            } else {
                Label(tr("Not sent yet"), systemImage: "circle.dashed")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    private var controls: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(spacing: 12) {
            layout {
                Button { Task { await model.back() } } label: {
                    Label(tr("Back"), systemImage: "chevron.backward")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(!model.canGoBack)
                .keyboardShortcut(.leftArrow, modifiers: [])
                .accessibilityHint(tr("Shows the previous step and sends it to the projector."))
                Button { Task { await model.next() } } label: {
                    Label(tr("Next"), systemImage: "chevron.forward")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canGoNext)
                .keyboardShortcut(.rightArrow, modifiers: [])
                .accessibilityHint(tr("Shows the next step and sends it to the projector."))
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            Button { Task { await model.restart() } } label: {
                Label(tr("Restart"), systemImage: "arrow.counterclockwise")
                    .frame(minHeight: 44)
            }
            .disabled(!model.canRestart)
            .accessibilityHint(tr("Goes back to the first step and sends it to the projector."))
        }
    }
}
