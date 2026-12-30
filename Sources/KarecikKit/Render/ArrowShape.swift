import CoreGraphics
import Foundation

/// Paths of arrows and lines in all their styles.
struct ArrowShape {
    enum Part {
        case fill(CGPath, softness: CGFloat)
        case stroke(CGPath, width: CGFloat, dashes: [CGFloat])
    }
    var parts: [Part] = []

    /// Half the width of the widest part, for bounds.
    static func reach(_ a: Annotation) -> CGFloat {
        let lw = a.style.lineWidth
        guard a.kind == .arrow else { return lw / 2 }
        let length = Arc(a).polyline.length
        let k = min(1, length / Double(lw * 8))
        return max(lw / 2, lw * 2.35 * CGFloat(k))
    }

    init(_ a: Annotation) {
        let line = Arc(a).polyline
        let lw = Double(a.style.lineWidth)
        guard line.length > 0.5 else { return }
        let dashed = a.style.dashed || (a.kind == .arrow && a.style.arrow == .dashed)
        if a.style.sketch {
            sketch(line, a: a, lw: lw, dashed: dashed)
        } else if a.kind == .line {
            stroke(line, from: 0, to: line.length, lw: lw, dashed: dashed)
        } else if dashed {
            headed(line, lw: lw, dashed: true, both: a.style.arrow == .double)
        } else {
            switch a.style.arrow {
            case .tapered: tapered(line, lw: lw)
            case .line: chevron(line, lw: lw)
            case .double: headed(line, lw: lw, dashed: false, both: true)
            case .dashed: headed(line, lw: lw, dashed: true, both: false)
            }
        }
    }

    private mutating func stroke(_ line: Polyline, from: Double, to: Double, lw: Double, dashed: Bool) {
        let points = line.slice(from: from, to: to, step: line.points.count > 2 ? 4 : .greatestFiniteMagnitude)
        let dashes = dashed ? StrokePaths.dashes(length: to - from, lineWidth: lw, closed: false) : []
        parts.append(.stroke(StrokePaths.smooth(points), width: lw, dashes: dashes))
    }

    /// One filled silhouette: a fine tail that swells into a swept head.
    private mutating func tapered(_ line: Polyline, lw: Double) {
        let length = line.length
        let k = min(1, length / (lw * 8))
        let w = lw * k
        let soft = w * 0.36
        let tipAt = length - soft * 0.7, headLength = w * 4.5
        let barbAt = max(0, length - headLength), neckAt = max(0, length - headLength * 0.82)
        let tip = line.point(at: tipAt), barb = line.point(at: barbAt), neck = line.point(at: neckAt)
        let along = (tip - barb).unit, across = along.normal
        let headHalf = w * 2.1, neckHalf = w * 0.58, tailHalf = w * 0.06
        var left: [Vec] = [], right: [Vec] = []
        let count = max(12, line.points.count)
        for i in 0...count {
            let t = Double(i) / Double(count), s = soft * 0.5 + (neckAt - soft * 0.5) * t
            let normal = line.direction(at: s).normal
            // Swells quickly near the tail, then evens out.
            let half = tailHalf + (neckHalf - tailHalf) * pow(t, 0.8)
            left.append(line.point(at: s) - normal * half)
            right.append(line.point(at: s) + normal * half)
        }
        left[count] = neck - across * neckHalf
        right[count] = neck + across * neckHalf
        let outline = left + [barb - across * headHalf, tip, barb + across * headHalf] + right.reversed()
        parts.append(.fill(StrokePaths.polygon(outline), softness: soft))
    }

    /// Even shaft with an open head.
    private mutating func chevron(_ line: Polyline, lw: Double) {
        let k = min(1, line.length / (lw * 8)), w = lw * k
        let path = CGMutablePath()
        let shaft = line.slice(from: 0, to: line.length - w * 0.5, step: line.points.count > 2 ? 4 : .greatestFiniteMagnitude)
        path.addPath(StrokePaths.smooth(shaft))
        path.addLines(between: Self.barbs(line, size: w * 3.9, spread: 0.6, tip: line.length - w * 0.5).map(\.point))
        parts.append(.stroke(path, width: w, dashes: []))
    }

    /// Even shaft with filled heads.
    private mutating func headed(_ line: Polyline, lw: Double, dashed: Bool, both: Bool) {
        let k = min(1, line.length / (lw * (both ? 12 : 8))), w = lw * k
        let headLength = w * 3.6
        stroke(line, from: both ? headLength * 0.8 : w * 0.5, to: line.length - headLength * (dashed ? 1.25 : 0.8), lw: w, dashed: dashed)
        let backwards = Polyline(line.points.reversed())
        for direction in both ? [line, backwards] : [line] {
            let soft = w * 0.6
            var head = Self.barbs(direction, size: headLength, spread: 0.5, tip: direction.length - soft * 0.7)
            // A shallow notch gives the triangle some direction.
            head.append(direction.point(at: direction.length - headLength * 0.78))
            parts.append(.fill(StrokePaths.polygon(head), softness: soft))
        }
    }

    private mutating func sketch(_ line: Polyline, a: Annotation, lw: Double, dashed: Bool) {
        let dashes = dashed ? StrokePaths.dashes(length: line.length, lineWidth: lw, closed: false) : []
        let width = CGFloat(lw * 0.72)
        parts.append(.stroke(StrokePaths.sketch(line, closed: false, lineWidth: lw, seed: a.style.seed), width: width, dashes: dashes))
        guard a.kind == .arrow else { return }
        let size = min(lw * 4.6, line.length * 0.45)
        let ends = a.style.arrow == .double ? [line, Polyline(line.points.reversed())] : [line]
        for (i, end) in ends.enumerated() {
            let head = Self.barbs(end, size: size, spread: 0.55, tip: end.length)
            let path = CGMutablePath()
            for (j, barb) in [head[0], head[2]].enumerated() {
                let seed = a.style.seed &+ UInt64(i * 2 + j + 11)
                path.addPath(StrokePaths.sketch(Polyline([barb, head[1]]), closed: false, lineWidth: lw, seed: seed))
            }
            parts.append(.stroke(path, width: width, dashes: []))
        }
    }

    /// [side, tip, side] of a head whose axis follows the curve.
    private static func barbs(_ line: Polyline, size: Double, spread: Double, tip: Double) -> [Vec] {
        let point = line.point(at: tip), base = line.point(at: max(0, tip - size))
        let along = (point - base).unit, back = point - along * size
        return [back - along.normal * size * spread, point, back + along.normal * size * spread]
    }

    func draw(in ctx: CGContext, color: CGColor) {
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        for part in parts {
            switch part {
            case let .fill(path, softness):
                ctx.setLineDash(phase: 0, lengths: [])
                ctx.setLineWidth(softness)
                ctx.addPath(path)
                ctx.drawPath(using: .fillStroke)
            case let .stroke(path, width, dashes):
                ctx.setLineDash(phase: 0, lengths: dashes)
                ctx.setLineWidth(width)
                ctx.addPath(path)
                ctx.strokePath()
            }
        }
        ctx.setLineDash(phase: 0, lengths: [])
    }
}
