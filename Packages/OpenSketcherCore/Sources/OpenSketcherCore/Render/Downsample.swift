/// The line-preserving downsample (SPEC §4.6).
///
/// A plain box average turns a thin dark line into pale grey, which a child cannot
/// trace. So each output pixel looks at its block of sub-pixels: if the block is
/// near-neutral (black, white and greys — line art), the darkest sub-pixel wins and
/// strokes stay crisp; if the block has real colour (a photo, a coloured fill), it is
/// averaged as usual so colours are not darkened.
enum Downsample {
    /// A sub-pixel is "near-neutral" when its channels differ by no more than this.
    static let neutralTolerance = 24

    static func linePreserving(_ source: PixelBuffer, factor: Int) -> PixelBuffer {
        precondition(factor >= 1 && source.width % factor == 0 && source.height % factor == 0)
        guard factor > 1 else { return source }
        let (width, height) = (source.width / factor, source.height / factor)
        let samples = factor * factor
        var out = [UInt8](repeating: 255, count: width * height * PixelBuffer.bytesPerPixel)
        let rowBytes = source.width * PixelBuffer.bytesPerPixel
        // Written with raw pointers and wrapping arithmetic: this loop runs for every
        // live preview, and checked code is many times slower in debug builds.
        source.bytes.withUnsafeBufferPointer { input in
            out.withUnsafeMutableBufferPointer { output in
                guard var block = input.baseAddress, var target = output.baseAddress else { return }
                for _ in 0..<height {
                    for x in 0..<width {
                        var (sumRed, sumGreen, sumBlue) = (0, 0, 0)
                        var darkestLuma = Int.max
                        var darkest = block + x &* factor &* PixelBuffer.bytesPerPixel
                        var neutral = true
                        var row = darkest
                        for _ in 0..<factor {
                            var pixel = row
                            for _ in 0..<factor {
                                let (red, green, blue) = (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
                                sumRed &+= red
                                sumGreen &+= green
                                sumBlue &+= blue
                                let high = red > green ? (red > blue ? red : blue) : (green > blue ? green : blue)
                                let low = red < green ? (red < blue ? red : blue) : (green < blue ? green : blue)
                                if high &- low > neutralTolerance { neutral = false }
                                let luma = red &* 299 &+ green &* 587 &+ blue &* 114
                                if luma < darkestLuma {
                                    darkestLuma = luma
                                    darkest = pixel
                                }
                                pixel += PixelBuffer.bytesPerPixel
                            }
                            row += rowBytes
                        }
                        if neutral {
                            target[0] = darkest[0]
                            target[1] = darkest[1]
                            target[2] = darkest[2]
                        } else {
                            let half = samples / 2
                            target[0] = UInt8(truncatingIfNeeded: (sumRed &+ half) / samples)
                            target[1] = UInt8(truncatingIfNeeded: (sumGreen &+ half) / samples)
                            target[2] = UInt8(truncatingIfNeeded: (sumBlue &+ half) / samples)
                        }
                        target += PixelBuffer.bytesPerPixel
                    }
                    block += rowBytes &* factor
                }
            }
        }
        return PixelBuffer(width: width, height: height, bytes: out)
    }

    /// How strongly `coverage` darkens a partly covered pixel: at 2, a stroke half a
    /// projector pixel wide is already full ink.
    static let coverageGain = 2

    /// The downsample for text and drawings. Each output pixel takes the share of its block that is
    /// ink, doubled: letters keep the weight the font gave them, dotted fonts keep
    /// their dots, and a hairline still shows as grey instead of vanishing.
    /// `linePreserving` would turn every pixel a stroke touches black, which makes
    /// all type look bold (found on hardware).
    ///
    /// - Parameter lightInk: the picture is inverted, so the ink is the light part.
    /// - Parameter gain: how much the ink share is multiplied by. Text doubles it so
    ///   a hairline still shows. Drawings use 1, the plain share: their strokes are
    ///   already widened to survive, and doubling made them a pixel fatter again.
    static func coverage(
        _ source: PixelBuffer, factor: Int, lightInk: Bool = false, gain: Int = coverageGain
    ) -> PixelBuffer {
        precondition(factor >= 1 && source.width % factor == 0 && source.height % factor == 0)
        guard factor > 1 else { return source }
        let (width, height) = (source.width / factor, source.height / factor)
        let full = factor * factor * 255
        var out = [UInt8](repeating: 255, count: width * height * PixelBuffer.bytesPerPixel)
        let rowBytes = source.width * PixelBuffer.bytesPerPixel
        source.bytes.withUnsafeBufferPointer { input in
            out.withUnsafeMutableBufferPointer { output in
                guard var block = input.baseAddress, var target = output.baseAddress else { return }
                for _ in 0..<height {
                    for x in 0..<width {
                        var (sumRed, sumGreen, sumBlue) = (0, 0, 0)
                        var row = block + x &* factor &* PixelBuffer.bytesPerPixel
                        for _ in 0..<factor {
                            var pixel = row
                            for _ in 0..<factor {
                                sumRed &+= Int(pixel[0])
                                sumGreen &+= Int(pixel[1])
                                sumBlue &+= Int(pixel[2])
                                pixel += PixelBuffer.bytesPerPixel
                            }
                            row += rowBytes
                        }
                        target[0] = boosted(sumRed, full: full, lightInk: lightInk, gain: gain)
                        target[1] = boosted(sumGreen, full: full, lightInk: lightInk, gain: gain)
                        target[2] = boosted(sumBlue, full: full, lightInk: lightInk, gain: gain)
                        target += PixelBuffer.bytesPerPixel
                    }
                    block += rowBytes &* factor
                }
            }
        }
        return PixelBuffer(width: width, height: height, bytes: out)
    }

    /// One channel of one output pixel: `sum` is the block's total, `full` what an
    /// all-white block would total.
    private static func boosted(_ sum: Int, full: Int, lightInk: Bool, gain: Int) -> UInt8 {
        let ink = min(full, (lightInk ? sum : full &- sum) &* gain)
        let level = lightInk ? ink : full &- ink
        return UInt8(truncatingIfNeeded: (level &* 255 &+ full / 2) / full)
    }
}
