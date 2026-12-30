import CoreGraphics

/// Alignment guides for moving and resizing objects.
public enum Snapping {
    public struct Guide: Equatable, Sendable {
        /// A vertical guide has a fixed x.
        public var vertical: Bool
        public var position: CGFloat
        /// Extent along the other axis.
        public var from, to: CGFloat
    }
    public struct Result: Equatable, Sendable {
        public var offset = CGVector.zero
        public var guides: [Guide] = []
    }

    /// Snaps the edges and middle of `rect` to those of `targets` when closer than `threshold`.
    public static func snap(_ rect: CGRect, to targets: [CGRect], threshold: CGFloat) -> Result {
        var result = Result()
        if let hit = nearest([rect.minX, rect.midX, rect.maxX], targets.flatMap { [$0.minX, $0.midX, $0.maxX] }, threshold) {
            result.offset.dx = hit
        }
        if let hit = nearest([rect.minY, rect.midY, rect.maxY], targets.flatMap { [$0.minY, $0.midY, $0.maxY] }, threshold) {
            result.offset.dy = hit
        }
        guard result.offset != .zero || touches(rect, targets) else { return result }
        result.guides = guides(rect.offsetBy(dx: result.offset.dx, dy: result.offset.dy), targets)
        return result
    }

    /// Snaps one dragged point, for resize handles and line ends.
    public static func snap(_ point: CGPoint, to targets: [CGRect], threshold: CGFloat) -> Result {
        snap(CGRect(origin: point, size: .zero), to: targets, threshold: threshold)
    }

    private static func nearest(_ mine: [CGFloat], _ theirs: [CGFloat], _ threshold: CGFloat) -> CGFloat? {
        var best: CGFloat?
        for a in mine { for b in theirs where abs(b - a) <= threshold && abs(b - a) < abs(best ?? .infinity) { best = b - a } }
        return best
    }

    private static func touches(_ rect: CGRect, _ targets: [CGRect]) -> Bool { !guides(rect, targets).isEmpty }

    private static func guides(_ rect: CGRect, _ targets: [CGRect]) -> [Guide] {
        var found: [Guide] = []
        func add(_ g: Guide) {
            if let i = found.firstIndex(where: { $0.vertical == g.vertical && abs($0.position - g.position) < 0.5 }) {
                found[i].from = min(found[i].from, g.from); found[i].to = max(found[i].to, g.to)
            } else { found.append(g) }
        }
        for t in targets {
            for x in Set([rect.minX, rect.midX, rect.maxX]) where [t.minX, t.midX, t.maxX].contains(where: { abs($0 - x) < 0.01 }) {
                add(Guide(vertical: true, position: x, from: min(rect.minY, t.minY), to: max(rect.maxY, t.maxY)))
            }
            for y in Set([rect.minY, rect.midY, rect.maxY]) where [t.minY, t.midY, t.maxY].contains(where: { abs($0 - y) < 0.01 }) {
                add(Guide(vertical: false, position: y, from: min(rect.minX, t.minX), to: max(rect.maxX, t.maxX)))
            }
        }
        return found
    }
}
