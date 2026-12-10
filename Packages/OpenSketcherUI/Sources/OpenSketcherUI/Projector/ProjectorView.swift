import OpenSketcherCore
import SketcherKit
import SwiftUI

/// The Projector screen (SPEC §3.2): the one active projector, its connection,
/// and the few things you can do to it.
public struct ProjectorView: View {
    @Bindable var model: ProjectorModel
    @State private var isFindingProjector = false
    @State private var brightness = 50.0

    /// The usable brightness range is not yet known (SPEC §4.5); this is a guess
    /// kept behind the `brightnessControl` flag until hardware confirms it.
    static let assumedBrightnessRange: ClosedRange<Double> = 0...100

    public init(model: ProjectorModel) {
        self.model = model
    }

    public var body: some View {
        Group {
            if model.activeProjector == nil {
                emptyState
            } else {
                projectorForm
            }
        }
        .navigationTitle(tr("Projector"))
        .sheet(isPresented: $isFindingProjector) {
            FindProjectorSheet(model: model)
        }
        .alert(
            tr("Projector Problem"),
            isPresented: Binding(get: { model.lastError != nil }, set: { if !$0 { model.lastError = nil } }),
            presenting: model.lastError
        ) { _ in
            Button(tr("OK")) { model.lastError = nil }
        } message: { error in
            Text(error.userMessage)
        }
    }

    // MARK: No projector yet

    private var emptyState: some View {
        EmptyState {
            Label(tr("No Projector Yet"), systemImage: "videoprojector")
        } description: {
            Text(tr("Switch on your smART Sketcher 2.0 projector and keep it nearby. You don't need to pair it in Bluetooth settings."))
        } actions: {
            Button(tr("Find My Projector")) { isFindingProjector = true }
                .primaryButton()
            if model.canOfferDemo {
                Button(tr("Try Without a Projector")) {
                    Task { await model.startDemo() }
                }
                .secondaryButton()
            }
        }
    }

    // MARK: Active projector

    private var projectorForm: some View {
        Form {
            if model.isDemo {
                Section {
                    FrameView(frame: model.demoDisplay)
                        .frame(maxWidth: 420)
                        .frame(maxWidth: .infinity)
                } header: {
                    Text(tr("Virtual Projector"))
                } footer: {
                    Text(tr("This is a stand-in for a real projector. Anything you send appears here.")).footnoteStyle()
                }
            }

            Section {
                InfoRow(tr("Name"), value: model.activeProjector?.name ?? "")
                InfoRow(tr("Status"), value: status.text, systemImage: status.symbol)
                if let progress = model.sendProgress {
                    ProgressView(value: progress) { Text(tr("Sending…")) }
                    Button(tr("Cancel"), role: .cancel) { model.cancelSend() }
                } else if model.isConnected {
                    Button(tr("Disconnect")) { Task { await model.disconnect() } }
                } else {
                    Button(tr("Connect")) { Task { await model.connect() } }
                        .disabled(model.connection == .connecting)
                }
            }

            Section {
                Button(tr("Send Last Image Again"), systemImage: "arrow.clockwise") {
                    Task { await model.resend() }
                }
                .disabled(model.lastSentFrame == nil || model.sendProgress != nil)
                Menu {
                    Button(tr("White")) { Task { await model.clear(to: .white) } }
                    Button(tr("Black")) { Task { await model.clear(to: .black) } }
                } label: {
                    Label(tr("Clear Projector"), systemImage: "rectangle.dashed")
                }
                .disabled(model.sendProgress != nil)
                if model.offersTestPattern {
                    Button(tr("Send Test Pattern"), systemImage: "rectangle.split.3x1") {
                        Task { await model.sendTestPattern() }
                    }
                    .disabled(model.sendProgress != nil)
                }
            } footer: {
                // Found on hardware: the toy's own focus control does little.
                Text(tr("Tip: for a sharper picture, raise the projector about 2 inches (5 cm) above the paper, on a book or a box.")).footnoteStyle()
            }

            if model.showsBrightness, model.isConnected {
                Section {
                    Slider(value: $brightness, in: Self.assumedBrightnessRange) {
                        Text(tr("Brightness"))
                    } onEditingChanged: { editing in
                        if !editing { Task { await model.setBrightness(UInt16(brightness)) } }
                    }
                } header: {
                    Text(tr("Brightness"))
                } footer: {
                    Text(tr("The picture already on the projector keeps its old brightness. Send it again to see the change.")).footnoteStyle()
                }
            }

            if model.systemVersion != nil || model.lcdVersion != nil {
                Section(tr("About This Projector")) {
                    if let version = model.systemVersion {
                        InfoRow(tr("System Version"), value: version)
                    }
                    if let version = model.lcdVersion {
                        InfoRow(tr("Display Version"), value: version)
                    }
                }
            }

            Section {
                if model.isDemo {
                    Button(tr("End Demo")) { Task { await model.endDemo() } }
                } else {
                    Button(tr("Find a Different Projector")) { isFindingProjector = true }
                }
            } footer: {
                if !model.isDemo {
                    Text(tr("The projector accepts images from any nearby device without pairing, and talks to one device at a time. Switch it off when you're done.")).footnoteStyle()
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: model.brightness, initial: true) { _, new in
            if let new { brightness = Double(new) }
        }
    }

    /// Status is words and a symbol, never colour alone (SPEC §3.6).
    private var status: (text: String, symbol: String) {
        switch model.connection {
        case .disconnected: (tr("Not Connected"), "circle")
        case .connecting: (tr("Connecting…"), "circle.dotted")
        case .connected: (tr("Connected"), "checkmark.circle.fill")
        case .sending: (tr("Sending…"), "arrow.up.circle")
        case .failed: (tr("Couldn't Connect"), "exclamationmark.triangle.fill")
        }
    }
}

/// Scans for projectors and lets the user pick one.
struct FindProjectorSheet: View {
    @Bindable var model: ProjectorModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let error = model.bluetoothState.blockingError {
                    Label(error.userMessage, systemImage: "exclamationmark.triangle")
                } else if model.discovered.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(tr("Looking for projectors…"))
                    }
                }
                ForEach(model.discovered) { projector in
                    Button {
                        Task {
                            await model.select(projector)
                            dismiss()
                        }
                    } label: {
                        Label(projector.name, systemImage: "videoprojector")
                    }
                }
                // An ordinary row, not a section footer, so it wraps on every platform.
                Text(tr("Not showing up? Make sure the projector is switched on, and close any other app that's connected to it."))
                    .font(.callout)
                    .footnoteStyle()
                    .listRowSeparator(.hidden)
            }
            .navigationTitle(tr("Find My Projector"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel")) { dismiss() }
                }
            }
        }
        .frame(minWidth: 320, minHeight: 320)
        .onAppear { model.startScan() }
        .onDisappear { model.stopScan() }
    }
}
