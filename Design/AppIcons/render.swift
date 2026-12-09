// Renders Design/AppIcons/svg/*.svg to 1024 x 1024 PNGs in Design/AppIcons/png.
// Run:  swift Design/AppIcons/render.swift
import AppKit

let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let source = here.appendingPathComponent("svg")
let output = here.appendingPathComponent("png")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let size = 1024
for url in try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
where url.pathExtension == "svg" {
    guard let image = NSImage(contentsOf: url) else { fatalError("cannot read \(url.lastPathComponent)") }
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    bitmap.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()
    let name = url.deletingPathExtension().lastPathComponent
    try bitmap.representation(using: .png, properties: [:])!
        .write(to: output.appendingPathComponent("\(name).png"))
    print("rendered", name)
}
