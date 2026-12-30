import CoreGraphics

/// Where overlay parts go so they stay on screen and do not cover each other.
/// All rects are display-local points, origin top left.
public enum Placement {
    /// Beside the cursor, away from `anchor` (the start of a drag), flipped at the display's edges.
    public static func loupe(size: CGSize, cursor: CGPoint, anchor: CGPoint?, bounds: CGRect, gap: CGFloat = 20) -> CGRect {
        func side(_ c: CGFloat, _ a: CGFloat?, _ length: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            let after = c + gap, before = c - gap - length
            let prefersAfter = a.map { c >= $0 } ?? true
            let first = prefersAfter ? after : before, second = prefersAfter ? before : after
            for value in [first, second] where value >= low && value + length <= high { return value }
            return min(max(first, low), max(low, high - length))
        }
        return CGRect(x: side(cursor.x, anchor?.x, size.width, bounds.minX, bounds.maxX),
                      y: side(cursor.y, anchor?.y, size.height, bounds.minY, bounds.maxY),
                      width: size.width, height: size.height)
    }

    /// Outside the corner of the selection that lies opposite the cursor, or inside it near an edge.
    public static func sizeLabel(size: CGSize, selection: CGRect, cursor: CGPoint, bounds: CGRect, gap: CGFloat = 8) -> CGRect {
        let cursorRight = cursor.x >= selection.midX, cursorBelow = cursor.y >= selection.midY
        let x = cursorRight ? selection.minX : selection.maxX - size.width
        var y = cursorBelow ? selection.minY - gap - size.height : selection.maxY + gap
        if y < bounds.minY + gap { y = selection.minY + gap }
        if y + size.height > bounds.maxY - gap { y = selection.maxY - gap - size.height }
        return clamp(CGRect(x: x, y: y, width: size.width, height: size.height), to: bounds.insetBy(dx: gap, dy: gap))
    }

    /// Below the area, else above, else beside it, else inside its bottom right corner.
    public static func beside(_ area: CGRect, size: CGSize, bounds: CGRect, gap: CGFloat = 16) -> CGRect {
        let x = min(max(area.midX - size.width / 2, bounds.minX + gap), bounds.maxX - gap - size.width)
        let y = min(max(area.midY - size.height / 2, bounds.minY + gap), bounds.maxY - gap - size.height)
        let spots = [CGPoint(x: x, y: area.maxY + gap), CGPoint(x: x, y: area.minY - gap - size.height),
                     CGPoint(x: area.maxX + gap, y: y), CGPoint(x: area.minX - gap - size.width, y: y)]
        for spot in spots where bounds.contains(CGRect(origin: spot, size: size)) { return CGRect(origin: spot, size: size) }
        return clamp(CGRect(x: area.maxX - gap - size.width, y: area.maxY - gap - size.height, width: size.width, height: size.height),
                     to: bounds)
    }

    public static func clamp(_ rect: CGRect, to bounds: CGRect) -> CGRect {
        CGRect(x: max(min(rect.minX, bounds.maxX - rect.width), bounds.minX),
               y: max(min(rect.minY, bounds.maxY - rect.height), bounds.minY), width: rect.width, height: rect.height)
    }
}
