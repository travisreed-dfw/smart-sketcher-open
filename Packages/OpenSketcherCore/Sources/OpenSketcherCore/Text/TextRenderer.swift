import CoreGraphics
import CoreText
import Foundation
import SketcherKit
#if canImport(UIKit)
import UIKit
private typealias PlatformFont = UIFont
#elseif canImport(AppKit)
import AppKit
private typealias PlatformFont = NSFont
#endif

/// Lays a `TextSpec` out on a transparent, frame-shaped canvas with Core Text. The
/// result enters `RenderPipeline` like any other picture.
enum TextRenderer {
    /// Space kept clear at each edge of the frame, in projector pixels.
    static let margin = 2.0
    /// The thinnest outline, in projector pixels, that survives the downsample.
    static let minimumOutlineWidth = 1.1

    static func image(_ spec: TextSpec, scale: Int) throws -> CGImage {
        let (width, height) = (Frame.width * scale, Frame.height * scale)
        let layout = Layout(spec: spec, scale: Double(scale))
        guard let buffer = PixelBuffer.drawing(width: width, height: height, { context in
            // Core Text's origin is bottom-left, as is the context's; centre vertically.
            let rect = CGRect(
                x: layout.box.minX, y: (Double(height) - layout.textSize.height) / 2,
                width: layout.box.width, height: layout.textSize.height
            )
            let frame = CTFramesetterCreateFrame(
                layout.framesetter, CFRange(location: 0, length: 0), CGPath(rect: rect, transform: nil), nil
            )
            context.setLineJoin(.round)
            CTFrameDraw(frame, context)
        }), let image = buffer.premultipliedImage() else { throw RenderError.renderFailed }
        return image
    }

    static func legibility(of spec: TextSpec) -> TextLegibility {
        let layout = Layout(spec: spec, scale: 1)
        let capHeight = Double(CTFontGetCapHeight(font(spec, scale: 1)))
        let empty = spec.string.allSatisfy(\.isWhitespace)
        return TextLegibility(
            capHeight: capHeight,
            isTooSmall: !empty && capHeight < TextLegibility.minimumCapHeight(for: spec.style),
            isClipped: layout.textSize.height > layout.box.height + 0.5
                || layout.textSize.width > layout.box.width + 0.5
        )
    }

    /// The measured text block and the box it must fit in, in canvas pixels.
    struct Layout {
        let framesetter: CTFramesetter
        let box: CGRect
        let textSize: CGSize

        init(spec: TextSpec, scale: Double) {
            let inset = TextRenderer.margin * scale
            box = CGRect(
                x: inset, y: inset,
                width: Double(Frame.width) * scale - inset * 2, height: Double(Frame.height) * scale - inset * 2
            )
            framesetter = CTFramesetterCreateWithAttributedString(TextRenderer.attributedString(spec, scale: scale))
            let fitted = CTFramesetterSuggestFrameSizeWithConstraints(
                framesetter, CFRange(location: 0, length: 0), nil,
                CGSize(width: box.width, height: .greatestFiniteMagnitude), nil
            )
            textSize = CGSize(width: fitted.width.rounded(.up), height: fitted.height.rounded(.up))
        }
    }

    static func attributedString(_ spec: TextSpec, scale: Double) -> CFAttributedString {
        var alignment: CTTextAlignment = switch spec.alignment {
        case .leading: .natural
        case .center: .center
        case .trailing: .right
        }
        let paragraph = withUnsafePointer(to: &alignment) { pointer in
            var setting = CTParagraphStyleSetting(
                spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pointer
            )
            return CTParagraphStyleCreate(&setting, 1)
        }
        let black = CGColor(colorSpace: PixelBuffer.colorSpace, components: [0, 0, 0, 1]) ?? CGColor(gray: 0, alpha: 1)
        var attributes: [CFString: Any] = [
            kCTFontAttributeName: font(spec, scale: scale),
            kCTForegroundColorAttributeName: black,
            kCTParagraphStyleAttributeName: paragraph,
        ]
        if spec.style == .outline {
            // Core Text takes the stroke width as a percentage of the font size; a
            // positive value strokes without filling.
            attributes[kCTStrokeWidthAttributeName] = max(3, 100 * minimumOutlineWidth / spec.clampedSize)
            attributes[kCTStrokeColorAttributeName] = black
        }
        return CFAttributedStringCreate(nil, spec.string as CFString, attributes as CFDictionary)
    }

    static func font(_ spec: TextSpec, scale: Double) -> CTFont {
        let size = CGFloat(spec.clampedSize * scale)
        let heavy = spec.weight != .regular && spec.weight != .medium
        switch spec.font.source {
        case .included, .device:
            return FontCatalog.font(family: spec.font.name, weight: spec.weight, size: size)
                ?? systemFont(size: size, weight: spec.weight, design: .rounded)
        case .style:
            break
        }
        switch TextFont.Style(rawValue: spec.font.name) ?? .rounded {
        case .system: return systemFont(size: size, weight: spec.weight, design: nil)
        case .rounded: return systemFont(size: size, weight: spec.weight, design: .rounded)
        case .serif: return systemFont(size: size, weight: spec.weight, design: .serif)
        case .monospaced: return PlatformFont.monospacedSystemFont(ofSize: size, weight: platformWeight(spec.weight))
        case .handwriting: return CTFontCreateWithName("BradleyHandITCTT-Bold" as CFString, size, nil)
        case .chalkboard:
            return CTFontCreateWithName((heavy ? "ChalkboardSE-Bold" : "ChalkboardSE-Regular") as CFString, size, nil)
        case .marker:
            return CTFontCreateWithName((heavy ? "MarkerFelt-Wide" : "MarkerFelt-Thin") as CFString, size, nil)
        }
    }

    private static func systemFont(
        size: CGFloat, weight: TextWeight, design: PlatformFontDesign?
    ) -> CTFont {
        let base = PlatformFont.systemFont(ofSize: size, weight: platformWeight(weight))
        guard let design else { return base }
        #if canImport(UIKit)
        guard let descriptor = base.fontDescriptor.withDesign(design) else { return base }
        return PlatformFont(descriptor: descriptor, size: size)
        #else
        guard let descriptor = base.fontDescriptor.withDesign(design) else { return base }
        return PlatformFont(descriptor: descriptor, size: size) ?? base
        #endif
    }

    #if canImport(UIKit)
    private typealias PlatformFontDesign = UIFontDescriptor.SystemDesign
    #else
    private typealias PlatformFontDesign = NSFontDescriptor.SystemDesign
    #endif

    private static func platformWeight(_ weight: TextWeight) -> PlatformFont.Weight {
        switch weight {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        }
    }
}

extension PixelBuffer {
    /// An image that keeps the buffer's (premultiplied) alpha.
    func premultipliedImage() -> CGImage? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: width * Self.bytesPerPixel, space: Self.colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}
