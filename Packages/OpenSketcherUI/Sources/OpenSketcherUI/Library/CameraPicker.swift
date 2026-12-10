#if os(iOS)
@preconcurrency import AVFoundation
import OpenSketcherCore
import SwiftUI
import UIKit

/// The camera (SPEC §3.2): a square live preview, a shutter, and a button to switch
/// between the front and back cameras. The photo handed on is the square that was
/// shown. The system asks for permission on first use.
///
/// This is the app's own capture screen, not `UIImagePickerController`. On an iPad
/// (iPadOS 27.2) taking a photo with that picker left every camera on the device
/// black, in every app, until a restart.
struct CameraPicker: View {
    static var isAvailable: Bool { AVCaptureDevice.default(for: .video) != nil }

    let taken: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var camera = CameraModel()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch camera.status {
            case .starting:
                ProgressView().tint(.white).accessibilityLabel(tr("Starting the camera"))
            case .running:
                CameraPreview(capture: camera.capture, device: camera.capture.device)
                    .aspectRatio(1, contentMode: .fit)
                    .clipped()
                    .accessibilityHidden(true)
            case .denied:
                message(tr("Open Sketcher is not allowed to use the camera. You can allow it in Settings, under Privacy & Security, Camera."))
            case .failed:
                message(tr("The camera could not be started."))
            }
        }
        .safeAreaInset(edge: .bottom) { controls }
        .task { await camera.start() }
        .onDisappear { camera.stop() }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(32)
    }

    private var controls: some View {
        HStack {
            Button(tr("Cancel")) { dismiss() }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task {
                    if let data = await camera.take() {
                        taken(data)
                        dismiss()
                    }
                }
            } label: {
                ZStack {
                    Circle().fill(.white).frame(width: 62, height: 62)
                    Circle().strokeBorder(.white, lineWidth: 3).frame(width: 74, height: 74)
                }
            }
            .buttonStyle(.plain)
            .disabled(camera.status != .running || camera.isBusy)
            .opacity(camera.status == .running ? 1 : 0.4)
            .accessibilityLabel(tr("Take Photo"))
            Button { Task { await camera.flip() } } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(.title2)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .foregroundStyle(.white)
            .disabled(camera.status != .running || camera.isBusy)
            .opacity(camera.canFlip ? 1 : 0)
            .accessibilityHidden(!camera.canFlip)
            .accessibilityLabel(tr("Switch Camera"))
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(.black.opacity(0.6))
    }
}

@MainActor
@Observable
private final class CameraModel {
    enum Status { case starting, running, denied, failed }

    private(set) var status = Status.starting
    private(set) var isBusy = false
    private var position = AVCaptureDevice.Position.back
    @ObservationIgnored let capture = CameraCapture()

    let canFlip = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil
        && AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil

    func start() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            status = .denied
            return
        }
        await use(position)
    }

    func flip() async {
        guard canFlip, !isBusy else { return }
        position = position == .back ? .front : .back
        await use(position)
    }

    private func use(_ position: AVCaptureDevice.Position) async {
        isBusy = true
        defer { isBusy = false }
        status = await capture.configure(position) ? .running : .failed
    }

    func take() async -> Data? {
        guard status == .running, !isBusy else { return nil }
        isBusy = true
        defer { isBusy = false }
        guard let photo = await capture.photo() else { return nil }
        return await Task.detached(priority: .userInitiated) { ImageImporter.centredSquare(photo) }.value
    }

    func stop() { capture.stop() }
}

/// The capture session. All session work happens on one private queue, as the
/// system asks; nothing here touches the main thread.
private final class CameraCapture: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    /// The camera in use. Set on the queue; read after `configure` has returned.
    private(set) var device: AVCaptureDevice?

    private let queue = DispatchQueue(label: "OpenSketcher.camera")
    private let output = AVCapturePhotoOutput()
    private var waiting: CheckedContinuation<Data?, Never>?

    /// Points the session at one camera and starts it. False if that failed.
    func configure(_ position: AVCaptureDevice.Position) async -> Bool {
        await withCheckedContinuation { done in
            queue.async { [self] in
                let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
                    ?? AVCaptureDevice.default(for: .video)
                guard let camera, let input = try? AVCaptureDeviceInput(device: camera) else {
                    return done.resume(returning: false)
                }
                session.beginConfiguration()
                session.sessionPreset = .photo
                for old in session.inputs { session.removeInput(old) }
                guard session.canAddInput(input) else {
                    session.commitConfiguration()
                    return done.resume(returning: false)
                }
                session.addInput(input)
                if !session.outputs.contains(output) {
                    guard session.canAddOutput(output) else {
                        session.commitConfiguration()
                        return done.resume(returning: false)
                    }
                    session.addOutput(output)
                }
                session.commitConfiguration()
                device = camera
                if !session.isRunning { session.startRunning() }
                done.resume(returning: session.isRunning)
            }
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
            waiting?.resume(returning: nil)
            waiting = nil
        }
    }

    /// One whole photo as JPEG, the right way up. Nil if it could not be taken.
    func photo() async -> Data? {
        await withCheckedContinuation { done in
            queue.async { [self] in
                guard waiting == nil, session.isRunning, let device,
                      let connection = output.connection(with: .video) else {
                    return done.resume(returning: nil)
                }
                let angle = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
                    .videoRotationAngleForHorizonLevelCapture
                if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
                waiting = done
                output.capturePhoto(
                    with: AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]), delegate: self
                )
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { [self] in
            waiting?.resume(returning: data)
            waiting = nil
        }
    }
}

/// The live picture, kept upright as the device turns.
private struct CameraPreview: UIViewRepresentable {
    let capture: CameraCapture
    let device: AVCaptureDevice?

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = capture.session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.device = device
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        if view.device !== device { view.device = device }
    }

    final class PreviewView: UIView {
        override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        private var rotation: AVCaptureDevice.RotationCoordinator?
        var device: AVCaptureDevice? {
            didSet {
                rotation = device.map { AVCaptureDevice.RotationCoordinator(device: $0, previewLayer: previewLayer) }
                setNeedsLayout()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let rotation, let connection = previewLayer.connection else { return }
            let angle = rotation.videoRotationAngleForHorizonLevelPreview
            if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        }
    }
}
#endif
