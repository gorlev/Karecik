import AppKit

/// Made-up windows for snapshots of screens that show pictures.
enum SampleArt {
    enum Kind: CaseIterable { case browser, code, chart, chat }

    static func image(_ kind: Kind, width: Int, height: Int) -> CGImage {
        let ctx = ImageCoding.context(width: width, height: height)!
        // Drawn on a 480 point wide page, top left origin.
        let unit = CGFloat(width) / 480
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: unit, y: -unit)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        defer { NSGraphicsContext.current = previous }
        draw(kind, height: CGFloat(height) / unit)
        return ctx.makeImage()!
    }

    private static func draw(_ kind: Kind, height: CGFloat) {
        let dark = kind == .code
        fill(CGRect(x: 0, y: 0, width: 480, height: height), dark ? 0x1C1F26 : 0xFFFFFF)
        fill(CGRect(x: 0, y: 0, width: 480, height: 28), dark ? 0x262A33 : 0xF0F1F3)
        for (i, color) in [UInt32(0xFF5F57), 0xFEBC2E, 0x28C840].enumerated() {
            fill(CGRect(x: 10 + CGFloat(i) * 14, y: 10, width: 8, height: 8), color, radius: 4)
        }
        switch kind {
        case .browser:
            text("Plan a slower week", at: CGPoint(x: 32, y: 54), size: 26, weight: .bold, color: 0x16181D)
            text("A calm planner for people who make things.", at: CGPoint(x: 32, y: 92), size: 13, color: 0x6B7280)
            fill(CGRect(x: 32, y: 120, width: 108, height: 30), 0xFF4F1F, radius: 15)
            text("Start free", at: CGPoint(x: 58, y: 127), size: 12, weight: .semibold, color: 0xFFFFFF)
            for (i, color) in [UInt32(0xFFE4D6), 0xDCEBFF, 0xE2F6E9].enumerated() {
                fill(CGRect(x: 32 + CGFloat(i) * 142, y: 174, width: 130, height: height - 198), color, radius: 10)
            }
        case .code:
            let lines: [(CGFloat, String, UInt32)] = [
                (0, "struct Frame {", 0xFF8A65), (20, "var origin: CGPoint", 0xC9D1D9), (20, "var size: CGSize", 0xC9D1D9),
                (20, "", 0), (20, "func contains(_ p: CGPoint) -> Bool {", 0x7CC7FF), (40, "rect.contains(p)", 0xC9D1D9),
                (20, "}", 0x7CC7FF), (0, "}", 0xFF8A65),
            ]
            for (i, line) in lines.enumerated() {
                text("\(i + 1)", at: CGPoint(x: 14, y: 46 + CGFloat(i) * 22), size: 12, mono: true, color: 0x4B5263)
                text(line.1, at: CGPoint(x: 42 + line.0, y: 46 + CGFloat(i) * 22), size: 13, mono: true, color: line.2)
            }
        case .chart:
            text("Weekly signups", at: CGPoint(x: 28, y: 46), size: 18, weight: .bold, color: 0x16181D)
            text("1,284 this week, up 18%", at: CGPoint(x: 28, y: 72), size: 12, color: 0x6B7280)
            let bars: [CGFloat] = [0.32, 0.45, 0.4, 0.58, 0.52, 0.7, 0.66, 0.9]
            let floor = height - 28
            for (i, value) in bars.enumerated() {
                let tall = (floor - 110) * value
                fill(CGRect(x: 28 + CGFloat(i) * 54, y: floor - tall, width: 36, height: tall),
                     i == bars.count - 1 ? 0xFF4F1F : 0xD9DDE4, radius: 6)
            }
        case .chat:
            let bubbles: [(Bool, String)] = [(false, "Can you send the new header?"), (true, "Sure, one screenshot coming up."),
                                             (false, "The spacing looks great now"), (true, "Shipping it on Friday")]
            for (i, bubble) in bubbles.enumerated() {
                let width = CGFloat(bubble.1.count) * 6.6 + 28
                let x = bubble.0 ? 460 - width : 20
                fill(CGRect(x: x, y: 44 + CGFloat(i) * 46, width: width, height: 34), bubble.0 ? 0x1787FF : 0xF0F1F3, radius: 17)
                text(bubble.1, at: CGPoint(x: x + 14, y: 53 + CGFloat(i) * 46), size: 12.5, color: bubble.0 ? 0xFFFFFF : 0x16181D)
            }
        }
    }

    private static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private static func fill(_ rect: CGRect, _ hex: UInt32, radius: CGFloat = 0) {
        color(hex).setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }

    private static func text(_ string: String, at point: CGPoint, size: CGFloat, weight: NSFont.Weight = .regular,
                             mono: Bool = false, color hex: UInt32) {
        let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
        (string as NSString).draw(at: point, withAttributes: [.font: font, .foregroundColor: color(hex)])
    }
}
