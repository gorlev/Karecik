import CoreGraphics
import CoreText
import AppKit

/// Text and step counters, with their pointers.
enum LabelDrawing {
    static func text(_ a: Annotation, in ctx: CGContext) {
        let block = TextLayout.Block(a), style = a.style
        switch style.textLook {
        case .plain:
            block.draw(at: a.rect.origin, in: ctx)
        case .outline:
            let edge = style.color.luminance > 0.55 ? RGBA.ink : .white
            ctx.setStrokeColor(edge.cgColor)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(style.fontSize * 0.17)
            ctx.addPath(block.path(at: a.rect.origin))
            ctx.strokePath()
            block.draw(at: a.rect.origin, in: ctx)
        case .plate, .callout:
            let plate = TextLayout.frame(a)
            let radius = min(style.fontSize * 0.32, plate.height / 2)
            ctx.setFillColor(style.color.cgColor)
            if style.textLook == .callout {
                tail(from: plate, radius: radius, tip: localTip(a) ?? defaultTip(a), em: style.fontSize, color: style.color, in: ctx)
            }
            ctx.addPath(Drawing.roundedRect(plate, radius: radius))
            ctx.fillPath()
            block.draw(at: a.rect.origin, in: ctx)
        }
    }

    /// Where a callout points until the user drags its pointer.
    static func defaultTip(_ a: Annotation) -> Vec {
        let plate = TextLayout.frame(a), em = a.style.fontSize
        return Vec(plate.minX + min(plate.width * 0.3, em * 1.4), plate.maxY + em * 0.7)
    }

    /// The pointer tip in the object's unrotated space.
    private static func localTip(_ a: Annotation) -> Vec? {
        a.points.first.map { Vec($0).rotated(-Double(a.rotation), around: Vec(AnnotationGeometry.bounds(a).center)) }
    }

    private static func tail(from plate: CGRect, radius: CGFloat, tip: Vec, em: CGFloat, color: RGBA, in ctx: CGContext) {
        let half = Double(min(em * 0.36, plate.width * 0.3, plate.height * 0.42))
        let inner = plate.insetBy(dx: min(radius + CGFloat(half), plate.width / 2), dy: min(CGFloat(half), plate.height / 2))
        let root = Vec(min(max(tip.x, inner.minX), inner.maxX), min(max(tip.y, inner.minY), inner.maxY))
        guard !plate.contains(tip.point) else { return }
        let side = (tip - root).unit.normal * half
        let soft = em * 0.07
        let end = tip - (tip - root).unit * Double(soft / 2)
        let path = CGMutablePath()
        path.move(to: (root - side).point)
        path.addQuadCurve(to: end.point, control: (root - side * 0.45 + (end - root) * 0.5).point)
        path.addQuadCurve(to: (root + side).point, control: (root + side * 0.45 + (end - root) * 0.5).point)
        path.closeSubpath()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(soft)
        ctx.addPath(path)
        ctx.drawPath(using: .fillStroke)
    }

    // MARK: Counters

    static func counter(_ a: Annotation, in ctx: CGContext) {
        let circle = AnnotationGeometry.counterCircle(a), d = circle.width, ring = d * 0.075
        var body = CGPath(ellipseIn: circle.insetBy(dx: ring, dy: ring), transform: nil)
        if let tip = localTip(a), let pointer = pointer(circle: circle.insetBy(dx: ring, dy: ring), tip: tip) {
            body = body.union(pointer)
        }
        let rim = a.style.color.luminance > 0.85 ? RGBA.ink : .white
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(rim.cgColor)
        ctx.setLineWidth(ring * 2)
        ctx.addPath(body)
        ctx.strokePath()
        ctx.setFillColor(a.style.color.cgColor)
        ctx.addPath(body)
        ctx.fillPath()
        number(label(a), in: circle, color: a.style.color.readableInk, ctx: ctx)
    }

    /// A drop shape whose sides leave the circle and curve in toward the tip.
    private static func pointer(circle: CGRect, tip: Vec) -> CGPath? {
        let c = Vec(circle.center), r = Double(circle.width) / 2, d = (tip - c).length
        guard d > r * 1.15 else { return nil }
        let along = (tip - c).unit, side = along.normal
        // Between the tangent points, but narrower for far tips, which would look like cones.
        let angle = acos(r / d) * min(1, 0.55 + 0.45 * (r * 1.4 / d))
        let left = c + along.rotated(-angle) * r, right = c + along.rotated(angle) * r
        let waist = (tip + (left + right) / 2) / 2, half = r * sin(angle) * 0.34
        let path = CGMutablePath()
        path.move(to: c.point)
        path.addLine(to: left.point)
        path.addQuadCurve(to: tip.point, control: (waist - side * half).point)
        path.addQuadCurve(to: right.point, control: (waist + side * half).point)
        path.closeSubpath()
        return path
    }

    private static func number(_ text: String, in circle: CGRect, color: RGBA, ctx: CGContext) {
        let size = circle.width * 0.54
        let base = NSFont.systemFont(ofSize: size, weight: .bold)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let path = CGMutablePath()
        TextLayout.addGlyphs(of: line, to: path, at: .zero)
        let box = path.boundingBoxOfPath
        guard !box.isEmpty, !box.isNull else { return }
        // Centered by the ink, not by the font's metrics, and shrunk when it is long.
        let k = min(1, circle.width * 0.62 / box.width)
        ctx.saveGState()
        ctx.translateBy(x: circle.midX, y: circle.midY)
        ctx.scaleBy(x: k, y: k)
        ctx.translateBy(x: -box.midX, y: -box.midY)
        ctx.setFillColor(color.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// "3", "C", or "III". Numbers without a letter or roman form stay digits.
    static func label(_ a: Annotation) -> String {
        guard a.number > 0 else { return String(a.number) }
        switch a.style.counter {
        case .numbers: return String(a.number)
        case .letters:
            var n = a.number, text = ""
            while n > 0 { n -= 1; text = String(UnicodeScalar(UInt8(65 + n % 26))) + text; n /= 26 }
            return text
        case .roman:
            guard a.number < 4000 else { return String(a.number) }
            var n = a.number, text = ""
            for (value, sign) in [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"),
                                  (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")] {
                while n >= value { text += sign; n -= value }
            }
            return text
        }
    }
}
