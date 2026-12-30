import AppKit
import KarecikKit

/// Color values as text, in the user's format.
enum ColorText {
    static func string(_ color: RGBA, _ format: AppSettings.ColorFormat) -> String {
        switch format {
        case .hex: ColorFormat.hex(color)
        case .hexBare: ColorFormat.bareHex(color)
        case .rgb: ColorFormat.rgbValues(color)
        case .hsl: ColorFormat.hsl(color)
        case .oklch: ColorFormat.oklch(color)
        case .swiftUI: ColorFormat.swiftUI(color)
        case .cssRGB: ColorFormat.rgb(color)
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
