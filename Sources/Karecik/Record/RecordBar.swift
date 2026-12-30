import SwiftUI

/// Options shown under the chosen area before recording.
struct RecordBar: View {
    @Bindable var options: RecordOptions
    var size: CGSize
    var isWholeDisplay: Bool
    var microphoneDenied = false
    var onWholeDisplay: () -> Void = {}
    var onMicrophone: () -> Void = {}
    var onMicrophoneSettings: () -> Void = {}
    var onCancel: () -> Void = {}
    var onRecord: () -> Void = {}

    var body: some View {
        VStack(spacing: Theme.s2) {
            HStack(spacing: Theme.s2) {
                Button(action: onCancel) { Image(systemName: "xmark") }
                    .buttonStyle(PanelIconStyle())
                    .keyboardShortcut(.cancelAction)
                    .help(Text("Cancel (Esc)"))
                    .accessibilityLabel(Text("Cancel"))
                Text(verbatim: "\(Int(size.width)) × \(Int(size.height))")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("Size"))
                Button(action: onWholeDisplay) { Image(systemName: "rectangle.inset.filled") }
                    .buttonStyle(PanelIconStyle(isOn: isWholeDisplay))
                    .help(Text("Record the full screen"))
                    .accessibilityLabel(Text("Full screen"))
                divider
                Picker(selection: $options.format) {
                    Text(verbatim: "MP4").tag(AppSettings.RecordFormat.mp4)
                    Text(verbatim: "GIF").tag(AppSettings.RecordFormat.gif)
                } label: { Text("Format") }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help(Text("File format"))
                divider
                HStack(spacing: 2) {
                    toggle(Text("Microphone"), "mic", "mic.slash", isOn: options.usesMicrophone, action: onMicrophone)
                        .disabled(options.format == .gif)
                    toggle(Text("System audio"), "speaker.wave.2", "speaker.slash", isOn: options.usesSystemAudio) { options.systemAudio.toggle() }
                        .disabled(options.format == .gif)
                    toggle(Text("Highlight clicks"), "cursorarrow.click.2", "cursorarrow.click.2", isOn: options.clicks) { options.clicks.toggle() }
                    toggle(Text("Show pointer"), "cursorarrow", "cursorarrow.slash", isOn: options.showsCursor) { options.showsCursor.toggle() }
                }
                divider
                Button(action: onRecord) {
                    HStack(spacing: 6) {
                        Circle().fill(.white).frame(width: 8, height: 8)
                        Text(String(localized: "record.button", defaultValue: "Record")).fixedSize()
                    }
                }
                .buttonStyle(PanelButtonStyle(isProminent: true))
                .keyboardShortcut(.defaultAction)
                .help(Text("Start recording (Return)"))
            }
            if microphoneDenied {
                HStack(spacing: Theme.s2) {
                    Image(systemName: "mic.slash").foregroundStyle(Theme.ember)
                    Text("Karecik is not allowed to use the microphone.").font(.system(size: 12))
                    Spacer()
                    Button(action: onMicrophoneSettings) { Text("Open Settings") }.buttonStyle(PanelButtonStyle())
                }
                .padding(.leading, Theme.s2)
            }
        }
        .padding(Theme.s2)
    }

    private var divider: some View {
        Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 18)
    }

    private func toggle(_ label: Text, _ on: String, _ off: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: isOn ? on : off) }
            .buttonStyle(PanelIconStyle(isOn: isOn))
            .help(label)
            .accessibilityLabel(label)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Large number before the recording starts.
struct CountdownView: View {
    var number: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(Theme.ink.opacity(0.82))
            Circle().strokeBorder(.white.opacity(0.14))
            Text(verbatim: "\(number)")
                .font(.system(size: 64, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .id(number)
                .transition(reduceMotion ? .opacity : .scale(scale: 1.5).combined(with: .opacity))
        }
        .frame(width: 128, height: 128)
        .animation(reduceMotion ? nil : Theme.snap, value: number)
        .accessibilityElement()
        .accessibilityLabel(Text("Recording starts in \(number)"))
    }
}

/// Time and controls while recording.
struct RecordingPill: View {
    var recorder: ScreenRecorder

    var body: some View {
        HStack(spacing: Theme.s1) {
            if recorder.isSaving {
                ProgressView(value: recorder.savingProgress)
                    .progressViewStyle(.circular)
                    .controlSize(.small)
                    .tint(Theme.ember)
                    .padding(.horizontal, Theme.s2)
                Text("Saving…").font(.system(size: 13, weight: .medium)).padding(.trailing, Theme.s3)
            } else {
                RecordingDot(isPaused: recorder.isPaused).padding(.leading, Theme.s2)
                Text(verbatim: ScreenRecorder.clock(recorder.elapsed))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(recorder.isPaused ? .secondary : .primary)
                    .frame(minWidth: 40, alignment: .leading)
                    .padding(.trailing, Theme.s1)
                Button { recorder.togglePause() } label: { Image(systemName: recorder.isPaused ? "play.fill" : "pause.fill") }
                    .buttonStyle(PanelIconStyle())
                    .help(recorder.isPaused ? Text("Resume") : Text("Pause"))
                    .accessibilityLabel(recorder.isPaused ? Text("Resume") : Text("Pause"))
                Button { recorder.discard() } label: { Image(systemName: "trash") }
                    .buttonStyle(PanelIconStyle())
                    .help(Text("Discard the recording"))
                    .accessibilityLabel(Text("Discard"))
                Button { recorder.toggle() } label: {
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 9, height: 9)
                        Text("Stop").fixedSize()
                    }
                }
                .buttonStyle(PanelButtonStyle(isProminent: true))
                .help([String(localized: "Stop and save"), AppSettings.shared.hotkey(for: .recordScreen)?.label].compactMap { $0 }.joined(separator: "  "))
            }
        }
        .frame(height: 28)
        .padding(6)
    }
}

private struct RecordingDot: View {
    var isPaused: Bool
    @State private var isDim = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(isPaused ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.ember))
            .frame(width: 9, height: 9)
            .opacity(isDim && !isPaused ? 0.35 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(), value: isDim)
            .onAppear { isDim = !reduceMotion }
            .accessibilityHidden(true)
    }
}
