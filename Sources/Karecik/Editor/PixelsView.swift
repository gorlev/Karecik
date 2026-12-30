import AppKit
import KarecikKit

/// The base picture and its backdrop as Core Animation layers, so zooming and panning only moves
/// textures. Very tall scrolling captures are split, since one texture may not exceed 16384 pixels.
final class PixelsView: NSView {
    private let backdropLayer = CALayer()
    /// The renderer's wide and tight shadow.
    private let shadows = [CALayer(), CALayer()]
    private let clip = CALayer()
    private let sheet = CALayer()
    private var tiles: [(layer: CALayer, rect: CGRect)] = []
    private var isSolid = true
    private var backdropKey: String?
    private static let tileSide = 8192

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        clip.masksToBounds = true
        clip.addSublayer(sheet)
        shadows.forEach { $0.shadowColor = .black }
        ([backdropLayer] + shadows + [clip]).forEach { layer?.addSublayer($0) }
        quietly { for l in [backdropLayer, clip, sheet] + shadows { l.anchorPoint = .zero } }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func quietly(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    func show(_ shot: Shot) {
        let image = shot.base
        isSolid = [.none, .noneSkipLast, .noneSkipFirst].contains(image.alphaInfo)
        backdropKey = nil
        quietly {
            tiles.forEach { $0.layer.removeFromSuperlayer() }
            tiles = []
            for y in stride(from: 0, to: image.height, by: Self.tileSide) {
                for x in stride(from: 0, to: image.width, by: Self.tileSide) {
                    let rect = CGRect(x: x, y: y, width: min(Self.tileSide, image.width - x), height: min(Self.tileSide, image.height - y))
                    let layer = CALayer()
                    layer.anchorPoint = .zero
                    layer.contents = rect.size == shot.baseRect.size ? image : image.cropping(to: rect)
                    layer.minificationFilter = .trilinear
                    layer.allowsEdgeAntialiasing = false
                    sheet.addSublayer(layer)
                    tiles.append((layer, rect))
                }
            }
        }
    }

    /// `factor` is the zoom where 1 means 100%.
    func place(_ shot: Shot, viewport: Viewport, document: CGRect, factor: CGFloat) {
        quietly {
            let frame = viewport.toView(shot.frame)
            let radius = shot.backdrop.map { CGFloat($0.cornerRadius) * shot.scale * viewport.zoom } ?? 0
            clip.frame = frame
            clip.cornerRadius = radius
            clip.cornerCurve = .continuous
            let origin = viewport.origin
            sheet.frame = CGRect(x: origin.x - frame.minX, y: origin.y - frame.minY, width: 1, height: 1)
            for tile in tiles {
                tile.layer.frame = CGRect(x: tile.rect.minX * viewport.zoom, y: tile.rect.minY * viewport.zoom,
                                          width: tile.rect.width * viewport.zoom, height: tile.rect.height * viewport.zoom)
                tile.layer.magnificationFilter = factor > 3 ? .nearest : .linear
            }
            placeShadow(shot, frame: frame, radius: radius, zoom: viewport.zoom)
            placeBackdrop(shot, rect: viewport.toView(document), document: document)
        }
    }

    private func placeShadow(_ shot: Shot, frame: CGRect, radius: CGFloat, zoom: CGFloat) {
        // Pictures with transparent edges (window captures) bring their own shadow.
        let path = CGPath(roundedRect: CGRect(origin: .zero, size: frame.size), cornerWidth: min(radius, frame.width / 2), cornerHeight: min(radius, frame.height / 2), transform: nil)
        let looks: [(blur: CGFloat, dy: CGFloat, alpha: CGFloat)]
        if let backdrop = shot.backdrop {
            // Same numbers as the export.
            let unit = max(shot.scale, max(shot.frame.width, shot.frame.height) / 900) * zoom, strength = min(max(backdrop.shadow, 0), 1)
            looks = [(44 * unit, 20 * unit, 0.62 * strength), (7 * unit, 2.5 * unit, 0.42 * strength)]
        } else { looks = [(28, 4, 0.2), (3, 0.5, 0.18)] }
        for (layer, look) in zip(shadows, looks) {
            layer.isHidden = !isSolid
            layer.frame = frame
            layer.shadowPath = path
            layer.shadowRadius = look.blur / 2
            layer.shadowOffset = CGSize(width: 0, height: look.dy)
            layer.shadowOpacity = Float(look.alpha)
        }
    }

    private func placeBackdrop(_ shot: Shot, rect: CGRect, document: CGRect) {
        guard let backdrop = shot.backdrop else { backdropLayer.isHidden = true; backdropKey = nil; return }
        backdropLayer.isHidden = false
        backdropLayer.frame = rect
        // Smooth fills look the same from a small bitmap, so 1400 pixels are plenty.
        let shrink = min(1, 1400 / max(document.width, document.height))
        let size = CGSize(width: max(1, (document.width * shrink).rounded()), height: max(1, (document.height * shrink).rounded()))
        let key = "\(backdrop.fill)|\(size)|\(shot.frame)"
        guard key != backdropKey, let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        backdropKey = key
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: shrink, y: -shrink)
        ShotRenderer.drawBackdrop(backdrop, shot: shot, in: CGRect(origin: .zero, size: document.size), ctx: ctx)
        backdropLayer.contents = ctx.makeImage()
    }
}
