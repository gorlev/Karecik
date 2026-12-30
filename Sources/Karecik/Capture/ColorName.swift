import Foundation
import KarecikKit

/// A short everyday name for a color: the nearest entry of a small table in OKLab.
nonisolated enum ColorName {
    static func of(_ color: RGBA) -> String {
        let c = lab(color)
        let nearest = table.min { distance($0.lab, c) < distance($1.lab, c) }
        return nearest?.name ?? ""
    }

    private struct Entry { let name: String; let lab: (Double, Double, Double) }

    private static func distance(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        // Hue decides a name more than lightness does.
        let l = (a.0 - b.0) * 0.55, x = a.1 - b.1, y = a.2 - b.2
        return l * l + x * x + y * y
    }

    private static func lab(_ c: RGBA) -> (Double, Double, Double) {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = linear(c.r), g = linear(c.g), b = linear(c.b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    private static let table: [Entry] = [
        (0x000000, String(localized: "Black")), (0x1C1D22, String(localized: "Ink")), (0x3A3D45, String(localized: "Charcoal")),
        (0x5F6470, String(localized: "Slate")), (0x808080, String(localized: "Gray")), (0xA8ABB2, String(localized: "Silver")),
        (0xD0D3D9, String(localized: "Light gray")), (0xF1F2F4, String(localized: "Mist")), (0xFFFFFF, String(localized: "White")),
        (0xFFF8E7, String(localized: "Ivory")), (0xEFE3CB, String(localized: "Sand")), (0xD2B48C, String(localized: "Tan")),
        (0xA98B6D, String(localized: "Taupe")), (0x8B5A2B, String(localized: "Brown")), (0x5A3A22, String(localized: "Coffee")),
        (0x7B1E22, String(localized: "Maroon")), (0xB3162C, String(localized: "Crimson")), (0xE5242A, String(localized: "Red")),
        (0xFF4F1F, String(localized: "Ember")), (0xFF7F5C, String(localized: "Coral")), (0xFFAD93, String(localized: "Salmon")),
        (0xFFD5C4, String(localized: "Peach")), (0xC4551E, String(localized: "Rust")), (0xFF8A1A, String(localized: "Orange")),
        (0xFFB84D, String(localized: "Apricot")), (0xF5B400, String(localized: "Amber")), (0xFFDD33, String(localized: "Yellow")),
        (0xFFF3A8, String(localized: "Cream yellow")), (0xB89B2E, String(localized: "Mustard")), (0x7D7A35, String(localized: "Olive")),
        (0xB7D84B, String(localized: "Lime")), (0x7FB03A, String(localized: "Leaf green")), (0x2FA84F, String(localized: "Green")),
        (0x1E6B3A, String(localized: "Forest green")), (0x173D2A, String(localized: "Deep green")), (0x9CC9A3, String(localized: "Sage")),
        (0xCFF2DA, String(localized: "Pale mint")), (0x5FD6A7, String(localized: "Mint")), (0x159A8C, String(localized: "Teal")),
        (0x0F5257, String(localized: "Deep teal")), (0x3CCFD0, String(localized: "Turquoise")), (0xC5F1F4, String(localized: "Ice")),
        (0x7CC8F2, String(localized: "Sky blue")), (0xD5E8FB, String(localized: "Pale blue")), (0x1787FF, String(localized: "Azure")),
        (0x1F4FE0, String(localized: "Blue")), (0x1B2F7A, String(localized: "Navy")), (0x121A3A, String(localized: "Midnight")),
        (0x5E82B5, String(localized: "Steel blue")), (0x5F6296, String(localized: "Slate blue")), (0x43406F, String(localized: "Dusk blue")), (0x5146D8, String(localized: "Indigo")), (0x8B6CF0, String(localized: "Violet")),
        (0xC9BBF7, String(localized: "Lavender")), (0x7A2FB5, String(localized: "Purple")), (0x3F1F5C, String(localized: "Aubergine")),
        (0xC79AD9, String(localized: "Lilac")), (0xD63AD9, String(localized: "Magenta")), (0x8E2A66, String(localized: "Plum")),
        (0xF0398B, String(localized: "Pink")), (0xF7A8C7, String(localized: "Rose")), (0xFCE1EA, String(localized: "Blush")),
        (0xB86A78, String(localized: "Dusty rose")),
    ].map { Entry(name: $0.1, lab: lab(RGBA(hex: $0.0))) }
}
