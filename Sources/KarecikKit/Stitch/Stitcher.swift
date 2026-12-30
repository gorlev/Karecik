import CoreGraphics
import Foundation

/// Joins pictures of a scrolling area into one tall picture.
///
/// Feed it frames in order with `add`. Frames that cannot be placed with confidence are dropped
/// and the last good frame stays the reference, so scrolling back a little recovers.
/// Not thread safe: use it from one task at a time.
public final class Stitcher: @unchecked Sendable {
    public struct Options: Sendable {
        /// Pixels. The result is never taller than this.
        public var maxHeight = 20_000
        /// Pixels at the right edge that may hold a scroll bar and are ignored when matching.
        public var scrollBarWidth = 32
        public init(maxHeight: Int = 20_000, scrollBarWidth: Int = 32) {
            self.maxHeight = maxHeight
            self.scrollBarWidth = scrollBarWidth
        }
    }

    public enum Outcome: Equatable, Sendable {
        case first
        /// Rows scrolled since the last placed frame. Negative when scrolling up.
        case moved(Int)
        /// Nothing scrolled. Small animations count as still.
        case still
        /// Could not be placed, for example after a jump farther than one screen.
        case dropped
        /// The height limit is reached.
        case full
    }

    public struct Step: Equatable, Sendable {
        public var outcome: Outcome
        /// 0...1
        public var confidence: Double
    }

    public private(set) var width = 0
    /// Any frame moved so far.
    public private(set) var hasMoved = false
    public private(set) var isFull = false
    /// Height of the picture so far, in pixels.
    public var height: Int { frameHeight == 0 ? 0 : min(options.maxHeight, farthest - nearest + frameHeight) }

    private let options: Options
    private var frameHeight = 0
    private var canvas: PixelCanvas?
    private var frame: PixelCanvas?
    private var reference: FrameSignature?
    private var lastStep: Int?
    private var bands: OffsetFinder.Bands?

    // Positions are content rows, and row 0 is the top of the first frame.
    private var position = 0
    /// Smallest and largest frame position painted.
    private var nearest = 0, farthest = 0
    /// Rows known to be scrolling content, without sticky bands. The next paint joins inside them.
    private var content = 0..<0
    private var grewUpward = false

    public init(options: Options = Options()) { self.options = options }

    /// `expected` is the scroll distance in pixels when it is known, positive for scrolling down.
    @discardableResult
    public func add(_ image: CGImage, expected: Int? = nil) -> Step {
        guard let frame, let reference else { return start(image) }
        if isFull { return Step(outcome: .full, confidence: 1) }
        guard image.width == width, image.height == frameHeight, frame.draw(image),
              let signature = FrameSignature(frame, ignoringRight: options.scrollBarWidth) else { return Step(outcome: .dropped, confidence: 0) }

        switch OffsetFinder.compare(reference, signature, expected: expected ?? lastStep, bands: bands ?? .init()) {
        case .still: return Step(outcome: .still, confidence: 1)
        case .lost: return Step(outcome: .dropped, confidence: 0)
        case .moved(let movement):
            place(movement)
            self.reference = signature
            lastStep = movement.offset
            hasMoved = true
            return Step(outcome: isFull ? .full : .moved(movement.offset), confidence: movement.confidence)
        }
    }

    /// The picture so far. Shares memory with the stitcher, so ask for it after the last `add`.
    public func image() -> CGImage? {
        guard let canvas else { return nil }
        return canvas.image(rows: visibleRows)
    }

    /// Small independent copy of the end that is growing, for live previews.
    public func preview(width target: Int, maxHeight: Int) -> CGImage? {
        guard let canvas, width > 0, target > 0 else { return nil }
        let scale = Double(target) / Double(width)
        let rows = visibleRows
        let shown = min(rows.count, Int(Double(maxHeight) / scale))
        let range = grewUpward ? rows.lowerBound..<(rows.lowerBound + shown) : (rows.upperBound - shown)..<rows.upperBound
        let size = CGSize(width: target, height: max(1, Int((Double(shown) * scale).rounded())))
        guard let source = canvas.image(rows: range),
              let context = CGContext(data: nil, width: target, height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: canvas.colorSpace, bitmapInfo: PixelCanvas.bitmapInfo) else { return nil }
        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }

    // MARK: Placing frames

    private var originRow: Int { options.maxHeight + frameHeight }

    private var visibleRows: Range<Int> {
        let all = (originRow + nearest)..<(originRow + farthest + frameHeight)
        return grewUpward ? (all.upperBound - height)..<all.upperBound : all.lowerBound..<(all.lowerBound + height)
    }

    private func start(_ image: CGImage) -> Step {
        width = image.width
        frameHeight = image.height
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let frame = PixelCanvas(width: width, rows: frameHeight, colorSpace: space), frame.draw(image),
              let canvas = PixelCanvas(width: width, rows: 2 * originRow + frameHeight, colorSpace: space),
              let signature = FrameSignature(frame, ignoringRight: options.scrollBarWidth) else {
            width = 0
            frameHeight = 0
            return Step(outcome: .dropped, confidence: 0)
        }
        self.frame = frame
        self.canvas = canvas
        reference = signature
        canvas.copyRows(from: frame, 0..<frameHeight, to: originRow)
        content = 0..<frameHeight
        return Step(outcome: .first, confidence: 1)
    }

    private func place(_ movement: OffsetFinder.Movement) {
        let old = position, header = movement.header, footer = movement.footer
        position += movement.offset
        // Blank rows can only enlarge a measured band, so the smallest measurement is the real one.
        bands = OffsetFinder.Bands(header: min(bands?.header ?? header, header), footer: min(bands?.footer ?? footer, footer))
        if position > farthest {
            let end = min(content.upperBound, old + frameHeight - footer)
            let seam = seam(in: (position + header)..<max(position + header, end), towardEnd: true, movement.rowCost)
            paint((seam - position)..<frameHeight)
            farthest = position
            content = content.lowerBound..<(position + frameHeight - footer)
            grewUpward = false
        } else if position < nearest {
            let begin = max(content.lowerBound, old + header)
            let seam = seam(in: min(begin, position + frameHeight - footer)..<(position + frameHeight - footer), towardEnd: false, movement.rowCost)
            paint(0..<(seam - position))
            nearest = position
            content = (position + header)..<content.upperBound
            grewUpward = true
        } else {
            undoOverscroll(from: old)
        }
        isFull = farthest - nearest + frameHeight >= options.maxHeight
    }

    private func paint(_ rows: Range<Int>) {
        guard let canvas, let frame else { return }
        canvas.copyRows(from: frame, rows, to: originRow + position + rows.lowerBound)
    }

    /// The row where old and new agree best. It lies a little inside the overlap: far enough to
    /// paint over soft shadows of sticky bars, close enough to keep hover effects near the
    /// pointer out of the picture.
    private func seam(in overlap: Range<Int>, towardEnd: Bool, _ cost: [Float]) -> Int {
        guard !overlap.isEmpty else { return towardEnd ? overlap.lowerBound : overlap.upperBound }
        let margin = min(overlap.count / 2, frameHeight / 10)
        let target = towardEnd ? overlap.upperBound - margin : overlap.lowerBound + margin
        var best = (row: target, cost: Float.infinity)
        for row in overlap {
            var sum: Float = 0
            for y in (row - position - 3)...(row - position + 3) { sum += cost.indices.contains(y) && cost[y].isFinite ? cost[y] : 40 }
            let total = sum / 7 + 12 * Float(abs(row - target)) / Float(frameHeight)
            if total < best.cost { best = (row, total) }
        }
        return best.row
    }

    /// Elastic scrolling shows blank rows past the end and springs back. Drop those rows again.
    private func undoOverscroll(from old: Int) {
        guard let canvas, let bands, abs(position - old) < frameHeight / 3 else { return }
        if old == farthest, position < old, position >= nearest {
            let end = position + frameHeight - bands.footer
            guard canvas.isPlain((originRow + end)..<(originRow + old + frameHeight - bands.footer)) else { return }
            farthest = position
            content = content.lowerBound..<max(content.lowerBound, min(content.upperBound, end))
            paint((frameHeight - bands.footer)..<frameHeight)
        } else if old == nearest, position > old, position <= farthest {
            let begin = position + bands.header
            guard canvas.isPlain((originRow + old + bands.header)..<(originRow + begin)) else { return }
            nearest = position
            content = min(content.upperBound, max(content.lowerBound, begin))..<content.upperBound
            paint(0..<bands.header)
        }
    }
}
