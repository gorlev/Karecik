import AVFoundation

/// Writes captured frames and sound into an MP4, with pause and resume.
///
/// Timestamps are those of the capture clock. All methods may be called from any thread.
public final class MovieWriter: @unchecked Sendable {
    public enum Track: Hashable, Sendable { case video, systemAudio, microphone }

    public enum Failure: LocalizedError {
        case nothingRecorded
        public var errorDescription: String? { String(localized: "No picture arrived from the screen.") }
    }

    public struct Options: Sendable {
        /// Pixels. Rounded down to even numbers, which the encoders need.
        public var width: Int
        public var height: Int
        public var framesPerSecond: Int
        public var systemAudio = false
        public var microphone = false
        public init(width: Int, height: Int, framesPerSecond: Int, systemAudio: Bool = false, microphone: Bool = false) {
            self.width = max(2, width / 2 * 2)
            self.height = max(2, height / 2 * 2)
            self.framesPerSecond = max(1, framesPerSecond)
            self.systemAudio = systemAudio
            self.microphone = microphone
        }
    }

    public let url: URL
    public let options: Options
    /// Called once, on an internal queue, when the encoder gives up (for example a full disk).
    public var onFailure: (@Sendable (Error) -> Void)?

    private let queue = DispatchQueue(label: "karecik.movie-writer")
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let pixels: AVAssetWriterInputPixelBufferAdaptor
    private var audio: [Track: AudioTrack] = [:]
    private var timeline = PauseTimeline()
    private var lastPicture: (buffer: CVPixelBuffer, time: CMTime)?
    /// A picture the encoder had no room for. Written at the end if nothing newer replaced it.
    private var pendingPicture: (buffer: CVPixelBuffer, time: CMTime)?
    private var isClosed = false
    private var reportedFailure = false

    private struct AudioTrack {
        var input: AVAssetWriterInput
        var end = CMTime.zero
        /// Sound waits here while the encoder is busy. Dropping it would be audible.
        var waiting: [CMSampleBuffer] = []
    }

    public init(url: URL, options: Options) throws {
        self.url = url
        self.options = options
        writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        video = AVAssetWriterInput(mediaType: .video, outputSettings: Self.videoSettings(options))
        video.expectsMediaDataInRealTime = true
        pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: nil)
        writer.add(video)
        for (track, isOn, channels) in [(Track.systemAudio, options.systemAudio, 2), (.microphone, options.microphone, 1)] where isOn {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: Self.audioSettings(channels: channels))
            input.expectsMediaDataInRealTime = true
            writer.add(input)
            audio[track] = AudioTrack(input: input)
        }
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
    }

    /// H.264 plays everywhere. HEVC only for pictures larger than H.264 levels reliably allow.
    static func videoSettings(_ options: Options) -> [String: Any] {
        let isLarge = max(options.width, options.height) > 4096 || options.width * options.height > 4096 * 2304
        let rate = Double(options.width * options.height * options.framesPerSecond) * (isLarge ? 0.06 : 0.09)
        return [
            AVVideoCodecKey: isLarge ? AVVideoCodecType.hevc : .h264,
            AVVideoWidthKey: options.width,
            AVVideoHeightKey: options.height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Int(min(45_000_000, max(3_000_000, rate))),
                AVVideoExpectedSourceFrameRateKey: options.framesPerSecond,
                AVVideoMaxKeyFrameIntervalDurationKey: 2,
                AVVideoAllowFrameReorderingKey: false,
            ],
        ]
    }

    static func audioSettings(channels: Int) -> [String: Any] {
        [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: channels, AVEncoderBitRateKey: 96_000 * channels]
    }

    // MARK: Recording

    public func append(_ sample: CMSampleBuffer, to track: Track) {
        guard sample.isValid else { return }
        queue.sync {
            guard !isClosed else { return }
            // The encoder works on its own time, so it may also have failed since the last sample.
            if writer.status == .writing {
                if track == .video { appendPicture(sample) } else { appendSound(sample, to: track) }
            }
            if writer.status == .failed, !reportedFailure {
                reportedFailure = true
                onFailure?(writer.error ?? CocoaError(.fileWriteUnknown))
            }
        }
    }

    public func pause(at time: CMTime = now) { queue.sync { timeline.pause(at: time) } }
    public func resume(at time: CMTime = now) { queue.sync { timeline.resume(at: time) } }

    /// Seconds recorded so far, without pauses.
    public func length(at time: CMTime = now) -> Double { queue.sync { timeline.length(at: time).seconds } }

    /// The clock ScreenCaptureKit stamps its buffers with.
    public static var now: CMTime { CMClockGetTime(CMClockGetHostTimeClock()) }

    /// Closes the movie. Removes the file and throws when there is nothing to keep.
    @discardableResult
    public func finish(at time: CMTime = now) async throws -> URL {
        let problem: Error? = queue.sync {
            guard !isClosed else { return CancellationError() }
            isClosed = true
            guard writer.status == .writing else { return writer.error ?? CocoaError(.fileWriteUnknown) }
            guard let last = lastPicture else { return Failure.nothingRecorded }
            close(after: last, length: timeline.length(at: time))
            return nil
        }
        if let problem {
            discard()
            throw problem
        }
        await writer.finishWriting()
        lastPicture = nil
        Self.removeLeftovers(of: url)
        guard writer.status == .completed else {
            let error = writer.error ?? CocoaError(.fileWriteUnknown)
            discard()
            throw error
        }
        return url
    }

    /// Stops and removes the file.
    public func cancel() {
        let wasOpen = queue.sync { defer { isClosed = true }; return !isClosed }
        if wasOpen { discard() }
    }

    private func discard() {
        if writer.status == .writing { writer.cancelWriting() }
        lastPicture = nil
        try? FileManager.default.removeItem(at: url)
        Self.removeLeftovers(of: url)
    }

    /// Optimizing for the network leaves a "name.sb-…" working file behind on some systems.
    static func removeLeftovers(of url: URL) {
        let folder = url.deletingLastPathComponent(), prefix = url.lastPathComponent + ".sb-"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasPrefix(prefix) { try? FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
    }

    // MARK: Samples

    private func appendPicture(_ sample: CMSampleBuffer) {
        guard let buffer = sample.imageBuffer else { return }
        timeline.start(at: sample.presentationTimeStamp)
        guard let time = timeline.movieTime(sample.presentationTimeStamp), lastPicture.map({ time > $0.time }) ?? true else { return }
        // Remember it even when the encoder is busy: it may be the last one for a long time.
        guard video.isReadyForMoreMediaData, pixels.append(buffer, withPresentationTime: time) else {
            pendingPicture = (buffer, time)
            return
        }
        pendingPicture = nil
        lastPicture = (buffer, time)
    }

    private func appendSound(_ sample: CMSampleBuffer, to track: Track) {
        guard var state = audio[track], let time = timeline.movieTime(sample.presentationTimeStamp),
              time + CMTime(value: 2, timescale: 1000) >= state.end,
              let moved = sample.moved(to: max(time, state.end)) else { return }
        // A buffer that reaches into a pause would overlap the first one after it.
        let duration = sample.duration.isNumeric ? sample.duration : .zero
        state.end = max(time, state.end) + duration
        state.waiting.append(moved)
        audio[track] = state
        drain(track)
    }

    private func drain(_ track: Track) {
        guard var state = audio[track] else { return }
        defer { audio[track] = state }
        while !state.waiting.isEmpty, state.input.isReadyForMoreMediaData, writer.status == .writing {
            state.input.append(state.waiting.removeFirst())
        }
    }

    /// The screen sends no frames while nothing changes, so the last picture is repeated at the
    /// end to give the movie its full length.
    private func close(after last: (buffer: CVPixelBuffer, time: CMTime), length: CMTime) {
        let frame = CMTime(value: 1, timescale: CMTimeScale(options.framesPerSecond))
        let newest = pendingPicture ?? last
        let end = max(length, newest.time + frame)
        var written = last.time
        for time in [newest.time, end - frame] {
            guard time > written, time == newest.time || time - written > frame else { continue }
            waitUntilReady(video)
            if video.isReadyForMoreMediaData, pixels.append(newest.buffer, withPresentationTime: time) { written = time }
        }
        pendingPicture = nil
        video.markAsFinished()
        for track in audio.keys {
            guard let input = audio[track]?.input else { continue }
            waitUntilReady(input)
            input.markAsFinished()
        }
        writer.endSession(atSourceTime: end)
    }

    /// Writes waiting sound meanwhile: the picture may be held back until the sound catches up.
    private func waitUntilReady(_ input: AVAssetWriterInput) {
        let deadline = Date().addingTimeInterval(2)
        repeat {
            audio.keys.forEach(drain)
            let isSoundWaiting = audio.values.contains { $0.input === input && !$0.waiting.isEmpty }
            if input.isReadyForMoreMediaData, !isSoundWaiting { return }
            usleep(1000)
        } while writer.status == .writing && Date() < deadline
    }
}

private extension CMSampleBuffer {
    /// The same samples at another time.
    func moved(to time: CMTime) -> CMSampleBuffer? {
        guard var timings = try? sampleTimingInfos(), let first = timings.first else { return nil }
        let shift = time - first.presentationTimeStamp
        for i in timings.indices {
            timings[i].presentationTimeStamp = timings[i].presentationTimeStamp + shift
            timings[i].decodeTimeStamp = .invalid
        }
        return try? CMSampleBuffer(copying: self, withNewTiming: timings)
    }
}
