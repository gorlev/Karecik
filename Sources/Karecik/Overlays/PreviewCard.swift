import SwiftUI

/// What the card after a capture can do.
struct PreviewCardActions {
    var copy: () -> Void = {}
    var save: () -> Void = {}
    var edit: () -> Void = {}
    var pin: () -> Void = {}
    var copyText: () -> Void = {}
    /// nil hides the button: upload is off.
    var upload: (() -> Void)?
    var close: () -> Void = {}
}

@Observable
final class PreviewCardState {
    var shown = false
    var hovered = false
    /// Horizontal offset while being swiped away.
    var swipe: CGFloat = 0
    /// The action that just succeeded, which shows a check.
    var done: Done?
    enum Done { case copy, save }

    init(shown: Bool = false, hovered: Bool = false, done: Done? = nil) {
        self.shown = shown
        self.hovered = hovered
        self.done = done
    }
}

struct PreviewCard<Catcher: View>: View {
    let image: CGImage
    let size: CGSize
    let state: PreviewCardState
    let actions: PreviewCardActions
    /// Sits under the buttons and handles click, drag, and swipe.
    @ViewBuilder var catcher: () -> Catcher

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flash = 0.0

    static func size(for image: CGImage) -> CGSize {
        let aspect = CGFloat(image.width) / CGFloat(max(image.height, 1))
        let fit = aspect > 232 / 164 ? CGSize(width: 232, height: 232 / aspect) : CGSize(width: 164 * aspect, height: 164)
        // Room for the buttons even when the picture is a sliver.
        return CGSize(width: max(fit.width, 200).rounded(), height: max(fit.height, 128).rounded())
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack {
            Theme.ink
            Image(decorative: image, scale: 1)
                .resizable().interpolation(.high).scaledToFit()
                .allowsHitTesting(false)
            Color.white.opacity(flash).allowsHitTesting(false)
            catcher()
            if state.hovered { controls.transition(.opacity) }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.85), lineWidth: 2))
        .overlay(shape.strokeBorder(.black.opacity(0.2), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.3), radius: 14, y: 7)
        .scaleEffect(state.hovered && !reduceMotion ? 1.025 : 1)
        .rotationEffect(.degrees(state.shown || reduceMotion ? 0 : -7), anchor: .bottomLeading)
        .offset(x: state.swipe + (state.shown || reduceMotion ? 0 : -(size.width + 48)))
        .opacity(state.shown ? Double(1 + min(state.swipe, 0) / 180) : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.72), value: state.shown)
        .animation(Theme.snap, value: state.hovered)
        .onChange(of: state.shown) { _, shown in
            guard shown, !reduceMotion else { return }
            // The picture lands with a brief flash, like the shutter that made it.
            flash = 0.85
            withAnimation(.easeOut(duration: 0.5).delay(0.08)) { flash = 0 }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("New screenshot")
    }

    private var controls: some View {
        ZStack {
            Theme.ink.opacity(0.62).allowsHitTesting(false)
            VStack(spacing: Theme.s2) {
                pill(state.done == .copy ? "Copied" : "Copy", done: state.done == .copy, action: actions.copy)
                pill(state.done == .save ? "Saved" : "Save", done: state.done == .save, action: actions.save)
            }
        }
        .overlay(alignment: .topLeading) { corner("xmark", "Dismiss", actions.close) }
        .overlay(alignment: .topTrailing) { corner("pin.fill", "Pin to screen", actions.pin) }
        .overlay(alignment: .bottomLeading) { corner("pencil", "Edit", actions.edit) }
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 0) {
                if let upload = actions.upload { corner("icloud.and.arrow.up", "Upload and copy link", upload) }
                corner("text.viewfinder", "Copy text", actions.copyText)
            }
        }
    }

    private func pill(_ title: LocalizedStringKey, done: Bool, action: @escaping () -> Void) -> some View {
        CardButton(action: action) { hovered in
            HStack(spacing: Theme.s1) {
                if done { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                Text(title)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(done || hovered ? .white : Theme.ink)
            .frame(width: 104, height: 28)
            .background(done || hovered ? Theme.ember : .white.opacity(0.95), in: Capsule())
        }
    }

    private func corner(_ symbol: String, _ label: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        CardButton(action: action) { hovered in
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(hovered ? Theme.ember : Theme.ink.opacity(0.86), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.22)))
                .padding(Theme.s2 - 2)
                .contentShape(Rectangle())
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct CardButton<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: (Bool) -> Label
    @State private var hovered = false

    var body: some View {
        Button(action: action) { label(hovered) }
            .buttonStyle(.plain)
            .onHover { hovered = $0 }
    }
}
