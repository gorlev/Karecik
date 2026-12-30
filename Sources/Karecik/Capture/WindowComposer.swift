import CoreGraphics
import KarecikKit

/// Puts a window picture on its background. The shadow is drawn from the window's own outline,
/// which gives the same margins on every macOS version.
nonisolated enum WindowComposer {
    enum Background: @unchecked Sendable { case none, shadow, picture(CGImage), solid(RGBA) }

    struct Result: @unchecked Sendable {
        let image: CGImage
        /// Added on every side, in points.
        let margin: CGFloat
    }

    static func compose(_ window: CGImage, scale: CGFloat, background: Background) -> Result {
        if case .none = background { return Result(image: window, margin: 0) }
        let margin: CGFloat = if case .shadow = background { 56 } else { 72 }
        let pad = (margin * scale).rounded()
        let size = CGSize(width: CGFloat(window.width) + 2 * pad, height: CGFloat(window.height) + 2 * pad)
        let outer = CGRect(origin: .zero, size: size), frame = outer.insetBy(dx: pad, dy: pad)
        guard let context = context(size, like: window), let shadow = shadow(of: window, in: frame, size: size, scale: scale) else {
            return Result(image: window, margin: 0)
        }
        switch background {
        case .none, .shadow: break
        case .solid(let color): context.setFillColor(color.cgColor); context.fill(outer)
        case .picture(let picture):
            context.interpolationQuality = .high
            context.draw(picture, in: fill(CGSize(width: picture.width, height: picture.height), over: outer))
        }
        context.draw(shadow, in: outer)
        context.draw(window, in: frame)
        return Result(image: context.makeImage() ?? window, margin: margin)
    }

    /// Only the shadow: the window is cut out, so translucent parts and smooth corners keep their alpha.
    private static func shadow(of window: CGImage, in frame: CGRect, size: CGSize, scale: CGFloat) -> CGImage? {
        guard let context = context(size, like: window) else { return nil }
        // A wide soft one below, and a tight one that outlines light windows on light pages.
        for (blur, drop, alpha) in [(CGFloat(38), CGFloat(14), CGFloat(0.45)), (3, 0, 0.3)] {
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale, color: CGColor(gray: 0, alpha: alpha))
            context.draw(window, in: frame)
            context.restoreGState()
        }
        context.setBlendMode(.destinationOut)
        context.draw(window, in: frame)
        return context.makeImage()
    }

    private static func context(_ size: CGSize, like image: CGImage) -> CGContext? {
        CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                  space: image.rgbColorSpace, bitmapInfo: CGImage.screenBitmapInfo)
    }

    private static func fill(_ size: CGSize, over rect: CGRect) -> CGRect {
        let k = max(rect.width / size.width, rect.height / size.height)
        let w = size.width * k, h = size.height * k
        return CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
    }
}

nonisolated extension CGImage {
    /// The image's own space when a bitmap context can use it.
    var rgbColorSpace: CGColorSpace {
        colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
    }
    /// 32-bit BGRA, what screen captures use.
    static var screenBitmapInfo: UInt32 { CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue }
}
