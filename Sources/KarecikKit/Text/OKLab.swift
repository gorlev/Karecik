import Foundation

/// A color in OKLab, where equal distances look about equally different.
public struct OKLab: Equatable, Sendable {
    public var l, a, b: Double
    public var alpha = 1.0

    public init(l: Double, a: Double, b: Double, alpha: Double = 1) { self.l = l; self.a = a; self.b = b; self.alpha = alpha }

    public init(_ c: RGBA) {
        let r = Self.linear(c.r), g = Self.linear(c.g), b = Self.linear(c.b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        self.init(l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                  a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                  b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s, alpha: c.a)
    }

    /// Lightness 0...1, chroma, hue in degrees.
    public init(l: Double, chroma: Double, hue: Double, alpha: Double = 1) {
        self.init(l: l, a: chroma * cos(hue * .pi / 180), b: chroma * sin(hue * .pi / 180), alpha: alpha)
    }

    public var chroma: Double { hypot(a, b) }
    public var hue: Double { let h = atan2(b, a) * 180 / .pi; return h < 0 ? h + 360 : h }

    /// In sRGB. Colors outside its range are clipped.
    public var rgba: RGBA {
        let x = l + 0.3963377774 * a + 0.2158037573 * b
        let y = l - 0.1055613458 * a - 0.0638541728 * b
        let z = l - 0.0894841775 * a - 1.2914855480 * b
        let (p, q, r) = (x * x * x, y * y * y, z * z * z)
        return RGBA(Self.encoded(4.0767416621 * p - 3.3077115913 * q + 0.2309699292 * r),
                    Self.encoded(-1.2684380046 * p + 2.6097574011 * q - 0.3413193965 * r),
                    Self.encoded(-0.0041960863 * p - 0.7034186147 * q + 1.7076147010 * r), alpha)
    }

    public func distance(to o: OKLab) -> Double {
        ((l - o.l) * (l - o.l) + (a - o.a) * (a - o.a) + (b - o.b) * (b - o.b)).squareRoot()
    }

    func mixed(with o: OKLab, _ t: Double) -> OKLab {
        OKLab(l: l + (o.l - l) * t, a: a + (o.a - a) * t, b: b + (o.b - b) * t, alpha: alpha + (o.alpha - alpha) * t)
    }

    static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    static func encoded(_ v: Double) -> Double {
        let c = min(max(v, 0), 1)
        return min(1, c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055)
    }
}
