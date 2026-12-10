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
}
