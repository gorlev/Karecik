import SwiftUI

/// Large capsule buttons for the welcome window. Ink on light, white on dark, so ember stays an accent.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, quiet, onEmber }
    var kind = Kind.primary
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 18)
            .frame(height: 34)
            .background(background, in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Theme.snap, value: configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .primary: scheme == .dark ? Theme.ink : .white
        case .quiet: .primary
        case .onEmber: Theme.ink
        }
    }
    private var background: Color {
        switch kind {
        case .primary: scheme == .dark ? .white : Theme.ink
        case .quiet: .primary.opacity(scheme == .dark ? 0.12 : 0.07)
        case .onEmber: .white
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static func pill(_ kind: PillButtonStyle.Kind = .primary) -> PillButtonStyle { PillButtonStyle(kind: kind) }
}
