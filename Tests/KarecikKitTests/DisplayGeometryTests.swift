import CoreGraphics
import Testing
@testable import KarecikKit

private let retina = DisplayGeometry(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), scale: 2)
/// Left of and below the primary display, not Retina.
private let external = DisplayGeometry(frame: CGRect(x: -1920, y: -300, width: 1920, height: 1080), scale: 1)

@Test func globalAndLocalRoundTrip() {
    for display in [retina, external] {
        let p = CGPoint(x: display.frame.minX + 10.5, y: display.frame.maxY - 20)
        #expect(display.local(p) == CGPoint(x: 10.5, y: 20))
        #expect(display.global(display.local(p)) == p)
        let r = CGRect(x: 100, y: 50, width: 300, height: 200)
        #expect(display.local(display.global(r)) == r)
    }
    #expect(external.global(CGRect(x: 0, y: 0, width: 100, height: 40)) == CGRect(x: -1920, y: 740, width: 100, height: 40))
}

@Test func quartzFlip() {
    // A window at the top left of the external display: its top is 780 in AppKit, 202 in Quartz.
    let quartz = CGRect(x: -1920, y: 202, width: 400, height: 300)
    let appKit = DisplayGeometry.flip(quartz, primaryHeight: 982)
    #expect(appKit == CGRect(x: -1920, y: 480, width: 400, height: 300))
    #expect(external.local(appKit) == CGRect(x: 0, y: 0, width: 400, height: 300))
    #expect(DisplayGeometry.flip(appKit, primaryHeight: 982) == quartz)
}

@Test func edgesBelongToOneDisplay() {
    #expect(retina.contains(CGPoint(x: 0, y: 982)))
    #expect(!external.contains(CGPoint(x: 0, y: 500)))
    #expect(external.contains(CGPoint(x: -0.5, y: 500)))
    #expect(!retina.contains(CGPoint(x: 5, y: 0)))
}

@Test func pixelUnderCursor() {
    #expect(retina.pixel(at: CGPoint(x: 0, y: 982)) == .zero)
    #expect(retina.pixel(at: CGPoint(x: 10.5, y: 972)) == CGPoint(x: 21, y: 20))
    #expect(retina.pixel(at: CGPoint(x: 1511.99, y: 0.01)) == CGPoint(x: 3023, y: 1963))
    #expect(external.pixel(at: CGPoint(x: -5000, y: 5000)) == .zero)
    for display in [retina, external] {
        let pixel = CGPoint(x: 777, y: 333)
        #expect(display.pixel(at: display.center(ofPixel: pixel)) == pixel)
    }
}

@Test func alignmentSnapsAndClamps() {
    #expect(retina.aligned(CGRect(x: 10.2, y: 10.3, width: 20.1, height: 5)) == CGRect(x: 10, y: 10.5, width: 20.5, height: 5))
    #expect(external.aligned(CGRect(x: -30, y: 1000, width: 100, height: 500)) == CGRect(x: 0, y: 1000, width: 70, height: 80))
    #expect(external.aligned(CGRect(x: 3000, y: 0, width: 10, height: 10)).isEmpty)
    #expect(retina.pixels(retina.bounds) == CGRect(x: 0, y: 0, width: 3024, height: 1964))
}

private let limit = CGSize(width: 100, height: 80)
private func drag(_ x: CGFloat, _ y: CGFloat, to cx: CGFloat, _ cy: CGFloat) -> SelectionDrag {
    var d = SelectionDrag(anchor: CGPoint(x: x, y: y), limit: limit)
    d.cursor = CGPoint(x: cx, y: cy)
    return d
}

@Test func dragIncludesBothPixels() {
    #expect(drag(10, 10, to: 10, 10).rect == CGRect(x: 10, y: 10, width: 1, height: 1))
    #expect(drag(10, 10, to: 19, 14).rect == CGRect(x: 10, y: 10, width: 10, height: 5))
    #expect(drag(19, 14, to: 10, 10).rect == CGRect(x: 10, y: 10, width: 10, height: 5))
    #expect(drag(0, 0, to: 99, 79).rect == CGRect(origin: .zero, size: limit))
}

@Test func squareStaysSquareAtTheEdge() {
    var d = drag(60, 60, to: 99, 65)
    d.isSquare = true
    #expect(d.rect == CGRect(x: 60, y: 60, width: 20, height: 20))
    d.cursor = CGPoint(x: 50, y: 58)
    #expect(d.rect == CGRect(x: 50, y: 50, width: 11, height: 11))
}

@Test func centeredGrowsBothWays() {
    var d = drag(50, 40, to: 59, 44)
    d.isCentered = true
    #expect(d.rect == CGRect(x: 40, y: 35, width: 20, height: 10))
    d.isSquare = true
    #expect(d.rect == CGRect(x: 40, y: 30, width: 20, height: 20))
    d.cursor = CGPoint(x: 0, y: 0)
    #expect(d.rect == CGRect(x: 10, y: 0, width: 80, height: 80))
}

@Test func movingKeepsSizeEvenAgainstAnEdge() {
    var d = drag(10, 10, to: 29, 19)
    d.beginMove()
    d.cursor = CGPoint(x: 39, y: 24)
    #expect(d.rect == CGRect(x: 20, y: 15, width: 20, height: 10))
    d.cursor = CGPoint(x: 99, y: 19)
    #expect(d.rect == CGRect(x: 80, y: 10, width: 20, height: 10))
    d.cursor = CGPoint(x: 0, y: 19)
    #expect(d.rect == CGRect(x: 0, y: 10, width: 20, height: 10))
    d.endMove()
    #expect(d.rect == CGRect(x: 0, y: 10, width: 20, height: 10))
    d.cursor.x += 5
    #expect(d.rect == CGRect(x: 0, y: 10, width: 25, height: 10))
}

@Test func placementsStayOnScreen() {
    let bounds = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let size = CGSize(width: 136, height: 164)
    for x in stride(from: 0.0, through: 1000, by: 50) {
        for y in stride(from: 0.0, through: 600, by: 50) {
            let c = CGPoint(x: x, y: y)
            for anchor in [nil, CGPoint(x: 500, y: 300)] {
                let r = Placement.loupe(size: size, cursor: c, anchor: anchor, bounds: bounds)
                #expect(bounds.contains(r))
                #expect(!r.contains(c))
            }
            let area = CGRect(x: min(x, 500), y: min(y, 300), width: abs(x - 500), height: abs(y - 300))
            #expect(bounds.contains(Placement.sizeLabel(size: CGSize(width: 80, height: 22), selection: area, cursor: c, bounds: bounds)))
            #expect(bounds.contains(Placement.beside(area, size: CGSize(width: 72, height: 72), bounds: bounds)))
        }
    }
    #expect(bounds.contains(Placement.beside(bounds, size: CGSize(width: 72, height: 72), bounds: bounds)))
}
