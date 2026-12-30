// Draws the disk image window: swift tools/dmg/background.swift out.tiff
import AppKit

let size = CGSize(width: 660, height: 400)
let ember = NSColor(srgbRed: 1, green: 0x4F / 255, blue: 0x1F / 255, alpha: 1)
let ink = NSColor(srgbRed: 0x16 / 255, green: 0x18 / 255, blue: 0x1D / 255, alpha: 1)

func draw() {
    NSColor(srgbRed: 0.965, green: 0.945, blue: 0.92, alpha: 1).setFill()
    NSRect(origin: .zero, size: size).fill()

    // Low hills along the bottom, as in the welcome tour.
    for (color, base, wave, phase) in [(0.10, 74.0, 16.0, 0.4), (0.16, 40.0, 12.0, 2.1)] {
        let hill = NSBezierPath()
        hill.move(to: .zero)
        for x in stride(from: 0.0, through: size.width, by: 4) { hill.line(to: CGPoint(x: x, y: base + wave * sin(x / 92 + phase))) }
        hill.line(to: CGPoint(x: size.width, y: 0))
        hill.close()
        ember.withAlphaComponent(color).setFill()
        hill.fill()
    }

    // Viewfinder corners around the Applications folder: this is where the app goes.
    let frame = CGRect(x: 480 - 88, y: 400 - 190 - 96, width: 176, height: 184), arm = 24.0, r = 16.0
    let corners = NSBezierPath()
    for (x, y, dx, dy) in [(frame.minX, frame.minY, 1.0, 1.0), (frame.maxX, frame.minY, -1, 1), (frame.maxX, frame.maxY, -1, -1), (frame.minX, frame.maxY, 1, -1)] {
        corners.move(to: CGPoint(x: x, y: y + dy * (r + arm)))
        corners.line(to: CGPoint(x: x, y: y + dy * r))
        corners.curve(to: CGPoint(x: x + dx * r, y: y), controlPoint1: CGPoint(x: x, y: y + dy * r * 0.45), controlPoint2: CGPoint(x: x + dx * r * 0.45, y: y))
        corners.line(to: CGPoint(x: x + dx * (r + arm), y: y))
    }
    corners.lineWidth = 7
    corners.lineCapStyle = .round
    ink.setStroke()
    corners.stroke()

    let arrow = NSBezierPath()
    arrow.move(to: CGPoint(x: 268, y: 212))
    arrow.curve(to: CGPoint(x: 368, y: 214), controlPoint1: CGPoint(x: 296, y: 244), controlPoint2: CGPoint(x: 336, y: 246))
    arrow.move(to: CGPoint(x: 366, y: 238))
    arrow.line(to: CGPoint(x: 369, y: 213))
    arrow.line(to: CGPoint(x: 345, y: 216))
    arrow.lineWidth = 7
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    ember.setStroke()
    arrow.stroke()
}

let image = NSImage(size: size)
for scale in [1, 2] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    image.addRepresentation(rep)
}
try image.tiffRepresentation(using: .lzw, factor: 0)!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
