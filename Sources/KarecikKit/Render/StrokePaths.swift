import CoreGraphics
import Foundation

/// Turns raw points into paths that look good: smoothed, hand-drawn, or evenly dashed.
enum StrokePaths {
    /// Smooth path through the points, using their midpoints as anchors.
    static func smooth(_ points: [Vec], closed: Bool = false) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        guard points.count > 2 else {
            path.move(to: first.point)
            path.addLine(to: (points.last ?? first).point)
            return path
        }
        if closed {
            path.move(to: ((points[points.count - 1] + first) / 2).point)
            for i in points.indices {
                let next = points[(i + 1) % points.count]
                path.addQuadCurve(to: ((points[i] + next) / 2).point, control: points[i].point)
            }
            path.closeSubpath()
        } else {
            path.move(to: first.point)
            for i in 1..<(points.count - 1) {
                let end = i == points.count - 2 ? points[i + 1] : (points[i] + points[i + 1]) / 2
                path.addQuadCurve(to: end.point, control: points[i].point)
            }
        }
        return path
    }

    static func polygon(_ points: [Vec]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points.map(\.point))
        path.closeSubpath()
        return path
    }

    /// Removes hand jitter from a mouse or trackpad path. Both ends stay where they were.
    static func steadied(_ raw: [Vec], lineWidth: Double) -> [Vec] {
        guard raw.count > 2 else { return raw }
        let line = Polyline(raw)
        let step = max(2, lineWidth * 0.5)
        guard line.length > step * 3 else { return [raw[0], raw[raw.count - 1]] }
        var points = line.slice(from: 0, to: line.length, step: step)
        for _ in 0..<3 {
            var next = points
            for i in 1..<(points.count - 1) { next[i] = (points[i - 1] + points[i] * 2 + points[i + 1]) / 4 }
            points = next
        }
        return points
    }

    /// Two loose passes of a pen. The same seed gives the same line.
    static func sketch(_ line: Polyline, closed: Bool, lineWidth: Double, seed: UInt64) -> CGPath {
        let result = CGMutablePath()
        let length = line.length
        guard length > 1 else { return smooth(line.points) }
        let amplitude = min(max(lineWidth * 0.35, 1) + length * 0.0025, lineWidth * 0.9 + 2)
        let wavelength = min(max(length / 4, lineWidth * 5), lineWidth * 28)
        let step = max(wavelength / 5, 2)
        for pass in 0..<2 {
            let wobbleX = Noise(seed: seed &+ UInt64(pass) &* 7919), wobbleY = Noise(seed: seed &+ UInt64(pass) &* 7919 &+ 104_729)
            // A pen starts and stops a little off the mark, and overshoots when closing a shape.
            let overshoot = closed ? lineWidth * (1.2 + 1.6 * wobbleX.unit(at: 901)) : 0
            let count = max(2, Int(((length + overshoot) / step).rounded(.up)))
            var points: [Vec] = []
            for i in 0...count {
                let s = (length + overshoot) * Double(i) / Double(count)
                let base = line.point(at: s > length ? s - length : s)
                // Ends of open lines stay close to their targets, so arrows still point at things.
                let hold = closed ? 1 : min(1, min(s, length - s) / wavelength + 0.25)
                points.append(base + Vec(wobbleX.value(at: s / wavelength), wobbleY.value(at: s / wavelength)) * amplitude * hold)
            }
            result.addPath(smooth(points))
        }
        return result
    }

    /// Diagonal pen strokes across a shape, clipped to it by the caller.
    static func hatch(in rect: CGRect, lineWidth: Double, seed: UInt64) -> CGPath {
        let path = CGMutablePath()
        let gap = max(lineWidth * 2.2, 6), noise = Noise(seed: seed &+ 31)
        var x = Double(rect.minX) - Double(rect.height), i = 0
        while x < Double(rect.maxX) {
            let a = Vec(x + noise.value(at: Double(i)) * gap * 0.35, Double(rect.maxY))
            let b = Vec(x + Double(rect.height) + noise.value(at: Double(i) + 0.5) * gap * 0.35, Double(rect.minY))
            path.move(to: a.point)
            let sway = (b - a).unit.normal * noise.value(at: Double(i) + 40) * gap * 0.3
            path.addQuadCurve(to: b.point, control: ((a + b) / 2 + sway).point)
            x += gap; i += 1
        }
        return path
    }

    /// Dash lengths that fit a whole number of times into the line, for round caps.
    static func dashes(length: Double, lineWidth: Double, closed: Bool) -> [CGFloat] {
        let dash = lineWidth * 1.7, gap = lineWidth * 2.3, period = dash + gap
        let usable = closed ? length : length + gap
        let fitted = usable / max(1, (usable / period).rounded())
        return [fitted * dash / period, fitted * gap / period]
    }
}

/// Smooth seeded noise in -1...1.
struct Noise {
    let seed: UInt64

    func unit(at index: Int) -> Double {
        var z = seed &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15 &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }

    func value(at x: Double) -> Double {
        let i = x.rounded(.down), f = x - i, k = f * f * (3 - 2 * f)
        let a = unit(at: Int(i)), b = unit(at: Int(i) + 1)
        return (a + (b - a) * k) * 2 - 1
    }
}
