import AppKit
import AVFoundation
import KarecikKit
import Observation

@Observable
final class ResultCardModel {
    var file: URL
    /// The recorded movie in the work folder. GIFs are trimmed from it, not from the GIF.
    let movie: URL
    var details = ""
    var poster: CGImage?
    var trim: TrimModel?
    var canTrim = false
    var isHovered = false
    @ObservationIgnored var onClose: () -> Void = {}
    @ObservationIgnored private var length = 0.0

    init(file: URL, movie: URL) {
        self.file = file
        self.movie = movie
    }

    var isGIF: Bool { file.pathExtension == "gif" }

    func load() async {
        let asset = AVURLAsset(url: movie)
        length = (try? await asset.load(.duration).seconds) ?? 0
        canTrim = length > 2 * TrimModel.shortest
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 900, height: 900)
        poster = try? await generator.image(at: .zero).image
        await describe(length)
    }

    private func describe(_ seconds: Double) async {
        let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        var parts = [ScreenRecorder.clock(seconds.rounded()), ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)]
        if let track = try? await AVURLAsset(url: movie).loadTracks(withMediaType: .video).first, let size = try? await track.load(.naturalSize) {
            let width = isGIF ? min(1200, size.width) : size.width
            parts.append("\(Int(width)) × \(Int((size.height * width / size.width).rounded()))")
        }
        details = parts.joined(separator: "  ·  ")
    }

    func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([file as NSURL])
    }

    func reveal() { NSWorkspace.shared.activateFileViewerSelecting([file]) }
    func open() { NSWorkspace.shared.open(file) }
    func close() { onClose() }

    func delete() {
        let file = file
        Task {
            do {
                _ = try await NSWorkspace.shared.recycle([file])
                close()
            } catch { Toast.show(String(localized: "Could not move the file to the Trash"), detail: error.localizedDescription, symbol: "exclamationmark.triangle") }
        }
    }

    // MARK: Trimming

    func beginTrim() {
        let model = TrimModel(movie: movie, duration: length, poster: poster)
        trim = model
        Task { await model.loadFrames() }
    }

    func endTrim() {
        trim?.stop()
        trim = nil
    }

    /// Always cuts the original recording, so a second trim can bring parts back.
    func saveTrim() {
        guard let trim, !trim.isSaving else { return }
        trim.pause()
        trim.isSaving = true
        Task {
            do {
                let range = trim.range
                let made = try await RecordingFiles.export(movie, isGIF: isGIF, range: range)
                // Replacing works only within one disk, and the user's folder may be on another.
                let beside = file.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).\(file.pathExtension)")
                defer { try? FileManager.default.removeItem(at: beside) }
                try FileManager.default.moveItem(at: made, to: beside)
                _ = try FileManager.default.replaceItemAt(file, withItemAt: beside)
                copy()
                await describe(range.duration.seconds)
                endTrim()
            } catch {
                trim.isSaving = false
                Toast.show(String(localized: "Could not trim"), detail: error.localizedDescription, symbol: "exclamationmark.triangle")
            }
        }
    }
}

/// Shows the card in the corner of the screen that was recorded. One at a time.
final class ResultCardController {
    private static var current: ResultCardController?
    private let panel: FloatingPanel
    private let model: ResultCardModel
    private var leaving: Task<Void, Never>?

    static func show(file: URL, movie: URL, on screen: NSScreen?) {
        current?.close()
        current = ResultCardController(ResultCardModel(file: file, movie: movie), on: screen)
    }

    private init(_ model: ResultCardModel, on screen: NSScreen?) {
        self.model = model
        let visible = (screen ?? NSScreen.main)?.visibleFrame ?? .zero
        panel = FloatingPanel(place: { size in
            CGRect(x: visible.maxX - size.width - 20, y: visible.minY + 20, width: size.width, height: size.height)
        }) { ResultCard(model: model) }
        model.onClose = { [weak self] in self?.close() }
        model.copy()
        // Without taking the keyboard: the user may already be typing somewhere else.
        panel.orderFrontRegardless()
        Task { await model.load() }
        leaveLater()
    }

    private func close() {
        leaving?.cancel()
        model.endTrim()
        panel.close()
        try? FileManager.default.removeItem(at: model.movie.deletingLastPathComponent())
        if Self.current === self { Self.current = nil }
    }

    /// Leaves after the time set for previews. Hovering or trimming starts the wait again.
    private func leaveLater() {
        let seconds = AppSettings.shared.previewSeconds
        guard seconds > 0 else { return }
        leaving = Task { [weak self] in
            var left = Double(max(seconds, 6))
            while left > 0 {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, !Task.isCancelled else { return }
                left = model.isHovered || model.trim != nil ? Double(max(seconds, 6)) : left - 0.25
            }
            self?.close()
        }
    }
}
