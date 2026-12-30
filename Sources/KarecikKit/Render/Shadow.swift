import CoreGraphics
import Foundation

struct Shadow {
    var blur: CGFloat
    var dy: CGFloat
    var alpha: CGFloat

    /// A blurred silhouette and where it goes, before the offset.
    struct Stamp { let image: CGImage, placed: CGRect }

    /// Shadow of whatever `shape` draws inside `rect`.
    ///
    /// CGContext shadows ignore the current transform and are measured differently in bitmaps and
    /// in Retina views, so the canvas would not match the export. The shadow is therefore drawn in
    /// a small bitmap of our own and placed like an image. Blurred content needs few pixels.
    /// The strength is part of the bitmap: drawing with a context alpha is many times slower.
    func stamp(of rect: CGRect, shape: (CGContext) -> Void) -> Stamp? {
        guard blur > 0, alpha > 0 else { return nil }
        let area = rect.insetBy(dx: -blur * 1.6, dy: -blur * 1.6).integral
        let k = min(1, 16 / blur, 1600 / max(area.width, area.height, 1))
        let w = Int((area.width * k).rounded(.up)), h = Int((area.height * k).rounded(.up))
        guard let small = Drawing.context(width: w, height: h, space: Drawing.sRGB) else { return nil }
        // The shape itself is drawn off the bitmap, only its shadow lands inside.
        let away = CGFloat(w) + 50
        small.setShadow(offset: CGSize(width: away, height: 0), blur: blur * k, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha))
        small.translateBy(x: -away, y: 0)
        small.scaleBy(x: k, y: k)
        small.translateBy(x: -area.minX, y: -area.minY)
        small.beginTransparencyLayer(in: area, auxiliaryInfo: nil)
        shape(small)
        small.endTransparencyLayer()
        return small.makeImage().map { Stamp(image: $0, placed: CGRect(x: area.minX, y: area.minY, width: CGFloat(w) / k, height: CGFloat(h) / k)) }
    }

    func draw(_ stamp: Stamp?, offset: CGPoint = .zero, in ctx: CGContext) {
        guard let stamp else { return }
        ctx.saveGState()
        // Enlarged shadows show steps with quick scaling.
        ctx.interpolationQuality = CGFloat(stamp.image.width) < stamp.placed.width ? .high : .low
        // Whole pixels: an unscaled image that needs no resampling draws much faster.
        Drawing.image(stamp.image, in: stamp.placed.offsetBy(dx: offset.x, dy: offset.y + dy.rounded()), ctx: ctx)
        ctx.restoreGState()
    }
}

/// Shadows of annotations, kept so that a busy picture stays smooth while one object is dragged.
enum ShadowCache {
    private final class Key: NSObject {
        let annotation: Annotation
        init(_ a: Annotation) { annotation = a }
        override var hash: Int { annotation.id.hashValue }
        override func isEqual(_ other: Any?) -> Bool { (other as? Key)?.annotation == annotation }
    }
    private final class Entry { let stamp: Shadow.Stamp?; init(_ stamp: Shadow.Stamp?) { self.stamp = stamp } }
    nonisolated(unsafe) private static let store: NSCache<Key, Entry> = {
        let cache = NSCache<Key, Entry>()
        cache.totalCostLimit = 96 << 20
        return cache
    }()

    /// `shape` draws the annotation it is given: the original moved near the origin, so that a
    /// moving object keeps its shadow.
    static func draw(_ shadow: Shadow, of a: Annotation, extent: CGRect, in ctx: CGContext, shape: (Annotation, CGContext) -> Void) {
        let origin = CGPoint(x: extent.minX.rounded(.down), y: extent.minY.rounded(.down))
        let local = AnnotationGeometry.moved(a, by: CGVector(dx: -origin.x, dy: -origin.y)), key = Key(local)
        let entry = store.object(forKey: key) ?? {
            let made = Entry(shadow.stamp(of: extent.offsetBy(dx: -origin.x, dy: -origin.y)) { shape(local, $0) })
            store.setObject(made, forKey: key, cost: made.stamp.map { $0.image.bytesPerRow * $0.image.height } ?? 0)
            return made
        }()
        shadow.draw(entry.stamp, offset: origin, in: ctx)
    }
}
