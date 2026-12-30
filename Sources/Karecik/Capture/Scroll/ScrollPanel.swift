import SwiftUI

/// What the control beside the scrolling area shows.
@Observable
final class ScrollPanelModel {
    enum Phase { case choosing, needsAccess, scrolling, nothingMoved }
    enum Direction: String { case down, up }
    enum Event {
        case auto, manual, done, cancel
        case openAccess, accessGranted
        case keepStill, again
        case finished
        case failed(Error)
    }

    var phase = Phase.choosing
    var isAuto = false
    var direction = Direction.down
    var preview: CGImage?
    /// Pixels.
    var height = 0
    var isTooFast = false
    @ObservationIgnored var send: (Event) -> Void = { _ in }
}

struct ScrollPanel: View {
    @Bindable var model: ScrollPanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch model.phase {
            case .choosing: chooser
            case .needsAccess: access
            case .scrolling: progress
            case .nothingMoved: nothing
            }
        }
        .padding(Theme.s3)
        .frame(width: 232)
        .animation(reduceMotion ? nil : Theme.snap, value: model.phase)
    }

    // MARK: Choosing

    private var chooser: some View {
        VStack(spacing: Theme.s2) {
            choice(Text("Auto"), Text("Scrolls to the end for you"), symbol: "arrow.down.to.line", flipped: model.direction == .up) { model.send(.auto) }
                .keyboardShortcut(.defaultAction)
                .help(Text("Scroll automatically (Return)"))
            choice(Text("I’ll scroll"), Text("By hand, up or down"), symbol: "hand.draw") { model.send(.manual) }
                .help(Text("Scroll by hand"))
            HStack {
                Picker(selection: $model.direction) {
                    Image(systemName: "arrow.down").tag(ScrollPanelModel.Direction.down).accessibilityLabel(Text("Down"))
                    Image(systemName: "arrow.up").tag(ScrollPanelModel.Direction.up).accessibilityLabel(Text("Up"))
                } label: { Text("Auto direction") }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help(Text("Direction of Auto"))
                Spacer()
                cancel
            }
            .padding(.top, Theme.s1)
        }
    }

    private func choice(_ title: Text, _ detail: Text, symbol: String, flipped: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.s3) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.ember)
                    .rotationEffect(.degrees(flipped ? 180 : 0))
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    title.font(.system(size: 13, weight: .semibold))
                    detail.font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(ChoiceButtonStyle())
    }

    private var cancel: some View {
        Button { model.send(.cancel) } label: { Text("Cancel") }
            .buttonStyle(PanelButtonStyle())
            .keyboardShortcut(.cancelAction)
            .help(Text("Cancel (Esc)"))
    }

    // MARK: Permission

    private var access: some View {
        VStack(alignment: .leading, spacing: Theme.s3) {
            Text("Auto needs Accessibility to turn the scroll wheel for you.")
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
            Button { model.send(.openAccess) } label: { Text("Open Settings").frame(maxWidth: .infinity) }
                .buttonStyle(PanelButtonStyle(isProminent: true))
                .keyboardShortcut(.defaultAction)
            HStack {
                Button { model.send(.manual) } label: { Text("I’ll scroll") }
                    .buttonStyle(PanelButtonStyle())
                Spacer()
                cancel
            }
        }
    }

    // MARK: Scrolling

    private var progress: some View {
        VStack(spacing: Theme.s3) {
            ScrollStrip(preview: model.preview, isUp: model.direction == .up)
            VStack(spacing: 2) {
                Text("\(model.height) px")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .contentTransition(.numericText(value: Double(model.height)))
                    .animation(reduceMotion ? nil : Theme.snap, value: model.height)
                hint.font(.system(size: 11)).foregroundStyle(model.isTooFast ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.secondary))
            }
            HStack {
                cancel
                Spacer()
                Button { model.send(.done) } label: { Text("Done").frame(minWidth: 48) }
                    .buttonStyle(PanelButtonStyle(isProminent: true))
                    .keyboardShortcut(.defaultAction)
                    .help(Text("Done (Return)"))
            }
        }
    }

    private var hint: Text {
        if model.isTooFast { return Text("Too fast. Scroll back a little.") }
        return model.isAuto ? Text("Scrolling…") : Text("Scroll up or down")
    }

    // MARK: Nothing moved

    private var nothing: some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            Text("Nothing scrolled").font(.system(size: 13, weight: .semibold))
            Text("Pick an area inside the part that scrolls, or scroll by hand.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { model.send(.again) } label: { Text("Try Again").frame(maxWidth: .infinity) }
                .buttonStyle(PanelButtonStyle(isProminent: true))
                .keyboardShortcut(.defaultAction)
                .padding(.top, Theme.s1)
            HStack {
                Button { model.send(.keepStill) } label: { Text("Keep As Is") }
                    .buttonStyle(PanelButtonStyle())
                    .help(Text("Keep the picture of the visible part"))
                Spacer()
                cancel
            }
        }
    }
}

/// The picture so far. It grows until it fills the strip, then the finished end fades out.
struct ScrollStrip: View {
    static let size = CGSize(width: 132, height: 260)
    var preview: CGImage?
    var isUp: Bool

    var body: some View {
        ZStack(alignment: isUp ? .bottom : .top) {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.primary.opacity(0.05))
            if let preview {
                let height = CGFloat(preview.height) * Self.size.width / CGFloat(preview.width)
                Image(decorative: preview, scale: 1)
                    .resizable()
                    .frame(width: Self.size.width, height: min(height, Self.size.height))
                    .mask(fade(isFull: height >= Self.size.height - 1))
                    .animation(Theme.gentle, value: preview.height)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.primary.opacity(0.1)))
        .accessibilityLabel(Text("Picture so far"))
    }

    private func fade(isFull: Bool) -> some View {
        LinearGradient(stops: [.init(color: .black.opacity(isFull ? 0 : 1), location: 0), .init(color: .black, location: 0.22)],
                       startPoint: isUp ? .bottom : .top, endPoint: isUp ? .top : .bottom)
    }
}
