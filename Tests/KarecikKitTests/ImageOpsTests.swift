import CoreGraphics
import Testing
@testable import KarecikKit

@Suite struct ImageOpsTests {
    /// Red top left, green top right, blue bottom left, black bottom right.
    let quarters = picture(40, 20) { c in c.box(red, 0, 0, 20, 10); c.box(green, 20, 0, 20, 10); c.box(blue, 0, 10, 20, 10); c.box(black, 20, 10, 20, 10) }

    func corners(_ image: CGImage?) -> [RGBA] {
        let b = PixelBuffer(image!)!
        return [b.color(x: 1, y: 1), b.color(x: b.width - 2, y: 1), b.color(x: 1, y: b.height - 2), b.color(x: b.width - 2, y: b.height - 2)]
    }

    @Test func turnsAndFlips() {
        #expect(corners(quarters) == [red, green, blue, black])
        #expect(corners(ImageOps.rotate(quarters, clockwise: true)) == [blue, red, black, green])
        #expect(corners(ImageOps.rotate(quarters, clockwise: false)) == [green, black, red, blue])
        #expect(corners(ImageOps.flip(quarters, horizontal: true)) == [green, red, black, blue])
        #expect(corners(ImageOps.flip(quarters, horizontal: false)) == [blue, black, red, green])
        #expect(ImageOps.rotate(quarters, clockwise: true)!.width == 20)
    }

    @Test func cropsInsideTheImage() {
        #expect(ImageOps.crop(quarters, to: CGRect(x: 30, y: -5, width: 100, height: 10))?.width == 10)
        #expect(ImageOps.crop(quarters, to: CGRect(x: 90, y: 0, width: 5, height: 5)) == nil)
    }

    @Test func cutsOutTheMiddle() {
        let bands = picture(30, 90) { c in c.box(red, 0, 0, 30, 30); c.box(green, 0, 30, 30, 30); c.box(blue, 0, 60, 30, 30) }
        let cut = PixelBuffer(ImageOps.cutOut(bands, .rows(30..<60))!)!
        #expect(cut.height == 60 && cut.color(x: 5, y: 29) == red && cut.color(x: 5, y: 30) == blue)
        let spaced = PixelBuffer(ImageOps.cutOut(bands, .rows(30..<60), gap: .space(10))!)!
        #expect(spaced.height == 70 && spaced.color(x: 5, y: 35).a == 0 && spaced.color(x: 5, y: 40) == blue)
        let torn = PixelBuffer(ImageOps.cutOut(bands, .rows(30..<60), gap: .torn(8))!)!
        #expect(torn.height == 68 && torn.color(x: 15, y: 10) == red && torn.color(x: 15, y: 60) == blue)
        #expect(ImageOps.cutOut(bands, .rows(0..<30))?.height == 60 && ImageOps.cutOut(bands, .rows(0..<90)) == nil)
        let columns = ImageOps.cutOut(quarters, .columns(10..<30))
        #expect(columns?.width == 20 && corners(columns) == [red, green, blue, black])
    }

    @Test func resizes() {
        let small = ImageOps.resize(picture(400, 400, blue), to: CGSize(width: 37, height: 50))!
        #expect(small.width == 37 && small.height == 50 && corners(small).allSatisfy { close($0, blue) })
        #expect(corners(ImageOps.resize(quarters, to: CGSize(width: 400, height: 200))) == [red, green, blue, black])
    }

    @Test func appendsOnEverySide() {
        let extra = picture(10, 10, blue), base = picture(20, 20, red)
        for edge in ImageOps.Edge.allCases {
            let (image, origin) = ImageOps.append(extra, to: base, edge: edge, spacing: 4)!
            let b = PixelBuffer(image)!, sideways = edge == .left || edge == .right
            #expect(b.width == (sideways ? 34 : 20) && b.height == (sideways ? 20 : 34))
            #expect(b.color(x: Int(origin.x) + 10, y: Int(origin.y) + 10) == red)
            #expect(origin == (edge == .left ? CGPoint(x: 14, y: 0) : edge == .top ? CGPoint(x: 0, y: 14) : .zero))
        }
        #expect(PixelBuffer(ImageOps.append(extra, to: base, edge: .right, background: green)!.image)!.color(x: 25, y: 1) == green)
    }

    @Test func erasesAndTrims() {
        let page = picture(100, 80) { $0.box(red, 30, 20, 25, 15) }
        #expect(ImageOps.autoCrop(page) == CGRect(x: 30, y: 20, width: 25, height: 15))
        #expect(ImageOps.autoCrop(picture(10, 10)) == nil && ImageOps.autoCrop(quarters) == nil)
        #expect(ImageOps.autoCrop(ImageOps.erase(page, CGRect(x: 25, y: 15, width: 40, height: 30))!) == nil)
    }

    @Test func findsColors() {
        let text = picture(200, 60, RGBA(hex: 0xF4F5F7)) { c in
            let a = object(.text) { $0.text = "Color me"; $0.style.fontSize = 36 }
            TextLayout.Block(a, color: RGBA(hex: 0x1D6BF2)).draw(at: CGPoint(x: 10, y: 5), in: c)
        }
        let b = PixelBuffer(text)!, found = ImageOps.textColors(b, in: b.bounds)!
        #expect(close(found.text, RGBA(hex: 0x1D6BF2), 0.02) && close(found.background, RGBA(hex: 0xF4F5F7), 0.01))
        let mean = ImageOps.averageColor(PixelBuffer(quarters)!, in: CGRect(x: 0, y: 0, width: 20, height: 20))!
        #expect(close(mean, RGBA(0.5, 0, 0.5), 0.01))
    }
}

@Suite struct MeasureTests {
    let page = PixelBuffer(picture(200, 100) { c in c.box(blue, 40, 20, 60, 30); c.box(white, 60, 30, 10, 10) })!

    @Test func distancesToEdges() {
        let e = Measure.edges(from: CGPoint(x: 20, y: 30), in: page)!
        #expect(e.right == 19 && e.left == 20 && e.up == 30 && e.down == 69 && e.width == 40)
        #expect(Measure.edges(from: CGPoint(x: 45, y: 25), in: page)!.rect == CGRect(x: 40, y: 20, width: 60, height: 30))
        #expect(Measure.edges(from: CGPoint(x: 200, y: 0), in: page) == nil)
    }

    @Test func selectionsSnapToContent() {
        let object = CGRect(x: 40, y: 20, width: 60, height: 30)
        #expect(Measure.snapRect(around: CGRect(x: 10, y: 5, width: 150, height: 80), in: page) == object)
        let empty = CGRect(x: 110, y: 10, width: 50, height: 50)
        #expect(Measure.snapRect(around: empty, in: page) == empty)
    }

    @Test func objectsUnderThePointer() {
        #expect(Measure.objectRect(at: CGPoint(x: 42, y: 22), in: page) == CGRect(x: 40, y: 20, width: 60, height: 30))
        #expect(Measure.objectRect(at: CGPoint(x: 65, y: 35), in: page) == CGRect(x: 60, y: 30, width: 10, height: 10))
        #expect(Measure.objectRect(at: CGPoint(x: 0, y: 0), in: page) == page.bounds)
    }

    @Test func readsColorsUnderAlpha() {
        let b = PixelBuffer(picture(4, 4, nil, opaque: false) { $0.box(RGBA(1, 0, 0, 0.5), 0, 0, 2, 4) })!
        #expect(close(b.color(x: 0, y: 0), RGBA(1, 0, 0, 0.5), 0.01) && b.color(x: 3, y: 0).a == 0 && b.color(x: -1, y: 0).a == 0)
    }
}
