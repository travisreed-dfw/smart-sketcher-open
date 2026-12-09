import SketcherKit
import SwiftUI

/// Shows a `Frame` exactly as the projector would: real pixels, no smoothing.
struct FrameView: View {
    let frame: Frame

    var body: some View {
        Group {
            if let image = frame.cgImage() {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
            } else {
                Color.white
            }
        }
        .aspectRatio(CGFloat(Frame.width) / CGFloat(Frame.height), contentMode: .fit)
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
        .accessibilityHidden(true)
    }
}
