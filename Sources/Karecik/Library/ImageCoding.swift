import AppKit
import ImageIO
import UniformTypeIdentifiers

/// ImageIO plumbing shared by the library and the exporter. Safe on any thread.
nonisolated enum ImageCoding {
    /// `dpi` is written so Retina pictures paste and open at their on-screen size.
    static func data(_ image: CGImage, type: UTType, dpi: CGFloat = 72, quality: Double? = nil) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        var properties: [CFString: Any] = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi]
        if let quality { properties[kCGImageDestinationLossyCompressionQuality] = quality }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// First frame, turned upright, with the scale its DPI implies.
    static func load(_ url: URL) -> (image: CGImage, scale: CGFloat)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return load(source)
    }

    static func load(_ data: Data) -> (image: CGImage, scale: CGFloat)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return load(source)
    }

    private static func load(_ source: CGImageSource) -> (image: CGImage, scale: CGFloat)? {
        guard CGImageSourceGetCount(source) > 0 else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let image: CGImage?
        if let orientation = properties[kCGImagePropertyOrientation] as? Int, orientation != 1 {
            let side = max(properties[kCGImagePropertyPixelWidth] as? Int ?? 0,
                           properties[kCGImagePropertyPixelHeight] as? Int ?? 0)
            image = thumbnail(source, maxSide: side)
        } else {
            image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        guard let image else { return nil }
        let dpi = (properties[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue ?? 72
        return (image, min(max((dpi / 72).rounded(), 1), 3))
    }

    /// A small decoded copy, without ever holding the full picture.
    static func thumbnail(at url: URL, maxSide: Int) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { thumbnail($0, maxSide: maxSide) }
    }

    private static func thumbnail(_ source: CGImageSource, maxSide: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(maxSide, 1),
        ] as CFDictionary)
    }

    static func context(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: max(width, 1), height: max(height, 1), bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Resized so the longer side is at most `maxSide`, on an opaque fill when one is given.
    static func resized(_ image: CGImage, maxSide: CGFloat, background: CGColor? = nil) -> CGImage? {
        let ratio = min(1, maxSide / CGFloat(max(image.width, image.height)))
        let width = Int((CGFloat(image.width) * ratio).rounded()), height = Int((CGFloat(image.height) * ratio).rounded())
        guard let ctx = context(width: width, height: height) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height)
        if let background {
            ctx.setFillColor(background)
            ctx.fill(rect)
        }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: rect)
        return ctx.makeImage()
    }
}
