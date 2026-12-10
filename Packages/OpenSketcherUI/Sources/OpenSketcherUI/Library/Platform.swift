import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Reading a picture off the clipboard, the same call on every platform.
@MainActor
enum Pasteboard {
    static func imageData() -> Data? {
        #if canImport(UIKit)
        let board = UIPasteboard.general
        for type in ["public.png", "public.jpeg", "public.heic", "public.svg-image", "public.tiff"] {
            if let data = board.data(forPasteboardType: type) { return data }
        }
        return board.image?.pngData()
        #else
        let board = NSPasteboard.general
        if let url = (board.readObjects(forClasses: [NSURL.self]) as? [URL])?.first(where: \.isFileURL),
           let data = try? Data(contentsOf: url) {
            return data
        }
        for type in [NSPasteboard.PasteboardType.png, .init("public.jpeg"), .init("public.svg-image"), .tiff] {
            if let data = board.data(forType: type) { return data }
        }
        return nil
        #endif
    }
}

#if os(iOS)
/// The system camera (SPEC §3.2). Permission is asked by the system on first use.
struct CameraPicker: UIViewControllerRepresentable {
    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    let taken: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let data = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95) {
                parent.taken(data)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
#endif
