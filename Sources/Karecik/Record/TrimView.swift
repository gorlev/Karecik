import AVFoundation
import SwiftUI

struct TrimView: View {
    @Bindable var model: TrimModel
    var onCancel: () -> Void
    var onSave: () -> Void
    private let width: CGFloat = 440

    var body: some View {
        VStack(spacing: Theme.s3) {
            ZStack {
                Color.black.opacity(0.85)
                // Behind the player until its first frame is ready.
                if let poster = model.poster { Image(decorative: poster, scale: 2).resizable().aspectRatio(contentMode: .fit) }
                PlayerView(player: model.player)
            }
            .frame(width: width, height: 248)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onTapGesture(perform: model.togglePlaying)

            HStack(spacing: Theme.s2) {
                Button(action: model.togglePlaying) { Image(systemName: model.isPlaying ? "pause.fill" : "play.fill") }
                    .buttonStyle(PanelIconStyle())
                    .keyboardShortcut(.space, modifiers: [])
                    .help(model.isPlaying ? Text("Pause (Space)") : Text("Play (Space)"))
                    .accessibilityLabel(model.isPlaying ? Text("Pause") : Text("Play"))
                TrimStrip(model: model)
            }

            HStack(spacing: Theme.s2) {
                Text(verbatim: "\(time(model.start)) – \(time(model.end))")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                Text("\(time(model.end - model.start)) long")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: onCancel) { Text("Cancel") }
                    .buttonStyle(PanelButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .help(Text("Cancel (Esc)"))
                Button(action: onSave) { model.isSaving ? Text("Saving…") : Text("Save") }
                    .buttonStyle(PanelButtonStyle(isProminent: true))
                    .keyboardShortcut(.defaultAction)
                    .help(Text("Replace the file with this part (Return)"))
            }
            .disabled(model.isSaving)
        }
        .frame(width: width)
    }

    private func time(_ seconds: Double) -> String {
        "\(ScreenRecorder.clock(seconds))\(Locale.current.decimalSeparator ?? ".")\(Int(seconds * 10) % 10)"
    }
}

/// Film strip with a handle at each end.
struct TrimStrip: View {
    @Bindable var model: TrimModel
    private let handle: CGFloat = 12
    private let height: CGFloat = 44

    var body: some View {
        GeometryReader { proxy in
            // Handles sit outside the kept part, so time runs between their inner edges.
            let length = max(1, proxy.size.width - 2 * handle)
            let left = handle + length * model.start / model.duration, right = handle + length * model.end / model.duration
            ZStack(alignment: .topLeading) {
                film.frame(width: length, height: height - 6).clipShape(RoundedRectangle(cornerRadius: 4)).offset(x: handle, y: 3)
                shade.frame(width: max(0, left - handle), height: height - 6).offset(x: handle, y: 3)
                shade.frame(width: max(0, handle + length - right), height: height - 6).offset(x: right, y: 3)
                Rectangle()
                    .fill(.white)
                    .frame(width: 2, height: height - 6)
                    .shadow(color: .black.opacity(0.5), radius: 1)
                    .offset(x: handle + length * model.position / model.duration - 1, y: 3)
                frame.frame(width: right - left + 2 * handle, height: height).offset(x: left - handle)
                grip(isStart: true, length: length).offset(x: left - handle)
                grip(isStart: false, length: length).offset(x: right)
            }
            .contentShape(Rectangle())
            .coordinateSpace(.named("strip"))
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("strip")).onChanged {
                model.scrub(to: ($0.location.x - handle) / length * model.duration)
            })
        }
        .frame(height: height)
    }

    private var film: some View {
        HStack(spacing: 0) {
            ForEach(0..<TrimModel.frameCount, id: \.self) { i in
                Color.primary.opacity(0.08)
                    .overlay {
                        if model.frames.indices.contains(i) {
                            Image(decorative: model.frames[i], scale: 2).resizable().aspectRatio(contentMode: .fill)
                        }
                    }
                    .clipped()
            }
        }
    }

    private var shade: some View { Rectangle().fill(Theme.ink.opacity(0.6)).allowsHitTesting(false) }

    private var frame: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .strokeBorder(Theme.ember, lineWidth: 3)
            .allowsHitTesting(false)
    }

    private func grip(isStart: Bool, length: CGFloat) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: isStart ? 7 : 0, bottomLeadingRadius: isStart ? 7 : 0,
                               bottomTrailingRadius: isStart ? 0 : 7, topTrailingRadius: isStart ? 0 : 7, style: .continuous)
            .fill(Theme.ember)
            .frame(width: handle, height: height)
            .overlay { Capsule().fill(.white.opacity(0.9)).frame(width: 2, height: 14) }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("strip")).onChanged { drag in
                // The inner edge of the handle marks the time.
                let edge = drag.location.x + (isStart ? handle / 2 : -handle / 2) - handle
                let time = edge / length * model.duration
                if isStart { model.moveStart(to: time) } else { model.moveEnd(to: time) }
            })
            .accessibilityElement()
            .accessibilityLabel(isStart ? Text("Start") : Text("End"))
            .accessibilityValue(Text(verbatim: ScreenRecorder.clock(isStart ? model.start : model.end)))
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? 0.5 : -0.5
                if isStart { model.moveStart(to: model.start + step) } else { model.moveEnd(to: model.end + step) }
            }
    }
}

/// Picture of a player without system controls.
private struct PlayerView: NSViewRepresentable {
    var player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
