import CoreGraphics
import Foundation

/// Covers parts of the picture for good. Nothing it draws can be turned back into the original:
/// every result keeps only a handful of heavily averaged colors, and covers are always opaque.
enum Redactor {
    private struct Cover {
        let image: CGImage
        /// Where the image goes, in base pixels. May reach past the redacted area.
        let placed: CGRect
        let crisp: Bool
    }
    private struct Recipe: Hashable {
        let x, y, width, height: Int
        let kind: Style.Redaction
        let strength: Double
    }
    private static let covers = ImageCache<Cover?>(limit: 160)

    static func drawAll(_ shot: Shot, in ctx: CGContext, skipping: UUID? = nil) {
        for a in shot.annotations where a.kind == .redact && a.id != skipping { draw(a, shot: shot, in: ctx) }
    }

    static func draw(_ a: Annotation, shot: Shot, in ctx: CGContext) {
        // Whole pixels, so no soft edge lets the original through.
        let rect = a.rect.standardized.integral
        guard rect.width > 0, rect.height > 0 else { return }
        let path = Drawing.turned(CGPath(rect: rect, transform: nil), by: a.rotation, around: a.rect.center)
        let area = path.boundingBox.integral.intersection(shot.baseRect)
        guard !area.isNull, area.width >= 1, area.height >= 1 else { return }

        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setShouldAntialias(a.rotation != 0)
        ctx.addPath(path)
        ctx.clip()
        if a.style.redaction == .solid {
            ctx.setFillColor(a.style.color.opacity(1).cgColor)
            ctx.fill(area)
            return
        }
        let strength = (min(max(a.style.redactionStrength, 0), 1) * 50).rounded() / 50
        let recipe = Recipe(x: Int(area.minX), y: Int(area.minY), width: Int(area.width), height: Int(area.height),
                            kind: a.style.redaction, strength: a.style.redaction == .erase ? 0 : strength)
        guard let cover = covers.value(for: shot.base, recipe, make: { make(recipe, area: area, base: shot.base) }) else {
            // Never leave the area readable, not even when memory runs out.
            ctx.setFillColor(RGBA.ink.cgColor)
            ctx.fill(area)
            return
        }
        ctx.clip(to: area)
        ctx.interpolationQuality = cover.crisp ? .none : .high
        Drawing.image(cover.image, in: cover.placed, ctx: ctx)
    }

    private static func make(_ recipe: Recipe, area: CGRect, base: CGImage) -> Cover? {
        let space = Drawing.workingSpace(of: base)
        switch recipe.kind {
        case .pixelate:
            let cell = Int((16 + 40 * recipe.strength).rounded())
            guard let (grid, placed) = averages(base, area: area, cell: cell, spread: cell / 2) else { return nil }
            return mosaic(grid).image(space: space).map { Cover(image: $0, placed: placed, crisp: true) }
        case .blur:
            let sigma = 16 + 36 * recipe.strength, cell = Int((sigma / 2).rounded())
            guard let (grid, placed) = averages(base, area: area, cell: cell, spread: cell / 2) else { return nil }
            return grid.blurred(sigma: Float(sigma) / Float(cell)).enlarged(by: 4).image(space: space).map { Cover(image: $0, placed: placed, crisp: false) }
        case .erase:
            return SurroundingFill.grid(base, area: area).flatMap { $0.image(space: space) }.map { Cover(image: $0, placed: area, crisp: false) }
        case .solid:
            return nil
        }
    }

    /// Cells are aligned to the picture rather than to the area, so they stand still while the
    /// area is dragged. Only pixels inside the area are read.
    private static func averages(_ base: CGImage, area: CGRect, cell: Int, spread: Int) -> (PixelGrid, CGRect)? {
        guard let pixels = AreaPixels(base, area: area) else { return nil }
        let left = Int(area.minX) / cell, top = Int(area.minY) / cell
        let right = (Int(area.maxX) + cell - 1) / cell, bottom = (Int(area.maxY) + cell - 1) / cell
        var grid = PixelGrid(width: right - left, height: bottom - top, cells: [])
        for row in top..<bottom {
            for column in left..<right {
                let x = column * cell - Int(area.minX), y = row * cell - Int(area.minY)
                grid.cells.append(pixels.average(x0: x - spread, y0: y - spread, x1: x + cell + spread, y1: y + cell + spread))
            }
        }
        return (grid, CGRect(x: left * cell, y: top * cell, width: grid.width * cell, height: grid.height * cell))
    }

    /// Exact block averages of text can be matched against guesses. Overlapping averages, lower
    /// contrast, and coarse color steps take that away.
    private static func mosaic(_ grid: PixelGrid) -> PixelGrid {
        let seen = grid.cells.filter { $0.w > 0 }
        guard !seen.isEmpty else { return grid }
        let mean = seen.reduce(.zero, +) / Float(seen.count)
        var result = grid
        for i in grid.cells.indices where grid.cells[i].w > 0 {
            var c = grid.cells[i] + (mean - grid.cells[i]) * 0.2
            c = (c / 8).rounded(.toNearestOrAwayFromZero) * 8
            c.w = 255
            result.cells[i] = c
        }
        return result
    }
}

/// Fills an area with what surrounds it, as if the content had never been there.
enum SurroundingFill {
    static func grid(_ base: CGImage, area: CGRect) -> PixelGrid? {
        let margin = 3
        let bounds = CGRect(x: 0, y: 0, width: base.width, height: base.height)
        let outer = area.insetBy(dx: -CGFloat(margin), dy: -CGFloat(margin)).intersection(bounds)
        guard let pixels = AreaPixels(base, area: outer) else { return nil }
        let x0 = Int(area.minX - outer.minX), y0 = Int(area.minY - outer.minY)
        let w = Int(area.width), h = Int(area.height), x1 = x0 + w, y1 = y0 + h
        let columns = min(w, 256), rows = min(h, 256)

        // Colors along each side, or nil where the area touches the edge of the picture.
        func side(_ count: Int, _ length: Int, strip: Range<Int>, pixel: (_ along: Int, _ across: Int) -> SIMD4<Float>) -> [SIMD4<Float>]? {
            guard !strip.isEmpty else { return nil }
            let window = max(12, length / 5), step = max(1, window / 24)
            return (0..<count).map { i in
                let middle = (2 * i + 1) * length / (2 * count)
                var samples: [SIMD4<Float>] = []
                for along in stride(from: max(0, middle - window), to: min(length, middle + window + 1), by: step) {
                    for across in strip { samples.append(pixel(along, across)) }
                }
                return typical(samples)
            }
        }
        let top = side(columns, w, strip: 0..<y0) { pixels.pixel(x0 + $0, $1) }
        let bottom = side(columns, w, strip: y1..<pixels.height) { pixels.pixel(x0 + $0, $1) }
        let left = side(rows, h, strip: 0..<x0) { pixels.pixel($1, y0 + $0) }
        let right = side(rows, h, strip: x1..<pixels.width) { pixels.pixel($1, y0 + $0) }

        guard top != nil || bottom != nil || left != nil || right != nil else {
            let c = pixels.average(x0: 0, y0: 0, x1: pixels.width, y1: pixels.height)
            return PixelGrid(width: 1, height: 1, cells: [c])
        }
        var grid = PixelGrid(width: columns, height: rows, cells: [])
        for y in 0..<rows {
            for x in 0..<columns {
                var sum = SIMD4<Float>.zero, weights: Float = 0
                func add(_ colors: [SIMD4<Float>]?, _ i: Int, distance: Float) {
                    guard let colors else { return }
                    let weight = 1 / max(distance, 0.5)
                    sum += colors[i] * weight; weights += weight
                }
                let px = (Float(x) + 0.5) * Float(w) / Float(columns), py = (Float(y) + 0.5) * Float(h) / Float(rows)
                add(top, x, distance: py); add(bottom, x, distance: Float(h) - py)
                add(left, y, distance: px); add(right, y, distance: Float(w) - px)
                var c = sum / weights
                if c.w > 2 { let k = 255 / c.w; c = SIMD4(c.x * k, c.y * k, c.z * k, 255) } else { c = .zero }
                grid.cells.append(c)
            }
        }
        return grid
    }

    /// Median per channel, which ignores letters or lines that cross the edge.
    private static func typical(_ samples: [SIMD4<Float>]) -> SIMD4<Float> {
        var result = SIMD4<Float>.zero
        for channel in 0..<4 { result[channel] = samples.map { $0[channel] }.sorted()[samples.count / 2] }
        return result
    }
}
