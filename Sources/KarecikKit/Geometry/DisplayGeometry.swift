import CoreGraphics

/// Converts between the coordinate systems a capture passes through.
///
/// - AppKit global: points, origin at the bottom left of the primary display, y up.
/// - Quartz global: points, origin at the top left of the primary display, y down.
/// - Local: points inside one display, origin top left, y down.
/// - Pixels: local, multiplied by the display's scale. A pixel is named by its top left corner.
public struct DisplayGeometry: Equatable, Sendable {
    /// AppKit global.
    public let frame: CGRect
    public let scale: CGFloat

    public init(frame: CGRect, scale: CGFloat) { self.frame = frame; self.scale = scale }

    public var bounds: CGRect { CGRect(origin: .zero, size: frame.size) }
    public var pixelSize: CGSize {
        CGSize(width: (frame.width * scale).rounded(), height: (frame.height * scale).rounded())
    }

    /// The cursor's y is in (minY, maxY], so the top edge belongs to the display and the bottom does not.
    public func contains(_ global: CGPoint) -> Bool {
        global.x >= frame.minX && global.x < frame.maxX && global.y > frame.minY && global.y <= frame.maxY
    }

    public func local(_ global: CGPoint) -> CGPoint { CGPoint(x: global.x - frame.minX, y: frame.maxY - global.y) }
    public func global(_ local: CGPoint) -> CGPoint { CGPoint(x: frame.minX + local.x, y: frame.maxY - local.y) }

    public func local(_ global: CGRect) -> CGRect {
        CGRect(x: global.minX - frame.minX, y: frame.maxY - global.maxY, width: global.width, height: global.height)
    }
    public func global(_ local: CGRect) -> CGRect {
        CGRect(x: frame.minX + local.minX, y: frame.maxY - local.maxY, width: local.width, height: local.height)
    }

    /// The pixel under a global point, kept inside the display.
    public func pixel(at global: CGPoint) -> CGPoint {
        let p = local(global)
        return clampPixel(CGPoint(x: (p.x * scale).rounded(.down), y: (p.y * scale).rounded(.down)))
    }

    public func clampPixel(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, 0), pixelSize.width - 1), y: min(max(p.y, 0), pixelSize.height - 1))
    }

    /// Global position of a pixel's middle, where the cursor belongs when it points at that pixel.
    public func center(ofPixel p: CGPoint) -> CGPoint {
        global(CGPoint(x: (p.x + 0.5) / scale, y: (p.y + 0.5) / scale))
    }

    /// Snaps each edge to the nearest pixel and cuts off what lies outside the display.
    /// Empty when nothing is left.
    public func aligned(_ local: CGRect) -> CGRect {
        points(pixels(local))
    }

    /// The same area in whole pixels of a picture of this display.
    public func pixels(_ local: CGRect) -> CGRect {
        let left = (local.minX * scale).rounded(), top = (local.minY * scale).rounded()
        let right = (local.maxX * scale).rounded(), bottom = (local.maxY * scale).rounded()
        let rect = CGRect(x: left, y: top, width: right - left, height: bottom - top)
            .intersection(CGRect(origin: .zero, size: pixelSize))
        return rect.isNull ? .zero : rect
    }

    public func points(_ pixels: CGRect) -> CGRect {
        CGRect(x: pixels.minX / scale, y: pixels.minY / scale, width: pixels.width / scale, height: pixels.height / scale)
    }

    /// Quartz global to AppKit global and back: the same flip around the primary display's height.
    public static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
    public static func flip(_ point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}
