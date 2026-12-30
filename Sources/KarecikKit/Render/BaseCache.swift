import CoreGraphics
import Foundation

/// Results that are expensive to compute and depend on one image, kept while it is in use.
///
/// Entries are found by the identity of the image. They do not keep the image alive, which can take
/// a hundred megabytes: an entry whose image is gone no longer counts, even if its address is reused.
final class ImageCache<Value>: @unchecked Sendable {
    private final class Key: NSObject {
        let address: UnsafeMutableRawPointer, detail: AnyHashable
        init(_ image: CGImage, _ detail: AnyHashable) { address = Unmanaged.passUnretained(image).toOpaque(); self.detail = detail }
        override var hash: Int { var h = Hasher(); h.combine(address); h.combine(detail); return h.finalize() }
        override func isEqual(_ other: Any?) -> Bool {
            guard let o = other as? Key else { return false }
            return o.address == address && o.detail == detail
        }
    }
    private final class Entry { weak var image: CGImage?; let value: Value; init(_ image: CGImage, _ value: Value) { self.image = image; self.value = value } }
    private let store = NSCache<Key, Entry>()

    init(limit: Int) { store.countLimit = limit }

    func value(for image: CGImage, _ detail: AnyHashable, make: () -> Value) -> Value {
        let key = Key(image, detail)
        if let hit = store.object(forKey: key), hit.image === image { return hit.value }
        let value = make()
        store.setObject(Entry(image, value), forKey: key)
        return value
    }
}

/// Facts about the base image that drawing needs again and again.
enum BaseCache {
    private struct Luminance { let width: Int, height: Int, values: [Double] }
    private static let luminance = ImageCache<Luminance?>(limit: 8)
    private static let masks = ImageCache<CGImage?>(limit: 4)

    /// Rough average luminance (0...1) of an area.
    static func averageLuminance(of image: CGImage, in rect: CGRect) -> Double {
        guard let map = luminance.value(for: image, "luminance", make: { luminanceMap(image) }) else { return 1 }
        let kx = CGFloat(map.width) / CGFloat(image.width), ky = CGFloat(map.height) / CGFloat(image.height)
        let area = CGRect(x: rect.minX * kx, y: rect.minY * ky, width: rect.width * kx, height: rect.height * ky)
            .integral.intersection(CGRect(x: 0, y: 0, width: map.width, height: map.height))
        guard !area.isEmpty else { return 1 }
        var sum = 0.0
        for y in Int(area.minY)..<Int(area.maxY) { for x in Int(area.minX)..<Int(area.maxX) { sum += map.values[y * map.width + x] } }
        return sum / Double(area.width * area.height)
    }

    private static func luminanceMap(_ image: CGImage) -> Luminance? {
        let k = min(1, 96 / CGFloat(max(image.width, image.height)))
        let w = max(1, Int(CGFloat(image.width) * k)), h = max(1, Int(CGFloat(image.height) * k))
        guard let ctx = Drawing.context(width: w, height: h, space: Drawing.sRGB) else { return nil }
        ctx.setFillColor(RGBA.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        Drawing.image(image, in: CGRect(x: 0, y: 0, width: w, height: h), ctx: ctx)
        guard let data = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var values: [Double] = []
        for y in 0..<h {
            for x in 0..<w {
                let p = data + y * ctx.bytesPerRow + x * 4
                values.append(RGBA(Double(p[0]) / 255, Double(p[1]) / 255, Double(p[2]) / 255).luminance)
            }
        }
        return Luminance(width: w, height: h, values: values)
    }

    /// Limits drawing to where the base has pixels, for window captures with see-through corners
    /// and shadows. Does nothing for opaque images.
    static func clipToPixels(_ shot: Shot, in ctx: CGContext) {
        guard let mask = masks.value(for: shot.base, "mask", make: { alphaMask(shot.base) }) else { return }
        let rect = shot.baseRect, flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: rect.height)
        ctx.concatenate(flip)
        ctx.clip(to: rect, mask: mask)
        ctx.concatenate(flip.inverted())
    }

    private static func alphaMask(_ image: CGImage) -> CGImage? {
        guard !Drawing.isOpaque(image) else { return nil }
        let w = image.width, h = image.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue),
              let data = ctx.data else { return nil }
        ctx.setBlendMode(.copy)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let bytes = Data(bytes: data, count: w * h)
        guard bytes.contains(where: { $0 < 255 }), let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)
    }
}
