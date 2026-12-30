import SwiftUI

/// The small controls that appear on a pinned picture while the pointer is over it.
struct PinButton: View {
    var symbol: String
    var label: LocalizedStringKey
    var help: LocalizedStringKey
    var action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(hovered ? Theme.ember : Theme.ink.opacity(0.82), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.18)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(help)
        .accessibilityLabel(label)
    }
}

struct PinActionBar: View {
    var copy: () -> Void
    var edit: () -> Void

    var body: some View {
        HStack(spacing: Theme.s1) {
            PinButton(symbol: "doc.on.doc", label: "Copy", help: "Copy (⌘C)", action: copy)
            PinButton(symbol: "pencil", label: "Edit", help: "Open in the editor (Return)", action: edit)
        }
    }
}

@Observable
final class PinState {
    var opacity: Double = 1
    /// Short readout while resizing or fading.
    var readout: String?
}

struct PinOpacityControl: View {
    @Bindable var state: PinState

    var body: some View {
        HStack(spacing: Theme.s2) {
            Image(systemName: "circle.lefthalf.filled").font(.system(size: 11, weight: .semibold))
            Slider(value: $state.opacity, in: PinGeometry.opacities)
                .controlSize(.mini)
                .tint(Theme.ember)
                .accessibilityLabel("Opacity")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Theme.s2)
        .frame(width: 132, height: 26)
        .background(Theme.ink.opacity(0.82), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
        .environment(\.colorScheme, .dark)
        .help("Opacity (⌥ scroll)")
    }
}

struct PinReadout: View {
    var state: PinState

    var body: some View {
        if let text = state.readout {
            Text(text).hud().fixedSize()
        }
    }
}
