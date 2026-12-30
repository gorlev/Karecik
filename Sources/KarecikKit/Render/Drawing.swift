import CoreGraphics
import Foundation

/// Bitmap contexts, upright images, and shadows for flipped drawing.
enum Drawing {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// A color space we can both read and draw in: the image's own when it is plain RGB.
    static func workingSpace(of image: CGImage) -> CGColorSpace {
        guard let space = image.colorSpace, space.model == .rgb, space.supportsOutput,
              !CGColorSpaceUsesExtendedRange(space) else { return sRGB }
        return space
    }

    /// Bitmap with origin top left, y down.
    static func context(width: Int, height: Int, space: CGColorSpace, opaque: Bool = false) -> CGContext? {
        guard width > 0, height > 0 else { return nil }
        let info = opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: info.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .high
        return ctx
    }

    /// Draws an image upright in a flipped context.
    static func image(_ image: CGImage, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    static func isOpaque(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: true
        default: false
        }
    }

    static func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
        let r = max(0, min(radius, rect.width / 2, rect.height / 2))
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    static func turned(_ path: CGPath, by angle: CGFloat, around c: CGPoint) -> CGPath {
        guard angle != 0 else { return path }
        var turn = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: angle).translatedBy(x: -c.x, y: -c.y)
        return path.copy(using: &turn) ?? path
    }
}

extension RGBA {
    static let ink = RGBA(hex: 0x16181D)
    static let white = RGBA(1, 1, 1)

    /// Relative luminance, WCAG definition.
    var luminance: Double {
        0.2126 * OKLab.linear(r) + 0.7152 * OKLab.linear(g) + 0.0722 * OKLab.linear(b)
    }

    /// Text color that reads well on this color. White is preferred on saturated colors.
    var readableInk: RGBA { luminance > 0.42 ? .ink : .white }

    func mixed(with o: RGBA, _ t: Double) -> RGBA {
        RGBA(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t, a + (o.a - a) * t)
    }
}
