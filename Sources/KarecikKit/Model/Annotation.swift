import CoreGraphics
import Foundation

/// sRGB color, 0...1 components.
public struct RGBA: Codable, Hashable, Sendable {
    public var r, g, b, a: Double
    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
    public init(hex: UInt32, alpha: Double = 1) {
        self.init(Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255, alpha)
    }
    public var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    public func opacity(_ value: Double) -> RGBA { RGBA(r, g, b, value) }

    /// Annotation palette, in the order the editor shows it (keys 1...8 in color menus).
    public static let palette: [RGBA] = [
        RGBA(hex: 0xFF4F1F), RGBA(hex: 0xE5243B), RGBA(hex: 0xFFC21A), RGBA(hex: 0x1FAF5F),
        RGBA(hex: 0x1787FF), RGBA(hex: 0xD63AF9), RGBA(hex: 0x16181D), RGBA(hex: 0xFFFFFF),
    ]
}

/// One editable object on top of a screenshot.
///
/// Coordinates are pixels of the base image, origin top left, y down.
/// Objects may lie outside the image: the canvas grows to include them.
public struct Annotation: Identifiable, Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case arrow, line, rectangle, oval, freehand, highlighter, text, counter
        case redact      // blur, pixelate, erase, or solid: style.redaction
        case spotlight   // dims everything outside all spotlight rects
        case magnifier   // rect = lens frame, points[0] = center of the magnified source
        case image       // overlay, assetID
        case ruler       // imprinted measurement, points = [start, end]
        case guide       // full-width or full-height line: points[0], rect.width > 0 means horizontal
    }

    public var id = UUID()
    public var kind: Kind
    /// Frame for box-like kinds. Unused (zero) for point-based kinds. For text, the renderer
    /// measures the size: only `rect.origin` matters.
    public var rect: CGRect = .zero
    /// arrow, line, ruler: [start, end]. freehand, highlighter: the path. magnifier: [source center].
    /// text: optional [pointer tip] for the callout style.
    public var points: [CGPoint] = []
    /// Arc of an arrow or line: signed distance of the curve's middle from the straight line.
    public var bend: CGFloat = 0
    /// Radians, clockwise, around the middle of the unrotated bounds.
    public var rotation: CGFloat = 0
    public var text = ""
    /// Step number for counters.
    public var number = 1
    public var assetID: UUID?
    public var style = Style()

    public init(kind: Kind, rect: CGRect = .zero, points: [CGPoint] = [], style: Style = Style()) {
        self.kind = kind; self.rect = rect; self.points = points; self.style = style
    }
}

public struct Style: Codable, Equatable, Sendable {
    public enum Fill: String, Codable, CaseIterable, Sendable { case none, translucent, solid }
    public enum Arrow: String, Codable, CaseIterable, Sendable { case tapered, line, double, dashed }
    public enum Font: String, Codable, CaseIterable, Sendable { case sans, serif, mono, hand }
    public enum TextLook: String, Codable, CaseIterable, Sendable { case plain, outline, plate, callout }
    public enum Redaction: String, Codable, CaseIterable, Sendable { case blur, pixelate, erase, solid }
    public enum Counter: String, Codable, CaseIterable, Sendable { case numbers, letters, roman }

    public var color = RGBA.palette[0]
    /// Pixels of the base image.
    public var lineWidth: CGFloat = 6
    public var opacity: Double = 1
    public var fill = Fill.none
    public var cornerRadius: CGFloat = 8
    public var dashed = false
    /// Hand-drawn look. `seed` keeps the wobble stable between redraws.
    public var sketch = false
    public var seed: UInt64 = 1
    public var shadow = true
    public var arrow = Arrow.tapered
    public var font = Font.sans
    /// Pixels of the base image. Also sizes counters.
    public var fontSize: CGFloat = 36
    public var textLook = TextLook.plate
    public var redaction = Redaction.pixelate
    /// 0...1, blur radius or pixel size.
    public var redactionStrength: Double = 0.5
    /// 0...1, how dark spotlight makes the rest.
    public var dim: Double = 0.55
    public var magnification: CGFloat = 2
    public var counter = Counter.numbers
    /// Highlighter cap: false is round.
    public var squareCap = true
    public init() {}
}
