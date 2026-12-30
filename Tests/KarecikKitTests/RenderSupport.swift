import CoreGraphics
@testable import KarecikKit

let white = RGBA(1, 1, 1), black = RGBA(0, 0, 0), red = RGBA(1, 0, 0), blue = RGBA(0, 0, 1), green = RGBA(0, 1, 0)

/// An image painted in flipped coordinates.
func picture(_ w: Int, _ h: Int, _ background: RGBA? = white, space: CGColorSpace = Drawing.sRGB, opaque: Bool = true, _ draw: (CGContext) -> Void = { _ in }) -> CGImage {
    let ctx = Drawing.context(width: w, height: h, space: space, opaque: opaque)!
    if let background { ctx.setFillColor(background.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    draw(ctx)
    return ctx.makeImage()!
}

extension CGContext {
    func box(_ color: RGBA, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        setFillColor(color.cgColor)
        fill(CGRect(x: x, y: y, width: w, height: h))
    }
}

func close(_ a: RGBA, _ b: RGBA, _ tolerance: Double = 0.03) -> Bool {
    abs(a.r - b.r) <= tolerance && abs(a.g - b.g) <= tolerance && abs(a.b - b.b) <= tolerance && abs(a.a - b.a) <= tolerance
}

/// One-pixel black and white stripes and checks: detail that a redaction must destroy.
func detailed(_ w: Int, _ h: Int) -> CGImage {
    picture(w, h) { c in
        for x in stride(from: 0, to: w, by: 4) { c.box(black, CGFloat(x), 0, 2, CGFloat(h)) }
        for y in stride(from: 0, to: h, by: 24) { c.box(red, 0, CGFloat(y), CGFloat(w), 6) }
    }
}

func object(_ kind: Annotation.Kind, _ rect: CGRect = .zero, _ points: [CGPoint] = [], _ change: (inout Annotation) -> Void = { _ in }) -> Annotation {
    var a = Annotation(kind: kind, rect: rect, points: points)
    a.style.shadow = false
    change(&a)
    return a
}

func shot(_ base: CGImage, scale: CGFloat = 1, _ annotations: Annotation...) -> Shot {
    var s = Shot(base: base, scale: scale)
    s.annotations = annotations
    return s
}

func rendered(_ s: Shot, downscale: Bool = false) -> PixelBuffer { PixelBuffer(ShotRenderer.export(s, downscaleTo1x: downscale)!)! }
