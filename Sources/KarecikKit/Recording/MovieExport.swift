import AVFoundation
import VideoToolbox

/// Turns a finished recording into other files.
public enum MovieExport {
    /// Animated GIF of a movie, read frame by frame.
    public static func gif(from movie: URL, to target: URL, range: CMTimeRange? = nil, framesPerSecond: Double = 12, maxWidth: Int = 1200,
                           progress: (@Sendable (Double) -> Void)? = nil) async throws {
        let asset = AVURLAsset(url: movie)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw CocoaError(.fileReadCorruptFile) }
        let size = try await track.load(.naturalSize)
        let whole = CMTimeRange(start: .zero, duration: try await asset.load(.duration))
        let range = range?.intersection(whole) ?? whole
        do {
            try await BlockingWork.run { checkCancellation in
                try writeGIF(asset, track, size, range, to: target, framesPerSecond: framesPerSecond, maxWidth: maxWidth,
                             progress: progress, checkCancellation: checkCancellation)
            }
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
    }

    private static func writeGIF(_ asset: AVAsset, _ track: AVAssetTrack, _ size: CGSize, _ range: CMTimeRange, to target: URL,
                                 framesPerSecond: Double, maxWidth: Int, progress: (@Sendable (Double) -> Void)?,
                                 checkCancellation: () throws -> Void) throws {
        let width = min(maxWidth, Int(size.width)), height = max(1, Int((size.height * CGFloat(width) / size.width).rounded()))
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = range
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }

        let writer = try GIFWriter(url: target, width: width, height: height)
        let step = 1 / framesPerSecond, length = range.duration.seconds
        var tick = 0.0
        // The newest frame not shown yet. A tick shows the state of the screen at that moment, so
        // the last frame before a still stretch is never skipped.
        var held: [UInt32]?
        while let sample = autoreleasepool(invoking: { output.copyNextSampleBuffer() }) {
            try checkCancellation()
            guard let buffer = sample.imageBuffer else { continue }
            let time = max(0, (sample.presentationTimeStamp - range.start).seconds)
            if let frame = held, time > tick + 0.0005 {
                try autoreleasepool { try writer.add(frame, at: tick) }
                tick = max(tick + step, (time / step).rounded(.down) * step)
                progress?(min(1, time / max(length, 0.001)))
            }
            held = scaled(buffer, width: width, height: height)
        }
        guard reader.status == .completed else { throw reader.error ?? CocoaError(.fileReadUnknown) }
        if let held { try writer.add(held, at: min(tick, max(0, length - 0.02))) }
        try writer.finish(at: length)
        progress?(1)
    }

    /// Drawing instead of plain scaling, because it also turns video colors into sRGB.
    private static func scaled(_ buffer: CVPixelBuffer, width: Int, height: Int) -> [UInt32]? {
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image)
        guard let image else { return nil }
        var pixels = [UInt32](repeating: 0, count: width * height)
        let isDrawn = pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: PixelCanvas.bitmapInfo) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return isDrawn ? pixels : nil
    }

    /// Cuts the start and end off. Encodes again on purpose: a cut without encoding keeps the
    /// removed part hidden in the file.
    public static func trim(_ movie: URL, to range: CMTimeRange, into target: URL) async throws {
        guard let session = AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPresetHighestQuality) else {
            throw CocoaError(.fileWriteUnknown)
        }
        session.timeRange = range
        session.shouldOptimizeForNetworkUse = true
        do {
            if #available(macOS 15, *) {
                try await session.export(to: target, as: .mp4)
            } else {
                session.outputURL = target
                session.outputFileType = .mp4
                await session.export()
                if session.status != .completed { throw session.error ?? CocoaError(.fileWriteUnknown) }
            }
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
    }
}
