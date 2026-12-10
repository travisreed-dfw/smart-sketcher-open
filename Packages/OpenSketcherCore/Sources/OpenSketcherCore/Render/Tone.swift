import Accelerate

/// Brightness, contrast, flattening onto the background, and invert (vImage).
enum Tone {
    /// A 256-entry lookup for the recipe's brightness and contrast.
    static func lookupTable(brightness: Double, contrast: Double) -> [UInt8] {
        let range = EditRecipe.adjustmentRange
        let brightness = min(max(brightness, range.lowerBound), range.upperBound)
        let contrast = min(max(contrast, range.lowerBound), range.upperBound)
        // -1 flattens to mid-grey, 0 is unchanged, +1 is four times the slope.
        let slope = contrast >= 0 ? 1 + 3 * contrast : 1 + contrast
        return (0..<256).map { level in
            let value = (Double(level) / 255 - 0.5) * slope + 0.5 + brightness
            return UInt8((min(max(value, 0), 1) * 255).rounded())
        }
    }

    private static let identityTable = (0..<256).map { UInt8($0) }
    private static let invertTable = (0..<256).map { UInt8(255 - $0) }

    /// Applies brightness and contrast to the content only, then flattens it onto the
    /// background colour. Input is premultiplied RGBA; output is opaque.
    static func flatten(_ content: PixelBuffer, recipe: EditRecipe) -> PixelBuffer {
        var out = content
        let table = lookupTable(brightness: recipe.brightness, contrast: recipe.contrast)
        let adjusts = table != identityTable
        var background = [recipe.background.red, recipe.background.green, recipe.background.blue, 255]
        out.withVImageBuffer { buffer in
            let flags = vImage_Flags(kvImageNoFlags)
            if adjusts {
                // The table must see real colours, not ones dimmed by their own alpha.
                vImageUnpremultiplyData_RGBA8888(&buffer, &buffer, flags)
                vImageTableLookUp_ARGB8888(&buffer, &buffer, table, table, table, identityTable, flags)
            }
            vImageFlatten_RGBA8888(&buffer, &buffer, &background, !adjusts, flags)
        }
        return out
    }

    static func invert(_ buffer: inout PixelBuffer) {
        buffer.withVImageBuffer { image in
            _ = vImageTableLookUp_ARGB8888(
                &image, &image, invertTable, invertTable, invertTable, identityTable, vImage_Flags(kvImageNoFlags)
            )
        }
    }
}

extension PixelBuffer {
    /// Lends the pixels to vImage for in-place work.
    mutating func withVImageBuffer(_ body: (inout vImage_Buffer) -> Void) {
        let (width, height) = (width, height)
        bytes.withUnsafeMutableBytes { pointer in
            var buffer = vImage_Buffer(
                data: pointer.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width),
                rowBytes: width * PixelBuffer.bytesPerPixel
            )
            body(&buffer)
        }
    }
}
