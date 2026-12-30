import AppKit
import KarecikKit

/// One scrolling capture, from the choice of mode to the finished picture.
final class ScrollSession {
    private let area: ScreenArea
    private let model = ScrollPanelModel()
    private var stitcher: Stitcher
    private var panel: FloatingPanel?
    private var frame: AreaFrameWindow?
    private var worker: Task<Void, Never>?
    private var accessCheck: Task<Void, Never>?

    init(area: ScreenArea) {
        self.area = area
        stitcher = Self.makeStitcher(area)
    }

    private static func makeStitcher(_ area: ScreenArea) -> Stitcher {
        Stitcher(options: .init(maxHeight: max(AppSettings.shared.maxScrollHeight, Int(area.rect.height * area.scale)),
                                scrollBarWidth: Int(16 * area.scale)))
    }

    /// nil when the user cancels.
    func run() async throws -> CGImage? {
        let (events, input) = AsyncStream.makeStream(of: ScrollPanelModel.Event.self)
        model.send = { input.yield($0) }
        let area = area
        frame = AreaFrameWindow(area)
        panel = FloatingPanel(place: { area.panelFrame($0, order: [.right, .left, .below, .above]) }) { ScrollPanel(model: model) }
        panel?.present()
        defer { close() }

        for await event in events {
            switch event {
            case .auto:
                guard Permissions.accessibility else {
                    model.phase = .needsAccess
                    waitForAccess()
                    continue
                }
                start(auto: true)
            case .manual: start(auto: false)
            case .openAccess: openAccessSettings()
            case .accessGranted: if model.phase == .needsAccess { model.phase = .choosing; panel?.present() }
            case .again: model.phase = .choosing
            case .keepStill: return stitcher.image()
            case .cancel: return nil
            case .failed(let error): throw error
            case .done, .finished:
                guard model.phase == .scrolling else { continue }
                await stopWorker()
                if stitcher.hasMoved { return stitcher.image() }
                model.phase = .nothingMoved
                panel?.present()
            }
        }
        // The stream ends when the surrounding task is cancelled.
        await stopWorker()
        return nil
    }

    private func close() {
        worker?.cancel()
        accessCheck?.cancel()
        panel?.close()
        frame?.close()
        model.send = { _ in }
    }

    private func stopWorker() async {
        worker?.cancel()
        await worker?.value
        worker = nil
    }

    // MARK: Accessibility

    private func openAccessSettings() {
        // Adds Karecik to the list, so that only the switch is left to flip.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) { Permissions.openSettings("Privacy_Accessibility") }
    }

    private func waitForAccess() {
        accessCheck?.cancel()
        accessCheck = Task { [model] in
            while !Task.isCancelled, !Permissions.accessibility { try? await Task.sleep(for: .milliseconds(700)) }
            if !Task.isCancelled { model.send(.accessGranted) }
        }
    }

    // MARK: Scrolling

    private func start(auto: Bool) {
        accessCheck?.cancel()
        stitcher = Self.makeStitcher(area)
        model.preview = nil
        model.height = 0
        model.isTooFast = false
        model.isAuto = auto
        model.phase = .scrolling
        worker = Task { [model] in
            do {
                if auto { try await scrollToEnd() } else { try await follow() }
                if !Task.isCancelled { model.send(.finished) }
            } catch {
                if !Task.isCancelled, !(error is CancellationError) { model.send(.failed(error)) }
            }
        }
    }

    private func addFrame(expected: Int? = nil) async throws -> Stitcher.Outcome {
        let image = try await CaptureService.shared.grab(area)
        try Task.checkCancellation()
        let stitcher = stitcher
        let target = CGSize(width: ScrollStrip.size.width * 2, height: ScrollStrip.size.height * 2)
        let (outcome, preview) = await Task.detached(priority: .userInitiated) {
            let outcome = stitcher.add(image, expected: expected).outcome
            switch outcome {
            case .first, .moved, .full: return (outcome, stitcher.preview(width: Int(target.width), maxHeight: Int(target.height)))
            case .still, .dropped: return (outcome, nil)
            }
        }.value
        if let preview { model.preview = preview }
        model.height = stitcher.height
        return outcome
    }

    /// The user scrolls. Frames follow as fast as they come, with a short rest for the processor.
    private func follow() async throws {
        var dropped = 0
        while !Task.isCancelled {
            let started = ContinuousClock.now
            switch try await addFrame() {
            case .full: return
            case .dropped: dropped += 1
            case .moved(let offset):
                dropped = 0
                model.direction = offset < 0 ? .up : .down
            case .first, .still: dropped = 0
            }
            model.isTooFast = dropped >= 2
            try await Task.sleep(until: started + .milliseconds(70))
        }
    }

    /// Karecik scrolls. Each step is a third of the area: enough overlap to match well, and the
    /// part under the pointer, where hover effects show, is never the part that gets painted.
    private func scrollToEnd() async throws {
        let wheel = ScrollWheel(over: area)
        defer { wheel.restorePointer() }
        let sign = model.direction == .down ? 1 : -1
        var step = min(500, max(24, Int(area.rect.height * 0.33)))
        var idle = 0, retreats = 0
        // Some apps scroll faster or slower than asked. Learn how much.
        var gain = 1.0
        _ = try await addFrame()

        while !Task.isCancelled {
            try await wheel.scroll(sign * step)
            // Longer waits after a standstill give endless pages time to load more.
            try await Task.sleep(for: .milliseconds([90, 300, 600][min(idle, 2)]))
            let expected = Int(Double(sign * step) * area.scale * gain)
            var outcome = try await addFrame(expected: expected)
            for _ in 0..<2 where outcome == .dropped {
                try await Task.sleep(for: .milliseconds(160))
                outcome = try await addFrame(expected: expected)
            }
            switch outcome {
            case .full: return
            case .moved(let offset):
                idle = 0
                let measured = Double(offset) / (Double(sign * step) * area.scale)
                if measured > 0.1 { gain = min(4, measured) }
                let ideal = area.rect.height * 0.33 / gain
                step = min(500, max(12, Int(ideal)))
            case .first, .still:
                idle += 1
                if idle == 3 { return }
            case .dropped:
                // Too far or the page changed. Go back a bit and take smaller steps.
                retreats += 1
                if retreats == 5 { return }
                try await wheel.scroll(-sign * step * 2 / 3)
                step = max(12, step / 2)
            }
        }
    }
}
