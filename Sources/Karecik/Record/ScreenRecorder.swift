import AppKit
import AVFoundation
import KarecikKit
import Observation
import SwiftUI

/// Records an area of the screen to MP4 or GIF: choose, count down, record, save.
@Observable
final class ScreenRecorder {
    static let shared = ScreenRecorder()
    static var snapshots: [Snapshot] { RecordSnapshots.all }

    private(set) var isRecording = false
    private(set) var isPaused = false
    private(set) var isSaving = false
    /// Recorded seconds without pauses, for the pill and the menu bar.
    private(set) var elapsed: TimeInterval = 0
    /// 0...1 while a GIF is made.
    private(set) var savingProgress: Double?

    @ObservationIgnored private var preparation: Task<Void, Never>?
    @ObservationIgnored private var session: Session?
    @ObservationIgnored private var clockTick: Timer?
    @ObservationIgnored private var saving: Task<Void, Never>?

    /// Everything that exists only while recording.
    private struct Session {
        var writer: MovieWriter
        var engine: CaptureEngine
        var folder: URL
        var isGIF: Bool
        var screen: NSScreen?
        var panel: ControlPanel
        var overlays: [NSWindow]
        var quitObserver: NSObjectProtocol?
    }

    init() {}

    /// A state to draw, for snapshots.
    init(elapsed: TimeInterval, isPaused: Bool = false, isSaving: Bool = false) {
        self.elapsed = elapsed
        self.isPaused = isPaused
        self.isSaving = isSaving
        isRecording = true
    }

    /// Starts with an area selection, or stops and saves the running recording.
    func toggle() {
        if isSaving { return }
        if isRecording { stop(); return }
        // A second press while choosing or counting down backs out.
        if let preparation { preparation.cancel(); return }
        guard Permissions.screenRecording else { OnboardingController.showPermission(); return }
        preparation = Task {
            defer { preparation = nil }
            do { try await prepare() }
            catch is CancellationError {}
            catch { report(error) }
        }
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let minutes = String(format: total >= 3600 ? "%02d" : "%d", total / 60 % 60), rest = String(format: "%02d", total % 60)
        return total >= 3600 ? "\(total / 3600):\(minutes):\(rest)" : "\(minutes):\(rest)"
    }

    private func report(_ error: Error) {
        Toast.show(String(localized: "Recording failed"), detail: error.localizedDescription, symbol: "exclamationmark.triangle")
    }

    // MARK: Preparing

    private func prepare() async throws {
        guard let chosen = try await CaptureService.shared.selectArea(prompt: String(localized: "Select what to record")) else { return }
        let options = RecordOptions()
        guard let area = await RecordSetup(area: chosen, options: options).run() else { return }
        try Task.checkCancellation()
        try await start(area, options)
    }

    private func start(_ area: ScreenArea, _ options: RecordOptions) async throws {
        let folder = try RecordingFiles.makeWorkFolder()
        var overlays: [NSWindow] = [AreaFrameWindow(area)]
        if options.clicks { overlays.append(ClickRings(over: area)) }
        let panel = ControlPanel(place: { area.panelFrame($0, order: [.below, .above, .right, .left]) }) { RecordingPill(recorder: self) }
        // On screen before the stream starts: only visible windows can be left out of it.
        panel.orderFrontRegardless()

        var writer: MovieWriter?
        do {
            let isGIF = options.format == .gif
            let movie = try MovieWriter(url: folder.appendingPathComponent("recording.mp4"), options: .init(
                width: Int((area.rect.width * area.scale).rounded()), height: Int((area.rect.height * area.scale).rounded()),
                framesPerSecond: isGIF ? min(30, options.framesPerSecond) : options.framesPerSecond,
                systemAudio: options.usesSystemAudio, microphone: options.usesMicrophone))
            writer = movie
            let stopEarly: @Sendable () -> Void = { [weak self] in Task { @MainActor in self?.stop() } }
            movie.onFailure = { _ in stopEarly() }
            let engine = CaptureEngine(writer: movie, onInterruption: stopEarly)
            let hidden = ([panel] + overlays.filter { !($0 is ClickRings) }).map { CGWindowID($0.windowNumber) }
            try await engine.start(.init(displayID: area.displayID, rect: area.rect, showsCursor: options.showsCursor, hiddenWindows: Set(hidden)))
            if Task.isCancelled {
                await engine.stop()
                throw CancellationError()
            }
            session = Session(writer: movie, engine: engine, folder: folder, isGIF: isGIF, screen: area.screen, panel: panel, overlays: overlays)
        } catch {
            writer?.cancel()
            panel.close()
            overlays.forEach { $0.close() }
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        session?.quitObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveBeforeQuitting() }
        }
        elapsed = 0
        isPaused = false
        isRecording = true
        clockTick = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        guard let session else { return }
        // Whole seconds only, so views redraw once a second.
        let seconds = session.writer.length().rounded(.down)
        if seconds != elapsed { elapsed = seconds }
    }

    // MARK: Recording

    func togglePause() {
        guard let session, isRecording, !isSaving else { return }
        if isPaused { session.writer.resume() } else { session.writer.pause() }
        isPaused.toggle()
    }

    /// Stops without keeping anything.
    func discard() {
        guard let session = beginClosing() else { return }
        session.panel.close()
        Task {
            await session.engine.stop()
            session.writer.cancel()
            try? FileManager.default.removeItem(at: session.folder)
            reset()
            Toast.show(String(localized: "Recording discarded"), symbol: "trash")
        }
    }

    private func stop() {
        guard let session = beginClosing() else { return }
        let end = MovieWriter.now
        saving = Task {
            defer { saving = nil }
            do {
                await session.engine.stop()
                let movie = try await session.writer.finish(at: end)
                // Two tracks are still a good recording, so a failed mix is not an error.
                try? await AudioMixdown.apply(to: movie)
                let report: @Sendable (Double) -> Void = { value in Task { @MainActor in self.savingProgress = value } }
                let made = try await RecordingFiles.export(movie, isGIF: session.isGIF, range: nil, progress: session.isGIF ? report : nil)
                let settings = AppSettings.shared
                let file = try RecordingFiles.deliver(made, to: settings.saveFolder, template: settings.filenameTemplate)
                session.panel.close()
                reset()
                ResultCardController.show(file: file, movie: movie, on: session.screen)
            } catch {
                session.panel.close()
                reset()
                try? FileManager.default.removeItem(at: session.folder)
                self.report(error)
            }
        }
    }

    /// Waits for a stopped recording to reach its folder.
    func finishSaving() async { await saving?.value }

    /// Takes the session, so that no second stop, discard, or stream error can end it again.
    private func beginClosing() -> Session? {
        guard let session, isRecording, !isSaving else { return nil }
        self.session = nil
        isSaving = true
        clockTick?.invalidate()
        clockTick = nil
        session.overlays.forEach { $0.close() }
        if let observer = session.quitObserver { NotificationCenter.default.removeObserver(observer) }
        return session
    }

    private func reset() {
        isRecording = false
        isPaused = false
        isSaving = false
        savingProgress = nil
        elapsed = 0
    }

    /// Quitting must not lose the recording. Blocks for a moment while the movie closes; it is
    /// saved as MP4 even when a GIF was asked for, since that would take too long.
    private func saveBeforeQuitting() {
        guard let session = beginClosing() else { return }
        let folder = AppSettings.shared.saveFolder, template = AppSettings.shared.filenameTemplate
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            if let movie = try? await session.writer.finish() { _ = try? RecordingFiles.deliver(movie, to: folder, template: template) }
            try? FileManager.default.removeItem(at: session.folder)
            done.signal()
        }
        _ = done.wait(timeout: .now() + 5)
    }
}
