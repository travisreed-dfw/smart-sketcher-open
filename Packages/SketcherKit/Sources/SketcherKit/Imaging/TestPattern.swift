/// The hardware confirmation image (SPEC §4.4, M0 checklist). Each element answers
/// one question about a real projector:
///
/// - a 1-pixel magenta border: do all 160 columns and 128 rows arrive?
/// - blue edge steps in the middle of each side, 1, 2, 3 and 4 pixels thick, with a
///   1-pixel blue line just inside them for comparison: a 1-pixel line at the very
///   edge is hard to see, so count the steps instead. Four steps, the thinnest as thin
///   as the comparison line, means nothing is cut off; each missing step is one lost
///   row or column;
/// - corner squares (top-left red, top-right green, bottom-left blue, bottom-right
///   yellow): orientation, mirroring and colour channel order;
/// - eight colour bars: colour accuracy;
/// - a circle: are projected pixels square?
/// - a letter F: catches any flip or rotation at a glance;
/// - ticks down the left edge every 16 rows: which rows are missing, if any.
public enum TestPattern {
    public static let cornerSize = 10
    /// Edge steps: how many, how long each runs along the edge, and how far in the
    /// comparison line sits.
    public static let edgeStepCount = 4
    public static let edgeStepLength = 8
    public static let edgeReferenceInset = 6
    public static let edgeColour: (UInt8, UInt8, UInt8) = (0, 0, 255)

    public static let barColours: [(UInt8, UInt8, UInt8)] = [
        (255, 255, 255), (255, 255, 0), (0, 255, 255), (0, 255, 0),
        (255, 0, 255), (255, 0, 0), (0, 0, 255), (0, 0, 0),
    ]

    public static func frame() -> Frame {
        let width = Frame.width
        let height = Frame.height
        var rgba = [UInt8](repeating: 255, count: width * height * 4)

        func set(_ x: Int, _ y: Int, _ colour: (UInt8, UInt8, UInt8)) {
            guard (0..<width).contains(x), (0..<height).contains(y) else { return }
            let index = (y * width + x) * 4
            rgba[index] = colour.0
            rgba[index + 1] = colour.1
            rgba[index + 2] = colour.2
        }
        func fill(x: Range<Int>, y: Range<Int>, _ colour: (UInt8, UInt8, UInt8)) {
            for row in y { for column in x { set(column, row, colour) } }
        }
        let black: (UInt8, UInt8, UInt8) = (0, 0, 0)
        let edge: (UInt8, UInt8, UInt8) = (255, 0, 255)

        // Border and bottom-right corner are coloured, not black: a projector shows
        // black as no light at all, so black edges cannot be seen (found on hardware).
        fill(x: 0..<width, y: 0..<1, edge)
        fill(x: 0..<width, y: (height - 1)..<height, edge)
        fill(x: 0..<1, y: 0..<height, edge)
        fill(x: (width - 1)..<width, y: 0..<height, edge)

        // Corner squares, just inside the border.
        let size = cornerSize
        fill(x: 1..<(1 + size), y: 1..<(1 + size), (255, 0, 0))
        fill(x: (width - 1 - size)..<(width - 1), y: 1..<(1 + size), (0, 255, 0))
        fill(x: 1..<(1 + size), y: (height - 1 - size)..<(height - 1), (0, 0, 255))
        fill(x: (width - 1 - size)..<(width - 1), y: (height - 1 - size)..<(height - 1), (255, 255, 0))

        // Colour bars: eight bars, 15 px wide, outlined so the white bar is visible.
        let barWidth = 15
        let barsX = 20
        let barsY = 16..<32
        for (index, colour) in barColours.enumerated() {
            fill(x: (barsX + index * barWidth)..<(barsX + (index + 1) * barWidth), y: barsY, colour)
        }
        let barsEnd = barsX + barColours.count * barWidth
        fill(x: (barsX - 1)..<(barsEnd + 1), y: (barsY.lowerBound - 1)..<barsY.lowerBound, black)
        fill(x: (barsX - 1)..<(barsEnd + 1), y: barsY.upperBound..<(barsY.upperBound + 1), black)
        fill(x: (barsX - 1)..<barsX, y: barsY, black)
        fill(x: barsEnd..<(barsEnd + 1), y: barsY, black)

        // Circle outline, 2 px thick: centre (64, 80), radius 34.
        let centreX = 64, centreY = 80, radius = 34
        for y in (centreY - radius - 1)...(centreY + radius + 1) {
            for x in (centreX - radius - 1)...(centreX + radius + 1) {
                let distanceSquared = (x - centreX) * (x - centreX) + (y - centreY) * (y - centreY)
                if distanceSquared <= radius * radius, distanceSquared >= (radius - 2) * (radius - 2) {
                    set(x, y, black)
                }
            }
        }

        // Letter F, right of the circle.
        fill(x: 116..<121, y: 56..<104, black) // stem
        fill(x: 116..<144, y: 56..<61, black) // top bar
        fill(x: 116..<136, y: 76..<81, black) // middle bar

        // Row ticks every 16 rows on the left edge; longer every 64. Row 0 is the border.
        for row in stride(from: 16, to: height, by: 16) {
            let length = row % 64 == 0 ? 8 : 4
            fill(x: 12..<(12 + length), y: row..<(row + 1), black)
        }

        // Edge steps and their comparison lines, centred on each side.
        let run = edgeStepCount * edgeStepLength
        let startX = (width - run) / 2, startY = (height - run) / 2
        let inset = edgeReferenceInset
        for step in 0..<edgeStepCount {
            let thickness = step + 1
            let along = step * edgeStepLength
            let xs = (startX + along)..<(startX + along + edgeStepLength)
            let ys = (startY + along)..<(startY + along + edgeStepLength)
            fill(x: xs, y: 0..<thickness, edgeColour) // top
            fill(x: xs, y: (height - thickness)..<height, edgeColour) // bottom
            fill(x: 0..<thickness, y: ys, edgeColour) // left
            fill(x: (width - thickness)..<width, y: ys, edgeColour) // right
        }
        fill(x: startX..<(startX + run), y: inset..<(inset + 1), edgeColour)
        fill(x: startX..<(startX + run), y: (height - 1 - inset)..<(height - inset), edgeColour)
        fill(x: inset..<(inset + 1), y: startY..<(startY + run), edgeColour)
        fill(x: (width - 1 - inset)..<(width - inset), y: startY..<(startY + run), edgeColour)

        return Frame(rgba: rgba)!
    }
}
