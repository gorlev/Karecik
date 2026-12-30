import AppKit
import AVFoundation
import Observation
import SwiftUI

/// The bar with options and the countdown, up to the moment recording starts.
final class RecordSetup {
    @Observable final class State {
        var area: ScreenArea
        var isWholeDisplay = false
        var microphoneDenied = false
        var count = 3
        init(area: ScreenArea) { self.area = area }
    }
    private enum Event { case record, cancel, wholeDisplay, microphone }

    private let chosen: ScreenArea
    private let options: RecordOptions
    private let state: State
    private var frame: AreaFrameWindow?
    private var panel: ControlPanel?

    init(area: ScreenArea, options: RecordOptions) {
        chosen = area
        self.options = options
        state = State(area: area)
    }

    /// The area to record, or nil when the user backs out.
    func run() async -> ScreenArea? {
        defer { close() }
        let (events, input) = AsyncStream.makeStream(of: Event.self)
        frame = AreaFrameWindow(state.area)
        showBar { input.yield($0) }
        for await event in events {
            switch event {
            case .cancel: return nil
            case .wholeDisplay:
                state.isWholeDisplay.toggle()
                state.area = state.isWholeDisplay ? chosen.wholeDisplay : chosen
                frame?.close()
                frame = AreaFrameWindow(state.area)
                showBar { input.yield($0) }
            case .microphone:
                if options.microphone { options.microphone = false } else { options.microphone = await allowMicrophone() }
            case .record:
                if options.usesMicrophone {
                    guard await allowMicrophone() else { options.microphone = false; continue }
                }
                return await countDown() ? state.area : nil
            }
        }
        return nil
    }

    private func close() {
        panel?.close()
        frame?.close()
    }

    private func showBar(_ send: @escaping (Event) -> Void) {
        panel?.close()
        let area = state.area, state = state, options = options
        panel = ControlPanel(place: { area.panelFrame($0, order: [.below, .above]) }) {
            RecordBarHost(options: options, state: state,
                          onWholeDisplay: { send(.wholeDisplay) }, onMicrophone: { send(.microphone) },
                          onCancel: { send(.cancel) }, onRecord: { send(.record) })
        }
        panel?.present()
    }

    private func allowMicrophone() async -> Bool {
        let isAllowed = await AVCaptureDevice.requestAccess(for: .audio)
        state.microphoneDenied = !isAllowed
        return isAllowed
    }

    /// False when cancelled with Esc or by pressing the shortcut again.
    private func countDown() async -> Bool {
        panel?.close()
        let area = state.area, state = state
        let (ticks, input) = AsyncStream.makeStream(of: Bool.self)
        panel = ControlPanel(cornerRadius: 64, place: { size in
            CGRect(x: (area.appKitRect.midX - size.width / 2).rounded(), y: (area.appKitRect.midY - size.height / 2).rounded(), width: size.width, height: size.height)
        }) { CountdownHost(state: state) { input.yield(false) } }
        panel?.present()
        let timer = Task {
            for number in [3, 2, 1] {
                state.count = number
                try await Task.sleep(for: .seconds(1))
            }
            input.yield(true)
        }
        defer { timer.cancel() }
        for await isFinished in ticks {
            // Fading out would last into the recording.
            panel?.animationBehavior = .none
            panel?.close()
            // One refresh, so the number is gone before the first frame.
            try? await Task.sleep(for: .milliseconds(60))
            return isFinished && !Task.isCancelled
        }
        return false
    }
}

private struct RecordBarHost: View {
    var options: RecordOptions
    var state: RecordSetup.State
    var onWholeDisplay: () -> Void
    var onMicrophone: () -> Void
    var onCancel: () -> Void
    var onRecord: () -> Void

    var body: some View {
        RecordBar(options: options, size: state.area.rect.size, isWholeDisplay: state.isWholeDisplay, microphoneDenied: state.microphoneDenied,
                  onWholeDisplay: onWholeDisplay, onMicrophone: onMicrophone,
                  onMicrophoneSettings: { Permissions.openSettings("Privacy_Microphone") }, onCancel: onCancel, onRecord: onRecord)
    }
}

private struct CountdownHost: View {
    var state: RecordSetup.State
    var onCancel: () -> Void

    var body: some View {
        CountdownView(number: state.count)
            .background {
                Button(action: onCancel) { Text("Cancel") }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
    }
}
