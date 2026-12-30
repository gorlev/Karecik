import CoreGraphics
import Foundation

/// Geometry of annotations for selecting and dragging.
public enum AnnotationGeometry {
    public enum Handle: Hashable, Sendable {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
        case start, end, bend, rotate, source, pointer
    }

    static let boxHandles: [Handle] = [.topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left]
    static let cornerHandles: [Handle] = [.topLeft, .topRight, .bottomRight, .bottomLeft]

    /// Unrotated bounds including line width. Pointers and the magnifier's source are left out:
    /// they stay in place when the object turns around the middle of these bounds.
    public static func bounds(_ a: Annotation) -> CGRect {
        let half = a.style.lineWidth / 2
        switch a.kind {
        case .rectangle, .oval, .magnifier:
            return a.rect.standardized.insetBy(dx: -half, dy: -half)
        case .redact, .spotlight, .image:
            return a.rect.standardized
        case .text:
            return TextLayout.frame(a)
        case .counter:
            return counterCircle(a)
        case .arrow, .line:
            let reach = ArrowShape.reach(a)
            return CGRect(around: Arc(a).polyline.points).insetBy(dx: -reach, dy: -reach)
        case .ruler:
            let cap = RulerDrawing.capHalf(a)
            return CGRect(around: a.points.map(Vec.init)).insetBy(dx: -cap, dy: -cap)
        case .freehand, .highlighter:
            return CGRect(around: a.points.map(Vec.init)).insetBy(dx: -half, dy: -half)
        case .guide:
            let p = a.points.first ?? .zero
            return a.rect.width > 0
                ? CGRect(x: p.x - a.rect.width / 2, y: p.y - half, width: a.rect.width, height: a.style.lineWidth)
                : CGRect(x: p.x - half, y: p.y - a.rect.height / 2, width: a.style.lineWidth, height: a.rect.height)
        }
    }

    /// Everything the annotation paints apart from its shadow, with rotation applied.
    public static func extent(_ source: Annotation) -> CGRect {
        let a = baked(source), box = bounds(a)
        var points = box.corners
        if a.rotation != 0 { points = points.map { $0.rotated(Double(a.rotation), around: Vec(box.center)) } }
        var result = CGRect(around: points)
        switch a.kind {
        case .text where a.style.textLook == .callout:
            let tip = a.points.first.map(Vec.init) ?? LabelDrawing.defaultTip(a).rotated(Double(a.rotation), around: Vec(box.center))
            result = result.union(CGRect(around: points + [tip]))
        case .text where a.style.textLook == .outline:
            result = result.insetBy(dx: -a.style.fontSize * 0.1, dy: -a.style.fontSize * 0.1)
        case .counter:
            if let tip = a.points.first { result = CGRect(around: points + [Vec(tip)]) }
        case .magnifier:
            result = result.insetBy(dx: -a.style.lineWidth / 2, dy: -a.style.lineWidth / 2).union(LensDrawing.source(a).insetBy(dx: -a.style.lineWidth, dy: -a.style.lineWidth))
        case .ruler:
            // The label is wider in points of a 2x picture or in pixels, depending on the length.
            result = result.union(RulerDrawing.plateFrame(a, scale: 1)).union(RulerDrawing.plateFrame(a, scale: 2))
        case .rectangle, .oval, .freehand, .arrow, .line:
            if a.style.sketch { result = result.insetBy(dx: -a.style.lineWidth - 2, dy: -a.style.lineWidth - 2) }
        default: break
        }
        return result
    }

    /// Diameter of a counter. The circle sits around the middle of `rect`, which may have no size.
    public static func counterDiameter(_ style: Style) -> CGFloat { (style.fontSize * 1.5).rounded() }

    static func counterCircle(_ a: Annotation) -> CGRect {
        let d = counterDiameter(a.style)
        return CGRect(center: a.rect.center, size: CGSize(width: d, height: d))
    }

    /// Point-based objects with their rotation moved into the points, which draws the same.
    static func baked(_ a: Annotation) -> Annotation {
        guard a.rotation != 0 else { return a }
        switch a.kind {
        case .arrow, .line, .ruler, .freehand, .highlighter:
            let c = Vec(bounds(a).center)
            var result = a
            result.points = a.points.map { Vec($0).rotated(Double(a.rotation), around: c).point }
            result.rotation = 0
            return result
        default: return a
        }
    }

    /// The rect whose corners carry the resize handles.
    static func handleBox(_ a: Annotation) -> CGRect {
        switch a.kind {
        case .rectangle, .oval, .magnifier: a.rect.standardized
        case .freehand, .highlighter: CGRect(around: a.points.map(Vec.init))
        default: bounds(a)
        }
    }

    // MARK: Handles

    /// Handle positions with rotation applied. `rotateDistance` is how far above the object the
    /// rotate handle floats, in base pixels: divide the wanted screen distance by the zoom.
    public static func handles(_ a: Annotation, rotateDistance: CGFloat = 32) -> [(Handle, CGPoint)] {
        switch a.kind {
        case .arrow, .line:
            let b = baked(a), arc = Arc(b)
            return [(.start, arc.start.point), (.end, arc.end.point), (.bend, arc.middle.point)]
        case .ruler:
            let b = baked(a)
            return [(.start, b.points.first ?? .zero), (.end, b.points.last ?? .zero)]
        case .guide:
            return []
        default: break
        }
        let box = handleBox(a), center = Vec(bounds(a).center), angle = Double(a.rotation)
        func turned(_ p: CGPoint) -> CGPoint { Vec(p).rotated(angle, around: center).point }
        let names = a.kind == .text || a.kind == .counter ? cornerHandles : boxHandles
        var result = names.map { ($0, turned(position(of: $0, in: box))) }
        if a.kind != .counter { result.append((.rotate, turned(CGPoint(x: box.midX, y: box.minY - rotateDistance)))) }
        switch a.kind {
        case .magnifier: result.append((.source, LensDrawing.source(a).center))
        case .text where a.style.textLook == .callout:
            result.append((.pointer, a.points.first ?? turned(LabelDrawing.defaultTip(a).point)))
        case .counter:
            // Without a pointer the handle rests just under the circle, ready to be pulled out.
            result.append((.pointer, a.points.first ?? CGPoint(x: box.midX, y: box.maxY + box.height * 0.18)))
        default: break
        }
        return result
    }

    static func position(of handle: Handle, in r: CGRect) -> CGPoint {
        switch handle {
        case .topLeft: CGPoint(x: r.minX, y: r.minY)
        case .top: CGPoint(x: r.midX, y: r.minY)
        case .topRight: CGPoint(x: r.maxX, y: r.minY)
        case .right: CGPoint(x: r.maxX, y: r.midY)
        case .bottomRight: CGPoint(x: r.maxX, y: r.maxY)
        case .bottom: CGPoint(x: r.midX, y: r.maxY)
        case .bottomLeft: CGPoint(x: r.minX, y: r.maxY)
        case .left: CGPoint(x: r.minX, y: r.midY)
        case .start, .end, .bend, .rotate, .source, .pointer: r.center
        }
    }

    // MARK: Hit testing

    /// Unfilled shapes react at their outline only, so things inside them stay reachable.
    public static func hitTest(_ source: Annotation, at point: CGPoint, tolerance: CGFloat) -> Bool {
        let a = baked(source), p = Vec(point), reach = Double(tolerance + a.style.lineWidth / 2)
        switch a.kind {
        case .arrow, .line:
            let line = Arc(a).polyline
            if line.distance(to: p) <= reach { return true }
            guard a.kind == .arrow else { return false }
            let head = Double(ArrowShape.reach(a) + tolerance)
            return (line.point(at: line.length - Double(a.style.lineWidth) * 2) - p).length <= head
        case .ruler, .freehand, .highlighter:
            if a.kind == .ruler, RulerDrawing.plateFrame(a, scale: 1).insetBy(dx: -tolerance, dy: -tolerance).contains(point) { return true }
            return Polyline(a.points.map(Vec.init)).distance(to: p) <= reach
        case .guide:
            guard let at = a.points.first else { return false }
            let local = p.rotated(-Double(a.rotation), around: Vec(at))
            return abs(a.rect.width > 0 ? local.y - Double(at.y) : local.x - Double(at.x)) <= reach
        default: break
        }
        let box = bounds(a), local = p.rotated(-Double(a.rotation), around: Vec(box.center)).point
        switch a.kind {
        case .rectangle, .oval:
            let path = AnnotationDrawing.outline(a)
            if a.style.fill != .none, path.contains(local) { return true }
            return path.copy(strokingWithWidth: a.style.lineWidth + tolerance * 2, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(local)
        case .magnifier:
            return box.insetBy(dx: -tolerance, dy: -tolerance).contains(local)
                || LensDrawing.source(a).insetBy(dx: -tolerance, dy: -tolerance).contains(point)
        case .text, .counter:
            if box.insetBy(dx: -tolerance, dy: -tolerance).contains(local) { return true }
            guard let tip = a.points.first, a.kind == .counter || a.style.textLook == .callout else { return false }
            return segmentDistance(p, Vec(box.center), Vec(tip)) <= Double(tolerance) + Double(a.style.fontSize) * 0.15
        default:
            return box.insetBy(dx: -tolerance, dy: -tolerance).contains(local)
        }
    }

    public static func moved(_ a: Annotation, by d: CGVector) -> Annotation {
        var result = a
        result.rect = a.rect.offsetBy(dx: d.dx, dy: d.dy)
        result.points = a.points.map { CGPoint(x: $0.x + d.dx, y: $0.y + d.dy) }
        return result
    }
}
