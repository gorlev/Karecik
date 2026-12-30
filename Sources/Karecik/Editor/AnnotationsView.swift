import AppKit
import KarecikKit

/// Draws the objects at screen resolution, only where something changed.
final class AnnotationsView: NSView {
    private let model: EditorModel
    weak var canvas: CanvasView?

    init(model: EditorModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let canvas, !model.shot.annotations.isEmpty, let ctx = NSGraphicsContext.current?.cgContext else { return }
        var shot = model.shot
        let viewport = canvas.viewport, origin = viewport.origin
        ctx.saveGState()
        ctx.clip(to: dirtyRect)
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.scaleBy(x: viewport.zoom, y: viewport.zoom)
        // Exports end here too.
        ctx.clip(to: canvas.documentRect)
        // Highlighters multiply with what is below them, but the picture is in another layer.
        // Drawing it here too, just under them, gives the same result as an export.
        let marks = shot.annotations.filter { $0.kind == .highlighter }.map { AnnotationGeometry.bounds($0).intersection(shot.frame) }.filter { !$0.isEmpty }
        if !marks.isEmpty {
            ctx.saveGState()
            ctx.clip(to: marks)
            ctx.interpolationQuality = viewport.zoom / canvas.actualSize > 3 ? .none : .high
            let whole = shot.baseRect
            ctx.translateBy(x: 0, y: whole.height)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(shot.base, in: whole)
            ctx.restoreGState()
        }
        // Skipping what lies elsewhere keeps drags smooth in busy pictures. Guides measure the
        // whole canvas, which depends on every object.
        if !shot.annotations.contains(where: { $0.kind == .guide }) {
            let visible = viewport.toImage(dirtyRect)
            shot.annotations.removeAll { $0.kind != .spotlight && !Self.reach($0).intersects(visible) }
        }
        ShotRenderer.drawAnnotations(shot, in: ctx)
        ctx.restoreGState()
    }

    func redraw(_ old: [Annotation], _ new: [Annotation], viewport: Viewport) {
        guard old != new else { return }
        // Spotlights dim everything, lenses may show any part of the picture.
        let wide: Set<Annotation.Kind> = [.spotlight, .guide]
        let before = Dictionary(old.map { ($0.id, $0) }) { a, _ in a }, after = Dictionary(new.map { ($0.id, $0) }) { a, _ in a }
        var dirty = CGRect.null
        for id in Set(before.keys).union(after.keys) where before[id] != after[id] {
            for a in [before[id], after[id]].compactMap({ $0 }) {
                if wide.contains(a.kind) { needsDisplay = true; return }
                dirty = dirty.union(Self.reach(a))
            }
        }
        if dirty.isNull { needsDisplay = true } else { setNeedsDisplay(viewport.toView(dirty).insetBy(dx: -4, dy: -4)) }
    }

    /// Everything an object may paint, shadow included.
    static func reach(_ a: Annotation) -> CGRect {
        let box = AnnotationGeometry.extent(a), style = a.style
        let blur: CGFloat = switch a.kind {
        case .text, .counter: style.fontSize * 0.6
        case .magnifier: min(a.rect.width, a.rect.height) * 0.3
        default: style.lineWidth * 3
        }
        return box.insetBy(dx: -24 - blur, dy: -24 - blur)
    }
}
