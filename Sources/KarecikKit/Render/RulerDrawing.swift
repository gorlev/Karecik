import AppKit
import CoreText

/// Imprinted measurements and guide lines.
enum RulerDrawing {
    /// "124 px" or "62 pt". The annotation's `text` picks the unit: "px" for pixels, else points.
    static func label(_ a: Annotation, scale: CGFloat) -> String {
        let pixels = (Vec(a.points.last ?? .zero) - Vec(a.points.first ?? .zero)).length
        let inPixels = a.text == "px"
        let value = (inPixels ? pixels : pixels / Double(max(scale, 0.01)))
        let rounded = (value * 10).rounded() / 10
        let number = inPixels || rounded == rounded.rounded() ? String(Int(value.rounded())) : String(format: "%.1f", rounded)
        return "\(number) \(inPixels ? "px" : "pt")"
    }

    static func capHalf(_ a: Annotation) -> CGFloat { max(6, a.style.lineWidth * 2) }
    static func labelSize(_ a: Annotation) -> CGFloat { max(11, a.style.fontSize * 0.6) }

    static func ruler(_ a: Annotation, scale: CGFloat, in ctx: CGContext) {
        guard a.points.count > 1 else { return }
        let start = Vec(a.points[0]), end = Vec(a.points[a.points.count - 1])
        let along = (end - start).unit, cap = along.normal * Double(capHalf(a)), width = max(1, a.style.lineWidth * 0.5)
        let inset = along * Double(width / 2)
        ctx.setStrokeColor(a.style.color.cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.butt)
        if a.style.dashed { ctx.setLineDash(phase: 0, lengths: [width * 3, width * 2]) }
        ctx.strokeLineSegments(between: [start.point, end.point])
        ctx.setLineDash(phase: 0, lengths: [])
        ctx.strokeLineSegments(between: [
            (start + inset - cap).point, (start + inset + cap).point, (end - inset - cap).point, (end - inset + cap).point,
        ])
        plate(label(a, scale: scale), frame: plateFrame(a, scale: scale), a: a, in: ctx)
    }

    /// Where the label goes: on the line, or beside it when the line is too short to hold it.
    static func plateFrame(_ a: Annotation, scale: CGFloat) -> CGRect {
        let start = Vec(a.points.first ?? .zero), end = Vec(a.points.last ?? .zero)
        let em = labelSize(a)
        let size = CGSize(width: line(label(a, scale: scale), em: em).width + em * 0.9, height: em * 1.55)
        let along = (end - start).unit
        let taken = abs(along.x) * Double(size.width) + abs(along.y) * Double(size.height)
        var center = (start + end) / 2
        if (end - start).length < taken + Double(em) * 1.6 {
            // Right of vertical lines, below horizontal ones.
            var side = along.normal
            if side.y < -0.01 || (abs(side.y) <= 0.01 && side.x < 0) { side = -side }
            let away = abs(side.x) * Double(size.width) / 2 + abs(side.y) * Double(size.height) / 2
            center += side * (away + Double(capHalf(a)) + Double(em) * 0.3)
        }
        return CGRect(center: center.point, size: size)
    }

    private static func line(_ text: String, em: CGFloat, color: RGBA = .white) -> (line: CTLine, width: CGFloat) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: em, weight: .semibold)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
        ]))
        return (line, CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    private static func plate(_ text: String, frame: CGRect, a: Annotation, in ctx: CGContext) {
        let em = labelSize(a)
        let (line, width) = line(text, em: em, color: a.style.color.readableInk)
        ctx.setFillColor(a.style.color.cgColor)
        ctx.addPath(Drawing.roundedRect(frame, radius: em * 0.42))
        ctx.fillPath()
        ctx.saveGState()
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: frame.midX - width / 2, y: frame.midY + em * 0.355)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    static func guide(_ a: Annotation, across area: CGRect, in ctx: CGContext) {
        guard let p = a.points.first else { return }
        let reach = area.width + area.height
        ctx.clip(to: area)
        ctx.translateBy(x: p.x, y: p.y)
        ctx.rotate(by: a.rotation + (a.rect.width > 0 ? 0 : .pi / 2))
        let width = max(1, a.style.lineWidth)
        ctx.setStrokeColor(a.style.color.cgColor)
        ctx.setLineWidth(width)
        if a.style.dashed { ctx.setLineDash(phase: 0, lengths: [width * 4, width * 3]) }
        ctx.strokeLineSegments(between: [CGPoint(x: -reach, y: 0), CGPoint(x: reach, y: 0)])
    }
}
