import Foundation

/// How readable text is on a background.
public enum ColorContrast {
    public enum Grade: String, Sendable { case fail = "Fail", aaLarge = "AA large", aa = "AA", aaa = "AAA" }

    /// WCAG 2 contrast ratio, 1...21. See-through text is mixed with the background first.
    public static func ratio(_ text: RGBA, on background: RGBA) -> Double {
        let a = flattened(text, on: background).luminance, b = flattened(background, on: .white).luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Best WCAG 2 level the ratio reaches. "AA large" is for text of 24 px and up, or 19 px bold.
    /// `large` grades by the easier limits of such text.
    public static func grade(_ ratio: Double, large: Bool = false) -> Grade {
        if ratio >= (large ? 4.5 : 7) { return .aaa }
        if ratio >= (large ? 3 : 4.5) { return .aa }
        return ratio >= 3 ? .aaLarge : .fail
    }

    /// APCA lightness contrast (0.0.98G-4g). Positive for dark text on light, negative for light
    /// text on dark. About 60 suits content text, 75 body text.
    public static func apca(_ text: RGBA, on background: RGBA) -> Double {
        func screenLuminance(_ c: RGBA) -> Double {
            let y = 0.2126729 * pow(c.r, 2.4) + 0.7151522 * pow(c.g, 2.4) + 0.0721750 * pow(c.b, 2.4)
            return y < 0.022 ? y + pow(0.022 - y, 1.414) : y
        }
        let back = flattened(background, on: .white)
        let t = screenLuminance(flattened(text, on: back)), b = screenLuminance(back)
        guard abs(b - t) >= 0.0005 else { return 0 }
        if b > t {
            let c = (pow(b, 0.56) - pow(t, 0.57)) * 1.14
            return c < 0.1 ? 0 : (c - 0.027) * 100
        }
        let c = (pow(b, 0.65) - pow(t, 0.62)) * 1.14
        return c > -0.1 ? 0 : (c + 0.027) * 100
    }

    private static func flattened(_ c: RGBA, on back: RGBA) -> RGBA {
        c.a >= 1 ? c : RGBA(c.r * c.a + back.r * (1 - c.a), c.g * c.a + back.g * (1 - c.a), c.b * c.a + back.b * (1 - c.a))
    }
}
