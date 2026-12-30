import CoreGraphics
import Foundation

/// Draws a Shot. The editor canvas and every export use the same code, so what you see is what
/// you get. All contexts passed in are flipped: origin top left, y down, 1 unit = 1 base pixel.
public enum ShotRenderer {
    // MARK: Export

    /// The final picture: crop, annotations, grown canvas, backdrop.
    /// `downscaleTo1x` divides the size by `shot.scale`.
    public static func export(_ shot: Shot, downscaleTo1x: Bool = false) -> CGImage? {
        let k = downscaleTo1x && shot.scale > 1 ? 1 / shot.scale : 1
        let content = contentBounds(shot)
        if k == 1, shot.annotations.isEmpty, shot.backdrop == nil, shot.baseRect.contains(content) {
            return content == shot.baseRect ? shot.base : shot.base.cropping(to: content)
        }
        let size = sceneSize(shot)
        let width = max(1, Int((size.width * k).rounded())), height = max(1, Int((size.height * k).rounded()))
        let seeThrough = switch shot.backdrop?.fill {
        case nil: !shot.baseRect.contains(content) || !Drawing.isOpaque(shot.base)
        case .transparent, .image: true
        case let .solid(color): color.a < 1
        default: false
        }
        guard let ctx = Drawing.context(width: width, height: height, space: Drawing.workingSpace(of: shot.base), opaque: !seeThrough) else { return nil }
        ctx.scaleBy(x: CGFloat(width) / size.width, y: CGFloat(height) / size.height)
        drawScene(shot, in: ctx)
        return ctx.makeImage()
    }

    /// Size of the finished picture in base pixels, backdrop included.
    public static func sceneSize(_ shot: Shot) -> CGSize {
        let content = contentBounds(shot)
        return shot.backdrop.map { backdropLayout($0, content: content.size, scale: shot.scale).outer } ?? content.size
    }

    /// Where the base image's top left corner lies inside the finished picture.
    public static func sceneOrigin(_ shot: Shot) -> CGPoint {
        let content = contentBounds(shot)
        let inset = shot.backdrop.map { backdropLayout($0, content: content.size, scale: shot.scale).content.origin } ?? .zero
        return CGPoint(x: inset.x - content.minX, y: inset.y - content.minY)
    }

    /// The finished picture with its top left corner at the origin.
    public static func drawScene(_ shot: Shot, in ctx: CGContext, skipping: UUID? = nil) {
        let origin = sceneOrigin(shot)
        ctx.saveGState()
        if let backdrop = shot.backdrop {
            drawBackdrop(backdrop, shot: shot, in: CGRect(origin: .zero, size: sceneSize(shot)), ctx: ctx)
        }
        ctx.translateBy(x: origin.x, y: origin.y)
        drawBase(shot, in: ctx)
        ctx.clip(to: contentBounds(shot))
        drawAnnotations(shot, in: ctx, skipping: skipping)
        ctx.restoreGState()
    }

    // MARK: Layers

    /// The screenshot itself, cropped. With a backdrop it gets rounded corners and a shadow.
    public static func drawBase(_ shot: Shot, in ctx: CGContext) {
        let card: (CGContext) -> Void = { c in
            c.saveGState()
            c.addPath(cardPath(shot))
            c.clip()
            // At actual size, and when single pixels are inspected, smoothing only costs time and blurs.
            let zoom = hypot(c.ctm.a, c.ctm.b)
            c.interpolationQuality = abs(zoom - 1) < 0.001 || zoom >= 4 ? .none : .high
            Drawing.image(shot.base, in: shot.baseRect, ctx: c)
            c.restoreGState()
        }
        if let backdrop = shot.backdrop { BackdropDrawing.cardShadow(backdrop, shot: shot, in: ctx, card: card) }
        card(ctx)
    }

    /// Outline of the visible screenshot in base pixels.
    static func cardPath(_ shot: Shot) -> CGPath {
        Drawing.roundedRect(shot.frame, radius: shot.backdrop.map { CGFloat($0.cornerRadius) * shot.scale } ?? 0)
    }

    /// Area of base-pixel space the export covers without backdrop: the frame plus any
    /// annotations that reach outside it. Sides that were cropped do not grow back.
    public static func contentBounds(_ shot: Shot) -> CGRect {
        let frame = shot.frame, base = shot.baseRect, far: CGFloat = 1e6
        let left = frame.minX <= base.minX ? -far : frame.minX, top = frame.minY <= base.minY ? -far : frame.minY
        let right = frame.maxX >= base.maxX ? far : frame.maxX, bottom = frame.maxY >= base.maxY ? far : frame.maxY
        let allowed = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        var result = frame
        for a in shot.annotations {
            guard a.kind != .redact, a.kind != .spotlight, a.kind != .guide else { continue }
            let extent = AnnotationGeometry.extent(a), visible = extent.intersection(allowed)
            guard !visible.isNull, !frame.contains(visible) else { continue }
            let margin = a.style.shadow ? max(a.style.lineWidth, 6) : 2
            result = result.union(extent.insetBy(dx: -margin, dy: -margin).intersection(allowed))
        }
        return result == frame ? frame : result.integral
    }

    /// Draws all annotations in stacking order (redactions first, then spotlight, then the rest).
    /// `skipping` leaves one out while the editor edits it in place (text).
    public static func drawAnnotations(_ shot: Shot, in ctx: CGContext, skipping: UUID? = nil) {
        ctx.saveGState()
        ctx.addPath(cardPath(shot))
        ctx.clip()
        Redactor.drawAll(shot, in: ctx, skipping: skipping)
        drawSpotlight(shot, in: ctx, skipping: skipping)
        ctx.restoreGState()
        for a in shot.annotations where a.kind != .redact && a.kind != .spotlight && a.id != skipping {
            AnnotationDrawing.draw(a, shot: shot, in: ctx)
        }
    }

    private static func drawSpotlight(_ shot: Shot, in ctx: CGContext, skipping: UUID?) {
        let lights = shot.annotations.filter { $0.kind == .spotlight && $0.id != skipping }
        guard let dim = lights.map(\.style.dim).max() else { return }
        var dark = cardPath(shot)
        for light in lights {
            let hole = Drawing.roundedRect(light.rect.standardized, radius: light.style.cornerRadius)
            dark = dark.subtracting(Drawing.turned(hole, by: light.rotation, around: light.rect.center))
        }
        ctx.saveGState()
        BaseCache.clipToPixels(shot, in: ctx)
        ctx.setFillColor(RGBA(0.02, 0.025, 0.04, min(max(dim, 0), 1)).cgColor)
        ctx.addPath(dark)
        ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()
    }

    // MARK: Backdrop

    /// Backdrop fill, for the canvas and for previews in the inspector.
    public static func drawBackdrop(_ backdrop: Backdrop, shot: Shot, in rect: CGRect, ctx: CGContext) {
        BackdropDrawing.fill(backdrop, shot: shot, in: rect, ctx: ctx)
    }

    /// Outer size in base pixels and where the content sits inside it.
    public static func backdropLayout(_ backdrop: Backdrop, content: CGSize, scale: CGFloat) -> (outer: CGSize, content: CGRect) {
        let padding = (max(content.width, content.height) * CGFloat(max(backdrop.padding, 0))).rounded()
        var outer = CGSize(width: content.width + padding * 2, height: content.height + padding * 2)
        if let ratio = backdrop.aspect.ratio {
            if outer.width / outer.height < ratio { outer.width = outer.height * ratio } else { outer.height = outer.width / ratio }
        }
        outer = CGSize(width: outer.width.rounded(), height: outer.height.rounded())
        let origin = CGPoint(x: ((outer.width - content.width) / 2).rounded(.down), y: ((outer.height - content.height) / 2).rounded(.down))
        return (outer, CGRect(origin: origin, size: content))
    }
}
