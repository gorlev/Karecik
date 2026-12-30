import CoreGraphics

/// Rectangle maths for the area selection: whole pixels, inside the picture.
public enum Marquee {
    /// The rectangle of a drag. `square` keeps the sides equal, `centered` grows from the start.
    public static func rect(from a: CGPoint, to b: CGPoint, square: Bool = false, centered: Bool = false) -> CGRect {
        var dx = b.x - a.x, dy = b.y - a.y
        if square {
            let side = max(abs(dx), abs(dy))
            dx = dx < 0 ? -side : side; dy = dy < 0 ? -side : side
        }
        let r = centered
            ? CGRect(x: a.x - dx, y: a.y - dy, width: dx * 2, height: dy * 2)
            : CGRect(x: a.x, y: a.y, width: dx, height: dy)
        return r.standardized
    }

    /// Whole pixels, clipped to `bounds`. nil when nothing is left.
    public static func pixels(_ rect: CGRect, in bounds: CGRect) -> CGRect? {
        let x0 = rect.minX.rounded(), y0 = rect.minY.rounded(), x1 = rect.maxX.rounded(), y1 = rect.maxY.rounded()
        let r = CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0).intersection(bounds)
        return r.isNull || r.width < 1 || r.height < 1 ? nil : r
    }

    /// Moves without leaving `bounds`.
    public static func moved(_ r: CGRect, by d: CGVector, in bounds: CGRect) -> CGRect {
        CGRect(x: min(max(r.minX + d.dx, bounds.minX), bounds.maxX - r.width).rounded(),
               y: min(max(r.minY + d.dy, bounds.minY), bounds.maxY - r.height).rounded(),
               width: r.width, height: r.height)
    }

    /// Moves the right and bottom edges.
    public static func resized(_ r: CGRect, by d: CGVector, in bounds: CGRect) -> CGRect {
        CGRect(x: r.minX, y: r.minY,
               width: min(max(1, r.width + d.dx), bounds.maxX - r.minX),
               height: min(max(1, r.height + d.dy), bounds.maxY - r.minY))
    }

    /// Grows (or shrinks, when negative) on all sides.
    public static func grown(_ r: CGRect, by amount: CGFloat, in bounds: CGRect) -> CGRect {
        let dx = max(amount, -((r.width - 1) / 2).rounded(.down)), dy = max(amount, -((r.height - 1) / 2).rounded(.down))
        return r.insetBy(dx: -dx, dy: -dy).intersection(bounds)
    }

    /// Drags one edge or corner. Crossing the opposite side flips the rectangle.
    public static func dragged(_ r: CGRect, handle: AnnotationGeometry.Handle, to p: CGPoint) -> CGRect {
        var x0 = r.minX, x1 = r.maxX, y0 = r.minY, y1 = r.maxY
        switch handle {
        case .topLeft: x0 = p.x; y0 = p.y
        case .top: y0 = p.y
        case .topRight: x1 = p.x; y0 = p.y
        case .right: x1 = p.x
        case .bottomRight: x1 = p.x; y1 = p.y
        case .bottom: y1 = p.y
        case .bottomLeft: x0 = p.x; y1 = p.y
        case .left: x0 = p.x
        default: break
        }
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0).standardized
    }

    public static func handles(_ r: CGRect) -> [(AnnotationGeometry.Handle, CGPoint)] {
        [(.topLeft, CGPoint(x: r.minX, y: r.minY)), (.top, CGPoint(x: r.midX, y: r.minY)), (.topRight, CGPoint(x: r.maxX, y: r.minY)),
         (.right, CGPoint(x: r.maxX, y: r.midY)), (.bottomRight, CGPoint(x: r.maxX, y: r.maxY)), (.bottom, CGPoint(x: r.midX, y: r.maxY)),
         (.bottomLeft, CGPoint(x: r.minX, y: r.maxY)), (.left, CGPoint(x: r.minX, y: r.midY))]
    }
}
