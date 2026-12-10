import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// A photo the user took as a cover, or a placeholder until they take one.
/// Square, like the camera's photos; a picture of another shape fills the square.
/// Decorative: the row or tile around it carries the label.
struct CoverImage<Placeholder: View>: View {
    let url: URL?
    @ViewBuilder var placeholder: Placeholder
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.background.secondary)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.medium)
                    .aspectRatio(contentMode: .fill)
            } else {
                placeholder
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.separator) }
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else {
                image = nil
                return
            }
            image = await Self.load(url)
        }
    }

    private static func load(_ url: URL) async -> CGImage? {
        await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }.value
    }
}

extension View {
    /// Gets a cover photo from the user: the camera where there is one (the system
    /// asks for permission the first time), otherwise a picture file.
    func coverPhotoPicker(
        isPresented: Binding<Bool>, picked: @escaping (Data) -> Void, failed: @escaping (any Error) -> Void
    ) -> some View {
        modifier(CoverPhotoPicker(isPresented: isPresented, picked: picked, failed: failed))
    }
}

private struct CoverPhotoPicker: ViewModifier {
    @Binding var isPresented: Bool
    let picked: (Data) -> Void
    let failed: (any Error) -> Void

    func body(content: Content) -> some View {
        #if os(iOS)
        if CameraPicker.isAvailable {
            content.fullScreenCover(isPresented: $isPresented) {
                CameraPicker(taken: picked).ignoresSafeArea()
            }
        } else {
            files(content)
        }
        #else
        files(content)
        #endif
    }

    private func files(_ content: Content) -> some View {
        content.fileImporter(isPresented: $isPresented, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do { picked(try Data(contentsOf: url)) } catch { failed(error) }
            case .failure(let error):
                failed(error)
            }
        }
    }

    /// What the button that opens this is called.
    static var actionTitle: String {
        #if os(iOS)
        CameraPicker.isAvailable ? tr("Take Cover Photo") : tr("Choose Cover Picture")
        #else
        tr("Choose Cover Picture")
        #endif
    }
}

enum CoverPhoto {
    @MainActor static var actionTitle: String { CoverPhotoPicker.actionTitle }
}
