import AVFoundation
import ImageIO
import Testing
@testable import KarecikKit

private func seconds(_ value: Double) -> CMTime { CMTime(seconds: value, preferredTimescale: 90_000) }

/// Capture clocks start at uptime, not at zero.
private let clock = 5000.0

private final class Folder {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("karecik-\(UUID().uuidString)")
    init() { try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }
    func file(_ name: String) -> URL { url.appendingPathComponent(name) }
    var contents: [String] { (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [] }
}

/// A gray picture whose brightness tells the time, with a dark square that moves.
private func pictureSample(width: Int, height: Int, level: UInt8, square: Int = 0, at time: Double) -> CMSampleBuffer {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
    CVPixelBufferLockBaseAddress(buffer!, [])
    let base = CVPixelBufferGetBaseAddress(buffer!)!, stride = CVPixelBufferGetBytesPerRow(buffer!)
    memset(base, Int32(level), stride * height)
    for y in 20..<40 { memset(base + y * stride + (20 + square) * 4, 10, 80) }
    CVPixelBufferUnlockBaseAddress(buffer!, [])
    let format = CMVideoFormatDescription.make(buffer!)
    return try! CMSampleBuffer(imageBuffer: buffer!, formatDescription: format,
                               sampleTiming: CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: seconds(time), decodeTimeStamp: .invalid))
}

private extension CMVideoFormatDescription {
    static func make(_ buffer: CVPixelBuffer) -> CMFormatDescription {
        var format: CMFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: buffer, formatDescriptionOut: &format)
        return format!
    }
}

/// Gives the real-time encoder a moment, as a real screen would.
private func pace() { usleep(4000) }

private func soundSample(at time: Double, frames: Int = 960, channels: UInt32 = 2, frequency: Double = 440) -> CMSampleBuffer {
    var description = AudioStreamBasicDescription(
        mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
        mBytesPerPacket: 4 * channels, mFramesPerPacket: 1, mBytesPerFrame: 4 * channels, mChannelsPerFrame: channels, mBitsPerChannel: 32, mReserved: 0)
    let samples = (0..<(frames * Int(channels))).map { Float(sin((time + Double($0 / Int(channels)) / 48_000) * frequency * 2 * .pi) * 0.3) }
    let block = try! CMBlockBuffer(length: samples.count * 4)
    samples.withUnsafeBytes { try! block.replaceDataBytes(with: $0) }
    var format: CMAudioFormatDescription?
    CMAudioFormatDescriptionCreate(allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                                   extensions: nil, formatDescriptionOut: &format)
    var sample: CMSampleBuffer?
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format!, sampleCount: frames,
                                                         presentationTimeStamp: seconds(time), packetDescriptions: nil, sampleBufferOut: &sample)
    return sample!
}

private func movie(_ url: URL) async throws -> (video: AVAssetTrack, audio: [AVAssetTrack], duration: Double) {
    let asset = AVURLAsset(url: url)
    let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
    return (video, try await asset.loadTracks(withMediaType: .audio), try await asset.load(.duration).seconds)
}

private func frameTimes(_ url: URL) async throws -> [Double] {
    let asset = AVURLAsset(url: url)
    let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
    return try await BlockingWork.run { _ in
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        reader.startReading()
        var times: [Double] = []
        while let sample = output.copyNextSampleBuffer() { if sample.numSamples > 0 { times.append(sample.presentationTimeStamp.seconds) } }
        return times.sorted()
    }
}

struct PauseTimelineTests {
    @Test func pausesAreCutOut() {
        var line = PauseTimeline()
        #expect(line.movieTime(seconds(9)) == nil)
        line.start(at: seconds(10))
        line.pause(at: seconds(12))
        #expect(line.movieTime(seconds(11.5)) == seconds(1.5))
        #expect(line.movieTime(seconds(12)) == nil)
        #expect(line.length(at: seconds(40)) == seconds(2))
        line.resume(at: seconds(15))
        #expect(line.movieTime(seconds(14.9)) == nil)
        #expect(line.movieTime(seconds(15)) == seconds(2))
        // A buffer delivered late still belongs before the pause.
        #expect(line.movieTime(seconds(11.9)) == seconds(1.9))
        line.pause(at: seconds(16))
        line.pause(at: seconds(17))
        line.resume(at: seconds(20))
        line.resume(at: seconds(30))
        #expect(line.movieTime(seconds(21)) == seconds(4))
        #expect(line.length(at: seconds(21)) == seconds(4))
    }

    @Test func pauseBeforeTheFirstFrameCountsNothing() {
        var line = PauseTimeline()
        line.pause(at: seconds(1))
        line.resume(at: seconds(3))
        line.start(at: seconds(3.5))
        #expect(line.movieTime(seconds(4)) == seconds(0.5))
    }
}

struct MovieWriterTests {
    private let folder = Folder()

    @Test func pausedTimeIsNotRecorded() async throws {
        let url = folder.file("a.mp4")
        let writer = try MovieWriter(url: url, options: .init(width: 321, height: 201, framesPerSecond: 30, systemAudio: true))
        func record(_ from: Double, _ to: Double) {
            for i in 0..<Int((to - from) * 30) {
                writer.append(pictureSample(width: 320, height: 200, level: 120, square: i, at: clock + from + Double(i) / 30), to: .video)
                writer.append(soundSample(at: clock + from + Double(i) / 30, frames: 1600), to: .systemAudio)
                pace()
            }
        }
        writer.append(pictureSample(width: 320, height: 200, level: 120, at: clock - 0.001), to: .video)
        record(0, 1)
        writer.pause(at: seconds(clock + 1))
        record(1, 3)
        writer.resume(at: seconds(clock + 3))
        record(3, 4)
        #expect(abs(writer.length(at: seconds(clock + 4)) - 2) < 0.01)
        try await writer.finish(at: seconds(clock + 4))

        let result = try await movie(url)
        #expect(try await result.video.load(.naturalSize) == CGSize(width: 320, height: 200))
        #expect(abs(result.duration - 2) < 0.05)
        #expect(result.audio.count == 1)
        #expect(abs(try await result.audio[0].load(.timeRange).duration.seconds - 2) < 0.1)
        let times = try await frameTimes(url)
        #expect((45...61).contains(times.count))
        #expect(zip(times, times.dropFirst()).allSatisfy { $1 > $0 && $1 - $0 < 0.25 })
    }

    /// ScreenCaptureKit sends nothing while the screen is still.
    @Test func stillScreenKeepsItsLength() async throws {
        let url = folder.file("still.mp4")
        let writer = try MovieWriter(url: url, options: .init(width: 200, height: 120, framesPerSecond: 30))
        writer.append(pictureSample(width: 200, height: 120, level: 90, at: clock), to: .video)
        try await writer.finish(at: seconds(clock + 3))
        #expect(abs(try await movie(url).duration - 3) < 0.05)
        #expect(try await frameTimes(url).count == 2)
    }

    @Test func stoppingWhilePausedEndsAtThePause() async throws {
        let url = folder.file("p.mp4")
        let writer = try MovieWriter(url: url, options: .init(width: 200, height: 120, framesPerSecond: 30))
        writer.append(pictureSample(width: 200, height: 120, level: 90, at: clock), to: .video)
        writer.pause(at: seconds(clock + 1.5))
        try await writer.finish(at: seconds(clock + 60))
        #expect(abs(try await movie(url).duration - 1.5) < 0.05)
    }

    @Test func nothingRecordedLeavesNoFile() async throws {
        let writer = try MovieWriter(url: folder.file("none.mp4"), options: .init(width: 200, height: 120, framesPerSecond: 30, systemAudio: true))
        writer.append(soundSample(at: clock), to: .systemAudio)
        await #expect(throws: MovieWriter.Failure.self) { try await writer.finish(at: seconds(clock + 1)) }
        #expect(folder.contents.isEmpty)
    }

    @Test func cancelLeavesNoFile() async throws {
        let writer = try MovieWriter(url: folder.file("c.mp4"), options: .init(width: 200, height: 120, framesPerSecond: 30))
        writer.append(pictureSample(width: 200, height: 120, level: 90, at: clock), to: .video)
        writer.cancel()
        writer.append(pictureSample(width: 200, height: 120, level: 90, at: clock + 1), to: .video)
        await #expect(throws: CancellationError.self) { try await writer.finish() }
        #expect(folder.contents.isEmpty)
    }

    @Test func twoSoundSourcesBecomeOneTrack() async throws {
        let url = folder.file("mix.mp4")
        let writer = try MovieWriter(url: url, options: .init(width: 200, height: 120, framesPerSecond: 30, systemAudio: true, microphone: true))
        for i in 0..<30 {
            let time = clock + Double(i) / 30
            writer.append(pictureSample(width: 200, height: 120, level: 90, square: i, at: time), to: .video)
            writer.append(soundSample(at: time, frames: 1600), to: .systemAudio)
            writer.append(soundSample(at: time, frames: 1600, channels: 1, frequency: 880), to: .microphone)
            pace()
        }
        try await writer.finish(at: seconds(clock + 1))
        #expect(try await movie(url).audio.count == 2)
        try await AudioMixdown.apply(to: url)
        let mixed = try await movie(url)
        #expect(mixed.audio.count == 1)
        #expect(abs(mixed.duration - 1) < 0.1)
        #expect(folder.contents == ["mix.mp4"])
    }

    /// A microphone that never delivers must not hold the picture back.
    @Test func missingSoundDoesNotStallThePicture() async throws {
        let url = folder.file("quiet.mp4")
        let writer = try MovieWriter(url: url, options: .init(width: 200, height: 120, framesPerSecond: 30, microphone: true))
        for i in 0..<240 {
            writer.append(pictureSample(width: 200, height: 120, level: 90, square: i % 60, at: clock + Double(i) / 30), to: .video)
            pace()
        }
        try await writer.finish(at: seconds(clock + 8))
        #expect(try await frameTimes(url).count > 200)
        #expect(abs(try await movie(url).duration - 8) < 0.05)
    }

    @Test func largePicturesUseHEVC() {
        func codec(_ w: Int, _ h: Int) -> AVVideoCodecType? {
            MovieWriter.videoSettings(.init(width: w, height: h, framesPerSecond: 30))[AVVideoCodecKey] as? AVVideoCodecType
        }
        #expect(codec(1920, 1080) == .h264)
        #expect(codec(5120, 2880) == .hevc)
    }
}

struct MovieExportTests {
    private let folder = Folder()

    /// One second of movement, then two still seconds.
    private func sample() async throws -> URL {
        let url = folder.file("source.mp4")
        let writer = try MovieWriter(url: url, options: .init(width: 400, height: 200, framesPerSecond: 30))
        for i in 0..<30 {
            writer.append(pictureSample(width: 400, height: 200, level: 200, square: i * 8, at: clock + Double(i) / 30), to: .video)
            pace()
        }
        try await writer.finish(at: seconds(clock + 3))
        return url
    }

    private func delays(_ source: CGImageSource) -> [Double] {
        (0..<CGImageSourceGetCount(source)).map { i in
            let properties = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            return gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0
        }
    }

    @Test func gifKeepsTimeAndPicture() async throws {
        let movie = try await sample(), url = folder.file("a.gif")
        try await MovieExport.gif(from: movie, to: url, framesPerSecond: 12, maxWidth: 200)
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let count = CGImageSourceGetCount(source)
        #expect((9...14).contains(count))
        #expect(abs(delays(source).reduce(0, +) - 3) < 0.05)
        let last = try #require(CGImageSourceCreateImageAtIndex(source, count - 1, nil))
        #expect(last.width == 200 && last.height == 100)
        // The square ends at (20 + 29 * 8) / 2, and its first place is painted over again.
        let pixels = bytes(last)
        func gray(_ x: Int, _ y: Int) -> Int { Int(pixels[(y * 200 + x) * 4 + 1]) }
        #expect(gray(131, 15) < 60)
        #expect(gray(15, 15) > 160)
        #expect(gray(100, 80) > 160)
    }

    @Test func gifOfARange() async throws {
        let url = folder.file("r.gif")
        try await MovieExport.gif(from: try await sample(), to: url, range: CMTimeRange(start: seconds(0.5), duration: seconds(1)))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        #expect(abs(delays(source).reduce(0, +) - 1) < 0.05)
    }

    @Test func trimmingCutsBothEnds() async throws {
        let url = folder.file("t.mp4")
        try await MovieExport.trim(try await sample(), to: CMTimeRange(start: seconds(0.5), duration: seconds(1.2)), into: url)
        #expect(abs(try await movie(url).duration - 1.2) < 0.08)
    }

    @Test func brokenMovieLeavesNoFile() async throws {
        let broken = folder.file("broken.mp4")
        try Data("not a movie".utf8).write(to: broken)
        await #expect(throws: (any Error).self) { try await MovieExport.gif(from: broken, to: folder.file("x.gif")) }
        #expect(folder.contents == ["broken.mp4"])
    }
}

struct PanelPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let size = CGSize(width: 200, height: 300)

    @Test func takesTheFirstSideWithRoom() {
        let left = CGRect(x: 100, y: 200, width: 600, height: 500), right = CGRect(x: 800, y: 200, width: 600, height: 500)
        #expect(PanelPlacement.frame(size: size, beside: left, in: screen, order: [.right, .left]).minX == 712)
        #expect(PanelPlacement.frame(size: size, beside: right, in: screen, order: [.right, .left]).maxX == 788)
    }

    @Test func staysOnScreenAndOutOfTheArea() {
        for area in [CGRect(x: 0, y: 0, width: 900, height: 120), CGRect(x: 20, y: 780, width: 1000, height: 110), CGRect(x: 500, y: 300, width: 400, height: 80)] {
            let frame = PanelPlacement.frame(size: size, beside: area, in: screen, order: [.right, .left, .below, .above])
            #expect(screen.contains(frame))
            #expect(!frame.intersects(area))
        }
        #expect(screen.contains(PanelPlacement.frame(size: size, beside: screen, in: screen, order: [.right, .left, .below, .above])))
    }
}
