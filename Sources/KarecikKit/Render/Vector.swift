import CoreGraphics
import Foundation

/// Double precision 2D vector, for the geometry behind arrows and strokes.
typealias Vec = SIMD2<Double>

extension SIMD2<Double> {
    init(_ p: CGPoint) { self.init(Double(p.x), Double(p.y)) }
    var point: CGPoint { CGPoint(x: x, y: y) }
    var length: Double { (x * x + y * y).squareRoot() }
    var unit: Vec { let l = length; return l > 1e-9 ? self / l : Vec(1, 0) }
    /// Rotated a quarter turn clockwise on screen (y down).
    var normal: Vec { Vec(-y, x) }
    func dot(_ o: Vec) -> Double { x * o.x + y * o.y }
    func rotated(_ angle: Double, around c: Vec = .zero) -> Vec {
        let d = self - c, s = sin(angle), k = cos(angle)
        return Vec(c.x + d.x * k - d.y * s, c.y + d.x * s + d.y * k)
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
    init(center: CGPoint, size: CGSize) {
        self.init(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }
    /// Smallest rect around the points. Zero for none.
    init(around points: [Vec]) {
        guard let first = points.first else { self = .zero; return }
        var lo = first, hi = first
        for p in points { lo = pointwiseMin(lo, p); hi = pointwiseMax(hi, p) }
        self.init(x: lo.x, y: lo.y, width: hi.x - lo.x, height: hi.y - lo.y)
    }
    var corners: [Vec] { [Vec(minX, minY), Vec(maxX, minY), Vec(maxX, maxY), Vec(minX, maxY)] }
}

/// Points along a path with their running length.
struct Polyline {
    private(set) var points: [Vec]
    private(set) var distances: [Double]
    var length: Double { distances.last ?? 0 }

    init(_ points: [Vec]) {
        self.points = points
        distances = []
        distances.reserveCapacity(points.count)
        var total = 0.0
        for (i, p) in points.enumerated() {
            if i > 0 { total += (p - points[i - 1]).length }
            distances.append(total)
        }
    }

    func point(at distance: Double) -> Vec {
        guard points.count > 1 else { return points.first ?? .zero }
        let i = segment(at: distance)
        let span = distances[i + 1] - distances[i]
        let t = span > 0 ? min(max((distance - distances[i]) / span, 0), 1) : 0
        return points[i] + (points[i + 1] - points[i]) * t
    }

    func direction(at distance: Double) -> Vec {
        guard points.count > 1 else { return Vec(1, 0) }
        let reach = max(length * 0.01, 0.5)
        let d = point(at: min(distance + reach, length)) - point(at: max(distance - reach, 0))
        return d.unit
    }

    /// Evenly spaced points between two distances, both ends included.
    func slice(from a: Double, to b: Double, step: Double) -> [Vec] {
        let count = max(1, Int(((b - a) / max(step, 0.1)).rounded(.up)))
        return (0...count).map { point(at: a + (b - a) * Double($0) / Double(count)) }
    }

    func distance(to p: Vec) -> Double {
        guard points.count > 1 else { return ((points.first ?? .zero) - p).length }
        var best = Double.infinity
        for i in 1..<points.count { best = min(best, segmentDistance(p, points[i - 1], points[i])) }
        return best
    }

    private func segment(at distance: Double) -> Int {
        var lo = 0, hi = points.count - 2
        while lo < hi {
            let mid = (lo + hi) / 2
            if distances[mid + 1] < distance { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}

func segmentDistance(_ p: Vec, _ a: Vec, _ b: Vec) -> Double {
    let d = b - a
    let l2 = d.dot(d)
    guard l2 > 0 else { return (p - a).length }
    let t = min(max((p - a).dot(d) / l2, 0), 1)
    return (p - (a + d * t)).length
}

/// The arc of an arrow or line: a quadratic curve whose middle lies `bend` away from the chord.
struct Arc {
    let start: Vec, end: Vec, control: Vec

    init(start: Vec, end: Vec, bend: Double) {
        self.start = start; self.end = end
        let normal = (end - start).length > 0 ? (end - start).unit.normal : .zero
        control = (start + end) / 2 + normal * (2 * bend)
    }

    init(_ a: Annotation) {
        let s = Vec(a.points.first ?? .zero), e = Vec(a.points.last ?? .zero)
        self.init(start: s, end: e, bend: Double(a.bend))
    }

    func point(_ t: Double) -> Vec {
        let u = 1 - t
        return start * (u * u) + control * (2 * u * t) + end * (t * t)
    }

    var middle: Vec { point(0.5) }

    var polyline: Polyline {
        let straight = (control - (start + end) / 2).length < 0.01
        let count = straight ? 1 : 64
        return Polyline((0...count).map { point(Double($0) / Double(count)) })
    }
}
