import CoreGraphics
import Foundation

extension AnnotationGeometry {
    /// The annotation after dragging a handle to `p`. Pass the annotation as it was when the drag
    /// began, so a box can be dragged through itself and back.
    /// `constrain` is Shift: square, 45 degree steps, or keep proportions for images.
    public static func dragging(_ a: Annotation, handle: Handle, to p: CGPoint, constrain: Bool) -> Annotation {
        switch handle {
        case .start, .end: return draggingEnd(a, start: handle == .start, to: p, constrain: constrain)
        case .bend: return bending(a, to: p)
        case .rotate: return rotating(a, to: p, constrain: constrain)
        case .source, .pointer: return pointing(a, handle: handle, to: p)
        default: break
        }
        switch a.kind {
        case .text, .counter: return scalingType(a, handle: handle, to: p)
        case .freehand, .highlighter:
            let from = handleBox(a), target = resized(a, box: from, handle: handle, to: p, constrain: constrain, keepRatio: constrain)
            return fitting(a, from: from, to: target)
        default:
            let ratio = constrain && a.kind == .image
            var result = a
            let center = Vec(bounds(a).center)
            let box = resized(a, box: a.rect.standardized, handle: handle, to: p, constrain: constrain, keepRatio: ratio).standardized
            // The object turns around its middle, which has just moved.
            result.rect = CGRect(center: Vec(box.center).rotated(Double(a.rotation), around: center).point, size: box.size)
            return result
        }
    }

    private static func draggingEnd(_ source: Annotation, start: Bool, to p: CGPoint, constrain: Bool) -> Annotation {
        var a = baked(source)
        guard a.points.count > 1 else { return a }
        let anchor = Vec(start ? a.points[a.points.count - 1] : a.points[0])
        var target = Vec(p)
        if constrain {
            let d = target - anchor, step = Double.pi / 4
            let angle = (atan2(d.y, d.x) / step).rounded() * step, direction = Vec(cos(angle), sin(angle))
            target = anchor + direction * max(0, d.dot(direction))
        }
        // The arc keeps its shape while the arrow gets longer or shorter.
        let before = (Vec(a.points[0]) - Vec(a.points[a.points.count - 1])).length, after = (target - anchor).length
        if a.bend != 0, before > 1 { a.bend *= CGFloat(after / before) }
        a.points[start ? 0 : a.points.count - 1] = target.point
        return a
    }

    private static func bending(_ source: Annotation, to p: CGPoint) -> Annotation {
        var a = baked(source)
        guard let s = a.points.first.map(Vec.init), let e = a.points.last.map(Vec.init), (e - s).length > 0 else { return a }
        let bend = (Vec(p) - (s + e) / 2).dot((e - s).unit.normal)
        // Easy to make straight again.
        a.bend = abs(bend) < max(3, (e - s).length * 0.012) ? 0 : CGFloat(bend)
        return a
    }

    private static func rotating(_ a: Annotation, to p: CGPoint, constrain: Bool) -> Annotation {
        var result = a
        let d = Vec(p) - Vec(bounds(a).center)
        guard d.length > 0 else { return a }
        var angle = atan2(d.y, d.x) + .pi / 2
        let step = constrain ? Double.pi / 12 : .pi / 2
        let nearest = (angle / step).rounded() * step
        if constrain || abs(angle - nearest) < 0.03 { angle = nearest }
        if angle > .pi { angle -= 2 * .pi }
        result.rotation = CGFloat(abs(angle) < 1e-9 ? 0 : angle)
        return result
    }

    private static func pointing(_ a: Annotation, handle: Handle, to p: CGPoint) -> Annotation {
        var result = a
        if a.kind == .counter {
            let circle = counterCircle(a)
            // Pushing the pointer back into the circle removes it.
            result.points = (Vec(p) - Vec(circle.center)).length < Double(circle.width) * 0.6 ? [] : [p]
        } else {
            result.points = [p]
        }
        return result
    }

    /// Corner drags change the type size. The opposite corner stays where it is.
    private static func scalingType(_ a: Annotation, handle: Handle, to p: CGPoint) -> Annotation {
        let box = bounds(a), center = Vec(box.center), angle = Double(a.rotation)
        let corner = Vec(position(of: handle, in: box))
        let fixed = a.kind == .counter ? center : center * 2 - corner
        let local = Vec(p).rotated(-angle, around: center), diagonal = corner - fixed
        guard diagonal.length > 0 else { return a }
        let k = max(0.02, (local - fixed).dot(diagonal) / diagonal.dot(diagonal))
        var result = a
        result.style.fontSize = min(max((a.style.fontSize * CGFloat(k)).rounded(), 8), 1200)
        guard a.kind == .text else { return result }
        let size = bounds(result).size, side = Vec(diagonal.x < 0 ? -1 : 1, diagonal.y < 0 ? -1 : 1)
        let middle = fixed + side * Vec(Double(size.width), Double(size.height)) / 2
        return centered(result, at: middle.rotated(angle, around: center).point)
    }

    /// Moves a text so that its frame is centered on a point.
    static func centered(_ a: Annotation, at p: CGPoint) -> Annotation {
        var result = a
        let c = bounds(a).center
        result.rect.origin = CGPoint(x: a.rect.minX + p.x - c.x, y: a.rect.minY + p.y - c.y)
        return result
    }

    private static func resized(_ a: Annotation, box: CGRect, handle: Handle, to p: CGPoint, constrain: Bool, keepRatio: Bool) -> CGRect {
        let local = Vec(p).rotated(-Double(a.rotation), around: Vec(bounds(a).center))
        var x0 = Double(box.minX), x1 = Double(box.maxX), y0 = Double(box.minY), y1 = Double(box.maxY)
        let leftSide = [.topLeft, .left, .bottomLeft].contains(handle), rightSide = [.topRight, .right, .bottomRight].contains(handle)
        let topSide = [.topLeft, .top, .topRight].contains(handle), bottomSide = [.bottomLeft, .bottom, .bottomRight].contains(handle)
        if leftSide { x0 = local.x }
        if rightSide { x1 = local.x }
        if topSide { y0 = local.y }
        if bottomSide { y1 = local.y }
        if constrain {
            let ratio = keepRatio && box.height > 0 && box.width > 0 ? Double(box.width / box.height) : 1
            var w = abs(x1 - x0), h = abs(y1 - y0)
            let horizontal = leftSide || rightSide, vertical = topSide || bottomSide
            if horizontal && (!vertical || w / ratio > h) { h = w / ratio } else { w = h * ratio }
            // Grow from the opposite corner, or evenly to both sides when a side is dragged.
            if horizontal {
                if leftSide { x0 = x1 + (x0 > x1 ? w : -w) } else { x1 = x0 + (x1 < x0 ? -w : w) }
            } else { let m = (x0 + x1) / 2; x0 = m - w / 2; x1 = m + w / 2 }
            if vertical {
                if topSide { y0 = y1 + (y0 > y1 ? h : -h) } else { y1 = y0 + (y1 < y0 ? -h : h) }
            } else { let m = (y0 + y1) / 2; y0 = m - h / 2; y1 = m + h / 2 }
        }
        // Not standardized: a negative size tells paths that they were mirrored.
        return CGRect(origin: CGPoint(x: x0, y: y0), size: CGSize(width: x1 - x0, height: y1 - y0))
    }

    /// Stretches a path from one box to another.
    private static func fitting(_ a: Annotation, from: CGRect, to: CGRect) -> Annotation {
        let old = Vec(bounds(a).center), angle = Double(a.rotation)
        let kx = from.width > 0.5 ? to.size.width / from.width : 1, ky = from.height > 0.5 ? to.size.height / from.height : 1
        var result = a
        result.points = a.points.map {
            CGPoint(x: to.origin.x + ($0.x - from.minX) * kx, y: to.origin.y + ($0.y - from.minY) * ky)
        }
        let middle = Vec(bounds(result).center), shift = middle.rotated(angle, around: old) - middle
        return moved(result, by: CGVector(dx: shift.x, dy: shift.y))
    }

    // MARK: Following the base image

    /// Move and scale all coordinates and sizes, for crop, resize, and rotate of the base.
    /// Quarter turns turn boxes and text along with the picture. Counters stay upright, and
    /// mirroring moves text without mirroring its letters.
    public static func transformed(_ source: Annotation, by t: CGAffineTransform) -> Annotation {
        var a = baked(source)
        let determinant = t.a * t.d - t.b * t.c, mirrored = determinant < 0
        let k = abs(determinant).squareRoot(), turn = atan2(t.b, t.a)
        let center = bounds(a).center.applying(t)
        a.points = a.points.map { $0.applying(t) }
        a.style.lineWidth *= k
        a.style.fontSize *= k
        a.style.cornerRadius *= k
        a.bend *= mirrored ? -k : k
        let rotation = mirrored ? -a.rotation : a.rotation
        switch a.kind {
        case .arrow, .line, .ruler, .freehand, .highlighter: break
        case .guide:
            let quarter = abs(sin(turn)) > 0.7
            let size = CGSize(width: a.rect.width * k, height: a.rect.height * k)
            a.rect = CGRect(origin: a.rect.origin.applying(t), size: quarter ? CGSize(width: size.height, height: size.width) : size)
            a.rotation = rotation
        case .counter:
            a.rect = CGRect(center: a.rect.center.applying(t), size: CGSize(width: a.rect.width * k, height: a.rect.height * k))
        case .text, .image:
            // Mirroring left to right reads as a half turn in the matrix, but nothing turned.
            let spin = mirrored ? (abs(cos(turn)) > 0.7 ? 0 : turn) : turn
            a.rotation = normalized(rotation + spin)
            if a.kind == .text {
                a = centered(a, at: center)
            } else {
                let kx = hypot(t.a, t.b), ky = hypot(t.c, t.d)
                a.rect = CGRect(center: center, size: CGSize(width: a.rect.width * kx, height: a.rect.height * ky))
            }
        default:
            if a.rotation == 0 {
                a.rect = a.rect.applying(t)
            } else {
                let quarter = abs(sin(turn)) > 0.7, kx = hypot(t.a, t.b), ky = hypot(t.c, t.d)
                let size = CGSize(width: a.rect.width * kx, height: a.rect.height * ky)
                a.rect = CGRect(center: a.rect.center.applying(t), size: quarter ? CGSize(width: size.height, height: size.width) : size)
                a.rotation = rotation
            }
        }
        return a
    }

    private static func normalized(_ angle: CGFloat) -> CGFloat {
        let turned = atan2(sin(angle), cos(angle))
        return abs(turned) < 1e-9 ? 0 : turned
    }
}
