import SwiftUI

/// A keyboard key that sinks onto its base when pressed.
struct KeyCap: View {
    var label: String
    var size: CGFloat = 44
    var pressed = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var depth: CGFloat { max(2, (size * 0.075).rounded()) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
        Text(verbatim: label)
            .font(.system(size: size * (label.count > 1 ? 0.3 : 0.4), weight: .medium, design: .rounded))
            .foregroundStyle(pressed ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(minWidth: size - 12).padding(.horizontal, 6)
            .frame(height: size)
            .background(pressed ? Theme.ember : top, in: shape)
            .overlay(shape.strokeBorder(edge, lineWidth: 1))
            .offset(y: pressed ? depth : 0)
            .background {
                shape.fill(pressed ? Color(red: 0.72, green: 0.2, blue: 0.06) : base).offset(y: depth)
                    .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.1), radius: pressed ? 1 : 3, y: pressed ? 0 : 2)
            }
            .padding(.bottom, depth)
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.6), value: pressed)
    }

    private var top: Color { scheme == .dark ? Color(white: 0.27) : .white }
    private var base: Color { scheme == .dark ? Color(white: 0.13) : Color(white: 0.78) }
    private var edge: Color { scheme == .dark ? .white.opacity(0.1) : .black.opacity(0.1) }
}
