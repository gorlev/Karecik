import AppKit
import KarecikKit
import SwiftUI

/// Key caps with what they do. Shown for the first few captures and with "?".
struct HintBar: View {
    struct Hint: Identifiable {
        let keys: [String]
        let label: String
        var id: String { label }
    }
    let hints: [Hint]

    var body: some View {
        HStack(spacing: Theme.s4) {
            ForEach(hints) { hint in
                HStack(spacing: 6) {
                    HStack(spacing: 3) { ForEach(hint.keys, id: \.self, content: keyCap) }
                    Text(hint.label).foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .font(.system(size: 12))
        .fixedSize()
        .padding(.horizontal, Theme.s4).padding(.vertical, 10)
        .background(Theme.ink.opacity(0.95), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(.white.opacity(0.1)))
    }

    private func keyCap(_ key: String) -> some View {
        Text(key)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .frame(minWidth: 22, minHeight: 20)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    static func hints(for mode: OverlayMode, dragging: Bool) -> [Hint] {
        func hint(_ keys: String..., does label: String) -> Hint { Hint(keys: keys, label: label) }
        let cancel = hint("esc", does: String(localized: "Cancel"))
        if dragging {
            return [hint(String(localized: "space"), does: String(localized: "Move")), hint("⇧", does: String(localized: "Square")),
                    hint("⌥", does: String(localized: "From center")), hint("⌘", does: String(localized: "Precise")),
                    hint("Z", does: String(localized: "Zoom")), cancel]
        }
        let click = String(localized: "click"), drag = String(localized: "drag")
        switch mode {
        case .capture, .area:
            return [hint(click, does: String(localized: "Window")), hint(drag, does: String(localized: "Area")),
                    hint("F", does: String(localized: "Full screen")), hint("Z", does: String(localized: "Zoom")),
                    hint("⇥", does: String(localized: "Copy color")), hint("L", does: String(localized: "Loupe")), cancel]
        case .window:
            return [hint(click, does: String(localized: "Capture window")), hint("F", does: String(localized: "Full screen")), cancel]
        case .color:
            return [hint(click, does: String(localized: "Copy color")), hint("⇧", click, does: String(localized: "Collect more")),
                    hint("C", does: String(localized: "Format")), hint("←", "→", does: String(localized: "Move by a pixel")),
                    hint("Z", does: String(localized: "Zoom")), cancel]
        }
    }
}

/// Icon and name of the window a click would capture.
struct WindowBadge: View {
    let hover: OverlayState.Hover
    var body: some View {
        HStack(spacing: Theme.s2) {
            if let icon = hover.icon { Image(nsImage: icon).resizable().frame(width: 24, height: 24) }
            VStack(alignment: .leading, spacing: 0) {
                Text(hover.appName).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                if let title = hover.title, title != hover.appName {
                    Text(title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).truncationMode(.middle)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: 260, alignment: .leading)
        }
        .fixedSize()
        .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, Theme.s2)
        .background(Theme.ink.opacity(0.95), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }
}

struct PromptLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
            .fixedSize()
            .padding(.horizontal, Theme.s4).padding(.vertical, Theme.s2)
            .background(Theme.ink.opacity(0.95), in: Capsule())
    }
}

/// Colors collected with Shift-click.
struct SwatchTray: View {
    let colors: [RGBA]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(colors.suffix(12).enumerated()), id: \.offset) { _, color in
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color.color)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.25)))
                    .frame(width: 24, height: 24)
            }
            Text("\(colors.count)").font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.75)).padding(.horizontal, 4)
        }
        .fixedSize()
        .padding(Theme.s2)
        .background(Theme.ink.opacity(0.95), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }
}
