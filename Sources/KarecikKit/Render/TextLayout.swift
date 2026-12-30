import AppKit
import CoreText

/// Measures and draws annotation text. The editor uses the same fonts and insets for its text field.
public enum TextLayout {
    public static func font(_ style: Style) -> NSFont {
        let size = max(1, style.fontSize)
        func system(_ design: NSFontDescriptor.SystemDesign, _ weight: NSFont.Weight) -> NSFont {
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        }
        switch style.font {
        case .sans: return system(.default, .semibold)
        case .serif: return system(.serif, .semibold)
        case .mono: return system(.monospaced, .medium)
        case .hand: return NSFont(name: "Noteworthy-Bold", size: size) ?? system(.rounded, .semibold)
        }
    }

    /// Space between the text and the edge of its plate. Zero for looks without a plate.
    public static func padding(_ style: Style) -> CGSize {
        switch style.textLook {
        case .plain, .outline: .zero
        case .plate, .callout: CGSize(width: (style.fontSize * 0.46).rounded(), height: (style.fontSize * 0.24).rounded())
        }
    }

    /// Color of the letters: the style color, or a readable ink on a plate of that color.
    public static func textColor(_ style: Style) -> RGBA {
        switch style.textLook {
        case .plain, .outline: style.color
        case .plate, .callout: style.color.readableInk
        }
    }

    /// Size of the text without padding. Empty text has the width of a caret and one line's height.
    public static func textSize(_ a: Annotation) -> CGSize {
        let block = Block(a)
        return CGSize(width: max(block.width.rounded(.up), 2), height: (block.lineHeight * CGFloat(block.lines.count)).rounded(.up))
    }

    /// The plate, or the text itself for looks without one. `rect.origin` is where the letters
    /// start, so changing the look does not move them.
    public static func frame(_ a: Annotation) -> CGRect {
        let pad = padding(a.style)
        return CGRect(origin: a.rect.origin, size: textSize(a)).insetBy(dx: -pad.width, dy: -pad.height)
    }

    /// Lines of one annotation, ready to draw.
    struct Block {
        let lines: [CTLine]
        let width: CGFloat
        let lineHeight: CGFloat
        let ascent: CGFloat

        init(_ a: Annotation, color: RGBA? = nil) {
            let font = TextLayout.font(a.style)
            let ink = (color ?? TextLayout.textColor(a.style)).cgColor
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink,
            ]
            lines = a.text.components(separatedBy: "\n").map {
                CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: attributes))
            }
            width = lines.map { CTLineGetTypographicBounds($0, nil, nil, nil) }.max() ?? 0
            let natural = font.ascender - font.descender
            lineHeight = max(natural, font.pointSize * 1.2)
            ascent = font.ascender + (lineHeight - natural) / 2
        }

        func draw(at origin: CGPoint, in ctx: CGContext) {
            ctx.saveGState()
            ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            for (i, line) in lines.enumerated() {
                ctx.textPosition = CGPoint(x: origin.x, y: origin.y + ascent + lineHeight * CGFloat(i))
                CTLineDraw(line, ctx)
            }
            ctx.restoreGState()
        }

        /// Outlines of all letters. Emoji have none.
        func path(at origin: CGPoint) -> CGPath {
            let path = CGMutablePath()
            for (i, line) in lines.enumerated() {
                let y = origin.y + ascent + lineHeight * CGFloat(i)
                TextLayout.addGlyphs(of: line, to: path, at: CGPoint(x: origin.x, y: y))
            }
            return path
        }
    }

    static func addGlyphs(of line: CTLine, to path: CGMutablePath, at baseline: CGPoint) {
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run)
            guard count > 0, let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] else { continue }
            var glyphs = [CGGlyph](repeating: 0, count: count), positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for i in 0..<count {
                guard let glyph = CTFontCreatePathForGlyph(font as! CTFont, glyphs[i], nil) else { continue }
                path.addPath(glyph, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: baseline.x + positions[i].x, ty: baseline.y - positions[i].y))
            }
        }
    }
}
