import CoreGraphics
import Foundation

/// Finds edges, gaps, and objects in the pixels of a screenshot.
/// `tolerance` is the allowed color difference per channel, 0...1.
public enum Measure {
    /// How many pixels in each direction look like the one under the pointer.
    public struct Edges: Equatable, Sendable {
        public let x, y: Int
        public let up, down, left, right: Int
        /// Full spans, the pixel itself included.
        public var width: Int { left + 1 + right }
        public var height: Int { up + 1 + down }
        /// The cross's reach as a rect in base pixels.
        public var rect: CGRect { CGRect(x: x - left, y: y - up, width: width, height: height) }
    }

    public static func edges(from point: CGPoint, in buffer: PixelBuffer, tolerance: Double = 0.06) -> Edges? {
        let x = Int(point.x.rounded(.down)), y = Int(point.y.rounded(.down))
        guard buffer.contains(x: x, y: y) else { return nil }
        let start = buffer.raw(x, y), limit = Int32((tolerance * 255).rounded())
        func run(_ dx: Int, _ dy: Int) -> Int {
            var cx = x + dx, cy = y + dy, count = 0
            while buffer.contains(x: cx, y: cy), PixelBuffer.similar(start, buffer.raw(cx, cy), limit) { count += 1; cx += dx; cy += dy }
            return count
        }
        return Edges(x: x, y: y, up: run(0, -1), down: run(0, 1), left: run(-1, 0), right: run(1, 0))
    }

    /// Shrinks a rough selection to the content inside it. Returns the rect itself when it holds
    /// nothing, or when content touches every side.
    public static func snapRect(around rect: CGRect, in buffer: PixelBuffer, tolerance: Double = 0.06) -> CGRect {
        let area = rect.standardized.integral.intersection(buffer.bounds)
        guard !area.isNull, area.width >= 1, area.height >= 1 else { return rect }
        var x0 = Int(area.minX), x1 = Int(area.maxX) - 1, y0 = Int(area.minY), y1 = Int(area.maxY) - 1
        let limit = Int32((tolerance * 255).rounded())
        let background = commonBorderColor(buffer, x0, y0, x1, y1)
        func rowIsPlain(_ y: Int) -> Bool { (x0...x1).allSatisfy { PixelBuffer.similar(background, buffer.raw($0, y), limit) } }
        func columnIsPlain(_ x: Int) -> Bool { (y0...y1).allSatisfy { PixelBuffer.similar(background, buffer.raw(x, $0), limit) } }
        while y0 <= y1, rowIsPlain(y0) { y0 += 1 }
        guard y0 <= y1 else { return area }
        while rowIsPlain(y1) { y1 -= 1 }
        while columnIsPlain(x0) { x0 += 1 }
        while columnIsPlain(x1) { x1 -= 1 }
        return CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
    }

    /// Bounds of the evenly colored object under a point: a button, a card, a bar.
    public static func objectRect(at point: CGPoint, in buffer: PixelBuffer, tolerance: Double = 0.06) -> CGRect? {
        let x = Int(point.x.rounded(.down)), y = Int(point.y.rounded(.down))
        guard buffer.contains(x: x, y: y) else { return nil }
        let start = buffer.raw(x, y), limit = Int32((tolerance * 255).rounded()), w = buffer.width
        var seen = [Bool](repeating: false, count: w * buffer.height)
        var minX = x, maxX = x, minY = y, maxY = y
        seen.withUnsafeMutableBufferPointer { seen in
            func open(_ x: Int, _ y: Int) -> Bool { !seen[y * w + x] && PixelBuffer.similar(start, buffer.raw(x, y), limit) }
            var queue = [(x, y)]
            // Fills whole runs at a time, then looks for new runs in the rows above and below.
            while let (sx, sy) = queue.popLast() {
                guard open(sx, sy) else { continue }
                var left = sx, right = sx
                while left > 0, open(left - 1, sy) { left -= 1 }
                while right < w - 1, open(right + 1, sy) { right += 1 }
                for i in left...right { seen[sy * w + i] = true }
                minX = min(minX, left); maxX = max(maxX, right); minY = min(minY, sy); maxY = max(maxY, sy)
                for row in [sy - 1, sy + 1] where row >= 0 && row < buffer.height {
                    var inside = false
                    for i in left...right {
                        let free = open(i, row)
                        if free, !inside { queue.append((i, row)) }
                        inside = free
                    }
                }
            }
        }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    private static func commonBorderColor(_ buffer: PixelBuffer, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> UInt32 {
        var counts: [UInt32: Int] = [:]
        for x in x0...x1 { counts[buffer.raw(x, y0), default: 0] += 1; counts[buffer.raw(x, y1), default: 0] += 1 }
        for y in y0...y1 { counts[buffer.raw(x0, y), default: 0] += 1; counts[buffer.raw(x1, y), default: 0] += 1 }
        return counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? 0
    }
}
