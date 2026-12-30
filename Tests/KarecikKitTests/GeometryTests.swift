import CoreGraphics
import Testing
@testable import KarecikKit

typealias Geometry = AnnotationGeometry

@Suite struct GeometryTests {
    let box = object(.rectangle, CGRect(x: 100, y: 100, width: 200, height: 100))
    let arrow = object(.arrow, .zero, [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0)])

    func near(_ a: CGPoint, _ b: CGPoint, _ d: CGFloat = 0.01) -> Bool { hypot(a.x - b.x, a.y - b.y) <= d }
    func handle(_ a: Annotation, _ h: Geometry.Handle) -> CGPoint { Geometry.handles(a).first { $0.0 == h }!.1 }

    @Test func handlesFitTheKind() {
        #expect(Geometry.handles(arrow).map(\.0) == [.start, .end, .bend])
        #expect(Geometry.handles(box).count == 9)
        #expect(Geometry.handles(object(.guide, .zero, [.zero])).isEmpty)
        #expect(Geometry.handles(object(.magnifier, box.rect, [.zero])).contains { $0.0 == .source })
        #expect(Geometry.handles(object(.text) { $0.style.textLook = .callout; $0.text = "a" }).contains { $0.0 == .pointer })
        #expect(near(handle(box, .rotate), CGPoint(x: 200, y: 68)))
    }

    @Test func resizingKeepsTheOtherCorner() {
        let bigger = Geometry.dragging(box, handle: .bottomRight, to: CGPoint(x: 400, y: 260), constrain: false)
        #expect(bigger.rect == CGRect(x: 100, y: 100, width: 300, height: 160))
        let through = Geometry.dragging(box, handle: .right, to: CGPoint(x: 40, y: 0), constrain: false)
        #expect(through.rect == CGRect(x: 40, y: 100, width: 60, height: 100))
        let square = Geometry.dragging(box, handle: .topLeft, to: CGPoint(x: 0, y: 90), constrain: true).rect
        #expect(square.width == square.height && near(CGPoint(x: square.maxX, y: square.maxY), CGPoint(x: 300, y: 200)))
        let picture = Geometry.dragging(object(.image, box.rect), handle: .bottomRight, to: CGPoint(x: 500, y: 210), constrain: true).rect
        #expect(abs(picture.width / picture.height - 2) < 0.001 && picture.origin == box.rect.origin)
    }

    @Test func resizingARotatedBoxPinsTheOppositeCorner() {
        var turned = box
        turned.rotation = 0.5
        let fixed = handle(turned, .topLeft), target = CGPoint(x: 330, y: 280)
        let result = Geometry.dragging(turned, handle: .bottomRight, to: target, constrain: false)
        #expect(near(handle(result, .topLeft), fixed) && near(handle(result, .bottomRight), target))
        var stroke = object(.freehand, .zero, [CGPoint(x: 0, y: 0), CGPoint(x: 50, y: 40), CGPoint(x: 100, y: 0)])
        stroke.rotation = 0.4
        let corner = handle(stroke, .topLeft)
        #expect(near(handle(Geometry.dragging(stroke, handle: .bottomRight, to: CGPoint(x: 150, y: 90), constrain: false), .topLeft), corner))
    }

    @Test func arrowEndsSnapAndBend() {
        let snapped = Geometry.dragging(arrow, handle: .end, to: CGPoint(x: 100, y: 90), constrain: true)
        #expect(abs(snapped.points[1].x - snapped.points[1].y) < 0.001)
        let bent = Geometry.dragging(arrow, handle: .bend, to: CGPoint(x: 50, y: 30), constrain: false)
        #expect(bent.bend == 30 && near(handle(bent, .bend), CGPoint(x: 50, y: 30)))
        #expect(Geometry.dragging(arrow, handle: .bend, to: CGPoint(x: 50, y: 2), constrain: false).bend == 0)
        var turned = arrow
        turned.rotation = .pi / 2
        let start = handle(turned, .start)
        #expect(near(handle(Geometry.dragging(turned, handle: .end, to: CGPoint(x: 9, y: 80), constrain: false), .start), start))
    }

    @Test func rotatingSnaps() {
        let c = CGPoint(x: 200, y: 150)
        #expect(Geometry.dragging(box, handle: .rotate, to: CGPoint(x: c.x + 100, y: c.y + 1), constrain: false).rotation == .pi / 2)
        let r = Geometry.dragging(box, handle: .rotate, to: CGPoint(x: c.x + 30, y: c.y - 100), constrain: true).rotation
        #expect(abs(r - .pi / 12) < 0.001)
    }

    @Test func textScalesFromItsCorner() {
        let a = object(.text, CGRect(x: 50, y: 50, width: 0, height: 0)) { $0.text = "Scale me" }
        let old = Geometry.bounds(a), corner = CGPoint(x: old.minX, y: old.minY)
        let big = Geometry.dragging(a, handle: .bottomRight, to: CGPoint(x: corner.x + old.width * 2, y: corner.y + old.height * 2), constrain: false)
        #expect(abs(big.style.fontSize - 72) <= 1 && near(Geometry.bounds(big).origin, corner, 1.5))
    }

    @Test func counterPointerComesAndGoes() {
        let a = object(.counter, CGRect(x: 100, y: 100, width: 0, height: 0))
        let out = Geometry.dragging(a, handle: .pointer, to: CGPoint(x: 200, y: 100), constrain: false)
        #expect(out.points == [CGPoint(x: 200, y: 100)] && Geometry.extent(out).maxX == 200)
        #expect(Geometry.dragging(out, handle: .pointer, to: CGPoint(x: 105, y: 100), constrain: false).points.isEmpty)
    }

    @Test func hitTesting() {
        #expect(Geometry.hitTest(box, at: CGPoint(x: 101, y: 150), tolerance: 4) && !Geometry.hitTest(box, at: CGPoint(x: 200, y: 150), tolerance: 4))
        var filled = box
        filled.style.fill = .translucent
        #expect(Geometry.hitTest(filled, at: CGPoint(x: 200, y: 150), tolerance: 4))
        var bent = arrow
        bent.bend = 40
        #expect(Geometry.hitTest(bent, at: CGPoint(x: 50, y: 41), tolerance: 2) && !Geometry.hitTest(bent, at: CGPoint(x: 50, y: 5), tolerance: 2))
        let guide = object(.guide, CGRect(x: 0, y: 0, width: 1, height: 0), [CGPoint(x: 5, y: 80)])
        #expect(Geometry.hitTest(guide, at: CGPoint(x: 900, y: 82), tolerance: 3) && !Geometry.hitTest(guide, at: CGPoint(x: 5, y: 95), tolerance: 3))
        var turned = object(.redact, CGRect(x: 0, y: 40, width: 100, height: 20))
        turned.rotation = .pi / 2
        #expect(Geometry.hitTest(turned, at: CGPoint(x: 50, y: 5), tolerance: 1) && !Geometry.hitTest(turned, at: CGPoint(x: 5, y: 50), tolerance: 1))
    }

    @Test func movingMovesEverything() {
        let a = object(.magnifier, box.rect, [CGPoint(x: 5, y: 5)])
        let moved = Geometry.moved(a, by: CGVector(dx: 10, dy: -5))
        #expect(moved.rect.origin == CGPoint(x: 110, y: 95) && moved.points == [CGPoint(x: 15, y: 0)])
    }

    /// Objects drawn before or after turning the picture must look the same.
    @Test(arguments: [Annotation.Kind.arrow, .rectangle, .text, .freehand, .oval, .guide]) func followsRotationOfTheBase(_ kind: Annotation.Kind) {
        let base = picture(300, 200)
        let a = object(kind, CGRect(x: 60, y: 50, width: 120, height: kind == .guide ? 0 : 60), [CGPoint(x: 60, y: 50), CGPoint(x: 100, y: 90), CGPoint(x: 220, y: 80)]) {
            $0.text = kind == .text ? "Turn" : ""
            if kind == .arrow { $0.bend = 20 }
            if kind == .rectangle { $0.rotation = 0.3 }
        }
        let t = ImageOps.rotation(of: CGSize(width: 300, height: 200), clockwise: true)
        let before = PixelBuffer(ImageOps.rotate(ShotRenderer.export(shot(base, a))!, clockwise: true)!)!
        let after = rendered(shot(ImageOps.rotate(base, clockwise: true)!, Geometry.transformed(a, by: t)))
        #expect(before.width == after.width && before.height == after.height)
        var different = 0, painted = 0
        for y in 0..<before.height {
            for x in 0..<before.width {
                if !close(before.color(x: x, y: y), white, 0.2) { painted += 1 }
                if !close(before.color(x: x, y: y), after.color(x: x, y: y), 0.35) { different += 1 }
            }
        }
        #expect(painted > 100 && Double(different) < Double(painted) * 0.06, "\(different) of \(painted)")
    }

    @Test func scalingAndMirroringAdjustSizes() {
        var a = arrow
        a.bend = 10
        let half = Geometry.transformed(a, by: CGAffineTransform(scaleX: 0.5, y: 0.5))
        #expect(half.points[1] == CGPoint(x: 50, y: 0) && half.style.lineWidth == 3 && half.bend == 5)
        let flipped = Geometry.transformed(a, by: ImageOps.flipping(CGSize(width: 100, height: 100), horizontal: true))
        #expect(flipped.points == [CGPoint(x: 100, y: 0), CGPoint(x: 0, y: 0)] && Arc(flipped).middle.y == 10)
        let label = object(.text, CGRect(x: 10, y: 10, width: 0, height: 0)) { $0.text = "abc" }
        for horizontal in [true, false] {
            #expect(Geometry.transformed(label, by: ImageOps.flipping(CGSize(width: 100, height: 100), horizontal: horizontal)).rotation == 0)
        }
    }
}
