import CoreGraphics
import Foundation

/// Edits of whole images. Everything keeps the color space, and coordinates start at the top left.
public enum ImageOps {
    /// Pixels in `rect`, limited to the image.
    public static func crop(_ image: CGImage, to rect: CGRect) -> CGImage? {
        let area = rect.standardized.integral.intersection(bounds(image))
        return area.isNull || area.isEmpty ? nil : image.cropping(to: area)
    }

    // MARK: Cut out

    public enum Strip: Equatable, Sendable {
        case rows(Range<Int>), columns(Range<Int>)
    }
    /// How the seam of a cut looks.
    public enum Gap: Equatable, Sendable {
        case none
        /// Empty space of this many pixels.
        case space(Int)
        /// Zigzag edges with a gap of this many pixels, like torn paper.
        case torn(Int)
    }

    /// Removes a strip from the middle and joins what is left.
    public static func cutOut(_ image: CGImage, _ strip: Strip, gap: Gap = .none) -> CGImage? {
        let w = image.width, h = image.height
        let (range, size, rows): (Range<Int>, Int, Bool) = switch strip {
        case let .rows(r): (r.clamped(to: 0..<h), h, true)
        case let .columns(r): (r.clamped(to: 0..<w), w, false)
        }
        guard !range.isEmpty else { return image }
        guard range.count < size else { return nil }
        func part(_ from: Int, _ to: Int) -> CGImage? {
            image.cropping(to: rows ? CGRect(x: 0, y: from, width: w, height: to - from) : CGRect(x: from, y: 0, width: to - from, height: h))
        }
        guard range.lowerBound > 0 else { return part(range.upperBound, size) }
        guard range.upperBound < size else { return part(0, range.lowerBound) }
        guard let first = part(0, range.lowerBound), let second = part(range.upperBound, size) else { return nil }

        let space: Int = switch gap { case .none: 0; case let .space(n), let .torn(n): max(0, n) }
        let start = range.lowerBound, total = size - range.count + space
        guard let ctx = Drawing.context(width: rows ? w : total, height: rows ? total : h, space: Drawing.workingSpace(of: image),
                                        opaque: Drawing.isOpaque(image) && space == 0) else { return nil }
        let a = CGRect(x: 0, y: 0, width: first.width, height: first.height)
        let b = CGRect(x: rows ? 0 : start + space, y: rows ? start + space : 0, width: second.width, height: second.height)
        if case .torn = gap, space > 0 {
            // Both edges follow the same zigzag, so the gap has an even width.
            let depth = min(CGFloat(space), CGFloat(min(start, size - range.upperBound)) / 2)
            tear(ctx, across: rows ? w : h, at: CGFloat(start) - depth, depth: depth, keepBefore: true, rows: rows) { Drawing.image(first, in: a, ctx: ctx) }
            tear(ctx, across: rows ? w : h, at: CGFloat(start + space), depth: depth, keepBefore: false, rows: rows) { Drawing.image(second, in: b, ctx: ctx) }
        } else {
            Drawing.image(first, in: a, ctx: ctx)
            Drawing.image(second, in: b, ctx: ctx)
        }
        return ctx.makeImage()
    }

    private static func tear(_ ctx: CGContext, across: Int, at line: CGFloat, depth: CGFloat, keepBefore: Bool, rows: Bool, draw: () -> Void) {
        let teeth = max(2, (CGFloat(across) / max(depth * 2, 1)).rounded()), step = CGFloat(across) / teeth, far: CGFloat = keepBefore ? -1 : 1e5
        var points = [CGPoint(x: 0, y: far)]
        for i in 0...Int(teeth) {
            points.append(CGPoint(x: CGFloat(i) * step, y: line))
            if i < Int(teeth) { points.append(CGPoint(x: (CGFloat(i) + 0.5) * step, y: line + depth)) }
        }
        points.append(CGPoint(x: CGFloat(across), y: far))
        ctx.saveGState()
        ctx.addLines(between: rows ? points : points.map { CGPoint(x: $0.y, y: $0.x) })
        ctx.clip()
        draw()
        ctx.restoreGState()
    }

    // MARK: Size and orientation

    /// Scales with high quality. Large reductions go in halving steps, which keeps text readable.
    public static func resize(_ image: CGImage, to size: CGSize) -> CGImage? {
        let w = max(1, Int(size.width.rounded())), h = max(1, Int(size.height.rounded()))
        if w == image.width, h == image.height { return image }
        var current = image
        while current.width >= w * 2, current.height >= h * 2, current.width > w * 2 || current.height > h * 2 {
            guard let half = scaled(current, (current.width + 1) / 2, (current.height + 1) / 2) else { return nil }
            current = half
        }
        return scaled(current, w, h)
    }

    private static func scaled(_ image: CGImage, _ w: Int, _ h: Int) -> CGImage? {
        guard let ctx = Drawing.context(width: w, height: h, space: Drawing.workingSpace(of: image), opaque: Drawing.isOpaque(image)) else { return nil }
        Drawing.image(image, in: CGRect(x: 0, y: 0, width: w, height: h), ctx: ctx)
        return ctx.makeImage()
    }

    public static func rotate(_ image: CGImage, clockwise: Bool) -> CGImage? {
        redrawn(image, width: image.height, height: image.width, by: rotation(of: size(image), clockwise: clockwise))
    }

    public static func flip(_ image: CGImage, horizontal: Bool) -> CGImage? {
        redrawn(image, width: image.width, height: image.height, by: flipping(size(image), horizontal: horizontal))
    }

    /// Maps old pixel coordinates to new ones, for `AnnotationGeometry.transformed` and the crop.
    public static func rotation(of size: CGSize, clockwise: Bool) -> CGAffineTransform {
        clockwise ? CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: size.height, ty: 0)
            : CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: size.width)
    }

    public static func flipping(_ size: CGSize, horizontal: Bool) -> CGAffineTransform {
        horizontal ? CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: size.width, ty: 0)
            : CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height)
    }

    private static func redrawn(_ image: CGImage, width: Int, height: Int, by t: CGAffineTransform) -> CGImage? {
        guard let ctx = Drawing.context(width: width, height: height, space: Drawing.workingSpace(of: image), opaque: Drawing.isOpaque(image)) else { return nil }
        ctx.concatenate(t)
        ctx.interpolationQuality = .none
        Drawing.image(image, in: bounds(image), ctx: ctx)
        return ctx.makeImage()
    }

    // MARK: Content

    /// Replaces an area with the colors around it.
    public static func erase(_ image: CGImage, _ rect: CGRect) -> CGImage? {
        var cover = Annotation(kind: .redact, rect: rect)
        cover.style.redaction = .erase
        guard let ctx = Drawing.context(width: image.width, height: image.height, space: Drawing.workingSpace(of: image), opaque: Drawing.isOpaque(image)) else { return nil }
        Drawing.image(image, in: bounds(image), ctx: ctx)
        Redactor.draw(cover, shot: Shot(base: image, scale: 1), in: ctx)
        return ctx.makeImage()
    }

    public enum Edge: String, CaseIterable, Sendable { case top, bottom, left, right }

    /// Puts a second picture next to the first, centered on the shared edge. Uncovered space
    /// stays clear, or takes `background`.
    /// `origin` is where the first picture ends up: move its annotations by that much.
    public static func append(_ addition: CGImage, to image: CGImage, edge: Edge, spacing: Int = 0, background: RGBA? = nil) -> (image: CGImage, origin: CGPoint)? {
        let a = size(image), b = size(addition), gap = CGFloat(max(0, spacing))
        let sideways = edge == .left || edge == .right
        let total = sideways ? CGSize(width: a.width + gap + b.width, height: max(a.height, b.height))
            : CGSize(width: max(a.width, b.width), height: a.height + gap + b.height)
        func middle(_ outer: CGFloat, _ inner: CGFloat) -> CGFloat { ((outer - inner) / 2).rounded(.down) }
        let first = CGPoint(x: edge == .left ? b.width + gap : sideways ? 0 : middle(total.width, a.width),
                            y: edge == .top ? b.height + gap : sideways ? middle(total.height, a.height) : 0)
        let second = CGPoint(x: edge == .right ? a.width + gap : sideways ? 0 : middle(total.width, b.width),
                             y: edge == .bottom ? a.height + gap : sideways ? middle(total.height, b.height) : 0)
        guard let ctx = Drawing.context(width: Int(total.width), height: Int(total.height), space: Drawing.workingSpace(of: image)) else { return nil }
        if let background {
            ctx.setFillColor(background.cgColor)
            ctx.fill(CGRect(origin: .zero, size: total))
        }
        Drawing.image(image, in: CGRect(origin: first, size: a), ctx: ctx)
        Drawing.image(addition, in: CGRect(origin: second, size: b), ctx: ctx)
        return ctx.makeImage().map { ($0, first) }
    }

    /// The image without its evenly colored borders. nil when there is nothing to trim.
    public static func autoCrop(_ image: CGImage, tolerance: Double = 0.03) -> CGRect? {
        guard let buffer = PixelBuffer(image) else { return nil }
        let rect = Measure.snapRect(around: buffer.bounds, in: buffer, tolerance: tolerance)
        return rect == buffer.bounds ? nil : rect
    }

    // MARK: Colors

    public static func averageColor(_ buffer: PixelBuffer, in rect: CGRect) -> RGBA? {
        guard let (xs, ys, step) = sampling(buffer, rect) else { return nil }
        var r = 0.0, g = 0.0, b = 0.0, a = 0.0, count = 0.0
        for y in stride(from: ys.lowerBound, to: ys.upperBound, by: step) {
            for x in stride(from: xs.lowerBound, to: xs.upperBound, by: step) {
                let v = buffer.raw(x, y)
                r += Double(v & 0xFF); g += Double((v >> 8) & 0xFF); b += Double((v >> 16) & 0xFF); a += Double(v >> 24)
                count += 1
            }
        }
        guard a > 0 else { return RGBA(0, 0, 0, 0) }
        return RGBA(r / a, g / a, b / a, a / count / 255)
    }

    /// The most frequent color is the background. The text is the most frequent color among those
    /// that stand out against it, so soft letter edges do not count.
    public static func textColors(_ buffer: PixelBuffer, in rect: CGRect) -> (text: RGBA, background: RGBA)? {
        guard let (xs, ys, step) = sampling(buffer, rect) else { return nil }
        var counts: [UInt32: Int] = [:]
        for y in stride(from: ys.lowerBound, to: ys.upperBound, by: step) {
            for x in stride(from: xs.lowerBound, to: xs.upperBound, by: step) { counts[buffer.raw(x, y), default: 0] += 1 }
        }
        guard let back = counts.max(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key else { return nil }
        let background = PixelBuffer.color(back), base = OKLab(background)
        let others = counts.map { (color: PixelBuffer.color($0.key), count: $0.value) }.map { ($0.color, $0.count, OKLab($0.color).distance(to: base)) }
        guard let strongest = others.map(\.2).max(), strongest > 0.02 else { return (background, background) }
        let text = others.filter { $0.2 >= strongest * 0.7 }.max { Double($0.1) * $0.2 < Double($1.1) * $1.2 }
        return text.map { ($0.0, background) }
    }

    /// Whole-pixel ranges of an area and a step that keeps large areas quick.
    private static func sampling(_ buffer: PixelBuffer, _ rect: CGRect) -> (Range<Int>, Range<Int>, Int)? {
        let area = rect.standardized.integral.intersection(buffer.bounds)
        guard !area.isNull, area.width >= 1, area.height >= 1 else { return nil }
        let step = max(1, Int((area.width * area.height / 400_000).squareRoot()))
        return (Int(area.minX)..<Int(area.maxX), Int(area.minY)..<Int(area.maxY), step)
    }

    private static func size(_ image: CGImage) -> CGSize { CGSize(width: image.width, height: image.height) }
    private static func bounds(_ image: CGImage) -> CGRect { CGRect(origin: .zero, size: size(image)) }
}
