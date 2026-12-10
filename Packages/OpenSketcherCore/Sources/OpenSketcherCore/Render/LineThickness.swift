import Accelerate

/// Grows or shrinks dark strokes with neighbourhood minimum / maximum passes
/// (SPEC §4.6). One pass moves every stroke edge by one pixel.
enum LineThickness {
    /// Positive `passes` thicken dark strokes, negative thin them.
    static func apply(_ buffer: inout PixelBuffer, passes: Int) {
        guard passes != 0 else { return }
        // `passes` 3 x 3 passes equal one pass with a (2 * passes + 1) square.
        let kernel = vImagePixelCount(2 * abs(passes) + 1)
        var source = buffer
        source.withVImageBuffer { input in
            buffer.withVImageBuffer { output in
                let flags = vImage_Flags(kvImageNoFlags)
                if passes > 0 {
                    vImageMin_ARGB8888(&input, &output, nil, 0, 0, kernel, kernel, flags)
                } else {
                    vImageMax_ARGB8888(&input, &output, nil, 0, 0, kernel, kernel, flags)
                }
            }
        }
    }
}
