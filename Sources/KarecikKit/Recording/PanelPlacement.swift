import CoreGraphics

/// Finds room for a floating control next to an area. AppKit coordinates, origin bottom left.
public enum PanelPlacement {
    public enum Side: Sendable { case right, left, below, above }

    /// The first side with room wins. Without room anywhere the panel goes to the bottom of the
    /// screen, inside the area.
    public static func frame(size: CGSize, beside area: CGRect, in screen: CGRect, order: [Side], gap: CGFloat = 12) -> CGRect {
        let bounds = screen.insetBy(dx: 8, dy: 8)
        for side in order {
            var frame = CGRect(origin: .zero, size: size)
            switch side {
            case .right: frame.origin = CGPoint(x: area.maxX + gap, y: area.maxY - size.height)
            case .left: frame.origin = CGPoint(x: area.minX - gap - size.width, y: area.maxY - size.height)
            case .below: frame.origin = CGPoint(x: area.midX - size.width / 2, y: area.minY - gap - size.height)
            case .above: frame.origin = CGPoint(x: area.midX - size.width / 2, y: area.maxY + gap)
            }
            // Slide along the area's edge to stay on screen, never across it.
            switch side {
            case .right, .left: frame.origin.y = min(max(frame.minY, bounds.minY), bounds.maxY - size.height)
            case .below, .above: frame.origin.x = min(max(frame.minX, bounds.minX), bounds.maxX - size.width)
            }
            frame.origin.x.round()
            frame.origin.y.round()
            if bounds.contains(frame) { return frame }
        }
        let x = min(max(area.midX - size.width / 2, bounds.minX), bounds.maxX - size.width)
        return CGRect(origin: CGPoint(x: x.rounded(), y: (bounds.minY + 16).rounded()), size: size)
    }
}
