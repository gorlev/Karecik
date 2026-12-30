import Foundation

/// Colors as text, in the notations designers and developers paste.
public enum ColorFormat {
    /// "#FF4F1F", with two more digits when the color is see-through.
    public static func hex(_ c: RGBA) -> String { "#" + bareHex(c) }

    /// "FF4F1F"
    public static func bareHex(_ c: RGBA) -> String {
        let alpha = byte(c.a)
        return ([c.r, c.g, c.b].map(byte) + (alpha < 255 ? [alpha] : [])).map { String(format: "%02X", $0) }.joined()
    }

    /// "rgb(255, 79, 31)" or "rgba(255, 79, 31, 0.5)"
    public static func rgb(_ c: RGBA) -> String {
        let values = rgbValues(c)
        return byte(c.a) < 255 ? "rgba(\(values), \(number(c.a, 2)))" : "rgb(\(values))"
    }

    /// "255, 79, 31"
    public static func rgbValues(_ c: RGBA) -> String { [c.r, c.g, c.b].map { String(byte($0)) }.joined(separator: ", ") }

    /// "hsl(13, 100%, 56%)"
    public static func hsl(_ c: RGBA) -> String {
        let high = max(c.r, c.g, c.b), low = min(c.r, c.g, c.b), span = high - low, l = (high + low) / 2
        var h = 0.0
        if span > 0 {
            if high == c.r { h = ((c.g - c.b) / span).truncatingRemainder(dividingBy: 6) }
            else if high == c.g { h = (c.b - c.r) / span + 2 }
            else { h = (c.r - c.g) / span + 4 }
        }
        let s = span > 0 ? span / (1 - abs(2 * l - 1)) : 0
        let hue = (Int((h * 60).rounded()) + 360) % 360
        let values = "\(hue), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%"
        return byte(c.a) < 255 ? "hsla(\(values), \(number(c.a, 2)))" : "hsl(\(values))"
    }

    /// "oklch(67.6% 0.217 34.9)"
    public static func oklch(_ c: RGBA) -> String {
        let lab = OKLab(c), gray = lab.chroma < 0.0005
        let alpha = byte(c.a) < 255 ? " / \(number(c.a, 2))" : ""
        return "oklch(\(number(lab.l * 100, 1))% \(gray ? "0" : number(lab.chroma, 3)) \(gray ? "0" : number(lab.hue, 1))\(alpha))"
    }

    /// "Color(red: 1, green: 0.31, blue: 0.122)"
    public static func swiftUI(_ c: RGBA) -> String {
        let alpha = byte(c.a) < 255 ? ", opacity: \(number(c.a, 2))" : ""
        return "Color(red: \(number(c.r, 3)), green: \(number(c.g, 3)), blue: \(number(c.b, 3))\(alpha))"
    }

    // MARK: Reading

    /// Reads hex with or without "#" (3, 4, 6, or 8 digits), rgb(), rgba(), "255, 79, 31", and oklch().
    public static func parse(_ text: String) -> RGBA? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ";"))).lowercased()
        if s.hasPrefix("oklch(") { return parseOKLCH(s) }
        if s.hasPrefix("rgb") || s.contains(",") { return parseRGB(s) }
        return parseHex(s)
    }

    private static func parseHex(_ s: String) -> RGBA? {
        var digits = s.hasPrefix("#") ? String(s.dropFirst()) : s.hasPrefix("0x") ? String(s.dropFirst(2)) : s
        guard digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        if digits.count == 3 || digits.count == 4 { digits = digits.map { "\($0)\($0)" }.joined() }
        if digits.count == 6 { digits += "ff" }
        guard digits.count == 8, let v = UInt32(digits, radix: 16) else { return nil }
        return RGBA(hex: v >> 8, alpha: Double(v & 0xFF) / 255)
    }

    private static func parseRGB(_ s: String) -> RGBA? {
        guard let parts = arguments(s, names: ["rgb", "rgba"]), parts.count == 3 || parts.count == 4 else { return nil }
        let channels = parts.prefix(3).compactMap { part -> Double? in
            part.hasSuffix("%") ? Double(part.dropLast()).map { $0 / 100 } : Double(part).map { $0 / 255 }
        }
        let alpha = parts.count == 4 ? fraction(parts[3]) : 1
        guard channels.count == 3, let alpha, (channels + [alpha]).allSatisfy({ (0...1).contains($0) }) else { return nil }
        return RGBA(channels[0], channels[1], channels[2], alpha)
    }

    private static func parseOKLCH(_ s: String) -> RGBA? {
        guard let parts = arguments(s, names: ["oklch"]), parts.count == 3 || parts.count == 4,
              let l = fraction(parts[0]), (0...1).contains(l) else { return nil }
        // 100% chroma is 0.4 in CSS.
        let chroma = parts[1].hasSuffix("%") ? Double(parts[1].dropLast()).map { $0 * 0.004 } : Double(parts[1])
        let hue = parts[2] == "none" ? 0 : Double(parts[2].replacingOccurrences(of: "deg", with: ""))
        let alpha = parts.count == 4 ? fraction(parts[3]) : 1
        guard let chroma, let hue, let alpha, chroma >= 0, hue.isFinite, (0...1).contains(alpha) else { return nil }
        return OKLab(l: l, chroma: chroma, hue: hue, alpha: alpha).rgba
    }

    /// The values between the parentheses of one of the named functions, or of a bare list.
    private static func arguments(_ s: String, names: [String]) -> [String]? {
        var body = Substring(s)
        if let open = s.firstIndex(of: "(") {
            guard names.contains(s[..<open].trimmingCharacters(in: .whitespaces)), s.hasSuffix(")") else { return nil }
            body = s[s.index(after: open)...].dropLast()
        } else if s.contains(where: \.isLetter) { return nil }
        return body.split { $0 == "," || $0 == "/" || $0.isWhitespace }.map(String.init)
    }

    private static func fraction(_ s: String) -> Double? {
        s.hasSuffix("%") ? Double(s.dropLast()).map { $0 / 100 } : Double(s)
    }

    private static func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }

    /// Rounded, without trailing zeros, and always with a decimal point.
    private static func number(_ v: Double, _ digits: Int) -> String {
        var s = String(format: "%.\(digits)f", v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s == "-0" ? "0" : s
    }
}
