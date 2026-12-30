import CoreGraphics
import KarecikKit

/// A picture of a display, or of the part around the cursor, addressed in display pixels.
nonisolated struct PixelPicture: @unchecked Sendable {
    let image: CGImage
    /// Display pixel of the image's top left corner.
    var origin = CGPoint.zero

    var rect: CGRect { CGRect(x: origin.x, y: origin.y, width: CGFloat(image.width), height: CGFloat(image.height)) }

    /// sRGB, whatever the display's profile is.
    func color(at pixel: CGPoint) -> RGBA? {
        guard let one = crop(CGRect(x: pixel.x, y: pixel.y, width: 1, height: 1)),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let alpha = Double(bytes[3])
        guard alpha > 0 else { return RGBA(0, 0, 0, 0) }
        return RGBA(min(Double(bytes[0]) / alpha, 1), min(Double(bytes[1]) / alpha, 1), min(Double(bytes[2]) / alpha, 1), alpha / 255)
    }

    /// Shares memory with the whole picture: fine for a moment on screen.
    func crop(_ pixels: CGRect) -> CGImage? {
        let part = pixels.intersection(rect)
        guard !part.isNull, part.width >= 1, part.height >= 1 else { return nil }
        return image.cropping(to: part.offsetBy(dx: -origin.x, dy: -origin.y))
    }

    /// Owns its pixels, so keeping it does not keep the whole display's picture alive.
    func copy(_ pixels: CGRect) -> CGImage? {
        guard let part = crop(pixels) else { return nil }
        guard let context = CGContext(data: nil, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: part.rgbColorSpace, bitmapInfo: CGImage.screenBitmapInfo) else { return part }
        context.setBlendMode(.copy)
        context.interpolationQuality = .none
        context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        return context.makeImage() ?? part
    }
}
