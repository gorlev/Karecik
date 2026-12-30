import CoreGraphics

/// The magnifier: a lens with a ring, a marked source area, and a line between them.
enum LensDrawing {
    /// Area of the picture the lens shows.
    static func source(_ a: Annotation) -> CGRect {
        let m = max(1, a.style.magnification)
        return CGRect(center: a.points.first ?? a.rect.center, size: CGSize(width: a.rect.width / m, height: a.rect.height / m))
    }

    static func shape(_ rect: CGRect) -> CGPath { Drawing.roundedRect(rect, radius: min(rect.width, rect.height) / 2) }

    private static func thin(_ a: Annotation) -> CGFloat { max(1.5, a.style.lineWidth * 0.45) }

    static func leader(_ a: Annotation, in ctx: CGContext) {
        let source = source(a), from = Vec(source.center), to = Vec(a.rect.center)
        let direction = (to - from).unit
        let start = from + direction * edge(source, direction), end = to - direction * edge(a.rect, direction)
        // Nothing to connect when the lens sits on its own source.
        guard (to - from).length > edge(a.rect, direction) else { return }
        ctx.setStrokeColor(a.style.color.cgColor)
        ctx.setLineWidth(thin(a))
        ctx.setLineCap(.round)
        if (end - start).dot(direction) > 0 {
            ctx.move(to: start.point)
            ctx.addLine(to: end.point)
            ctx.strokePath()
        }
        ctx.setFillColor(a.style.color.opacity(0.12).cgColor)
        ctx.addPath(shape(source))
        ctx.drawPath(using: .fillStroke)
    }

    /// Distance from the center of a capsule to its edge along a direction.
    private static func edge(_ rect: CGRect, _ direction: Vec) -> Double {
        let path = shape(rect), c = Vec(rect.center)
        var lo = 0.0, hi = Double(max(rect.width, rect.height))
        for _ in 0..<16 {
            let mid = (lo + hi) / 2
            if path.contains((c + direction * mid).point) { lo = mid } else { hi = mid }
        }
        return lo
    }

    static func lens(_ a: Annotation, shot: Shot, silhouette: Bool, in ctx: CGContext) {
        let ring = max(2, a.style.lineWidth), path = shape(a.rect)
        if silhouette {
            ctx.addPath(shape(a.rect.insetBy(dx: -ring / 2, dy: -ring / 2)))
            ctx.fillPath()
            return
        }
        let source = source(a), m = a.rect.width / max(source.width, 0.001)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.setFillColor(RGBA.white.cgColor)
        ctx.fill(a.rect)
        ctx.translateBy(x: a.rect.minX, y: a.rect.minY)
        ctx.scaleBy(x: m, y: m)
        ctx.translateBy(x: -source.minX, y: -source.minY)
        // Pixels stay square when they are large enough to be looked at one by one.
        ctx.interpolationQuality = m >= 4 ? .none : .high
        Drawing.image(shot.base, in: shot.baseRect, ctx: ctx)
        // The lens must never show what a redaction hides.
        Redactor.drawAll(shot, in: ctx)
        ctx.restoreGState()

        ctx.addPath(path)
        ctx.setStrokeColor(RGBA.white.cgColor)
        ctx.setLineWidth(ring * 2)
        ctx.strokePath()
        ctx.addPath(path)
        ctx.setStrokeColor(a.style.color.cgColor)
        ctx.setLineWidth(ring)
        ctx.strokePath()
    }
}
