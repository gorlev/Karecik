import AppKit
import KarecikKit

/// What the pointer is doing between mouse down and mouse up.
enum Drag {
    case none
    case pan(last: CGPoint)
    case create(UUID, from: CGPoint)
    case move(from: CGPoint, originals: [Annotation], began: Bool)
    case handle(AnnotationGeometry.Handle, original: Annotation)
    case newMarquee(from: CGPoint)
    case moveMarquee(from: CGPoint, original: CGRect)
    case resizeMarquee(AnnotationGeometry.Handle, original: CGRect)
    case band(from: CGPoint)
    case ruler(from: CGPoint)
}

extension CanvasView {
    /// View points a press may wander before it counts as a drag.
    private static let slop: CGFloat = 3
    var grabTolerance: CGFloat { 6 / viewport.zoom }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .inVisibleRect], owner: self))
    }

    // MARK: Down

    override func mouseDown(with event: NSEvent) {
        let wasEditing = textEditor != nil
        window?.makeFirstResponder(self)
        endTextEditing()
        let p = imagePoint(event), flags = event.modifierFlags
        pointer = p
        drag = .none
        if spaceDown { drag = .pan(last: convert(event.locationInWindow, from: nil)); NSCursor.closedHand.set(); return }
        if event.clickCount == 2, doubleClick(at: p) { return }

        if model.selection.count == 1, let one = model.selected.first, let handle = handle(of: one, at: p) {
            model.begin()
            drag = .handle(handle, original: one)
            return
        }
        let hit = model.object(at: p, tolerance: grabTolerance)
        if flags.contains(.command) { press(hit, at: p, flags: flags, orElse: .band(from: p)); return }

        switch model.tool {
        case .select, .backdrop:
            if let marquee = model.marquee {
                if let handle = marqueeHandle(marquee, at: p) { drag = .resizeMarquee(handle, original: marquee); return }
                if marquee.contains(p) { drag = .moveMarquee(from: p, original: marquee); return }
            }
            press(hit, at: p, flags: flags, orElse: model.tool == .select ? .newMarquee(from: p) : .none)
        case .text:
            if let hit, hit.kind == .text { model.selection = [hit.id]; startTextEditing(hit.id) } else if !wasEditing { createText(at: p) }
        case .color: copyProbedColor()
        case .ruler:
            if let hit, model.selection.contains(hit.id) { press(hit, at: p, flags: flags, orElse: .none) } else { model.selection = []; drag = .ruler(from: p) }
        default:
            if let hit, model.selection.contains(hit.id) { press(hit, at: p, flags: flags, orElse: .none) } else { create(at: p) }
        }
    }

    /// Selects and prepares to move the object under the pointer.
    private func press(_ hit: Annotation?, at p: CGPoint, flags: NSEvent.ModifierFlags, orElse other: Drag) {
        guard let hit else {
            if !flags.contains(.shift) { model.selection = [] }
            drag = other
            return
        }
        model.setMarquee(nil)
        if flags.contains(.shift) {
            if model.selection.remove(hit.id) != nil { return }
            model.selection.insert(hit.id)
        } else if !model.selection.contains(hit.id) { model.selection = [hit.id] }
        drag = .move(from: p, originals: model.selected, began: false)
    }

    private func doubleClick(at p: CGPoint) -> Bool {
        if let hit = model.object(at: p, tolerance: grabTolerance) {
            guard hit.kind == .text, [.select, .text, .backdrop].contains(model.tool) else { return false }
            model.selection = [hit.id]
            startTextEditing(hit.id)
            return true
        }
        guard model.tool == .select, model.shot.frame.contains(p) else { return false }
        selectObjectArea(at: p)
        return true
    }

    private func create(at p: CGPoint) {
        guard let kind = model.tool.kind else { return }
        var a: Annotation
        switch kind {
        case .arrow, .line: a = model.make(kind, points: [p, p])
        case .freehand, .highlighter: a = model.make(kind, points: [p])
        case .counter: a = model.make(kind, rect: CGRect(origin: p, size: .zero))
        case .magnifier:
            let side = 220 * model.unit
            a = model.make(kind, rect: CGRect(x: p.x - side / 2, y: p.y - side / 2, width: side, height: side), points: [p])
        default: a = model.make(kind, rect: CGRect(origin: p, size: .zero))
        }
        model.begin()
        model.live { $0.annotations.append(a) }
        model.selection = []
        drag = .create(a.id, from: p)
    }

    // MARK: Drag

    override func mouseDragged(with event: NSEvent) {
        let view = convert(event.locationInWindow, from: nil)
        var p = viewport.toImage(view)
        let flags = event.modifierFlags, shift = flags.contains(.shift), option = flags.contains(.option)
        if case .none = drag { return }
        if !model.isDragging { model.isDragging = true }
        pointer = p
        switch drag {
        case .none: break
        case .pan(let last):
            pan(to: viewport.panned(by: CGVector(dx: view.x - last.x, dy: view.y - last.y)))
            drag = .pan(last: view)
        case .create(let id, let start): updateCreated(id, from: start, to: &p, shift: shift, option: option, free: flags.contains(.control))
        case .move(let start, var originals, var began):
            var d = CGVector(dx: p.x - start.x, dy: p.y - start.y)
            if !began {
                guard hypot(d.dx, d.dy) * viewport.zoom > Self.slop else { return }
                began = true
                model.begin()
                if option {
                    originals = EditorModel.copies(originals, offset: .zero)
                    let copies = originals
                    model.live { $0.annotations += copies }
                    model.selection = Set(copies.map(\.id))
                }
                drag = .move(from: start, originals: originals, began: true)
            }
            if shift { if abs(d.dx) > abs(d.dy) { d.dy = 0 } else { d.dx = 0 } }
            d = CGVector(dx: d.dx.rounded(), dy: d.dy.rounded())
            if !flags.contains(.control) {
                let box = originals.map(AnnotationGeometry.bounds).reduce(CGRect.null) { $0.union($1) }.offsetBy(dx: d.dx, dy: d.dy)
                let snap = Snapping.snap(box, to: snapTargets(except: Set(originals.map(\.id))), threshold: 5 / viewport.zoom)
                if !shift || d.dx != 0 { d.dx += snap.offset.dx }
                if !shift || d.dy != 0 { d.dy += snap.offset.dy }
                guides = snap.guides
            } else { guides = [] }
            model.replace(originals.map { AnnotationGeometry.moved($0, by: d) })
        case .handle(let handle, let original): resize(original, handle: handle, to: p, shift: shift, option: option, free: flags.contains(.control))
        case .newMarquee(let start):
            // Space moves the area while it is being drawn.
            if spaceDown, let marquee = model.marquee {
                drag = .moveMarquee(from: p, original: marquee)
            } else { model.setMarquee(Marquee.rect(from: start, to: p, square: shift, centered: option)) }
        case .moveMarquee(let start, let original):
            model.setMarquee(Marquee.moved(original, by: CGVector(dx: p.x - start.x, dy: p.y - start.y), in: model.shot.frame))
        case .resizeMarquee(let handle, let original): model.setMarquee(Marquee.dragged(original, handle: handle, to: p))
        case .band(let start):
            let rect = Marquee.rect(from: start, to: p)
            band = rect
            model.selection = Set(model.shot.annotations.filter { rect.intersects(AnnotationGeometry.bounds($0)) }.map(\.id))
        case .ruler(let start):
            guard hypot(p.x - start.x, p.y - start.y) * viewport.zoom > Self.slop else { return }
            model.probe = nil
            model.begin()
            let a = model.makeRuler(from: start, to: start)
            model.live { $0.annotations.append(a) }
            drag = .create(a.id, from: start)
        }
        overlay.needsDisplay = true
    }

    private func updateCreated(_ id: UUID, from start: CGPoint, to p: inout CGPoint, shift: Bool, option: Bool, free: Bool) {
        guard var a = model.annotation(id) else { return }
        guides = []
        switch a.kind {
        case .freehand: a.points.append(p)
        case .highlighter:
            if shift, let first = a.points.first {
                a.points = [first, abs(p.x - first.x) > abs(p.y - first.y) ? CGPoint(x: p.x, y: first.y) : CGPoint(x: first.x, y: p.y)]
            } else { a.points.append(p) }
        case .arrow, .line, .ruler:
            if shift || (a.kind == .ruler && !free) { p = Self.stepped(p, from: start, step: a.kind == .ruler ? .pi / 2 : .pi / 4) }
            a.points = [option ? CGPoint(x: 2 * start.x - p.x, y: 2 * start.y - p.y) : start, p]
        case .counter: a.rect.origin = p
        case .magnifier:
            a.rect.origin = CGPoint(x: (p.x - a.rect.width / 2).rounded(), y: (p.y - a.rect.height / 2).rounded())
        default:
            if !free, !shift {
                let snap = Snapping.snap(p, to: snapTargets(except: [id]), threshold: 4 / viewport.zoom)
                p.x += snap.offset.dx; p.y += snap.offset.dy
                guides = snap.guides
            }
            let r = Marquee.rect(from: start, to: p, square: shift, centered: option)
            a.rect = CGRect(x: r.minX.rounded(), y: r.minY.rounded(), width: r.width.rounded(), height: r.height.rounded())
        }
        model.replace([a])
    }

    static func stepped(_ p: CGPoint, from start: CGPoint, step: CGFloat) -> CGPoint {
        let d = hypot(p.x - start.x, p.y - start.y)
        let angle = (atan2(p.y - start.y, p.x - start.x) / step).rounded() * step
        return CGPoint(x: start.x + cos(angle) * d, y: start.y + sin(angle) * d)
    }

    private func resize(_ original: Annotation, handle: AnnotationGeometry.Handle, to p: CGPoint, shift: Bool, option: Bool, free: Bool) {
        var p = p
        guides = []
        if original.rotation == 0, handle != .rotate, handle != .bend, !shift, !free {
            let snap = Snapping.snap(p, to: snapTargets(except: [original.id]), threshold: 4 / viewport.zoom)
            p.x += snap.offset.dx; p.y += snap.offset.dy
            guides = snap.guides
        }
        var a = AnnotationGeometry.dragging(original, handle: handle, to: p, constrain: shift)
        let edges: Set<AnnotationGeometry.Handle> = [.topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left]
        if option, original.rotation == 0, edges.contains(handle), original.rect.width > 0 {
            // Grow evenly around the middle: the opposite side does what the dragged side did.
            let o = original.rect, dx = a.rect.width - o.width, dy = a.rect.height - o.height
            a.rect = CGRect(x: o.minX - dx, y: o.minY - dy, width: max(1, o.width + dx * 2), height: max(1, o.height + dy * 2))
        }
        model.replace([a])
    }

    private func snapTargets(except ids: Set<UUID>) -> [CGRect] {
        let loose: Set<Annotation.Kind> = [.freehand, .highlighter, .arrow, .line, .guide]
        return [model.shot.frame] + model.shot.annotations.filter { !ids.contains($0.id) && !loose.contains($0.kind) && $0.rotation == 0 }.map(AnnotationGeometry.bounds)
            + model.shot.annotations.filter { $0.kind == .guide && !ids.contains($0.id) }.compactMap { g in
                g.points.first.map { g.rect.width > 0 ? CGRect(x: -1e6, y: $0.y, width: 0, height: 0) : CGRect(x: $0.x, y: -1e6, width: 0, height: 0) }
            }
    }

    // MARK: Up

    override func mouseUp(with event: NSEvent) {
        let p = imagePoint(event), finished = drag
        drag = .none
        guides = []
        band = nil
        model.isDragging = false
        switch finished {
        case .create(let id, let start): finish(id, from: start, to: p)
        case .move(_, _, true): model.commit(String(localized: "Move"))
        case .handle: model.commit(String(localized: "Resize"))
        case .newMarquee(let start):
            if hypot(p.x - start.x, p.y - start.y) * viewport.zoom < Self.slop { model.setMarquee(nil) }
        case .ruler: imprintProbe(flags: event.modifierFlags)
        default: break
        }
        settle()
        updateCursor()
        overlay.needsDisplay = true
    }

    private func finish(_ id: UUID, from start: CGPoint, to p: CGPoint) {
        guard var a = model.annotation(id) else { model.cancel(); return }
        let moved = hypot(p.x - start.x, p.y - start.y) * viewport.zoom >= Self.slop
        switch a.kind {
        case .counter: break
        case .magnifier:
            if !moved {
                // A click magnifies the spot in place, set off to the side that has room.
                let frame = model.shot.frame, gap = a.rect.width * 0.75
                a.rect.origin.x += start.x + gap + a.rect.width / 2 < frame.maxX ? gap : -gap
                a.rect.origin.y += start.y - gap - a.rect.height / 2 > frame.minY ? -gap : gap
                model.replace([a])
            }
        case .freehand where !moved: break
        default:
            guard moved else {
                model.cancel()
                model.selection = model.object(at: p, tolerance: grabTolerance).map { [$0.id] } ?? []
                return
            }
        }
        model.commit(model.tool.title)
        // Strokes are drawn one after another; handles would be in the way.
        model.selection = [.freehand, .highlighter].contains(a.kind) ? [] : [id]
    }

    // MARK: Move, cursor

    override func mouseMoved(with event: NSEvent) { pointerMoved(to: convert(event.locationInWindow, from: nil)) }
    override func mouseEntered(with event: NSEvent) { pointerMoved(to: convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { pointer = nil; model.probe = nil }
    override func cursorUpdate(with event: NSEvent) { updateCursor() }

    func pointerMoved(to view: CGPoint) {
        pointer = isCovered(view) ? nil : viewport.toImage(view)
        updateCursor()
        refreshProbe()
    }

    func updateCursor() {
        guard let p = pointer else { NSCursor.arrow.set(); return }
        if spaceDown { NSCursor.openHand.set(); return }
        if textEditor?.contains(viewport.toView(p)) == true { NSCursor.iBeam.set(); return }
        if model.selection.count == 1, let one = model.selected.first, let handle = handle(of: one, at: p) { Self.cursor(for: handle).set(); return }
        if let marquee = model.marquee {
            if let handle = marqueeHandle(marquee, at: p) { Self.cursor(for: handle).set(); return }
            if marquee.contains(p) { NSCursor.openHand.set(); return }
        }
        if model.tool == .select, model.object(at: p, tolerance: grabTolerance) == nil { NSCursor.crosshair.set(); return }
        model.tool.cursor.set()
    }

    private static func cursor(for handle: AnnotationGeometry.Handle) -> NSCursor {
        guard #available(macOS 15, *) else { return .crosshair }
        switch handle {
        case .topLeft: return .frameResize(position: .topLeft, directions: .all)
        case .top: return .frameResize(position: .top, directions: .all)
        case .topRight: return .frameResize(position: .topRight, directions: .all)
        case .right: return .frameResize(position: .right, directions: .all)
        case .bottomRight: return .frameResize(position: .bottomRight, directions: .all)
        case .bottom: return .frameResize(position: .bottom, directions: .all)
        case .bottomLeft: return .frameResize(position: .bottomLeft, directions: .all)
        case .left: return .frameResize(position: .left, directions: .all)
        default: return .openHand
        }
    }

    // MARK: Hit testing

    func handle(of a: Annotation, at p: CGPoint) -> AnnotationGeometry.Handle? {
        nearest(AnnotationGeometry.handles(a, rotateDistance: 24 / viewport.zoom), to: p)
    }

    func marqueeHandle(_ marquee: CGRect, at p: CGPoint) -> AnnotationGeometry.Handle? {
        if let hit = nearest(Marquee.handles(marquee), to: p) { return hit }
        // The whole edge can be dragged, not only its middle.
        let t = grabTolerance
        guard marquee.insetBy(dx: -t, dy: -t).contains(p) else { return nil }
        if abs(p.x - marquee.minX) < t { return .left }
        if abs(p.x - marquee.maxX) < t { return .right }
        if abs(p.y - marquee.minY) < t { return .top }
        if abs(p.y - marquee.maxY) < t { return .bottom }
        return nil
    }

    private func nearest(_ handles: [(AnnotationGeometry.Handle, CGPoint)], to p: CGPoint) -> AnnotationGeometry.Handle? {
        let reach = 9 / viewport.zoom
        return handles.map { ($0.0, hypot($0.1.x - p.x, $0.1.y - p.y)) }.filter { $0.1 <= reach }.min { $0.1 < $1.1 }?.0
    }

    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = imagePoint(event)
        if let hit = model.object(at: p, tolerance: grabTolerance), !model.selection.contains(hit.id) { model.setMarquee(nil); model.selection = [hit.id] }
        super.rightMouseDown(with: event)
    }
    override func menu(for event: NSEvent) -> NSMenu? { EditorMenus.context(for: model) }
}
