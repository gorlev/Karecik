import AVFoundation

/// Mixes the system sound and the microphone into one track. Browsers and chat apps play only
/// the first audio track of a movie.
public enum AudioMixdown {
    /// Replaces the movie in place. Movies with fewer than two audio tracks stay as they are.
    public static func apply(to url: URL) async throws {
        let asset = AVURLAsset(url: url)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        guard audio.count > 1, let video = try await asset.loadTracks(withMediaType: .video).first else { return }
        let format = try await video.load(.formatDescriptions).first
        let duration = try await asset.load(.duration)

        let reader = try AVAssetReader(asset: asset)
        let videoOut = AVAssetReaderTrackOutput(track: video, outputSettings: nil)
        let audioOut = AVAssetReaderAudioMixOutput(audioTracks: audio, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false,
        ])
        reader.add(videoOut)
        reader.add(audioOut)

        let mixed = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".mp4")
        defer {
            try? FileManager.default.removeItem(at: mixed)
            MovieWriter.removeLeftovers(of: mixed)
        }
        let writer = try AVAssetWriter(outputURL: mixed, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: format)
        let audioIn = AVAssetWriterInput(mediaType: .audio, outputSettings: MovieWriter.audioSettings(channels: 2))
        writer.add(videoIn)
        writer.add(audioIn)
        guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        async let pictures: Void = Pump(from: videoOut, to: videoIn).run()
        async let sound: Void = Pump(from: audioOut, to: audioIn).run()
        _ = await (pictures, sound)
        writer.endSession(atSourceTime: duration)
        await writer.finishWriting()
        guard reader.status == .completed, writer.status == .completed else {
            throw reader.error ?? writer.error ?? CocoaError(.fileWriteUnknown)
        }
        _ = try FileManager.default.replaceItemAt(url, withItemAt: mixed)
    }
}

/// Moves every sample from a reader output to a writer input.
private final class Pump: @unchecked Sendable {
    private let output: AVAssetReaderOutput
    private let input: AVAssetWriterInput
    private var isDone = false

    init(from output: AVAssetReaderOutput, to input: AVAssetWriterInput) {
        self.output = output
        self.input = input
    }

    func run() async {
        await withCheckedContinuation { done in
            input.requestMediaDataWhenReady(on: DispatchQueue(label: "karecik.pump")) { [self] in
                while !isDone, input.isReadyForMoreMediaData {
                    if let sample = output.copyNextSampleBuffer(), input.append(sample) { continue }
                    isDone = true
                    input.markAsFinished()
                    done.resume()
                }
            }
        }
    }
}
