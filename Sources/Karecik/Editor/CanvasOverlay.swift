import AppKit
import KarecikKit

/// Everything that is not part of the picture: outlines, handles, guides, marquee, readouts.
final class CanvasOverlay: NSView {
    let model: EditorModel
    weak var canvas: CanvasView?
    private static let accent = Theme.emberNS

    init(model: EditorModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let canvas, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let v = canvas.viewport
        pixelGrid(v, factor: v.zoom / canvas.actualSize, ctx)
        if let marquee = model.marquee { draw(marquee: v.toView(marquee), pixels: marquee, ctx) }
        selection(v, ctx)
        for guide in canvas.guides { draw(guide, v, ctx) }
        if let band = canvas.band {
            let r = v.toView(band)
            ctx.setFillColor(Self.accent.withAlphaComponent(0.1).cgColor); ctx.fill(r)
            ctx.setStrokeColor(Self.accent.cgColor); ctx.setLineWidth(1); ctx.stroke(r)
        }
        switch model.probe {
        case .distances(let p, let h, let w): distances(p, h, w, v, ctx)
        case .color(let p, let color): Loupe.draw(at: v.toView(p), pixel: p, color: color, image: model.shot.base, bounds: bounds, notation: AppSettings.shared.colorFormat.notation(color), ctx)
        case nil: break
        }
    }

    // MARK: Grid

    private func pixelGrid(_ v: Viewport, factor: CGFloat, _ ctx: CGContext) {
        guard factor > 8 else { return }
        let area = v.toImage(bounds).intersection(model.shot.frame).integral
        guard !area.isNull else { return }
        let r = v.toView(area)
        ctx.setLineWidth(1 / v.backing)
        ctx.setStrokeColor(NSColor(white: 0.5, alpha: min(0.35, (factor - 8) / 24)).cgColor)
        for x in stride(from: area.minX, through: area.maxX, by: 1) { let q = v.toView(CGPoint(x: x, y: 0)).x; ctx.move(to: CGPoint(x: q, y: r.minY)); ctx.addLine(to: CGPoint(x: q, y: r.maxY)) }
        for y in stride(from: area.minY, through: area.maxY, by: 1) { let q = v.toView(CGPoint(x: 0, y: y)).y; ctx.move(to: CGPoint(x: r.minX, y: q)); ctx.addLine(to: CGPoint(x: r.maxX, y: q)) }
        ctx.strokePath()
    }

    // MARK: Objects

    private func selection(_ v: Viewport, _ ctx: CGContext) {
        let chosen = model.selected
        guard !chosen.isEmpty, model.editingText == nil else { return }
        let bare: Set<Annotation.Kind> = [.arrow, .line, .ruler, .guide]
        for a in chosen where !bare.contains(a.kind) || chosen.count > 1 {
            // The line runs through the resize handles.
            let b = [.rectangle, .oval, .magnifier].contains(a.kind) ? a.rect.standardized : AnnotationGeometry.bounds(a)
            ctx.saveGState()
            let c = v.toView(CGPoint(x: b.midX, y: b.midY)), r = v.toView(b)
            ctx.translateBy(x: c.x, y: c.y); ctx.rotate(by: a.rotation); ctx.translateBy(x: -c.x, y: -c.y)
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor); ctx.setLineWidth(3); ctx.stroke(r)
            ctx.setStrokeColor(Self.accent.cgColor); ctx.setLineWidth(1); ctx.stroke(r)
            ctx.restoreGState()
        }
        guard chosen.count == 1, let one = chosen.first, !model.isDragging else { return }
        let handles = AnnotationGeometry.handles(one, rotateDistance: 24 / v.zoom)
        if let turn = handles.first(where: { $0.0 == .rotate })?.1 {
            // A short stem ties the rotate handle to its object.
            let corners = handles.filter { $0.0 == .topLeft || $0.0 == .topRight }.map(\.1)
            if corners.count == 2 {
                let top = v.toView(CGPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2)), end = v.toView(turn)
                for (color, width) in [(NSColor.white.withAlphaComponent(0.85), 3.0), (Self.accent, 1)] {
                    ctx.move(to: top); ctx.addLine(to: end)
                    ctx.setStrokeColor(color.cgColor); ctx.setLineWidth(width); ctx.strokePath()
                }
            }
        }
        for (handle, p) in handles { knob(v.toView(p), filled: [.rotate, .bend, .source, .pointer].contains(handle), ctx) }
    }

    private func knob(_ p: CGPoint, filled: Bool, _ ctx: CGContext) {
        let r = CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -0.5), blur: 2.5, color: NSColor.black.withAlphaComponent(0.4).cgColor)
        ctx.setFillColor(NSColor.white.cgColor); ctx.fillEllipse(in: r.insetBy(dx: -0.75, dy: -0.75))
        ctx.restoreGState()
        ctx.setFillColor(Self.accent.cgColor); ctx.fillEllipse(in: r.insetBy(dx: 0.5, dy: 0.5))
        if !filled { ctx.setFillColor(NSColor.white.cgColor); ctx.fillEllipse(in: r.insetBy(dx: 2, dy: 2)) }
    }

    private func draw(_ guide: Snapping.Guide, _ v: Viewport, _ ctx: CGContext) {
        let a = guide.vertical ? CGPoint(x: guide.position, y: guide.from) : CGPoint(x: guide.from, y: guide.position)
        let b = guide.vertical ? CGPoint(x: guide.position, y: guide.to) : CGPoint(x: guide.to, y: guide.position)
        ctx.move(to: v.toView(a)); ctx.addLine(to: v.toView(b))
        ctx.setStrokeColor(Self.accent.withAlphaComponent(0.8).cgColor); ctx.setLineWidth(1); ctx.strokePath()
    }

    // MARK: Marquee

    private func draw(marquee r: CGRect, pixels: CGRect, _ ctx: CGContext) {
        guard let canvas else { return }
        let frame = canvas.viewport.toView(model.shot.frame)
        ctx.saveGState()
        ctx.addRect(frame); ctx.addRect(r)
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.38).cgColor); ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.35).cgColor); ctx.setLineWidth(3); ctx.stroke(r.insetBy(dx: -0.5, dy: -0.5))
        ctx.setStrokeColor(NSColor.white.cgColor); ctx.setLineWidth(1); ctx.stroke(r.insetBy(dx: -0.5, dy: -0.5))
        corners(r.insetBy(dx: -1.5, dy: -1.5), ctx)

        let s = AppSettings.shared.measureInPixels ? 1 : model.shot.scale
        var parts: [Plate.Part] = [.text("\(Self.number(pixels.width / s)) × \(Self.number(pixels.height / s))")]
        if let info = model.areaInfo, !model.isDragging {
            parts += [.swatch(info.average), .text(AppSettings.shared.colorFormat.notation(info.average))]
            if let text = info.text, let background = info.background {
                let ratio = ColorContrast.ratio(text, on: background)
                parts += [.sample(text: text, background: background), .text("\(ratio.formatted(.number.precision(.fractionLength(1)))) \(LocalizedName.grade(ColorContrast.grade(ratio)))")]
            }
        }
        let size = Plate.size(parts)
        let above = r.minY - size.height - 8
        Plate.draw(parts, at: CGPoint(x: min(max(8, r.minX), bounds.width - size.width - 8), y: above > 40 ? above : r.minY + 8), ctx)
    }

    /// The little frame: four bold corners.
    private func corners(_ r: CGRect, _ ctx: CGContext) {
        let l = min(14, r.width / 3, r.height / 3)
        for (x, y, sx, sy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1, 1), (r.maxX, r.maxY, -1, -1), (r.minX, r.maxY, 1, -1)] {
            ctx.move(to: CGPoint(x: x + sx * l, y: y)); ctx.addLine(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x, y: y + sy * l))
        }
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.setStrokeColor(Self.accent.cgColor); ctx.setLineWidth(3); ctx.strokePath()
    }

    static func number(_ value: CGFloat) -> String {
        abs(value - value.rounded()) < 0.01 ? "\(Int(value.rounded()))" : String(format: "%.1f", value)
    }

    // MARK: Measuring

    private func distances(_ p: CGPoint, _ h: ClosedRange<CGFloat>, _ w: ClosedRange<CGFloat>, _ v: Viewport, _ ctx: CGContext) {
        let y = (p.y.rounded(.down) + 0.5), x = (p.x.rounded(.down) + 0.5)
        let l = v.toView(CGPoint(x: h.lowerBound, y: y)), r = v.toView(CGPoint(x: h.upperBound, y: y))
        let t = v.toView(CGPoint(x: x, y: w.lowerBound)), b = v.toView(CGPoint(x: x, y: w.upperBound))
        let path = CGMutablePath()
        path.addLines(between: [l, r]); path.addLines(between: [t, b])
        for q in [l, r] { path.addLines(between: [CGPoint(x: q.x, y: q.y - 5), CGPoint(x: q.x, y: q.y + 5)]) }
        for q in [t, b] { path.addLines(between: [CGPoint(x: q.x - 5, y: q.y), CGPoint(x: q.x + 5, y: q.y)]) }
        ctx.addPath(path); ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor); ctx.setLineWidth(3); ctx.strokePath()
        ctx.addPath(path); ctx.setStrokeColor(Self.accent.cgColor); ctx.setLineWidth(1.25); ctx.strokePath()

        let s = AppSettings.shared.measureInPixels ? 1 : model.shot.scale
        let parts: [Plate.Part] = [.text("\(Self.number((h.upperBound - h.lowerBound) / s)) × \(Self.number((w.upperBound - w.lowerBound) / s))")]
        let size = Plate.size(parts), c = v.toView(p)
        var at = CGPoint(x: c.x + 12, y: c.y + 12)
        if at.x + size.width > bounds.width - 8 { at.x = c.x - 12 - size.width }
        if at.y + size.height > bounds.height - 8 { at.y = c.y - 12 - size.height }
        Plate.draw(parts, at: at, ctx)
    }
}
