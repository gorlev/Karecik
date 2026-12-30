import AppKit
import KarecikKit

/// The zoomable picture. Three stacked views: the pixels (layers, moved by the GPU), the
/// annotations (redrawn only where they change), and the overlay (handles, guides, readouts).
final class CanvasView: NSView {
    let model: EditorModel
    let pixels = PixelsView()
    let drawing: AnnotationsView
    let overlay: CanvasOverlay

    private(set) var viewport = Viewport()
    /// Keep showing everything when the window or the content changes size.
    private(set) var follows = true
    private var link: CADisplayLink?
    private var animation: (from: Viewport, to: Viewport, start: CFTimeInterval)?

    var drag = Drag.none
    var guides: [Snapping.Guide] = []
    /// Rubber band for selecting objects, base pixels.
    var band: CGRect?
    var pointer: CGPoint?
    var spaceDown = false { didSet { if spaceDown != oldValue { updateCursor() } } }
    var textEditor: TextEditor?
    var onToolChange: () -> Void = {}
    /// Floating bars, in this view's coordinates. The pointer belongs to them there.
    var isCovered: (CGPoint) -> Bool = { _ in false }

    init(model: EditorModel) {
        self.model = model
        drawing = AnnotationsView(model: model)
        overlay = CanvasOverlay(model: model)
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
        for view in [pixels, drawing, overlay] as [NSView] {
            view.autoresizingMask = [.width, .height]
            view.frame = bounds
            addSubview(view)
        }
        drawing.canvas = self
        overlay.canvas = self
        model.canvas = self
        pixels.show(model.shot)
        registerForDraggedTypes([.fileURL, .png, .tiff])
        setAccessibilityLabel(String(localized: "Screenshot"))
        setAccessibilityRole(.image)
        setAccessibilityElement(true)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    // MARK: Geometry

    /// What an export would cover, in base pixels, backdrop included.
    var documentRect: CGRect { Self.documentRect(model.shot) }

    static func documentRect(_ shot: Shot) -> CGRect {
        let content = ShotRenderer.contentBounds(shot)
        guard let backdrop = shot.backdrop else { return content }
        let layout = ShotRenderer.backdropLayout(backdrop, content: content.size, scale: shot.scale)
        return CGRect(x: content.minX - layout.content.minX, y: content.minY - layout.content.minY, width: layout.outer.width, height: layout.outer.height)
    }

    /// View points per base pixel at "100%".
    var actualSize: CGFloat { 1 / model.shot.scale }
    private var zoomRange: ClosedRange<CGFloat> { min(0.05, viewport.fitZoom(documentRect, limit: 1)) * actualSize...32 * actualSize }

    /// Base pixel in the middle of the visible picture.
    var visibleCenter: CGPoint {
        let frame = model.shot.frame
        return CGPoint(x: min(max(viewport.center.x, frame.minX), frame.maxX), y: min(max(viewport.center.y, frame.minY), frame.maxY))
    }

    func imagePoint(_ event: NSEvent) -> CGPoint { viewport.toImage(convert(event.locationInWindow, from: nil)) }

    override func layout() {
        super.layout()
        guard viewport.size != bounds.size else { return }
        viewport.size = bounds.size
        viewport.backing = window?.backingScaleFactor ?? 2
        follows ? fit(animated: false) : apply(viewport)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        viewport.backing = window?.backingScaleFactor ?? 2
        apply(viewport)
    }

    func setInsets(_ insets: Viewport.Insets, animated: Bool) {
        guard insets != viewport.insets else { return }
        let before = viewport.origin
        viewport.insets = insets
        if follows { fit(animated: animated) } else {
            // Keep the picture where it is; only the usable area changed.
            let after = viewport.origin
            apply(viewport.panned(by: CGVector(dx: before.x - after.x, dy: before.y - after.y)))
        }
    }

    // MARK: Zoom and pan

    func fit(animated: Bool = true) {
        follows = true
        move(to: viewport.fitted(documentRect, limit: actualSize), animated: animated)
    }

    /// Long scrolling captures open at full width from the top: whole, they would be a thin strip.
    func openLongPicture() {
        let document = documentRect, wide = viewport.fitZoom(CGRect(x: 0, y: 0, width: document.width, height: 1), limit: actualSize)
        guard viewport.fitZoom(document, limit: actualSize) < wide * 0.4 else { return }
        var top = viewport
        top.zoom = wide
        top.center = CGPoint(x: document.midX, y: document.minY + viewport.area.height / 2 / wide)
        follows = false
        apply(top.clamped(to: document))
    }

    func zoom(toFactor factor: CGFloat, at anchor: CGPoint? = nil, animated: Bool = true) {
        follows = false
        let target = min(max(factor * actualSize, zoomRange.lowerBound), zoomRange.upperBound)
        let area = viewport.area
        move(to: viewport.zoomed(to: target, at: anchor ?? CGPoint(x: area.midX, y: area.midY)), animated: animated)
    }

    func zoomStep(up: Bool) { zoom(toFactor: Viewport.step(from: (animation?.to ?? viewport).zoom / actualSize, up: up)) }

    func zoom(to rect: CGRect) {
        follows = false
        move(to: viewport.fitted(rect.insetBy(dx: -rect.width * 0.05, dy: -rect.height * 0.05), limit: 8 * actualSize), animated: true)
    }

    private func move(to target: Viewport, animated: Bool) {
        let goal = target.clamped(to: documentRect, slack: 40)
        guard animated, window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, viewport.size != .zero else {
            stopAnimation(); apply(goal); return
        }
        animation = (viewport, goal, CACurrentMediaTime())
        if link == nil {
            link = displayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        }
    }

    @objc private func tick() {
        guard let animation else { stopAnimation(); return }
        let t = min(1, (CACurrentMediaTime() - animation.start) / 0.24)
        apply(.interpolate(animation.from, animation.to, 1 - pow(1 - t, 3)))
        if t >= 1 { stopAnimation() }
    }

    private func stopAnimation() { link?.invalidate(); link = nil; animation = nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopAnimation() }
    }

    private func apply(_ next: Viewport) {
        viewport = next
        pixels.place(model.shot, viewport: next, document: documentRect, factor: next.zoom / actualSize)
        drawing.needsDisplay = true
        overlay.needsDisplay = true
        textEditor?.place()
        placeMarquee()
        let percent = Int((next.zoom / actualSize * 100).rounded())
        if model.percent != percent { model.percent = percent }
    }

    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            let step = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY * 0.01 : event.scrollingDeltaY * 0.1
            zoom(toFactor: viewport.zoom / actualSize * exp(step), at: convert(event.locationInWindow, from: nil), animated: false)
            return
        }
        stopAnimation()
        let factor: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
        let next = viewport.panned(by: CGVector(dx: event.scrollingDeltaX * factor, dy: event.scrollingDeltaY * factor))
        pan(to: next)
        pointerMoved(to: convert(event.locationInWindow, from: nil))
    }

    func pan(to next: Viewport) {
        let goal = next.clamped(to: documentRect, slack: 40)
        if goal != viewport { follows = false; apply(goal) }
    }

    override func magnify(with event: NSEvent) {
        zoom(toFactor: viewport.zoom / actualSize * (1 + event.magnification), at: convert(event.locationInWindow, from: nil), animated: false)
    }

    override func smartMagnify(with event: NSEvent) {
        follows ? zoom(toFactor: max(1, viewport.zoom / actualSize * 2), at: convert(event.locationInWindow, from: nil)) : fit()
    }

    // MARK: Model changes

    func shotChanged(from old: Shot) {
        let shot = model.shot
        let sameFrame = old.base === shot.base && old.crop == shot.crop && old.backdrop == shot.backdrop
        if !sameFrame {
            if old.base !== shot.base { pixels.show(shot) }
            drawing.needsDisplay = true
            if follows, viewport.size != .zero { fit(animated: old.base === shot.base && old.backdrop == shot.backdrop) }
            else { apply(viewport.clamped(to: documentRect, slack: 40)) }
        } else {
            drawing.redraw(old.annotations, shot.annotations, viewport: viewport)
            // The canvas grows for objects outside the picture, but not in the middle of a drag.
            if shot.backdrop != nil || !model.isDragging { settle() }
        }
        overlay.needsDisplay = true
    }

    /// After a drag: make room for objects that now reach outside.
    func settle() {
        guard viewport.size != .zero else { return }
        if follows, viewport.fitted(documentRect, limit: actualSize) != (animation?.to ?? viewport) { fit() }
        else { pixels.place(model.shot, viewport: viewport, document: documentRect, factor: viewport.zoom / actualSize) }
    }

    func overlayChanged() {
        overlay.needsDisplay = true
        placeMarquee()
    }

    private func placeMarquee() {
        let frame = model.marquee.map { viewport.toView($0) }
        if frame != model.marqueeFrame { model.marqueeFrame = frame }
    }

    func styleChanged() { textEditor?.styleChanged() }

    func toolChanged() {
        endTextEditing()
        onToolChange()
        updateCursor()
        refreshProbe()
        overlay.needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
        overlay.needsDisplay = true
    }

    override var wantsUpdateLayer: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        Self.surface.setFill()
        dirtyRect.fill()
    }

    /// Canvas behind the picture: warm gray that suits light and dark screenshots.
    static let surface = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.105, green: 0.103, blue: 0.108, alpha: 1)
            : NSColor(srgbRed: 0.918, green: 0.912, blue: 0.904, alpha: 1)
    }
}
