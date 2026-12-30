import AppKit
@testable import KarecikKit

/// SplitMix64, so every run sees the same pictures.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Top-left origin drawing into a BGRA picture.
func stitchPicture(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: PixelCanvas.bitmapInfo)!
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    draw(context)
    return context.makeImage()!
}

func fill(_ context: CGContext, _ rect: CGRect, _ white: CGFloat) {
    context.setFillColor(CGColor(srgbRed: white, green: white, blue: white, alpha: 1))
    context.fill(rect)
}

/// Draws an upright image in a flipped context.
func blit(_ context: CGContext, _ image: CGImage, at point: CGPoint) {
    context.saveGState()
    context.translateBy(x: point.x, y: point.y + CGFloat(image.height))
    context.scaleBy(x: 1, y: -1)
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    context.restoreGState()
}

func bytes(_ image: CGImage) -> [UInt8] {
    let canvas = PixelCanvas(width: image.width, rows: image.height, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
    _ = canvas.draw(image)
    return Array(UnsafeRawBufferPointer(start: canvas.base, count: canvas.bytesPerRow * canvas.rows))
}

/// First row that differs by more than `tolerance` in any channel, or nil.
func firstDifference(_ a: CGImage, _ b: CGImage, rows: Range<Int>? = nil, tolerance: Int = 0) -> Int? {
    guard a.width == b.width, a.height == b.height else { return -1 }
    let pa = bytes(a), pb = bytes(b), stride = a.width * 4
    return pa.withUnsafeBytes { x in
        pb.withUnsafeBytes { y in
            (rows ?? 0..<a.height).first { row in
                let p = x.baseAddress! + row * stride, q = y.baseAddress! + row * stride
                if memcmp(p, q, stride) == 0 { return false }
                return (0..<stride).contains { abs(Int(x[row * stride + $0]) - Int(y[row * stride + $0])) > tolerance }
            }
        }
    }
}

enum Page {
    private static let words = "frame light quiet river paper signal orange window margin copper lantern sketch measure harbor pixel gentle summit thread velvet north".split(separator: " ")

    static func text(_ context: CGContext, _ string: String, x: CGFloat, y: CGFloat, size: CGFloat = 13, white: CGFloat = 0.1) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
            .font: font, .foregroundColor: NSColor(white: white, alpha: 1),
        ]))
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: x, y: y + size)
        CTLineDraw(line, context)
    }

    /// Paragraphs, headings, and a few pictures.
    static func article(width: Int = 600, height: Int, seed: UInt64 = 7) -> CGImage {
        var random = SeededRandom(seed)
        return stitchPicture(width, height) { c in
            fill(c, CGRect(x: 0, y: 0, width: width, height: height), 1)
            var y: CGFloat = 14
            while y < CGFloat(height) {
                switch Int.random(in: 0..<12, using: &random) {
                case 0:
                    text(c, sentence(3, &random), x: 24, y: y + 10, size: 22)
                    y += 48
                case 1:
                    let tone = CGFloat.random(in: 0.3...0.8, using: &random)
                    fill(c, CGRect(x: 24, y: y, width: CGFloat(width) * 0.6, height: 70), tone)
                    y += 84
                case 2: y += 26
                default:
                    text(c, sentence(Int.random(in: 4...10, using: &random), &random), x: 24, y: y)
                    y += 19
                }
            }
        }
    }

    /// Rows that repeat exactly except for a short number.
    static func table(width: Int = 600, height: Int, rowHeight: Int = 24) -> CGImage {
        stitchPicture(width, height) { c in
            fill(c, CGRect(x: 0, y: 0, width: width, height: height), 1)
            for row in 0...(height / rowHeight) {
                let y = CGFloat(row * rowHeight)
                fill(c, CGRect(x: 0, y: y, width: CGFloat(width), height: 1), 0.85)
                text(c, "Status: ready", x: 20, y: y + 4)
                text(c, "Owner: nobody", x: 200, y: y + 4)
                text(c, "\(row * 7919 % 1000)", x: 420, y: y + 4)
            }
        }
    }

    static func sentence(_ count: Int, _ random: inout SeededRandom) -> String {
        (0..<count).map { _ in String(words.randomElement(using: &random)!) }.joined(separator: " ")
    }
}

/// A window onto a page, with the furniture real apps put around scrolling content.
struct Viewport {
    var page: CGImage
    var height = 400
    var header = 0
    var footer = 0
    var scrollBar = false
    var sidebar = 0
    var noise = 0

    var contentHeight: Int { height - header - footer }
    var end: Int { page.height - contentHeight }

    func frame(at offset: Int, extra: ((CGContext) -> Void)? = nil) -> CGImage {
        let width = page.width
        let image = stitchPicture(width, height) { c in
            fill(c, CGRect(x: 0, y: 0, width: width, height: height), 1)
            let top = max(0, offset), rows = min(contentHeight, page.height - top)
            if rows > 0, let part = page.cropping(to: CGRect(x: 0, y: top, width: width, height: rows)) {
                blit(c, part, at: CGPoint(x: 0, y: header + top - offset))
            }
            if sidebar > 0 {
                fill(c, CGRect(x: 0, y: 0, width: sidebar, height: height), 0.93)
                for i in 0..<(height / 28) { Page.text(c, "Item \(i * 37 % 91)", x: 10, y: CGFloat(i * 28 + 6)) }
            }
            if header > 0 {
                fill(c, CGRect(x: 0, y: 0, width: width, height: header), 0.2)
                Page.text(c, "Karecik  Home  Docs  About", x: 16, y: 8, size: 14, white: 1)
            }
            if footer > 0 {
                fill(c, CGRect(x: 0, y: height - footer, width: width, height: footer), 0.3)
                Page.text(c, "Accept  Decline  Learn more", x: 200, y: CGFloat(height - footer + 6), size: 14, white: 1)
            }
            if scrollBar {
                let length = max(20, height * contentHeight / page.height)
                let y = (height - length) * offset / max(1, end)
                fill(c, CGRect(x: width - 12, y: y, width: 8, height: length), 0.5)
            }
            extra?(c)
        }
        return noise == 0 ? image : noisy(image, seed: UInt64(bitPattern: Int64(offset)))
    }

    /// The picture a perfect stitch would give for a scroll from `from` to `to`.
    func expected(from: Int, to: Int) -> CGImage {
        let rows = to - from + contentHeight
        return stitchPicture(page.width, rows + header + footer) { c in
            blit(c, page.cropping(to: CGRect(x: 0, y: from, width: page.width, height: rows))!, at: CGPoint(x: 0, y: header))
            let plain = frame(at: from)
            if header > 0 { blit(c, plain.cropping(to: CGRect(x: 0, y: 0, width: page.width, height: header))!, at: .zero) }
            if footer > 0 {
                blit(c, plain.cropping(to: CGRect(x: 0, y: height - footer, width: page.width, height: footer))!, at: CGPoint(x: 0, y: header + rows))
            }
        }
    }

    private func noisy(_ image: CGImage, seed: UInt64) -> CGImage {
        var random = SeededRandom(seed)
        let canvas = PixelCanvas(width: image.width, rows: image.height, colorSpace: image.colorSpace!)!
        _ = canvas.draw(image)
        let words = canvas.base.assumingMemoryBound(to: UInt32.self)
        // Flip low bits only, so nothing overflows into the next channel.
        let mask = UInt32(noise) * 0x0001_0101
        for i in 0..<(image.width * image.height) where words[i] & 0xFF > 8 { words[i] ^= UInt32(truncatingIfNeeded: random.next()) & mask }
        return canvas.image(rows: 0..<image.height)!
    }
}
