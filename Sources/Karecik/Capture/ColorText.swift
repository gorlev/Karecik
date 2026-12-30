import AppKit
import KarecikKit

/// Color values as text, in the user's format.
enum ColorText {
    static func string(_ c: RGBA, _ format: AppSettings.ColorFormat) -> String {
        let r = Int((c.r * 255).rounded()), g = Int((c.g * 255).rounded()), b = Int((c.b * 255).rounded())
        switch format {
        case .hex: return String(format: "#%02X%02X%02X", r, g, b)
        case .hexBare: return String(format: "%02X%02X%02X", r, g, b)
        default: return "\(r), \(g), \(b)"
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
