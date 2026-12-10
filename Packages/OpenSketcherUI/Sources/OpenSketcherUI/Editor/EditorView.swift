import OpenSketcherCore
import SwiftUI

/// The Editor (SPEC §3.2): place the picture in the projector's frame, adjust it,
/// and send it. Dragging and pinching the preview pan and zoom; every one of those
/// gestures also has buttons and sliders (SPEC §3.6).
struct EditorView: View {
    let app: AppModel
    @State private var model: EditorModel
    @State private var dragStart: (x: Double, y: Double)?
    @State private var zoomStart: Double?
    @Environment(\.self) private var environment

    init(app: AppModel, item: Item) {
        self.app = app
        _model = State(initialValue: EditorModel(app: app, item: item))
    }

    var body: some View {
        ToolLayout {
            previewArea
        } controls: {
            placementSection
            positionSection
            adjustSection
            if model.showsTrace { traceSection }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SendBar(app: app) { await model.send() }
        }
        .navigationTitle(model.item.name)
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbar }
        .task { await model.load() }
        .onDisappear { Task { _ = await model.save() } }
    }

    // MARK: Preview with gestures

    private var previewArea: some View {
        GeometryReader { proxy in
            ProjectedPreview(preview: model.preview, description: model.item.name)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(panGesture(in: proxy.size))
                .simultaneousGesture(zoomGesture)
        }
        .aspectRatio(RenderPipeline.frameAspect, contentMode: .fit)
        .accessibilityHint(tr("Use the Position controls below to move and zoom the picture."))
    }

    private func panGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                let start = dragStart ?? (model.recipe.panX, model.recipe.panY)
                dragStart = start
                guard size.width > 0, size.height > 0 else { return }
                model.edit(coalescing: "pan") {
                    $0.panX = start.x + value.translation.width / size.width
                    $0.panY = start.y + value.translation.height / size.height
                }
            }
            .onEnded { _ in dragStart = nil }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = zoomStart ?? model.recipe.zoom
                zoomStart = start
                model.edit(coalescing: "zoom") { $0.zoom = start * value.magnification }
            }
            .onEnded { _ in zoomStart = nil }
    }

    // MARK: Controls

    private var placementSection: some View {
        Section {
            Picker(tr("Placement"), selection: model.binding(\.fit)) {
                Text(tr("Fit")).tag(FitMode.fit)
                Text(tr("Fill")).tag(FitMode.fill)
            }
            .pickerStyle(.segmented)
            .accessibilityHint(tr("Fit shows the whole picture. Fill covers the whole frame and crops what overhangs."))

            // Each row keeps its labels on one line, so a row that is too wide is
            // passed over instead of squeezing its text into a column of letters.
            ViewThatFits(in: .horizontal) {
                HStack { rotateButtons; flipButtons }.fixedSize()
                VStack(alignment: .leading) {
                    HStack { rotateButtons }.fixedSize()
                    HStack { flipButtons }.fixedSize()
                }
                VStack(alignment: .leading) { rotateButtons; flipButtons }
            }
            .lineLimit(1)
            .buttonStyle(.bordered)

            ColorPicker(
                tr("Background Colour"),
                selection: Binding(
                    get: { model.recipe.background.color },
                    set: { colour in
                        let pixel = PixelColor(colour.resolve(in: environment))
                        model.edit(coalescing: "background") { $0.background = pixel }
                    }
                ),
                supportsOpacity: false
            )
        } header: {
            Text(tr("Placement")).accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder private var rotateButtons: some View {
        Button { model.edit { $0.rotateCounterClockwise() } } label: {
            Label(tr("Rotate Left"), systemImage: "rotate.left")
        }
        Button { model.edit { $0.rotateClockwise() } } label: {
            Label(tr("Rotate Right"), systemImage: "rotate.right")
        }
    }

    @ViewBuilder private var flipButtons: some View {
        Button { model.edit { $0.flipHorizontally() } } label: {
            Label(tr("Flip Horizontally"), systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
        }
        Button { model.edit { $0.flipVertically() } } label: {
            Label(tr("Flip Vertically"), systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down")
        }
    }

    private var positionSection: some View {
        Section {
            LabelledSlider(
                title: tr("Zoom"),
                value: Binding(
                    get: { log2(model.recipe.zoom) },
                    set: { value in model.edit(coalescing: "zoom") { $0.zoom = pow(2, value) } }
                ),
                range: log2(EditorModel.zoomRange.lowerBound)...log2(EditorModel.zoomRange.upperBound),
                step: 0.1,
                format: { percentText(pow(2, $0)) }
            )
            LabelledSlider(
                title: tr("Move Left or Right"), value: model.binding(\.panX, coalescing: "panX"),
                range: EditorModel.panRange, format: signedPercentText
            )
            LabelledSlider(
                title: tr("Move Up or Down"), value: model.binding(\.panY, coalescing: "panY"),
                range: EditorModel.panRange, format: signedPercentText
            )
            ViewThatFits(in: .horizontal) {
                HStack { zoomButtons; moveButtons }.fixedSize()
                VStack(alignment: .leading) {
                    HStack { zoomButtons }.fixedSize()
                    HStack { moveButtons }.fixedSize()
                }
            }
            .buttonStyle(.bordered)
            .labelStyle(.iconOnly)
            Button(tr("Reset Position")) { model.resetGeometry() }
                .disabled(model.recipe.isIdentityGeometry)
        } header: {
            Text(tr("Position")).accessibilityAddTraits(.isHeader)
        } footer: {
            Text(tr("You can also drag the preview to move the picture and pinch to zoom.")).footnoteStyle()
        }
    }

    @ViewBuilder private var zoomButtons: some View {
        Button { model.zoomOut() } label: { Label(tr("Zoom Out"), systemImage: "minus.magnifyingglass") }
        Button { model.zoomIn() } label: { Label(tr("Zoom In"), systemImage: "plus.magnifyingglass") }
    }

    @ViewBuilder private var moveButtons: some View {
        Button { model.nudge(x: -1, y: 0) } label: { Label(tr("Move Left"), systemImage: "arrow.left") }
        Button { model.nudge(x: 1, y: 0) } label: { Label(tr("Move Right"), systemImage: "arrow.right") }
        Button { model.nudge(x: 0, y: -1) } label: { Label(tr("Move Up"), systemImage: "arrow.up") }
        Button { model.nudge(x: 0, y: 1) } label: { Label(tr("Move Down"), systemImage: "arrow.down") }
    }

    private var adjustSection: some View {
        Section {
            LabelledSlider(
                title: tr("Brightness"), value: model.binding(\.brightness, coalescing: "brightness"),
                range: EditRecipe.adjustmentRange, format: signedPercentText
            )
            LabelledSlider(
                title: tr("Contrast"), value: model.binding(\.contrast, coalescing: "contrast"),
                range: EditRecipe.adjustmentRange, format: signedPercentText
            )
            Toggle(tr("Invert Colours"), isOn: model.binding(\.invert))
            Button(tr("Reset Adjustments")) { model.resetAdjustments() }
        } header: {
            Text(tr("Adjust")).accessibilityAddTraits(.isHeader)
        }
    }

    private var traceSection: some View {
        Section {
            Toggle(tr("Trace Mode"), isOn: model.binding(\.trace))
            if model.recipe.trace {
                LabelledSlider(
                    title: tr("Detail"), value: model.binding(\.traceDetail, coalescing: "traceDetail"),
                    range: EditRecipe.traceDetailRange, format: percentText
                )
            }
            Stepper(
                value: model.binding(\.lineThickness),
                in: EditRecipe.lineThicknessRange
            ) {
                InfoRow(tr("Line Thickness"), value: model.recipe.lineThickness.formatted(.number.sign(strategy: .always(includingZero: false))))
            }
        } header: {
            Text(tr("Trace")).accessibilityAddTraits(.isHeader)
        } footer: {
            Text(tr("Trace Mode turns a photo into line art that is easier to trace.")).footnoteStyle()
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Button { model.undo() } label: { Label(tr("Undo"), systemImage: "arrow.uturn.backward") }
                .disabled(!model.canUndo)
                .keyboardShortcut("z", modifiers: .command)
            Button { model.redo() } label: { Label(tr("Redo"), systemImage: "arrow.uturn.forward") }
                .disabled(!model.canRedo)
                .keyboardShortcut("z", modifiers: [.command, .shift])
            ShareLink(
                item: ExportedPNG(app: app, item: model.item),
                preview: SharePreview(model.item.name)
            ) {
                Label(tr("Share as Image"), systemImage: "square.and.arrow.up")
            }
        }
    }
}
