import CoreGraphics
import Foundation

/// Decorative background behind an exported screenshot.
public struct Backdrop: Codable, Equatable, Sendable {
    public enum Fill: Codable, Equatable, Sendable {
        case gradient(String)        // GradientPreset.id
        case solid(RGBA)
        case image(UUID)             // Shot.assets
        case blurredSelf             // the screenshot itself, enlarged and blurred
        case transparent
    }
    public enum Aspect: String, Codable, CaseIterable, Sendable {
        case auto, square, wide16x9, classic4x3, portrait4x5, story9x16
        public var ratio: CGFloat? {
            switch self {
            case .auto: nil
            case .square: 1
            case .wide16x9: 16.0 / 9
            case .classic4x3: 4.0 / 3
            case .portrait4x5: 4.0 / 5
            case .story9x16: 9.0 / 16
            }
        }
    }
    public var fill = Fill.gradient(GradientPreset.all[0].id)
    /// Fraction of the longer image side, 0...0.3.
    public var padding: Double = 0.08
    /// Points (multiplied by the shot's scale).
    public var cornerRadius: Double = 12
    /// 0...1
    public var shadow: Double = 0.5
    public var aspect = Aspect.auto
    public init() {}
}

public struct GradientPreset: Identifiable, Sendable {
    public let id: String
    public let colors: [RGBA]
    /// Degrees, 0 is left to right, 90 is top to bottom.
    public let angle: Double
    public static let all: [GradientPreset] = [
        .init(id: "ember", colors: [RGBA(hex: 0xFFB36B), RGBA(hex: 0xFF4F1F), RGBA(hex: 0xB3163F)], angle: 55),
        .init(id: "bosphorus", colors: [RGBA(hex: 0x9BE3E8), RGBA(hex: 0x2B8FC4), RGBA(hex: 0x173B78)], angle: 70),
        .init(id: "tulip", colors: [RGBA(hex: 0xFFD3DC), RGBA(hex: 0xF26A8D), RGBA(hex: 0x9C2C77)], angle: 45),
        .init(id: "olive", colors: [RGBA(hex: 0xEEF0C0), RGBA(hex: 0x9DB25A), RGBA(hex: 0x3E5C3A)], angle: 60),
        .init(id: "fog", colors: [RGBA(hex: 0xF4F5F7), RGBA(hex: 0xC9CFD8)], angle: 90),
        .init(id: "night", colors: [RGBA(hex: 0x3A4154), RGBA(hex: 0x12141B)], angle: 80),
        .init(id: "apricot", colors: [RGBA(hex: 0xFFF1D6), RGBA(hex: 0xFFC27A)], angle: 90),
        .init(id: "mint", colors: [RGBA(hex: 0xD8FBE8), RGBA(hex: 0x4CC9A0), RGBA(hex: 0x127475)], angle: 50),
    ]
}

/// Everything the editor edits. A value type: undo keeps old copies, and CGImage copies are
/// references, so that is cheap.
public struct Shot: @unchecked Sendable {
    /// The pixels. Cut, resize, rotate, and erase replace it.
    public var base: CGImage
    /// Pixels per point of the source display (2 on Retina).
    public var scale: CGFloat
    /// Visible part of the base, in base pixels. nil shows everything.
    public var crop: CGRect?
    public var annotations: [Annotation] = []
    public var backdrop: Backdrop?
    /// Overlay and backdrop pictures.
    public var assets: [UUID: CGImage] = [:]

    public init(base: CGImage, scale: CGFloat) { self.base = base; self.scale = scale }

    public var baseRect: CGRect { CGRect(x: 0, y: 0, width: base.width, height: base.height) }
    /// Crop, or the full base.
    public var frame: CGRect { crop ?? baseRect }
}
