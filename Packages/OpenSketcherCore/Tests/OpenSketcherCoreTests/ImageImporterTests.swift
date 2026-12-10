import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import OpenSketcherCore

@Suite struct ImageImporterTests {
    private let picture = TestImages.quadrants(width: 100, height: 60)

    @Test(arguments: [UTType.png, .jpeg, .tiff, .gif, .bmp, .heic])
    func decodesEveryFormatImageIOWrites(_ type: UTType) throws {
        // HEIC encoding needs hardware some CI machines lack; decoding is what we test.
        let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        guard writable.contains(type.identifier) else { return }
        let prepared = try ImageImporter.prepare(TestImages.encoded(picture, as: type))
        #expect(prepared.pixelWidth == 100 && prepared.pixelHeight == 60)
        // Stored as PNG whatever came in.
        #expect(prepared.png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        let stored = try #require(PixelBuffer(cgImage: try decode(prepared.png)))
        #expect(stored.color(x: 10, y: 10).isClose(to: TestImages.red, tolerance: 40))
        #expect(stored.color(x: 90, y: 50).isClose(to: TestImages.yellow, tolerance: 40))
    }

    @Test func picturesAreReadable() {
        #expect(ImageImporter.isReadable(TestImages.encoded(picture, as: .png)))
        #expect(ImageImporter.isReadable(TestImages.encoded(picture, as: .gif)))
        #expect(ImageImporter.isReadable(Data("<svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8)))
    }

    @Test func thingsThatAreNotPicturesAreNotReadable() {
        #expect(!ImageImporter.isReadable(Data()))
        #expect(!ImageImporter.isReadable(Data("file:///Users/someone/cactus.gif".utf8)))
        #expect(!ImageImporter.isReadable(Data("https://example.com/cactus.gif".utf8)))
        #expect(!ImageImporter.isReadable(Data("%PDF-1.7".utf8)))
        #expect(!ImageImporter.isReadable(Data("<html><body>cactus</body></html>".utf8)))
    }

    @Test func decodesWebP() throws {
        // ImageIO reads WebP but cannot write it, so this one is a tiny canned file (1 x 1).
        let webp = try #require(Data(base64Encoded: "UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA=="))
        let prepared = try ImageImporter.prepare(webp)
        #expect(prepared.pixelWidth == 1 && prepared.pixelHeight == 1)
    }

    @Test func onlyTheFirstFrameOfAGIFIsKept() throws {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, 2, nil))
        CGImageDestinationAddImage(destination, TestImages.solid(TestImages.red, width: 20, height: 20), nil)
        CGImageDestinationAddImage(destination, TestImages.solid(TestImages.blue, width: 20, height: 20), nil)
        #expect(CGImageDestinationFinalize(destination))
        let prepared = try ImageImporter.prepare(data as Data)
        let stored = try #require(PixelBuffer(cgImage: try decode(prepared.png)))
        #expect(stored.color(x: 10, y: 10).isClose(to: TestImages.red, tolerance: 40))
    }

    @Test func largeImagesAreDownscaledToTheStoredLimit() throws {
        let big = TestImages.solid(TestImages.green, width: 3000, height: 1500)
        let prepared = try ImageImporter.prepare(TestImages.encoded(big))
        #expect(prepared.pixelWidth == ImageImporter.maxStoredDimension)
        #expect(prepared.pixelHeight == ImageImporter.maxStoredDimension / 2)
        let stored = try decode(prepared.png)
        #expect(stored.width == 2048 && stored.height == 1024)
    }

    @Test func smallImagesAreNotEnlarged() throws {
        let prepared = try ImageImporter.prepare(TestImages.encoded(picture))
        #expect(prepared.pixelWidth == 100)
    }

    @Test func cameraRotationIsApplied() throws {
        // EXIF orientation 6: the stored pixels lie on their side; upright is 60 x 100.
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, picture, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let prepared = try ImageImporter.prepare(data as Data)
        #expect(prepared.pixelWidth == 60 && prepared.pixelHeight == 100)
    }

    private func pixels(of png: Data) throws -> PixelBuffer {
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return try #require(PixelBuffer(cgImage: image))
    }

    @Test func aWidePhotoIsCutToItsMiddleSquare() throws {
        // Left third red, middle third green, right third blue: only green survives.
        let wide = TestImages.image(width: 180, height: 60) { x, _ in
            x < 60 ? TestImages.red : x < 120 ? TestImages.green : TestImages.blue
        }
        let data = try #require(ImageImporter.centredSquare(TestImages.encoded(wide)))
        let square = try ImageImporter.prepare(data)
        #expect(square.pixelWidth == 60 && square.pixelHeight == 60)
        let pixels = try pixels(of: square.png)
        for x in [4, 30, 55] {
            #expect(pixels.color(x: x, y: 30).isClose(to: TestImages.green, tolerance: 40))
        }
    }

    @Test func aTallPhotoIsCutToItsMiddleSquare() throws {
        let tall = TestImages.image(width: 60, height: 180) { _, y in
            y < 60 ? TestImages.red : y < 120 ? TestImages.green : TestImages.blue
        }
        let data = try #require(ImageImporter.centredSquare(TestImages.encoded(tall, as: .jpeg)))
        let square = try ImageImporter.prepare(data)
        #expect(square.pixelWidth == 60 && square.pixelHeight == 60)
        let pixels = try pixels(of: square.png)
        #expect(pixels.color(x: 30, y: 6).isClose(to: TestImages.green, tolerance: 40))
        #expect(pixels.color(x: 30, y: 54).isClose(to: TestImages.green, tolerance: 40))
    }

    @Test func aSquareIsCutFromThePhotoAsItIsSeenNotAsItIsStored() throws {
        // Orientation 6: stored 100 x 60 on its side, seen as 60 x 100.
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, picture, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let square = try ImageImporter.prepare(try #require(ImageImporter.centredSquare(data as Data)))
        #expect(square.pixelWidth == 60 && square.pixelHeight == 60)
    }

    @Test func noSquareFromBytesThatAreNotAPicture() {
        #expect(ImageImporter.centredSquare(Data("not a picture".utf8)) == nil)
    }

    @Test func refusesEmptyData() {
        #expect(throws: ImportError.empty) { try ImageImporter.prepare(Data()) }
    }

    @Test func refusesFilesOverTheByteCap() {
        #expect(ImageImporter.maxByteCount == 20 * 1024 * 1024)
        #expect(throws: ImportError.fileTooLarge) {
            try ImageImporter.prepare(Data(count: ImageImporter.maxByteCount + 1))
        }
    }

    @Test func refusesImagesOverThePixelCap() {
        // Small on disk, enormous once decoded.
        let wide = TestImages.solid(.white, width: ImageImporter.maxPixelDimension + 1, height: 1)
        #expect(throws: ImportError.dimensionsTooLarge) { try ImageImporter.prepare(TestImages.encoded(wide)) }
        #expect(ImageImporter.maxPixelDimension * ImageImporter.maxPixelDimension > ImageImporter.maxPixelCount)
    }

    @Test func refusesPDFWithItsOwnError() throws {
        #expect(ImageImporter.format(of: try makePDF()) == .pdf)
        #expect(throws: ImportError.pdfNotSupported) { try ImageImporter.prepare(try makePDF()) }
    }

    @Test func refusesThingsThatAreNotImages() {
        #expect(throws: ImportError.unsupportedFormat) { try ImageImporter.prepare(Data("just some text".utf8)) }
        #expect(throws: ImportError.self) { try ImageImporter.prepare(Data((0..<512).map { UInt8($0 % 251) })) }
    }

    @Test func refusesATruncatedImage() {
        let whole = TestImages.encoded(TestImages.photo())
        #expect(throws: ImportError.self) { try ImageImporter.prepare(whole.prefix(40)) }
    }

    @Test func tellsFormatsApartFromTheirBytes() {
        #expect(ImageImporter.format(of: TestImages.encoded(picture)) == .raster)
        #expect(ImageImporter.format(of: Data("<?xml version=\"1.0\"?>\n<svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8)) == .svg)
        #expect(ImageImporter.format(of: Data("\u{FEFF}  <svg/>".utf8)) == .svg)
        #expect(ImageImporter.format(of: Data("a story about <svg".utf8)) == .raster)
    }

    private func decode(_ png: Data) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private func makePDF() throws -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 100, height: 100)
        let consumer = try #require(CGDataConsumer(data: data))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 10, y: 10, width: 50, height: 50))
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}
