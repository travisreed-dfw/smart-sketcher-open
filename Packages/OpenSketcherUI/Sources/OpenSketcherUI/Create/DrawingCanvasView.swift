import OpenSketcherCore
import PencilKit
import SwiftUI

/// The Drawing screen (SPEC §3.5). On iPhone and iPad it is a PencilKit canvas in the
/// projector's shape; on the Mac a drawing can be looked at and sent but not edited.
struct DrawingCanvasView: View {
    let app: AppModel
    @State private var model: DrawingModel
    @State private var isConfirmingClear = false
    @State private var isChoosingSteps = false
    @State private var madeSequence: StepSequence?
    #if canImport(UIKit)
    @State private var canvas = CanvasController()
    /// Where this screen's bottom edge is in its window, and how tall the window is.
    @State private var globalBottom: CGFloat = 0
    @State private var windowBottom: CGFloat = 0
    private var bottomEdge: CGFloat { max(globalBottom, windowBottom) }
    @State private var windowHeight: CGFloat = 0
    #endif

    init(app: AppModel, item: Item?) {
        self.app = app
        _model = State(initialValue: DrawingModel(app: app, item: item))
    }

    var body: some View {
        if model.isAvailable {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            #if canImport(UIKit)
            // The system tool palette rests along the bottom of the window and would
            // cover whatever is there (seen on an iPad mini, worst in landscape). So
            // Send sits right under the canvas, and both stay above the palette.
            drawingArea
                .padding()
                .layoutPriority(1)
            sendBar
            Spacer(minLength: 0)
            Color.clear.frame(height: Self.paletteOverlap(bottomEdge: bottomEdge, windowHeight: windowHeight))
            #else
            drawingArea
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            #endif
            if !DrawingModel.canEdit {
                Text(tr("Drawings can be edited on iPhone and iPad. On the Mac you can view, tag and send them."))
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
        }
        #if canImport(UIKit)
        // Two readings of where the bottom edge is, and the lower one wins: SwiftUI's
        // global space (seen working when the screen fills the window) and the
        // window's own coordinates.
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { globalBottom = $0 }
        .background { WindowPlacementReader { windowBottom = $0; windowHeight = $1 } }
        #else
        .safeAreaInset(edge: .bottom, spacing: 0) { sendBar }
        #endif
        .navigationTitle(model.item?.name ?? tr("New Drawing"))
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbar }
        .confirmationDialog(tr("Clear the whole drawing?"), isPresented: $isConfirmingClear, titleVisibility: .visible) {
            Button(tr("Clear Drawing"), role: .destructive) { clear() }
            Button(tr("Cancel"), role: .cancel) {}
        }
        .sheet(isPresented: $isChoosingSteps) { stepsSheet }
        .navigationDestination(item: $madeSequence) { sequence in
            SequenceBuilderView(app: app, sequence: sequence)
        }
        .task { await model.load() }
        .onDisappear { Task { _ = await model.save() } }
    }

    /// Room the tool palette takes at the bottom of the window in its resting place,
    /// measured on an iPad mini (about 112 points tall, 18 above the edge).
    static let paletteAllowance: CGFloat = 132

    /// How much of this screen the resting palette would cover. A sheet that ends
    /// above the palette loses nothing.
    static func paletteOverlap(bottomEdge: CGFloat, windowHeight: CGFloat) -> CGFloat {
        guard windowHeight > 0 else { return 0 }
        return min(paletteAllowance, max(0, bottomEdge - (windowHeight - paletteAllowance)))
    }

    private var sendBar: some View {
        SendBar(app: app, isDisabled: model.isEmpty) { await model.send() }
    }

    @ViewBuilder private var drawingArea: some View {
        #if canImport(UIKit)
        @Bindable var model = model
        CanvasView(drawing: $model.drawing, canvasSize: model.canvasSize, controller: canvas)
            .aspectRatio(RenderPipeline.frameAspect, contentMode: .fit)
            .background(Color.white)
            .clipShape(.rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("Drawing canvas"))
            .accessibilityValue(tr("Strokes: %@", "\(model.strokeCount)"))
            .accessibilityHint(tr("Draw with a finger or Apple Pencil. To make something without drawing, use the Text tool."))
        #else
        ProjectedPreview(preview: model.preview, description: model.item?.name ?? tr("Drawing"))
        #endif
    }

    private func clear() {
        #if canImport(UIKit)
        canvas.clear()
        #endif
        model.clear()
        Announcer.say(tr("Drawing cleared"))
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        #if canImport(UIKit)
        ToolbarItemGroup {
            Button { canvas.undo() } label: { Label(tr("Undo"), systemImage: "arrow.uturn.backward") }
                .keyboardShortcut("z", modifiers: .command)
            Button { canvas.redo() } label: { Label(tr("Redo"), systemImage: "arrow.uturn.forward") }
                .keyboardShortcut("z", modifiers: [.command, .shift])
            Button(role: .destructive) { isConfirmingClear = true } label: {
                Label(tr("Clear Drawing"), systemImage: "trash")
            }
            .disabled(model.isEmpty)
        }
        #endif
        ToolbarItemGroup {
            if model.showsMakeSteps {
                Button { isChoosingSteps = true } label: {
                    Label(tr("Make Steps"), systemImage: "list.number")
                }
                .disabled(!model.canMakeSteps)
                .accessibilityHint(tr("Turns this drawing into a step-by-step sequence, in the order you drew it."))
            }
            if let item = model.item {
                ShareLink(item: ExportedPNG(app: app, item: item), preview: SharePreview(item.name)) {
                    Label(tr("Share as Image"), systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    private var stepsSheet: some View {
        @Bindable var model = model
        return NavigationStack {
            Form {
                Section {
                    Stepper(value: $model.stepCount, in: model.stepCountRange) {
                        InfoRow(tr("Steps"), value: model.stepCount.formatted())
                    }
                } footer: {
                    Text(tr("The first step shows your first strokes. Each step after that adds more, in the order you drew them.")).footnoteStyle()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(tr("Make Steps"))
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel")) { isChoosingSteps = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Make Steps")) {
                        Task {
                            let sequence = await model.makeSteps()
                            isChoosingSteps = false
                            madeSequence = sequence
                        }
                    }
                    .disabled(model.isMakingSteps)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

#if canImport(UIKit)
import UIKit

/// Reports where this view's bottom edge sits in its window, and the window's height.
private struct WindowPlacementReader: UIViewRepresentable {
    /// The view's bottom edge in the window, and the window's height.
    let report: (CGFloat, CGFloat) -> Void

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.report = report
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {
        view.report = report
        view.tell()
    }

    final class Probe: UIView {
        var report: ((CGFloat, CGFloat) -> Void)?
        private var last = CGSize.zero

        override func layoutSubviews() {
            super.layoutSubviews()
            tell()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            tell()
            // A sheet is still settling into place when this view joins the window.
            for delay in [0.3, 0.8] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.tell() }
            }
        }

        func tell() {
            guard let window else { return }
            let now = CGSize(width: convert(bounds, to: window).maxY, height: window.bounds.height)
            guard now != last else { return }
            last = now
            DispatchQueue.main.async { [weak self] in self?.report?(now.width, now.height) }
        }
    }
}

/// Lets toolbar buttons reach the PencilKit canvas (Undo, Redo, Clear).
@MainActor
final class CanvasController {
    weak var view: PKCanvasView?

    func undo() { view?.undoManager?.undo() }
    func redo() { view?.undoManager?.redo() }
    func clear() { view?.drawing = PKDrawing() }
}

/// A `PKCanvasView` whose drawing space is always `canvasSize`, scaled to whatever
/// room the screen gives it, with the system tool picker.
private struct CanvasView: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    let canvasSize: CGSize
    let controller: CanvasController

    func makeCoordinator() -> Coordinator { Coordinator(drawing: $drawing) }

    func makeUIView(context: Context) -> PKCanvasView {
        let view = PKCanvasView()
        view.drawing = drawing
        view.drawingPolicy = .anyInput
        view.backgroundColor = .white
        view.isOpaque = true
        // The projected picture is always dark lines on white, whatever the app's appearance.
        view.overrideUserInterfaceStyle = .light
        view.isScrollEnabled = false
        view.bouncesZoom = false
        view.contentSize = canvasSize
        view.delegate = context.coordinator
        controller.view = view
        let picker = context.coordinator.toolPicker
        picker.setVisible(true, forFirstResponder: view)
        picker.addObserver(view)
        DispatchQueue.main.async { view.becomeFirstResponder() }
        return view
    }

    func updateUIView(_ view: PKCanvasView, context: Context) {
        context.coordinator.drawing = $drawing
        if view.drawing.dataRepresentation() != drawing.dataRepresentation(), !context.coordinator.isReporting {
            view.drawing = drawing
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PKCanvasView, context: Context) -> CGSize? {
        let size = proposal.replacingUnspecifiedDimensions(by: canvasSize)
        let scale = max(size.width / canvasSize.width, 0.01)
        if abs(uiView.zoomScale - scale) > 0.0001 {
            uiView.minimumZoomScale = scale
            uiView.maximumZoomScale = scale
            uiView.zoomScale = scale
        }
        uiView.contentSize = CGSize(width: canvasSize.width * scale, height: canvasSize.height * scale)
        return size
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var drawing: Binding<PKDrawing>
        let toolPicker = PKToolPicker()
        var isReporting = false

        init(drawing: Binding<PKDrawing>) {
            self.drawing = drawing
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            isReporting = true
            drawing.wrappedValue = canvasView.drawing
            isReporting = false
        }
    }
}
#endif
