import AppKit
import KarecikKit

/// Small dark label for sizes and colors.
enum Plate {
    enum Part {
        case text(String)
        case swatch(RGBA)
        /// "Aa" in the measured colors.
        case sample(text: RGBA, background: RGBA)
    }
    private static let height: CGFloat = 24, pad: CGFloat = 9, gap: CGFloat = 7
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)

    private static func string(_ s: String, _ color: NSColor = .white) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
    }
    private static func width(_ part: Part) -> CGFloat {
        switch part {
        case .text(let s): ceil(string(s).size().width)
        case .swatch: 12
        case .sample: 24
        }
    }
    static func size(_ parts: [Part]) -> CGSize {
        CGSize(width: parts.map(width).reduce(0, +) + gap * CGFloat(max(0, parts.count - 1)) + pad * 2, height: height)
    }

    static func draw(_ parts: [Part], at origin: CGPoint, _ ctx: CGContext) {
        let r = CGRect(origin: CGPoint(x: origin.x.rounded(), y: origin.y.rounded()), size: size(parts))
        NSColor(srgbRed: 0.07, green: 0.075, blue: 0.09, alpha: 0.9).setFill()
        NSBezierPath(roundedRect: r, xRadius: 7, yRadius: 7).fill()
        var x = r.minX + pad
        for part in parts {
            let w = width(part)
            switch part {
            case .text(let s):
                let line = string(s)
                line.draw(at: CGPoint(x: x, y: r.midY - line.size().height / 2))
            case .swatch(let color):
                let dot = NSBezierPath(ovalIn: CGRect(x: x, y: r.midY - 6, width: 12, height: 12))
                color.nsColor.setFill(); dot.fill()
                NSColor.white.withAlphaComponent(0.35).setStroke(); dot.lineWidth = 1; dot.stroke()
            case .sample(let text, let background):
                let box = NSBezierPath(roundedRect: CGRect(x: x, y: r.midY - 8, width: w, height: 16), xRadius: 4, yRadius: 4)
                background.nsColor.setFill(); box.fill()
                NSColor.white.withAlphaComponent(0.2).setStroke(); box.stroke()
                let line = NSAttributedString(string: "Aa", attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: text.nsColor])
                line.draw(at: CGPoint(x: x + (w - line.size().width) / 2, y: r.midY - line.size().height / 2))
            }
            x += w + gap
        }
    }
}

/// Enlarged pixels around the cursor with the color's value and name.
enum Loupe {
    static func draw(at p: CGPoint, pixel: CGPoint, color: RGBA, image: CGImage, bounds: CGRect, notation: String, _ ctx: CGContext) {
        let cells = 13, cell: CGFloat = 10, side = CGFloat(cells) * cell, footer: CGFloat = 44
        let size = CGSize(width: side, height: side + footer)
        var o = CGPoint(x: p.x + 20, y: p.y + 20)
        if o.x + size.width > bounds.width - 8 { o.x = p.x - 20 - size.width }
        if o.y + size.height > bounds.height - 8 { o.y = p.y - 20 - size.height }
        let card = CGRect(origin: CGPoint(x: o.x.rounded(), y: o.y.rounded()), size: size)
        let shape = CGPath(roundedRect: card, cornerWidth: 12, cornerHeight: 12, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 16, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.setFillColor(NSColor(srgbRed: 0.07, green: 0.075, blue: 0.09, alpha: 1).cgColor)
        ctx.addPath(shape); ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape); ctx.clip()
        let glass = CGRect(x: card.minX, y: card.minY, width: side, height: side)
        ctx.clip(to: glass)
        let px = Int(pixel.x.rounded(.down)), py = Int(pixel.y.rounded(.down)), half = cells / 2
        let source = CGRect(x: px - half, y: py - half, width: cells, height: cells).intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        if !source.isEmpty, let patch = image.cropping(to: source) {
            let target = CGRect(x: glass.minX + (source.minX - CGFloat(px - half)) * cell, y: glass.minY + (source.minY - CGFloat(py - half)) * cell, width: source.width * cell, height: source.height * cell)
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.translateBy(x: 0, y: target.maxY + target.minY); ctx.scaleBy(x: 1, y: -1)
            ctx.draw(patch, in: target)
            ctx.restoreGState()
        }
        ctx.setStrokeColor(NSColor(white: 0.5, alpha: 0.2).cgColor); ctx.setLineWidth(0.5)
        for i in 1..<cells {
            let q = CGFloat(i) * cell
            ctx.move(to: CGPoint(x: glass.minX + q, y: glass.minY)); ctx.addLine(to: CGPoint(x: glass.minX + q, y: glass.maxY))
            ctx.move(to: CGPoint(x: glass.minX, y: glass.minY + q)); ctx.addLine(to: CGPoint(x: glass.maxX, y: glass.minY + q))
        }
        ctx.strokePath()
        let middle = CGRect(x: glass.minX + CGFloat(half) * cell, y: glass.minY + CGFloat(half) * cell, width: cell, height: cell)
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.5).cgColor); ctx.setLineWidth(3); ctx.stroke(middle)
        ctx.setStrokeColor(NSColor.white.cgColor); ctx.setLineWidth(1.5); ctx.stroke(middle)
        ctx.restoreGState()

        color.nsColor.setFill()
        let dot = NSBezierPath(ovalIn: CGRect(x: card.minX + 10, y: glass.maxY + 13, width: 18, height: 18))
        dot.fill(); NSColor.white.withAlphaComponent(0.3).setStroke(); dot.stroke()
        let cut = NSMutableParagraphStyle(); cut.lineBreakMode = .byTruncatingTail
        let value = NSAttributedString(string: notation, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white, .paragraphStyle: cut])
        let name = NSAttributedString(string: LocalizedName.color(ColorNames.name(for: color)), attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.white.withAlphaComponent(0.65), .paragraphStyle: cut])
        let left = card.minX + 36, room = card.maxX - left - 6
        value.draw(with: CGRect(x: left, y: glass.maxY + 6, width: room, height: 16), options: .usesLineFragmentOrigin)
        name.draw(with: CGRect(x: left, y: glass.maxY + 22, width: room, height: 15), options: .usesLineFragmentOrigin)
    }
}
