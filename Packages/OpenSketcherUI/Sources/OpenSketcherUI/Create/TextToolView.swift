import OpenSketcherCore
import SwiftUI

/// The Text tool (SPEC §3.5): type a name or a short phrase and project it. This is
/// also the route to making something without drawing (SPEC §3.6).
struct TextToolView: View {
    let app: AppModel
    @State private var model: TextToolModel
    @FocusState private var isTyping: Bool

    init(app: AppModel, item: Item?) {
        self.app = app
        _model = State(initialValue: TextToolModel(app: app, item: item))
    }

    var body: some View {
        if model.isAvailable {
            content
        }
    }

    private var content: some View {
        @Bindable var model = model
        return ToolLayout {
            ProjectedPreview(preview: model.preview, description: model.spec.string)
        } controls: {
            if !model.warnings.isEmpty {
                Section {
                    ForEach(model.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .accessibilityLabel(tr("Warning: %@", "\(warning)"))
                    }
                }
            }
            Section {
                TextField(tr("Type here"), text: $model.spec.string, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($isTyping)
                    .accessibilityLabel(tr("Text to project"))
            } header: {
                Text(tr("Text")).accessibilityAddTraits(.isHeader)
            }
            Section {
                Picker(tr("Letters"), selection: $model.spec.style) {
                    Text(tr("Outline")).tag(TextStyle.outline)
                    Text(tr("Filled")).tag(TextStyle.filled)
                }
                .pickerStyle(.segmented)
                .accessibilityHint(tr("Outline letters are easier to trace."))
                if model.offersFontLibrary {
                    NavigationLink {
                        FontPickerView(app: app, selection: $model.spec.font, sample: model.spec.string)
                    } label: {
                        InfoRow(tr("Font"), value: model.spec.font.title)
                    }
                } else {
                    Picker(tr("Font"), selection: $model.spec.font) {
                        ForEach(TextFont.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                Picker(tr("Weight"), selection: $model.spec.weight) {
                    ForEach(TextWeight.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                LabelledSlider(
                    title: tr("Size"), value: $model.spec.size, range: TextSpec.sizeRange, step: 1,
                    format: { $0.formatted(.number.precision(.fractionLength(0))) }
                )
                Picker(tr("Alignment"), selection: $model.spec.alignment) {
                    Label(tr("Left"), systemImage: "text.alignleft").tag(OpenSketcherCore.TextAlignment.leading)
                    Label(tr("Centre"), systemImage: "text.aligncenter").tag(OpenSketcherCore.TextAlignment.center)
                    Label(tr("Right"), systemImage: "text.alignright").tag(OpenSketcherCore.TextAlignment.trailing)
                }
            } header: {
                Text(tr("Style")).accessibilityAddTraits(.isHeader)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SendBar(app: app, isDisabled: model.isEmpty) { await model.send() }
        }
        .navigationTitle(model.item?.name ?? tr("New Text"))
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(tr("Save")) { Task { _ = await model.save() } }
                    .disabled(!model.hasChanges)
            }
        }
        .task {
            await model.load()
            if model.item == nil { isTyping = true }
        }
        .onChange(of: model.warnings) { _, warnings in
            if let first = warnings.first { Announcer.say(first) }
        }
        .onDisappear { Task { _ = await model.save() } }
    }
}

extension TextFont {
    /// The name shown for a font: a translated name for the built-in styles, the
    /// family's own name for everything else.
    var title: String {
        switch style {
        case nil: name
        case .system: tr("Standard")
        case .rounded: tr("Rounded")
        case .serif: tr("Serif")
        case .monospaced: tr("Typewriter")
        case .handwriting: tr("Handwriting")
        case .chalkboard: tr("Chalkboard")
        case .marker: tr("Marker")
        }
    }
}

extension TextWeight {
    var title: String {
        switch self {
        case .regular: tr("Regular")
        case .medium: tr("Medium")
        case .semibold: tr("Semibold")
        case .bold: tr("Bold")
        case .heavy: tr("Heavy")
        }
    }
}
