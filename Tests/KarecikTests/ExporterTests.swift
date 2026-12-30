import AppKit
import CoreText
import ImageIO
import KarecikKit
import Testing
@testable import Karecik

/// Noise with soft gradients, the way a photo looks to the encoder.
private func photo() -> CGImage {
    let ctx = ImageCoding.context(width: 320, height: 200)!
    let pixels = ctx.data!.bindMemory(to: UInt8.self, capacity: ctx.bytesPerRow * 200)
    for i in 0..<(ctx.bytesPerRow * 200) { pixels[i] = i % 4 == 3 ? 255 : UInt8.random(in: 60...200) }
    return ctx.makeImage()!
}

@Test func autoFormatPicksPNGForInterfacesAndJPEGForPhotos() throws {
    let interface = SampleArt.image(.browser, width: 960, height: 600)
    #expect(Encoding.encode(interface, format: .auto, dpi: 144, quality: 0.8)?.ext == "png")
    #expect(Encoding.encode(photo(), format: .auto, dpi: 72, quality: 0.8)?.ext == "jpg")
}

@Test func retinaDPIGivesBackTheScale() throws {
    let data = try #require(Encoding.encode(photo(), format: .png, dpi: 144, quality: 1)).data
    let back = try #require(ImageCoding.load(data))
    #expect(back.scale == 2)
    #expect(back.image.width == 320)
}

@Test func existingFilesAreNeverReplaced() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("karecik-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let names = (0..<3).compactMap { _ in Exporter.writeUnique(Data([1]), name: "Shot", ext: "png", in: folder)?.lastPathComponent }
    #expect(names == ["Shot.png", "Shot 2.png", "Shot 3.png"])
}

@MainActor @Test func copyAndReadOnAPrivatePasteboard() throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    Exporter.copy(Shot(base: photo(), scale: 2), to: pasteboard)
    #expect(pasteboard.data(forType: .png) != nil)
    #expect(pasteboard.data(forType: .tiff) != nil)
    #expect(Exporter.clipboardImage(from: pasteboard)?.width == 320)
}

@Test func comparisonGIFHasTwoFramesOfOneSize() throws {
    let data = try #require(Exporter.comparisonGIF(before: photo(), after: SampleArt.image(.chat, width: 100, height: 100)))
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    #expect(CGImageSourceGetCount(source) == 2)
    #expect(CGImageSourceCreateImageAtIndex(source, 1, nil)?.width == 320)
}
