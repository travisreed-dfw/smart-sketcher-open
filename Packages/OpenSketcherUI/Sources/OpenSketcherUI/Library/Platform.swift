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
