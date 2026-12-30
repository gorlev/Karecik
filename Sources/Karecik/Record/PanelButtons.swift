import SwiftUI

/// Buttons for floating panels. System buttons turn gray when a panel is not the key window,
/// which is most of the time here.
struct PanelButtonStyle: ButtonStyle {
    var isProminent = false
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        configuration.label
            .font(.system(size: 13, weight: isProminent ? .semibold : .medium))
            .foregroundStyle(isProminent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, Theme.s3)
            .frame(height: 28)
            .background {
                if isProminent {
                    shape.fill(Theme.ember).brightness(configuration.isPressed ? -0.1 : isHovered ? 0.05 : 0)
                } else {
                    shape.fill(.primary.opacity(configuration.isPressed ? 0.18 : isHovered ? 0.12 : 0.07))
                }
            }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { isHovered = $0 }
    }
}

/// Large two-line choice.
struct ChoiceButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        configuration.label
            .padding(.horizontal, Theme.s2)
            .padding(.vertical, 10)
            .background(.primary.opacity(configuration.isPressed ? 0.14 : isHovered ? 0.09 : 0.05), in: shape)
            .contentShape(shape)
            .onHover { isHovered = $0 }
    }
}

/// Square icon button. `isOn` marks a switched-on option.
struct PanelIconStyle: ButtonStyle {
    var isOn = false
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(isOn ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.primary.opacity(0.75)))
            .frame(width: 32, height: 28)
            .background(isOn ? AnyShapeStyle(Theme.ember.opacity(isHovered ? 0.22 : 0.15))
                             : AnyShapeStyle(.primary.opacity(configuration.isPressed ? 0.16 : isHovered ? 0.09 : 0)), in: shape)
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.35)
            .onHover { isHovered = $0 }
    }
}

/// Stands in for the panel's glass in off-screen renders, where glass has nothing to refract.
struct PanelStage<Content: View>: View {
    var cornerRadius: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .underPageBackgroundColor))
    }
}
