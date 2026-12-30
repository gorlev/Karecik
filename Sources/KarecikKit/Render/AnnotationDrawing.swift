import CoreGraphics
import Foundation

/// Draws single annotations in base-pixel space.
enum AnnotationDrawing {
    static func draw(_ source: Annotation, shot: Shot, in ctx: CGContext) {
        let a = AnnotationGeometry.baked(source)
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setAlpha(a.style.opacity)
        if a.kind == .highlighter { return highlighter(a, shot: shot, in: ctx) }
        let extent = AnnotationGeometry.extent(a), shadow = a.style.shadow ? shadow(for: a) : nil
        // One layer, so overlapping parts and the shadow do not show through a translucent object.
        let layered = a.style.opacity < 1
        if layered {
            let reach = -(shadow?.blur ?? 0) * 2 - 2
            ctx.beginTransparencyLayer(in: extent.insetBy(dx: reach, dy: reach), auxiliaryInfo: nil)
        }
        if let shadow {
            ShadowCache.draw(shadow, of: a, extent: extent, in: ctx) { paint($0, shot: shot, silhouette: true, in: $1) }
        }
        paint(a, shot: shot, silhouette: false, in: ctx)
        if layered { ctx.endTransparencyLayer() }
    }

    private static func shadow(for a: Annotation) -> Shadow? {
        let lw = a.style.lineWidth, em = a.style.fontSize
        switch a.kind {
        case .arrow, .line, .rectangle, .oval, .freehand:
            return .init(blur: max(3, lw * 1.3), dy: max(1, lw * 0.3), alpha: 0.32)
        case .text:
            return a.style.textLook == .plain || a.style.textLook == .outline
                ? .init(blur: max(2, em * 0.14), dy: max(0.5, em * 0.03), alpha: 0.35)
                : .init(blur: max(3, em * 0.36), dy: max(1, em * 0.1), alpha: 0.3)
        case .counter: return .init(blur: max(3, em * 0.34), dy: max(1, em * 0.1), alpha: 0.34)
        case .magnifier: return .init(blur: max(8, min(a.rect.width, a.rect.height) * 0.14), dy: max(3, min(a.rect.width, a.rect.height) * 0.04), alpha: 0.42)
        case .image: return .init(blur: 16, dy: 5, alpha: 0.32)
        case .ruler, .guide, .highlighter, .redact, .spotlight: return nil
        }
    }

    /// `silhouette` leaves out see-through fills, which would show the shadow behind them.
    private static func paint(_ a: Annotation, shot: Shot, silhouette: Bool, in ctx: CGContext) {
        // Pointers aim at a place in the picture, so they ignore the object's own rotation.
        if a.kind == .magnifier, !silhouette { LensDrawing.leader(a, in: ctx) }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        if a.rotation != 0, a.kind != .guide {
            let c = AnnotationGeometry.bounds(a).center
            ctx.translateBy(x: c.x, y: c.y)
            ctx.rotate(by: a.rotation)
            ctx.translateBy(x: -c.x, y: -c.y)
        }
        switch a.kind {
        case .arrow, .line: ArrowShape(a).draw(in: ctx, color: a.style.color.cgColor)
        case .rectangle, .oval: closedShape(a, silhouette: silhouette, in: ctx)
        case .freehand: freehand(a, silhouette: silhouette, in: ctx)
        case .text: LabelDrawing.text(a, in: ctx)
        case .counter: LabelDrawing.counter(a, in: ctx)
        case .magnifier: LensDrawing.lens(a, shot: shot, silhouette: silhouette, in: ctx)
        case .image: overlay(a, shot: shot, in: ctx)
        case .ruler: RulerDrawing.ruler(a, scale: shot.scale, in: ctx)
        case .guide: RulerDrawing.guide(a, across: shot.frame, in: ctx)
        case .highlighter, .redact, .spotlight: break
        }
    }

    // MARK: Shapes

    static func outline(_ a: Annotation) -> CGPath {
        a.kind == .oval ? CGPath(ellipseIn: a.rect, transform: nil) : Drawing.roundedRect(a.rect, radius: a.style.cornerRadius)
    }

    private static func closedShape(_ a: Annotation, silhouette: Bool, in ctx: CGContext) {
        let path = outline(a), style = a.style, lw = Double(style.lineWidth)
        let color = style.color.cgColor
        if style.fill == .solid || (style.fill == .translucent && !silhouette) {
            ctx.saveGState()
            if style.sketch, style.fill == .translucent {
                ctx.addPath(path)
                ctx.clip()
                ctx.addPath(StrokePaths.hatch(in: a.rect, lineWidth: lw, seed: style.seed))
                ctx.setStrokeColor(style.color.opacity(style.color.a * 0.55).cgColor)
                ctx.setLineWidth(max(1, style.lineWidth * 0.4))
                ctx.strokePath()
            } else {
                ctx.setFillColor(style.fill == .solid ? color : style.color.opacity(style.color.a * 0.2).cgColor)
                ctx.addPath(path)
                ctx.fillPath()
            }
            ctx.restoreGState()
        }
        guard lw > 0 else { return }
        let line = Polyline(flattened(path))
        ctx.setStrokeColor(color)
        ctx.setLineJoin(.round)
        ctx.setLineCap(style.sketch || style.dashed ? .round : .butt)
        ctx.setLineWidth(style.sketch ? style.lineWidth * 0.72 : style.lineWidth)
        if style.dashed { ctx.setLineDash(phase: 0, lengths: StrokePaths.dashes(length: line.length, lineWidth: lw, closed: true)) }
        ctx.addPath(style.sketch ? StrokePaths.sketch(line, closed: true, lineWidth: lw, seed: style.seed) : path)
        ctx.strokePath()
    }

    /// Points along a closed path, dense enough to follow its curves.
    static func flattened(_ path: CGPath) -> [Vec] {
        var points: [Vec] = [], start = Vec.zero
        func curve(_ steps: Int, _ f: (Double) -> Vec) { for i in 1...steps { points.append(f(Double(i) / Double(steps))) } }
        path.applyWithBlock { pointer in
            let e = pointer.pointee, p = e.points
            switch e.type {
            case .moveToPoint: start = Vec(p[0]); points.append(start)
            case .addLineToPoint: points.append(Vec(p[0]))
            case .addQuadCurveToPoint:
                let a = points.last ?? start, b = Vec(p[0]), c = Vec(p[1])
                curve(8) { t in a * ((1 - t) * (1 - t)) + b * (2 * t * (1 - t)) + c * (t * t) }
            case .addCurveToPoint:
                let a = points.last ?? start, b = Vec(p[0]), c = Vec(p[1]), d = Vec(p[2])
                curve(16) { t in
                    let u = 1 - t
                    let ab = a * (u * u * u) + b * (3 * u * u * t)
                    return ab + c * (3 * u * t * t) + d * (t * t * t)
                }
            case .closeSubpath: points.append(start)
            @unknown default: break
            }
        }
        return points
    }

    private static func freehand(_ a: Annotation, silhouette: Bool, in ctx: CGContext) {
        let lw = Double(a.style.lineWidth)
        let points = StrokePaths.steadied(a.points.map(Vec.init), lineWidth: lw)
        let path = StrokePaths.smooth(points)
        if a.style.fill == .solid || (a.style.fill == .translucent && !silhouette) {
            ctx.setFillColor(a.style.color.opacity(a.style.color.a * (a.style.fill == .solid ? 1 : 0.2)).cgColor)
            ctx.addPath(path)
            ctx.fillPath()
        }
        let line = Polyline(points)
        ctx.setStrokeColor(a.style.color.cgColor)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(a.style.sketch ? a.style.lineWidth * 0.72 : a.style.lineWidth)
        if a.style.dashed { ctx.setLineDash(phase: 0, lengths: StrokePaths.dashes(length: line.length, lineWidth: lw, closed: false)) }
        ctx.addPath(a.style.sketch ? StrokePaths.sketch(line, closed: false, lineWidth: lw, seed: a.style.seed) : path)
        ctx.strokePath()
    }

    private static func highlighter(_ a: Annotation, shot: Shot, in ctx: CGContext) {
        let points = StrokePaths.steadied(a.points.map(Vec.init), lineWidth: Double(a.style.lineWidth))
        guard !points.isEmpty else { return }
        // Multiply keeps dark text crisp on light pages. On dark pages it would be invisible,
        // so light is added instead.
        let dark = BaseCache.averageLuminance(of: shot.base, in: AnnotationGeometry.bounds(a)) < 0.12
        ctx.setBlendMode(dark ? .screen : .multiply)
        let color = dark ? a.style.color.mixed(with: RGBA(0, 0, 0), 0.5) : a.style.color.mixed(with: .white, 0.3)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineCap(a.style.squareCap ? .square : .round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(a.style.lineWidth)
        ctx.addPath(StrokePaths.smooth(points))
        ctx.strokePath()
    }

    private static func overlay(_ a: Annotation, shot: Shot, in ctx: CGContext) {
        guard let id = a.assetID, let image = shot.assets[id] else { return }
        ctx.saveGState()
        ctx.interpolationQuality = .high
        if a.style.cornerRadius > 0, Drawing.isOpaque(image) {
            ctx.addPath(Drawing.roundedRect(a.rect, radius: a.style.cornerRadius))
            ctx.clip()
        }
        Drawing.image(image, in: a.rect, ctx: ctx)
        ctx.restoreGState()
    }
}
