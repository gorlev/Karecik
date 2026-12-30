import AppKit
import KarecikKit
import SwiftUI

/// The look of Karecik: one warm accent ("ember"), system grays, generous rounding, short springs.
enum Theme {
    static let ember = Color(red: 1, green: 0.31, blue: 0.12)
    static let emberNS = NSColor(srgbRed: 1, green: 0.31, blue: 0.12, alpha: 1)
    /// Dark ink used by HUDs drawn over the screen, in both appearances.
    static let ink = Color(red: 0.07, green: 0.075, blue: 0.09)

    // Spacing on a 4 pt grid.
    static let s1: CGFloat = 4, s2: CGFloat = 8, s3: CGFloat = 12, s4: CGFloat = 16, s6: CGFloat = 24, s8: CGFloat = 32
    static let radius: CGFloat = 12

    static let snap = Animation.spring(response: 0.28, dampingFraction: 0.78)
    static let gentle = Animation.spring(response: 0.5, dampingFraction: 0.85)
}

extension View {
    /// Floating bar or card: Liquid Glass on macOS 26, material before that.
    @ViewBuilder func floatingSurface(cornerRadius: CGFloat = Theme.radius) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if Snapshots.isRunning {
            // Glass and materials need the window server, so off-screen renders get a plain fill.
            background(Color(nsColor: .controlBackgroundColor), in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.1)))
                .shadow(color: .black.opacity(0.18), radius: 14, y: 5)
        } else if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.08)))
                .shadow(color: .black.opacity(0.22), radius: 18, y: 6)
        }
    }

    /// Dark readout drawn over live screen content (sizes, colors, hints).
    func hud() -> some View {
        font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.s2).padding(.vertical, Theme.s1)
            .background(Theme.ink.opacity(0.88), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

extension RGBA {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
    var nsColor: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
}
