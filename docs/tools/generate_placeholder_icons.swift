#!/usr/bin/env swift
// Draws the PLACEHOLDER app icons into App/Assets.xcassets.
//
// Final artwork does not exist yet (SPEC §12, "Icon artwork"). These icons are
// deliberately plain and are stamped "PLACEHOLDER" so nobody mistakes them for
// the real thing. Replace the PNGs (keeping the file names) when artwork arrives.
//
// Usage, from the repository root:   swift docs/tools/generate_placeholder_icons.swift
// (or: make icons). Output is deterministic apart from PNG encoder details.

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct IconStyle {
    let name: String // asset name suffix; "" is the primary icon
    let top: (CGFloat, CGFloat, CGFloat)
    let bottom: (CGFloat, CGFloat, CGFloat)
    let ink: (CGFloat, CGFloat, CGFloat)
}

// The primary icon plus six alternates. Keep these names in step with
// ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES in project.yml.
let styles: [IconStyle] = [
    IconStyle(name: "", top: (0.30, 0.56, 0.95), bottom: (0.16, 0.36, 0.80), ink: (0.12, 0.20, 0.40)),
    IconStyle(name: "Blueprint", top: (0.10, 0.25, 0.55), bottom: (0.05, 0.14, 0.38), ink: (0.10, 0.25, 0.55)),
    IconStyle(name: "Chalkboard", top: (0.20, 0.33, 0.27), bottom: (0.11, 0.21, 0.17), ink: (0.14, 0.25, 0.20)),
    IconStyle(name: "Crayon", top: (0.96, 0.36, 0.33), bottom: (0.82, 0.20, 0.25), ink: (0.60, 0.12, 0.16)),
    IconStyle(name: "Midnight", top: (0.17, 0.17, 0.24), bottom: (0.05, 0.05, 0.09), ink: (0.10, 0.10, 0.16)),
    IconStyle(name: "Mint", top: (0.45, 0.86, 0.72), bottom: (0.22, 0.66, 0.56), ink: (0.10, 0.38, 0.32)),
    IconStyle(name: "Sunrise", top: (1.00, 0.72, 0.30), bottom: (0.96, 0.45, 0.26), ink: (0.62, 0.26, 0.10)),
]

func color(_ c: (CGFloat, CGFloat, CGFloat), _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: alpha)
}

/// Draws one square icon, opaque (iOS icons may not carry an alpha channel).
func render(_ style: IconStyle, size: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    let s = CGFloat(size)

    // Background gradient.
    let gradient = CGGradient(
        colorsSpace: space, colors: [color(style.top), color(style.bottom)] as CFArray, locations: [0, 1]
    )!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: s), end: CGPoint(x: 0, y: 0), options: [])

    // A sheet of paper in the projector's 160:128 proportions.
    let paperWidth = s * 0.62
    let paper = CGRect(
        x: (s - paperWidth) / 2, y: s * 0.30, width: paperWidth, height: paperWidth * 128 / 160
    )
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    ctx.addPath(CGPath(roundedRect: paper, cornerWidth: s * 0.03, cornerHeight: s * 0.03, transform: nil))
    ctx.fillPath()

    // A plain squiggle "drawing" on the paper.
    ctx.setStrokeColor(color(style.ink))
    ctx.setLineWidth(max(1, s * 0.03))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let steps = 48
    for i in 0 ... steps {
        let t = CGFloat(i) / CGFloat(steps)
        let x = paper.minX + paper.width * (0.14 + 0.72 * t)
        let y = paper.midY + paper.height * 0.24 * sin(t * .pi * 3)
        if i == 0 { ctx.move(to: CGPoint(x: x, y: y)) } else { ctx.addLine(to: CGPoint(x: x, y: y)) }
    }
    ctx.strokePath()

    // The stamp. Skipped at tiny sizes where it would only be noise.
    if size >= 128 {
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, s * 0.085, nil)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95),
            kCTKernAttributeName: s * 0.008,
        ]
        let line = CTLineCreateWithAttributedString(
            CFAttributedStringCreate(nil, "PLACEHOLDER" as CFString, attributes as CFDictionary)!
        )
        let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
        ctx.textPosition = CGPoint(x: (s - bounds.width) / 2 - bounds.minX, y: s * 0.13)
        CTLineDraw(line, ctx)
    }
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination), "could not write \(url.path)")
}

func writeJSON(_ object: Any, to url: URL) {
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    try! (data + Data("\n".utf8)).write(to: url)
}

let fileManager = FileManager.default
let catalog = URL(fileURLWithPath: fileManager.currentDirectoryPath)
    .appendingPathComponent("App/Assets.xcassets", isDirectory: true)
guard fileManager.fileExists(atPath: catalog.deletingLastPathComponent().path) else {
    FileHandle.standardError.write(Data("Run this from the repository root.\n".utf8))
    exit(1)
}
let info: [String: Any] = ["author": "xcode", "version": 1]

func folder(_ name: String) -> URL {
    let url = catalog.appendingPathComponent(name, isDirectory: true)
    try? fileManager.removeItem(at: url)
    try! fileManager.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

try! fileManager.createDirectory(at: catalog, withIntermediateDirectories: true)
writeJSON(["info": info], to: catalog.appendingPathComponent("Contents.json"))

// macOS wants every size listed; iOS takes the single 1024 pt image.
let macSizes: [(points: Int, scale: Int)] = [
    (16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2),
]

for style in styles {
    let assetName = style.name.isEmpty ? "AppIcon" : "AppIcon-\(style.name)"
    let iconSet = folder("\(assetName).appiconset")
    var images: [[String: Any]] = [
        ["filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"],
    ]
    writePNG(render(style, size: 1024), to: iconSet.appendingPathComponent("icon-1024.png"))

    // Only the primary icon ships on the Mac; alternates are an iOS feature (SPEC §7).
    if style.name.isEmpty {
        for (points, scale) in macSizes {
            let file = "mac-\(points)@\(scale)x.png"
            writePNG(render(style, size: points * scale), to: iconSet.appendingPathComponent(file))
            images.append([
                "filename": file, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)",
            ])
        }
    }
    writeJSON(["images": images, "info": info], to: iconSet.appendingPathComponent("Contents.json"))

    // A small ordinary image of each icon, for the icon picker (app icon sets
    // cannot be loaded as images) and for the Mac's running Dock icon.
    let previewName = style.name.isEmpty ? "IconPreview-Default" : "IconPreview-\(style.name)"
    let preview = folder("\(previewName).imageset")
    writePNG(render(style, size: 256), to: preview.appendingPathComponent("preview.png"))
    writeJSON(
        ["images": [["filename": "preview.png", "idiom": "universal"]], "info": info],
        to: preview.appendingPathComponent("Contents.json")
    )
}

print("Wrote \(styles.count) placeholder icons to \(catalog.path)")
