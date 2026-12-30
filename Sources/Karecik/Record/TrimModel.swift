import AVFoundation
import Observation

/// Start and end of a cut, with a looping preview of what stays.
@Observable
final class TrimModel {
    /// Seconds.
    static let shortest = 0.5
    static let frameCount = 9

    let duration: Double
    var start = 0.0
    var end: Double
    var position = 0.0
    var frames: [CGImage] = []
    var poster: CGImage?
    var isPlaying = false
    var isSaving = false
    let player: AVPlayer
    private let movie: URL
    @ObservationIgnored private var observer: Any?

    init(movie: URL, duration: Double, poster: CGImage?) {
        self.movie = movie
        self.duration = duration
        self.poster = poster
        end = duration
        player = AVPlayer(url: movie)
        player.actionAtItemEnd = .pause
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.follow(time.seconds) }
        }
    }

    var range: CMTimeRange {
        CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), end: CMTime(seconds: end, preferredTimescale: 600))
    }

    func loadFrames() async {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: movie))
        generator.maximumSize = CGSize(width: 160, height: 160)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        for i in 0..<Self.frameCount {
            let time = CMTime(seconds: duration * (Double(i) + 0.5) / Double(Self.frameCount), preferredTimescale: 600)
            if let image = try? await generator.image(at: time).image { frames.append(image) }
        }
    }

    // MARK: Handles

    func moveStart(to value: Double) {
        start = min(max(0, value), end - Self.shortest)
        show(start)
    }

    func moveEnd(to value: Double) {
        end = max(min(duration, value), start + Self.shortest)
        show(end)
    }

    /// Shows a moment, kept inside the cut.
    func scrub(to value: Double) { show(min(max(start, value), end)) }

    private func show(_ seconds: Double) {
        pause()
        position = seconds
        // The very last instant has no frame.
        player.seek(to: CMTime(seconds: min(seconds, duration - 0.02), preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    // MARK: Playing

    func togglePlaying() {
        if isPlaying { pause(); return }
        isPlaying = true
        if position >= end - 0.05 || position < start { rewind() }
        player.play()
    }

    func pause() {
        isPlaying = false
        player.pause()
    }

    func stop() {
        pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
    }

    private func follow(_ seconds: Double) {
        guard isPlaying else { return }
        position = seconds
        if seconds >= end - 0.03 {
            rewind()
            player.play()
        }
    }

    private func rewind() {
        position = start
        player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
}
