import CoreGraphics

/// Maps base-image pixels to view points (both with the origin top left) for a zoomable canvas.
public struct Viewport: Equatable, Sendable {
    public struct Insets: Equatable, Sendable {
        public var top, left, bottom, right: CGFloat
        public init(top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) {
            self.top = top; self.left = left; self.bottom = bottom; self.right = right
        }
    }

    /// Visible view size in points.
    public var size: CGSize = .zero
    /// Parts of the view covered by floating bars.
    public var insets = Insets()
    /// Device pixels per point. Positions snap to whole device pixels so 100% stays crisp.
    public var backing: CGFloat = 2
    /// View points per base pixel.
    public var zoom: CGFloat = 1
    /// Base pixel in the middle of the uncovered area.
    public var center: CGPoint = .zero

    public init() {}

    /// The uncovered part of the view.
    public var area: CGRect {
        CGRect(x: insets.left, y: insets.top,
               width: max(1, size.width - insets.left - insets.right),
               height: max(1, size.height - insets.top - insets.bottom))
    }

    /// Where base pixel (0, 0) sits in the view.
    public var origin: CGPoint {
        let a = area
        return CGPoint(x: ((a.midX - center.x * zoom) * backing).rounded() / backing,
                       y: ((a.midY - center.y * zoom) * backing).rounded() / backing)
    }

    public func toView(_ p: CGPoint) -> CGPoint {
        let o = origin
        return CGPoint(x: p.x * zoom + o.x, y: p.y * zoom + o.y)
    }
    public func toView(_ r: CGRect) -> CGRect {
        CGRect(origin: toView(r.origin), size: CGSize(width: r.width * zoom, height: r.height * zoom))
    }
    public func toImage(_ p: CGPoint) -> CGPoint {
        let o = origin
        return CGPoint(x: (p.x - o.x) / zoom, y: (p.y - o.y) / zoom)
    }
    public func toImage(_ r: CGRect) -> CGRect {
        CGRect(origin: toImage(r.origin), size: CGSize(width: r.width / zoom, height: r.height / zoom))
    }

    /// Zoom that shows all of `content`, never above `limit`.
    public func fitZoom(_ content: CGRect, limit: CGFloat) -> CGFloat {
        guard content.width > 0, content.height > 0 else { return limit }
        return min(limit, area.width / content.width, area.height / content.height)
    }

    public func fitted(_ content: CGRect, limit: CGFloat) -> Viewport {
        var v = self
        v.zoom = fitZoom(content, limit: limit)
        v.center = CGPoint(x: content.midX, y: content.midY)
        return v
    }

    /// Changes the zoom while the base pixel under `anchor` (view point) stays put.
    public func zoomed(to newZoom: CGFloat, at anchor: CGPoint) -> Viewport {
        let p = toImage(anchor)
        var v = self
        v.zoom = newZoom
        let a = area
        v.center = CGPoint(x: p.x - (anchor.x - a.midX) / newZoom, y: p.y - (anchor.y - a.midY) / newZoom)
        return v
    }

    public func panned(by delta: CGVector) -> Viewport {
        var v = self
        v.center.x -= delta.dx / zoom
        v.center.y -= delta.dy / zoom
        return v
    }

    /// Content smaller than the area stays centered. Larger content can be pushed at most
    /// `slack` points past the edge of the area.
    public func clamped(to content: CGRect, slack: CGFloat = 0) -> Viewport {
        var v = self
        func clamp(_ c: CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ span: CGFloat) -> CGFloat {
            let half = span / 2 / zoom, extra = slack / zoom
            guard hi - lo > half * 2 + 0.01 else { return (lo + hi) / 2 }
            return min(max(c, lo + half - extra), hi - half + extra)
        }
        v.center = CGPoint(x: clamp(center.x, content.minX, content.maxX, area.width),
                           y: clamp(center.y, content.minY, content.maxY, area.height))
        return v
    }

    /// The next stop of a "zoom in" or "zoom out" command, as a percentage factor (1 is 100%).
    public static func step(from factor: CGFloat, up: Bool) -> CGFloat {
        let stops: [CGFloat] = [0.05, 0.1, 0.25, 0.33, 0.5, 0.67, 0.75, 1, 1.5, 2, 3, 4, 6, 8, 12, 16, 24, 32]
        return up ? stops.first { $0 > factor * 1.01 } ?? stops.last! : stops.last { $0 < factor * 0.99 } ?? stops[0]
    }

    public static func interpolate(_ a: Viewport, _ b: Viewport, _ t: CGFloat) -> Viewport {
        guard t < 1 else { return b }
        var v = b
        // Zoom moves on a log scale, so it feels even.
        v.zoom = a.zoom * pow(b.zoom / a.zoom, t)
        // The center follows the zoom, so that a shared fixed point does not wobble.
        let share = abs(b.zoom - a.zoom) < 1e-6 ? t : (1 / a.zoom - 1 / v.zoom) / (1 / a.zoom - 1 / b.zoom)
        v.center = CGPoint(x: a.center.x + (b.center.x - a.center.x) * share,
                           y: a.center.y + (b.center.y - a.center.y) * share)
        return v
    }
}
