import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Testing
@testable import Karecik

/// Black text on white; points are pixels from the top left.
private func page(width: Int, height: Int, _ lines: [(String, CGFloat, CGFloat)], code: String? = nil) -> CGImage {
    let ctx = ImageCoding.context(width: width, height: height)!
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    if let code {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(code.utf8)
        let output = filter.outputImage!.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let image = CIContext().createCGImage(output, from: output.extent)!
        ctx.draw(image, in: CGRect(x: width - image.width - 40, y: 40, width: image.width, height: image.height))
    }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    for (text, x, y) in lines {
        (text as NSString).draw(at: CGPoint(x: x, y: CGFloat(height) - y - 34),
                                withAttributes: [.font: NSFont.systemFont(ofSize: 28), .foregroundColor: NSColor.black])
    }
    NSGraphicsContext.current = nil
    return ctx.makeImage()!
}

@MainActor @Suite(.serialized) struct TextRecognizerTests {
    @Test func readsTextCodesAndBoxes() async throws {
        let image = page(width: 900, height: 400, [("Quarterly planning notes", 40, 60), ("Budget review on Friday", 40, 120)],
                         code: "https://example.com/karecik")
        let result = try await TextRecognizer.recognize(image, languages: ["en-US"])
        #expect(result.string(keepLineBreaks: true)
            == "Quarterly planning notes\nBudget review on Friday\nhttps://example.com/karecik")
        #expect(result.codes == ["https://example.com/karecik"])
        let line = try #require(result.lines.first)
        #expect(line.rect.minX > 20 && line.rect.minX < 70 && line.rect.minY > 40 && line.rect.minY < 90)
        let word = try #require(line.text.range(of: "planning"))
        let box = try #require(line.box(word))
        #expect(box.minX > line.rect.minX && box.maxX < line.rect.maxX)
    }

    @Test func readsColumnsOneAfterTheOther() async throws {
        let left = ["The first column begins", "and keeps going down", "until it finally stops"]
        let right = ["A second column starts", "with its own sentences", "and ends down here too"]
        let lines = left.enumerated().map { ($1, CGFloat(40), CGFloat(60 + $0 * 46)) }
            + right.enumerated().map { ($1, CGFloat(640), CGFloat(60 + $0 * 46)) }
        let result = try await TextRecognizer.recognize(page(width: 1200, height: 300, lines), languages: ["en-US"])
        #expect(result.lines.map(\.text) == left + right)
    }

    @Test func readsVeryTallPicturesInSlices() async throws {
        let marks: [(String, CGFloat, CGFloat)] = [("Top of the page", 40, 60), ("Right on the seam", 40, 3070),
                                                  ("Bottom of the page", 40, 7800)]
        let result = try await TextRecognizer.recognize(page(width: 800, height: 7900, marks), languages: ["en-US"])
        #expect(result.lines.map(\.text) == marks.map(\.0))
        #expect(abs(result.lines[2].rect.minY - 7800) < 30)
    }
}

@Test func joiningLinesMendsHyphenatedWords() {
    func line(_ text: String, _ y: CGFloat) -> RecognizedText.Line {
        .init(text: text, rect: CGRect(x: 0, y: y, width: 100, height: 10), box: { _ in nil })
    }
    let text = RecognizedText(lines: [line("A screen-", 0), line("shot of the", 20), line("Anglo-", 40), line("Saxon era", 60)])
    #expect(text.string(keepLineBreaks: false) == "A screenshot of the Anglo- Saxon era")
    #expect(text.string(keepLineBreaks: true) == "A screen-\nshot of the\nAnglo-\nSaxon era")
}

@Test func tablesReadAcrossAndTilesCoverOnce() {
    let cells = [(0.0, 0.0), (300, 0), (0, 20), (300, 20), (0, 40), (300, 40)].map { CGRect(x: $0.0, y: $0.1, width: 40, height: 10) }
    #expect(ReadingOrder.sorted(cells, rect: { $0 }) == cells)
    let tiles = Tiles.split(width: 1000, height: 9000)
    for y in stride(from: CGFloat(0), to: 9000, by: 7) {
        #expect(tiles.filter { $0.core.contains(y) }.count == 1)
    }
}
