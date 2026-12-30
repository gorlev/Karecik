import SwiftUI

/// A small desktop drawn in code: a strait with a ferry, by day in light mode and by night in dark,
/// with a window and two files on it.
struct DesktopScene: View {
    @Environment(\.colorScheme) private var scheme

    private static let sun = CGPoint(x: 588, y: 104), ferry = CGPoint(x: 500, y: 214)
    private static let window = CGRect(x: 56, y: 60, width: 276, height: 196)
    private static let bars: [CGFloat] = [0.42, 0.58, 0.5, 0.94, 0.7, 0.8]

    /// The thing worth pointing at inside a selection.
    static func interest(in rect: CGRect) -> CGPoint {
        let spots = [sun, ferry, CGPoint(x: barX(3) + 12, y: window.maxY - 24 - 84 * bars[3]),
                     CGPoint(x: 684, y: 62), CGPoint(x: 684, y: 134)]
        let middle = CGPoint(x: rect.midX, y: rect.midY)
        return spots.filter(rect.insetBy(dx: 12, dy: 12).contains)
            .min { hypot($0.x - middle.x, $0.y - middle.y) < hypot($1.x - middle.x, $1.y - middle.y) } ?? middle
    }

    private static func barX(_ i: Int) -> CGFloat { window.minX + 24 + CGFloat(i) * 40 }

    var body: some View {
        let night = scheme == .dark
        Canvas { ctx, size in
            Self.drawLandscape(&ctx, size, night: night)
            Self.drawMenuBar(&ctx, size, night: night)
            Self.drawFiles(&ctx)
            Self.drawWindow(&ctx, night: night)
        }
        .frame(width: TryScene.size.width, height: TryScene.size.height)
    }

    private static func color(_ hex: UInt32, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }

    private static func drawLandscape(_ ctx: inout GraphicsContext, _ size: CGSize, night: Bool) {
        let water: CGFloat = 206
        let sky = night ? [color(0x141B33), color(0x2A3763), color(0x6A5A83)] : [color(0x8FCFE0), color(0xD5E9E0), color(0xFFE2BF)]
        ctx.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: water)),
                 with: .linearGradient(Gradient(colors: sky), startPoint: .zero, endPoint: CGPoint(x: 0, y: water)))
        ctx.fill(Path(ellipseIn: CGRect(x: sun.x - 26, y: sun.y - 26, width: 52, height: 52)), with: .color(night ? color(0xF6EFD9) : color(0xFFF7E3)))
        if night {
            for (x, y) in [(370, 52), (420, 90), (468, 44), (520, 70), (650, 58), (360, 112), (30, 44), (545, 128)] {
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(.white.opacity(0.7)))
            }
        }
        // Far shore with domes and minarets, then a nearer hill.
        let far = night ? color(0x3B4470) : color(0x93BDC2)
        ctx.fill(hills(base: water, height: 38, period: 260, phase: 0.6, width: size.width), with: .color(far))
        for (x, scale) in [(432.0, 1.0), (640, 0.7)] {
            let y = 178.0
            var p = Path()
            p.addArc(center: CGPoint(x: x, y: y), radius: 17 * scale, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addRect(CGRect(x: x - 23 * scale, y: y - 1, width: 46 * scale, height: 30))
            for side in [-32.0, 32] {
                let mx = x + side * scale
                p.move(to: CGPoint(x: mx, y: y - 38 * scale))
                p.addLine(to: CGPoint(x: mx + 2.5, y: y - 26 * scale)); p.addLine(to: CGPoint(x: mx + 2.5, y: y + 30))
                p.addLine(to: CGPoint(x: mx - 2.5, y: y + 30)); p.addLine(to: CGPoint(x: mx - 2.5, y: y - 26 * scale)); p.closeSubpath()
            }
            ctx.fill(p, with: .color(far))
        }
        ctx.fill(hills(base: water, height: 24, period: 190, phase: 2.4, width: size.width), with: .color(night ? color(0x262E52) : color(0x5E9A9B)))

        let sea = night ? [color(0x27335C), color(0x121830)] : [color(0x4FA3B4), color(0x1F6A86)]
        ctx.fill(Path(CGRect(x: 0, y: water, width: size.width, height: size.height - water)),
                 with: .linearGradient(Gradient(colors: sea), startPoint: CGPoint(x: 0, y: water), endPoint: CGPoint(x: 0, y: size.height)))
        for i in 0..<9 {
            let width = 46 - CGFloat(i) * 3, y = water + 8 + CGFloat(i) * 12
            ctx.fill(Path(roundedRect: CGRect(x: sun.x - width / 2 + (i % 2 == 0 ? 5 : -7), y: y, width: width, height: 2.5), cornerRadius: 1.25),
                     with: .color(color(0xFFF1D6, night ? 0.3 : 0.55)))
        }
        drawFerry(&ctx, night: night)
        for (x, y, s) in [(470.0, 92.0, 1.0), (496, 80, 0.7), (522, 98, 0.8)] {
            var gull = Path()
            gull.move(to: CGPoint(x: x - 9 * s, y: y - 3 * s))
            gull.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 4 * s, y: y - 6 * s))
            gull.addQuadCurve(to: CGPoint(x: x + 9 * s, y: y - 3 * s), control: CGPoint(x: x + 4 * s, y: y - 6 * s))
            ctx.stroke(gull, with: .color(night ? .white.opacity(0.5) : color(0x2C5561)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
    }

    private static func hills(base: CGFloat, height: CGFloat, period: CGFloat, phase: CGFloat, width: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 0, y: base + 1))
            for x in stride(from: CGFloat(0), through: width + 6, by: 6) {
                let wave = sin(x / period * 2 * .pi + phase) * 0.35 + sin(x / period * 3.7 + phase * 2) * 0.2
                p.addLine(to: CGPoint(x: x, y: base - height * (0.6 + wave)))
            }
            p.addLine(to: CGPoint(x: width + 6, y: base + 1)); p.closeSubpath()
        }
    }

    private static func drawFerry(_ ctx: inout GraphicsContext, night: Bool) {
        let x = ferry.x, y = ferry.y
        let white = night ? color(0xD9DDEC) : .white
        ctx.fill(Path(roundedRect: CGRect(x: x - 34, y: y - 2, width: 66, height: 10), cornerRadius: 2), with: .color(white))
        ctx.fill(Path(roundedRect: CGRect(x: x - 24, y: y - 11, width: 44, height: 9), cornerRadius: 2), with: .color(white))
        ctx.fill(Path(CGRect(x: x - 4, y: y - 22, width: 9, height: 11)), with: .color(Theme.ember))
        ctx.fill(Path(CGRect(x: x - 4, y: y - 22, width: 9, height: 3)), with: .color(color(0x16181D)))
        var hull = Path()
        hull.addLines([CGPoint(x: x - 42, y: y + 8), CGPoint(x: x + 42, y: y + 8), CGPoint(x: x + 34, y: y + 18), CGPoint(x: x - 36, y: y + 18)])
        ctx.fill(hull, with: .color(color(0x16181D)))
        for i in 0..<6 {
            let lit = night ? color(0xFFC96B) : color(0x3C6C7C)
            ctx.fill(Path(CGRect(x: x - 29 + CGFloat(i) * 10, y: y + 1, width: 5, height: 4)), with: .color(lit))
        }
    }

    private static func drawMenuBar(_ ctx: inout GraphicsContext, _ size: CGSize, night: Bool) {
        ctx.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 22)), with: .color(night ? .black.opacity(0.3) : .white.opacity(0.45)))
        let ink = night ? Color.white.opacity(0.85) : color(0x16181D, 0.8)
        for (x, w) in [(36.0, 34.0), (82, 20), (114, 22), (148, 24)] {
            ctx.fill(Path(roundedRect: CGRect(x: x, y: 8.5, width: w, height: 5), cornerRadius: 2.5), with: .color(ink.opacity(0.55)))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: 15, y: 6.5, width: 9, height: 9)), with: .color(ink))
        let mark = BrandGeometry.paths(BrandPose(), in: CGRect(x: 634, y: 4, width: 14, height: 14))
        ctx.fill(Path(mark.brackets), with: .color(ink)); ctx.fill(Path(mark.square), with: .color(ink))
        ctx.draw(Text(verbatim: "9:41").font(.system(size: 10, weight: .medium)).foregroundStyle(ink), at: CGPoint(x: 696, y: 11))
    }

    private static func drawFiles(_ ctx: inout GraphicsContext) {
        let folder = CGRect(x: 666, y: 46, width: 36, height: 29)
        ctx.fill(Path(roundedRect: CGRect(x: folder.minX, y: folder.minY - 4, width: 17, height: 12), cornerRadius: 3), with: .color(color(0x3D8FD9)))
        ctx.fill(Path(roundedRect: folder, cornerRadius: 4), with: .color(color(0x62AEEF)))
        let paper = CGRect(x: 670, y: 114, width: 28, height: 36)
        ctx.fill(Path(roundedRect: paper, cornerRadius: 3), with: .color(.white))
        for i in 0..<4 {
            ctx.fill(Path(CGRect(x: paper.minX + 5, y: paper.minY + 8 + CGFloat(i) * 6, width: i == 3 ? 10 : 18, height: 2)), with: .color(color(0xB9C0CA)))
        }
        for y in [84.0, 158] {
            ctx.fill(Path(roundedRect: CGRect(x: 666, y: y, width: 36, height: 5), cornerRadius: 2.5), with: .color(.white.opacity(0.9)))
        }
    }

    private static func drawWindow(_ ctx: inout GraphicsContext, night: Bool) {
        let shape = Path(roundedRect: window, cornerRadius: 10, style: .continuous)
        ctx.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.35), radius: 16, y: 9))
            layer.fill(shape, with: .color(night ? color(0x23262F) : .white))
        }
        for (i, dot) in [color(0xFF5F57), color(0xFEBC2E), color(0x28C840)].enumerated() {
            ctx.fill(Path(ellipseIn: CGRect(x: window.minX + 14 + CGFloat(i) * 14, y: window.minY + 13, width: 8, height: 8)), with: .color(dot))
        }
        let ink = night ? Color.white : color(0x16181D)
        ctx.draw(Text("Visitors").font(.system(size: 11, weight: .medium)).foregroundStyle(ink.opacity(0.55)),
                 at: CGPoint(x: window.minX + 24, y: window.minY + 44), anchor: .leading)
        ctx.draw(Text(verbatim: "12,480").font(.system(size: 21, weight: .bold).monospacedDigit()).foregroundStyle(ink),
                 at: CGPoint(x: window.minX + 24, y: window.minY + 64), anchor: .leading)
        for (i, value) in bars.enumerated() {
            let height = 84 * value
            ctx.fill(Path(roundedRect: CGRect(x: barX(i), y: window.maxY - 24 - height, width: 24, height: height), cornerRadius: 4),
                     with: .color(i == 3 ? Theme.ember : ink.opacity(night ? 0.2 : 0.12)))
        }
    }
}
