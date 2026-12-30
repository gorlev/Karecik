import AVFoundation
import KarecikKit
import ScreenCaptureKit

/// Feeds the screen, the system sound, and the microphone into a movie writer.
nonisolated final class CaptureEngine: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    struct Setup: Sendable {
        var displayID: CGDirectDisplayID
        /// Points inside the display, origin top left.
        var rect: CGRect
        var showsCursor: Bool
        /// Karecik's own controls. Everything else on screen is recorded.
        var hiddenWindows: Set<CGWindowID>
    }

    enum Failure: LocalizedError {
        case displayGone
        var errorDescription: String? { String(localized: "The display is no longer connected.") }
    }

    private let writer: MovieWriter
    private let queue = DispatchQueue(label: "karecik.capture", qos: .userInteractive)
    private var stream: SCStream?
    private var microphone: MicrophoneSource?
    /// The stream ended on its own: the display went away, or the user stopped it in the menu bar.
    private let onInterruption: @Sendable () -> Void

    init(writer: MovieWriter, onInterruption: @escaping @Sendable () -> Void) {
        self.writer = writer
        self.onInterruption = onInterruption
    }

    func start(_ setup: Setup) async throws {
        let content = try await Self.content(listing: setup.hiddenWindows)
        guard let display = content.displays.first(where: { $0.displayID == setup.displayID }) else { throw Failure.displayGone }
        let hidden = content.windows.filter { setup.hiddenWindows.contains($0.windowID) }
        let filter = SCContentFilter(display: display, excludingWindows: hidden)

        let configuration = SCStreamConfiguration()
        configuration.sourceRect = setup.rect
        configuration.width = writer.options.width
        configuration.height = writer.options.height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(writer.options.framesPerSecond))
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.colorSpaceName = CGColorSpace.itur_709
        configuration.showsCursor = setup.showsCursor
        configuration.queueDepth = 6
        configuration.capturesAudio = writer.options.systemAudio
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        configuration.excludesCurrentProcessAudio = true
        if #available(macOS 15, *) { configuration.captureMicrophone = writer.options.microphone }

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        if writer.options.systemAudio { try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue) }
        if writer.options.microphone {
            if #available(macOS 15, *) {
                try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue)
            } else {
                microphone = try MicrophoneSource(queue: queue) { [writer] in writer.append($0, to: .microphone) }
            }
        }
        self.stream = stream
        do {
            try await stream.startCapture()
            microphone?.start()
        } catch {
            await stop()
            throw error
        }
    }

    /// A window shown a moment ago may not be listed yet, and would then be in the recording.
    private static func content(listing windows: Set<CGWindowID>) async throws -> SCShareableContent {
        for _ in 0..<10 {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            if windows.isSubset(of: content.windows.map(\.windowID)) { return content }
            try await Task.sleep(for: .milliseconds(50))
        }
        return try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
    }

    /// Safe to call more than once, and after the stream ended by itself.
    func stop() async {
        microphone?.stop()
        microphone = nil
        let running = stream
        stream = nil
        try? await running?.stopCapture()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        switch type {
        case .screen:
            // Frames without a new picture arrive too, marked idle or blank.
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]]
            guard let raw = attachments?.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete else { return }
            writer.append(sample, to: .video)
        case .audio: writer.append(sample, to: .systemAudio)
        case .microphone: writer.append(sample, to: .microphone)
        @unknown default: break
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) { onInterruption() }
}

/// Microphone on macOS 14, where ScreenCaptureKit has none.
nonisolated private final class MicrophoneSource: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let deliver: (CMSampleBuffer) -> Void

    enum Failure: LocalizedError {
        case noMicrophone
        var errorDescription: String? { String(localized: "No microphone found.") }
    }

    init(queue: DispatchQueue, deliver: @escaping (CMSampleBuffer) -> Void) throws {
        self.deliver = deliver
        super.init()
        guard let device = AVCaptureDevice.default(for: .audio) else { throw Failure.noMicrophone }
        let input = try AVCaptureDeviceInput(device: device), output = AVCaptureAudioDataOutput()
        guard session.canAddInput(input), session.canAddOutput(output) else { throw Failure.noMicrophone }
        session.addInput(input)
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
    }

    func start() { session.startRunning() }
    func stop() { session.stopRunning() }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        // The session may run on the microphone's own clock. The movie runs on the host clock.
        let host = CMClockGetHostTimeClock()
        guard let clock = session.synchronizationClock, clock != host else { return deliver(sample) }
        let time = CMSyncConvertTime(sample.presentationTimeStamp, from: clock, to: host)
        guard var timings = try? sample.sampleTimingInfos(), let first = timings.first else { return }
        for i in timings.indices { timings[i].presentationTimeStamp = time + (timings[i].presentationTimeStamp - first.presentationTimeStamp) }
        if let moved = try? CMSampleBuffer(copying: sample, withNewTiming: timings) { deliver(moved) }
    }
}
