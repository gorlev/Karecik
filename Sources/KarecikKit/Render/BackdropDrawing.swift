import CoreGraphics
import Foundation

/// Backgrounds behind an exported screenshot.
enum BackdropDrawing {
    private static let blurs = ImageCache<CGImage?>(limit: 6)
    private static let shadows = ImageCache<Shadow.Stamp?>(limit: 12)

    static func fill(_ backdrop: Backdrop, shot: Shot, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: rect)
        switch backdrop.fill {
        case let .solid(color):
            ctx.setFillColor(color.cgColor)
            ctx.fill(rect)
        case let .gradient(id):
            gradient(GradientPreset.all.first { $0.id == id } ?? GradientPreset.all[0], in: rect, ctx: ctx)
        case let .image(id):
            guard let image = shot.assets[id] else { return }
            ctx.interpolationQuality = .high
            Drawing.image(image, in: covering(rect, width: image.width, height: image.height, zoom: 1), ctx: ctx)
        case .blurredSelf:
            guard let image = blurred(shot) else { return }
            ctx.interpolationQuality = .high
            // Zoomed in, so the soft edges of the picture stay out of sight.
            Drawing.image(image, in: covering(rect, width: image.width, height: image.height, zoom: 1.25), ctx: ctx)
        case .transparent: break
        }
    }

    private static func gradient(_ preset: GradientPreset, in rect: CGRect, ctx: CGContext) {
        // Mixed in OKLab: the middle tones stay clean instead of turning gray.
        let labs = preset.colors.map(OKLab.init)
        let steps = 12 * (labs.count - 1)
        let colors = (0...steps).map { i -> CGColor in
            let t = Double(i) / 12, k = min(Int(t), labs.count - 2)
            return labs[k].mixed(with: labs[k + 1], t - Double(k)).rgba.cgColor
        }
        guard let gradient = CGGradient(colorsSpace: Drawing.sRGB, colors: colors as CFArray, locations: nil) else { return }
        let angle = preset.angle * .pi / 180, direction = Vec(cos(angle), sin(angle)), c = Vec(rect.center)
        let reach = (abs(direction.x) * Double(rect.width) + abs(direction.y) * Double(rect.height)) / 2
        ctx.drawLinearGradient(gradient, start: (c - direction * reach).point, end: (c + direction * reach).point,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func covering(_ rect: CGRect, width: Int, height: Int, zoom: CGFloat) -> CGRect {
        let k = max(rect.width / CGFloat(width), rect.height / CGFloat(height)) * zoom
        return CGRect(center: rect.center, size: CGSize(width: CGFloat(width) * k, height: CGFloat(height) * k))
    }

    /// Tiny and heavily blurred. Redactions are applied first, so hidden content stays hidden.
    private static func blurred(_ shot: Shot) -> CGImage? {
        let hidden = shot.annotations.filter { $0.kind == .redact }
        let detail = "\(shot.frame)" + hidden.map { "\($0.rect)\($0.rotation)\($0.style)" }.joined()
        return blurs.value(for: shot.base, detail) {
            let frame = shot.frame, k = 72 / max(frame.width, frame.height, 1)
            let w = max(4, Int(frame.width * k)), h = max(4, Int(frame.height * k))
            let space = Drawing.workingSpace(of: shot.base)
            guard let ctx = Drawing.context(width: w, height: h, space: space) else { return nil }
            ctx.scaleBy(x: CGFloat(w) / frame.width, y: CGFloat(h) / frame.height)
            ctx.translateBy(x: -frame.minX, y: -frame.minY)
            Drawing.image(shot.base, in: shot.baseRect, ctx: ctx)
            Redactor.drawAll(shot, in: ctx)
            guard let small = ctx.makeImage(),
                  let pixels = AreaPixels(small, area: CGRect(x: 0, y: 0, width: w, height: h)) else { return nil }
            var grid = PixelGrid(width: w, height: h, cells: [])
            for y in 0..<h { for x in 0..<w { grid.cells.append(pixels.average(x0: x, y0: y, x1: x + 1, y1: y + 1)) } }
            grid = grid.blurred(sigma: 5)
            // A touch more color and less light, so the screenshot itself stands out.
            for i in grid.cells.indices {
                let c = grid.cells[i], gray = c.x * 0.3 + c.y * 0.59 + c.z * 0.11
                var rich = (gray + (c - gray) * 1.35) * 0.92
                rich.w = 255
                grid.cells[i] = rich
            }
            return grid.enlarged(by: 8).image(space: space)
        }
    }

    /// Two shadows: a tight one where the card touches, and a wide one below it.
    static func cardShadow(_ backdrop: Backdrop, shot: Shot, in ctx: CGContext, card: (CGContext) -> Void) {
        let strength = CGFloat(min(max(backdrop.shadow, 0), 1))
        guard strength > 0 else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        if Drawing.isOpaque(shot.base) {
            // Most of the shadow lies under the card. Skipping that part saves most of the time.
            let hidden = shot.frame.insetBy(dx: CGFloat(backdrop.cornerRadius) * shot.scale + 2, dy: CGFloat(backdrop.cornerRadius) * shot.scale + 2)
            ctx.addRect(shot.frame.insetBy(dx: -shot.frame.width, dy: -shot.frame.height))
            if !hidden.isNull { ctx.addRect(hidden.integral) }
            ctx.clip(using: .evenOdd)
        }
        // Grows with the picture: a small shadow under a full-screen capture would look pasted on.
        let unit = max(shot.scale, max(shot.frame.width, shot.frame.height) / 900)
        for layer in [Shadow(blur: 44 * unit, dy: 20 * unit, alpha: 0.62 * strength),
                      Shadow(blur: 7 * unit, dy: 2.5 * unit, alpha: 0.42 * strength)] {
            let stamp = shadows.value(for: shot.base, "\(shot.frame) \(backdrop.cornerRadius) \(layer.blur) \(layer.alpha)") {
                layer.stamp(of: shot.frame, shape: card)
            }
            layer.draw(stamp, in: ctx)
        }
    }
}
