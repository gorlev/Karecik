import CoreGraphics

/// An area being dragged, in whole pixels of one display.
///
/// Both the pixel where the drag began and the pixel under the cursor belong to the area, so
/// the last row and column of a display are reachable and the loupe's middle pixel is included.
public struct SelectionDrag: Equatable, Sendable {
    public let limit: CGSize
    public private(set) var anchor: CGPoint
    public var cursor: CGPoint
    /// Shift.
    public var isSquare = false
    /// Option: the anchor is the middle.
    public var isCentered = false

    private struct Move: Equatable, Sendable { var rect: CGRect; var start: CGPoint }
    private var move: Move?
    /// Keeps the size after the area was pushed against an edge and the cursor went on.
    private var endOffset = CGVector.zero

    public init(anchor: CGPoint, limit: CGSize) {
        self.anchor = anchor; cursor = anchor; self.limit = limit
    }

    public var isMoving: Bool { move != nil }

    /// Space: the area follows the cursor and keeps its size.
    public mutating func beginMove() {
        guard move == nil else { return }
        move = Move(rect: rect, start: cursor)
    }

    public mutating func endMove() {
        guard let move else { return }
        let wanted = CGVector(dx: cursor.x - move.start.x, dy: cursor.y - move.start.y)
        let applied = allowed(wanted, for: move.rect)
        anchor.x += applied.dx; anchor.y += applied.dy
        endOffset.dx += applied.dx - wanted.dx; endOffset.dy += applied.dy - wanted.dy
        self.move = nil
    }

    public var rect: CGRect {
        if let move {
            let d = allowed(CGVector(dx: cursor.x - move.start.x, dy: cursor.y - move.start.y), for: move.rect)
            return move.rect.offsetBy(dx: d.dx, dy: d.dy)
        }
        let end = CGPoint(x: min(max(cursor.x + endOffset.dx, 0), limit.width - 1),
                          y: min(max(cursor.y + endOffset.dy, 0), limit.height - 1))
        return isCentered ? centered(end) : cornered(end)
    }

    private func cornered(_ end: CGPoint) -> CGRect {
        let right = end.x >= anchor.x, down = end.y >= anchor.y
        var width = abs(end.x - anchor.x) + 1, height = abs(end.y - anchor.y) + 1
        if isSquare {
            let roomX = right ? limit.width - anchor.x : anchor.x + 1
            let roomY = down ? limit.height - anchor.y : anchor.y + 1
            width = min(max(width, height), roomX, roomY)
            height = width
        }
        return CGRect(x: right ? anchor.x : anchor.x - width + 1, y: down ? anchor.y : anchor.y - height + 1,
                      width: width, height: height)
    }

    private func centered(_ end: CGPoint) -> CGRect {
        func reach(_ a: CGFloat, _ e: CGFloat) -> CGFloat { e >= a ? e - a + 1 : a - e }
        let roomX = max(min(anchor.x, limit.width - anchor.x), 1), roomY = max(min(anchor.y, limit.height - anchor.y), 1)
        var x = min(reach(anchor.x, end.x), roomX), y = min(reach(anchor.y, end.y), roomY)
        if isSquare { x = min(max(x, y), roomX, roomY); y = x }
        return CGRect(x: anchor.x - x, y: anchor.y - y, width: 2 * x, height: 2 * y)
            .intersection(CGRect(origin: .zero, size: limit))
    }

    private func allowed(_ d: CGVector, for rect: CGRect) -> CGVector {
        CGVector(dx: min(max(d.dx, -rect.minX), limit.width - rect.maxX),
                 dy: min(max(d.dy, -rect.minY), limit.height - rect.maxY))
    }
}
