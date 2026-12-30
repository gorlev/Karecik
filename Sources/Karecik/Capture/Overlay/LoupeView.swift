import AppKit
import KarecikKit
import SwiftUI

/// Magnified pixels around the cursor with the color below.
final class LoupeView: NSView {
    private struct Metrics {
        let cells: Int, cell: CGFloat, footer: CGFloat
        var side: CGFloat { CGFloat(cells) * cell }
        var size: CGSize { CGSize(width: side, height: side + footer) }
    }
    private static func metrics(_ size: OverlayState.LoupeSize) -> Metrics {
        switch size {
        case .normal: Metrics(cells: 17, cell: 8, footer: 28)
        case .zoomed: Metrics(cells: 17, cell: 20, footer: 28)
        case .picker: Metrics(cells: 15, cell: 12, footer: 52)
        case .pickerZoomed: Metrics(cells: 17, cell: 20, footer: 52)
        }
    }
    static func size(_ size: OverlayState.LoupeSize) -> CGSize { metrics(size).size }

    private var metrics = LoupeView.metrics(.normal)
    private var picture: PixelPicture?
    private var pixel = CGPoint.zero
    private var readout: OverlayState.Readout?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        shadow = NSShadow()
        layer?.shadowOpacity = 0.4
        layer?.shadowRadius = 14
        layer?.shadowOffset = CGSize(width: 0, height: -5)
    }
    required init?(coder: NSCoder) { nil }

    func update(size: OverlayState.LoupeSize, picture: PixelPicture, pixel: CGPoint, readout: OverlayState.Readout?) {
        metrics = Self.metrics(size)
        self.picture = picture; self.pixel = pixel; self.readout = readout
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, let picture else { return }
        let card = NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14)
        NSColor(Theme.ink).setFill(); card.fill()
        context.saveGState()
        card.addClip()
        let lens = CGRect(x: 0, y: metrics.footer, width: metrics.side, height: metrics.side)
        drawPixels(picture, in: lens, context)
        drawMarks(in: lens, context)
        context.restoreGState()
        drawFooter()
        NSColor.white.withAlphaComponent(0.22).setStroke()
        let rim = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 13.5, yRadius: 13.5)
        rim.lineWidth = 1; rim.stroke()
    }

    private func drawPixels(_ picture: PixelPicture, in lens: CGRect, _ context: CGContext) {
        let n = CGFloat(metrics.cells), half = CGFloat(metrics.cells / 2)
        let wanted = CGRect(x: pixel.x - half, y: pixel.y - half, width: n, height: n)
        let part = wanted.intersection(picture.rect)
        guard !part.isNull, let image = picture.crop(part) else { return }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: lens.minX + (part.minX - wanted.minX) * metrics.cell,
                                       y: lens.maxY - (part.maxY - wanted.minY) * metrics.cell,
                                       width: part.width * metrics.cell, height: part.height * metrics.cell))
    }

    private func drawMarks(in lens: CGRect, _ context: CGContext) {
        let cell = metrics.cell
        let grid = CGMutablePath()
        for i in 1..<metrics.cells {
            let d = CGFloat(i) * cell
            grid.move(to: CGPoint(x: lens.minX + d, y: lens.minY)); grid.addLine(to: CGPoint(x: lens.minX + d, y: lens.maxY))
            grid.move(to: CGPoint(x: lens.minX, y: lens.minY + d)); grid.addLine(to: CGPoint(x: lens.maxX, y: lens.minY + d))
        }
        context.addPath(grid)
        context.setStrokeColor(CGColor(gray: 0.5, alpha: 0.22)); context.setLineWidth(0.5); context.strokePath()

        let middle = CGRect(x: lens.midX - cell / 2, y: lens.midY - cell / 2, width: cell, height: cell)
        context.setFillColor(Theme.emberNS.withAlphaComponent(0.2).cgColor)
        context.fill([CGRect(x: lens.minX, y: middle.minY, width: middle.minX - lens.minX, height: cell),
                      CGRect(x: middle.maxX, y: middle.minY, width: lens.maxX - middle.maxX, height: cell),
                      CGRect(x: middle.minX, y: lens.minY, width: cell, height: middle.minY - lens.minY),
                      CGRect(x: middle.minX, y: middle.maxY, width: cell, height: lens.maxY - middle.maxY)])
        // Two rings so the middle stands out on any color, ember itself included.
        context.setLineWidth(1.5)
        context.setStrokeColor(Theme.emberNS.cgColor); context.stroke(middle.insetBy(dx: -0.75, dy: -0.75))
        context.setLineWidth(1)
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.9)); context.stroke(middle.insetBy(dx: -2, dy: -2))
    }

    private func drawFooter() {
        guard let readout else { return }
        let big = readout.name != nil
        let swatch = CGFloat(big ? 28 : 12), inset = CGFloat(big ? 12 : 8)
        let box = CGRect(x: inset, y: (metrics.footer - swatch) / 2, width: swatch, height: swatch)
        let path = NSBezierPath(roundedRect: box, xRadius: big ? 7 : 3.5, yRadius: big ? 7 : 3.5)
        readout.color.nsColor.withAlphaComponent(1).setFill(); path.fill()
        NSColor.white.withAlphaComponent(0.3).setStroke(); path.lineWidth = 1; path.stroke()

        let left = box.maxX + (big ? 10 : 7), width = bounds.width - left - 8
        let value = readout.copied ? String(localized: "Copied") : readout.text
        let color = readout.copied ? Theme.emberNS : NSColor.white
        if let name = readout.name {
            draw(value, size: 13, weight: .semibold, color: color, at: CGPoint(x: left, y: metrics.footer / 2), width: width)
            draw(name, size: 11, weight: .regular, color: .white.withAlphaComponent(0.65),
                 at: CGPoint(x: left, y: metrics.footer / 2 - 16), width: width)
        } else {
            draw(value, size: 11, weight: .medium, color: color, at: CGPoint(x: left, y: metrics.footer / 2 - 7), width: width)
        }
    }

    /// Long formats such as OKLCH shrink instead of losing their end.
    private func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, at point: CGPoint, width: CGFloat) {
        func string(_ size: CGFloat) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight), .foregroundColor: color])
        }
        let natural = string(size), full = natural.size().width
        let fitted = full > width ? string(max(7, size * width / full)) : natural
        fitted.draw(at: CGPoint(x: point.x, y: point.y + (natural.size().height - fitted.size().height) / 2))
    }
}
