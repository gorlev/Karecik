import CoreGraphics
import Foundation

/// A small grid of colors (0...255, straight alpha) computed from an area of an image.
struct PixelGrid {
    var width: Int, height: Int
    var cells: [SIMD4<Float>]

    subscript(x: Int, y: Int) -> SIMD4<Float> { cells[y * width + x] }

    func image(space: CGColorSpace) -> CGImage? {
        var bytes = Data(capacity: cells.count * 4)
        for c in cells {
            let a = min(max(c.w, 0), 255)
            for v in [c.x, c.y, c.z] { bytes.append(UInt8(min(max(v * a / 255, 0), a).rounded())) }
            bytes.append(UInt8(a.rounded()))
        }
        guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Enlarged with a smooth curve. Plain image scaling shows the cells of very small images, and
    /// bands in dark tones: a trace of noise breaks those up.
    func enlarged(by factor: Int) -> PixelGrid {
        var result = PixelGrid(width: width * factor, height: height * factor, cells: [])
        result.cells.reserveCapacity(result.width * result.height)
        let weights = (0..<factor).map { i -> (shift: Int, SIMD4<Float>) in
            let at = (Float(i) + 0.5) / Float(factor) - 0.5, shift = at < 0 ? -1 : 0, t = at - Float(shift), u = 1 - t
            return (shift, SIMD4(u * u * u, 3 * t * t * t - 6 * t * t + 4, 3 * u * u * u - 6 * u * u + 4, t * t * t) / 6)
        }
        // Columns first: one stretched row per source row.
        let wide = (0..<height).map { y in
            (0..<result.width).map { x -> SIMD4<Float> in
                let (shift, w) = weights[x % factor], base = x / factor + shift
                var c = SIMD4<Float>.zero
                for k in 0..<4 { c += self[min(max(base + k - 1, 0), width - 1), y] * w[k] }
                return c
            }
        }
        let noise = Noise(seed: 5)
        for y in 0..<result.height {
            let (shift, w) = weights[y % factor], base = y / factor + shift
            let rows = (0..<4).map { wide[min(max(base + $0 - 1, 0), height - 1)] }
            for x in 0..<result.width {
                var c = rows[0][x] * w[0] + rows[1][x] * w[1] + rows[2][x] * w[2] + rows[3][x] * w[3]
                let grain = Float(noise.unit(at: y * result.width + x)) - 0.5
                c = SIMD4(c.x + grain, c.y + grain, c.z + grain, c.w)
                result.cells.append(c)
            }
        }
        return result
    }

    /// Gaussian blur, with the edge cells repeated outward.
    func blurred(sigma: Float) -> PixelGrid {
        let radius = max(1, Int((sigma * 3).rounded(.up)))
        var kernel = (-radius...radius).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
        let sum = kernel.reduce(0, +)
        kernel = kernel.map { $0 / sum }
        var pass = self, result = self
        for y in 0..<height {
            for x in 0..<width {
                var c = SIMD4<Float>.zero
                for k in -radius...radius { c += self[min(max(x + k, 0), width - 1), y] * kernel[k + radius] }
                pass.cells[y * width + x] = c
            }
        }
        for y in 0..<height {
            for x in 0..<width {
                var c = SIMD4<Float>.zero
                for k in -radius...radius { c += pass[x, min(max(y + k, 0), height - 1)] * kernel[k + radius] }
                result.cells[y * width + x] = c
            }
        }
        return result
    }
}

/// Pixels of one area of an image, in the image's own color space.
final class AreaPixels {
    let area: CGRect
    let width: Int, height: Int
    private let ctx: CGContext
    private let data: UnsafeMutablePointer<UInt8>
    private let rowBytes: Int

    /// `area` must be whole pixels inside the image.
    init?(_ image: CGImage, area: CGRect) {
        guard let part = image.cropping(to: area),
              let ctx = Drawing.context(width: part.width, height: part.height, space: Drawing.workingSpace(of: image)),
              let raw = ctx.data else { return nil }
        ctx.setBlendMode(.copy)
        Drawing.image(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height), ctx: ctx)
        self.area = area; self.ctx = ctx
        width = part.width; height = part.height
        data = raw.assumingMemoryBound(to: UInt8.self)
        rowBytes = ctx.bytesPerRow
    }

    /// Premultiplied color, 0...255.
    func pixel(_ x: Int, _ y: Int) -> SIMD4<Float> {
        let p = data + y * rowBytes + x * 4
        return SIMD4(Float(p[0]), Float(p[1]), Float(p[2]), Float(p[3]))
    }

    /// Average of an area in local coordinates, reading at most a few hundred pixels.
    /// Visible areas come back opaque: a see-through cover would reveal what it hides.
    func average(x0: Int, y0: Int, x1: Int, y1: Int) -> SIMD4<Float> {
        let left = max(0, x0), top = max(0, y0), right = min(width, x1), bottom = min(height, y1)
        guard left < right, top < bottom else { return .zero }
        let stepX = max(1, (right - left) / 16), stepY = max(1, (bottom - top) / 16)
        var sum = SIMD4<Float>.zero, count: Float = 0
        for y in stride(from: top, to: bottom, by: stepY) {
            for x in stride(from: left, to: right, by: stepX) { sum += pixel(x, y); count += 1 }
        }
        sum /= count
        guard sum.w > 2 else { return .zero }
        let k = 255 / sum.w
        return SIMD4(sum.x * k, sum.y * k, sum.z * k, 255)
    }
}
