import CoreGraphics
import Testing
@testable import KarecikKit

@Suite struct RedactionTests {
    let area = CGRect(x: 40, y: 30, width: 200, height: 60)

    func covered(_ kind: Style.Redaction, strength: Double = 0, base: CGImage? = nil, _ change: (inout Annotation) -> Void = { _ in }) -> PixelBuffer {
        rendered(shot(base ?? detailed(300, 120), object(.redact, area) { $0.style.redaction = kind; $0.style.redactionStrength = strength; change(&$0) }))
    }

    /// Largest difference between horizontal neighbors. The original has steps of 1.
    func contrast(_ b: PixelBuffer) -> Double {
        var most = 0.0
        for y in 30..<90 { for x in 41..<240 { most = max(most, abs(b.color(x: x, y: y).g - b.color(x: x - 1, y: y).g)) } }
        return most
    }

    @Test func weakestSettingsStillDestroyDetail() {
        #expect(contrast(covered(.blur)) < 0.05)
        #expect(contrast(covered(.pixelate)) < 0.1)
    }

    @Test func pixelBlocksAreLarge() {
        let out = covered(.pixelate, base: picture(300, 120) { $0.box(black, 100, 0, 200, 120) })
        var changes: [Int] = []
        for x in 41..<240 where out.color(x: x, y: 60) != out.color(x: x - 1, y: 60) { changes.append(x) }
        #expect(!changes.isEmpty && zip(changes, changes.dropFirst()).allSatisfy { $1 - $0 >= 16 })
    }

    @Test(arguments: Style.Redaction.allCases) func onlyTheAreaChanges(_ kind: Style.Redaction) {
        let before = PixelBuffer(detailed(300, 120))!, after = covered(kind)
        for (x, y) in [(39, 50), (240, 50), (100, 29), (100, 90)] { #expect(before.color(x: x, y: y) == after.color(x: x, y: y)) }
    }

    @Test func coversAreAlwaysOpaque() {
        let faint = covered(.solid) { $0.style.opacity = 0.1; $0.style.color = RGBA(0, 0, 1, 0.2) }
        #expect(close(faint.color(x: 100, y: 50), blue) && close(faint.color(x: 40, y: 30), blue))
        // Half-transparent content must not shine through a half-transparent average.
        let glass = picture(300, 120, nil, opaque: false) { $0.box(RGBA(1, 0, 0, 0.5), 0, 0, 300, 120) }
        #expect(covered(.pixelate, base: glass).color(x: 100, y: 50).a == 1)
        #expect(covered(.blur, base: glass).color(x: 100, y: 50).a == 1)
    }

    @Test func fractionalEdgesCoverWholePixels() {
        let out = rendered(shot(picture(100, 100), object(.redact, CGRect(x: 10.5, y: 10.5, width: 20, height: 20)) { $0.style.redaction = .solid; $0.style.color = black }))
        #expect(close(out.color(x: 10, y: 10), black) && close(out.color(x: 30, y: 30), black) && close(out.color(x: 9, y: 9), white))
    }

    @Test func eraseContinuesTheSurroundings() {
        let flat = covered(.erase, base: picture(300, 120, RGBA(0.2, 0.4, 0.6)) { $0.box(black, 80, 45, 100, 30) })
        #expect(close(flat.color(x: 120, y: 60), RGBA(0.2, 0.4, 0.6), 0.01))
        // Text that crosses one edge does not bleed into the fill.
        let crossed = covered(.erase, base: picture(300, 120) { $0.box(black, 20, 50, 60, 6) })
        #expect(close(crossed.color(x: 60, y: 52), white, 0.02))
        let fade = covered(.erase, base: picture(300, 120) { c in for x in 0..<300 { let v = Double(x) / 300; c.box(RGBA(v, v, v), CGFloat(x), 0, 1, 120) } })
        for x in [60, 140, 220] { #expect(abs(fade.color(x: x, y: 60).r - Double(x) / 300) < 0.05) }
        // Touching the border of the picture.
        let edge = rendered(shot(picture(300, 120, green) { $0.box(black, 0, 0, 40, 40) }, object(.redact, CGRect(x: -10, y: -10, width: 60, height: 60)) { $0.style.redaction = .erase }))
        #expect(close(edge.color(x: 5, y: 5), green))
    }

    @Test func magnifierAndBackdropNeverRevealIt() {
        let base = picture(400, 300) { $0.box(red, 40, 40, 20, 20) }
        var s = shot(base, object(.redact, CGRect(x: 30, y: 30, width: 40, height: 40)) { $0.style.redaction = .solid; $0.style.color = black },
                     object(.magnifier, CGRect(x: 200, y: 100, width: 100, height: 100), [CGPoint(x: 50, y: 50)]))
        #expect(close(rendered(s).color(x: 250, y: 150), black))
        s.annotations = [object(.redact, s.baseRect) { $0.style.redaction = .solid; $0.style.color = black }]
        s.backdrop = Backdrop()
        s.backdrop!.fill = .blurredSelf
        #expect(close(rendered(s).color(x: 3, y: 3), black, 0.02))
    }

    @Test func rotatedRedactionCoversItsShape() {
        let out = rendered(shot(detailed(300, 300), object(.redact, CGRect(x: 50, y: 130, width: 200, height: 40)) { $0.style.redaction = .solid; $0.style.color = blue; $0.rotation = .pi / 2 }))
        #expect(close(out.color(x: 150, y: 60), blue) && !close(out.color(x: 60, y: 150), blue))
    }
}
