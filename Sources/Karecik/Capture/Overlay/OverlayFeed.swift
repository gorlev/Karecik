import AppKit
import KarecikKit
import ScreenCaptureKit

/// Pictures for the overlay: one frozen picture per display, or small live ones around the cursor.
final class OverlayFeed {
    typealias Handler = (_ display: Display, _ picture: PixelPicture, _ isFrozen: Bool) -> Void

    let displays = Display.all
    let freezes: Bool
    private let showsCursor: Bool
    private let hidesDesktopIcons: Bool
    private var content: Task<ScreenContent, Error>?
    private var frozen: [CGDirectDisplayID: Task<PixelPicture, Error>] = [:]
    private var handler: Handler?
    private var filters: [CGDirectDisplayID: SCContentFilter] = [:]
    private var isSampling = false
    private var nextSample: (display: Display, pixel: CGPoint)?

    init(freezes: Bool, showsCursor: Bool, hidesDesktopIcons: Bool) {
        self.freezes = freezes; self.showsCursor = showsCursor; self.hidesDesktopIcons = hidesDesktopIcons
    }

    /// Called once the overlay is up: from then on the app is known to ScreenCaptureKit and can be left out.
    func start(_ handler: @escaping Handler) {
        self.handler = handler
        let content = Task.detached { try await ScreenContent.load() }
        self.content = content
        guard freezes else { return }
        for display in displays {
            let id = display.id, bounds = display.geometry.bounds, scale = display.geometry.scale
            let cursor = showsCursor, hides = hidesDesktopIcons
            let task = Task.detached {
                let filter = try await content.value.filter(display: id, hidesDesktopIcons: hides)
                let picture = PixelPicture(image: try await ScreenGrabber.picture(filter, rect: bounds, scale: scale, showsCursor: cursor))
                // The loupe reads single pixels many times a second. Plain memory makes that cheap.
                return picture.copy(picture.rect).map { PixelPicture(image: $0) } ?? picture
            }
            frozen[id] = task
            Task { [weak self] in
                if let picture = try? await task.value { self?.handler?(display, picture, true) }
            }
        }
    }

    /// Stops updates. Frozen pictures stay available for the crop.
    func stop() { handler = nil; nextSample = nil }

    func frozenPicture(of display: CGDirectDisplayID) async throws -> PixelPicture? { try await frozen[display]?.value }

    func waitUntilFrozen(atMost limit: Duration) async {
        let tasks = Array(frozen.values)
        let (stream, done) = AsyncStream<Void>.makeStream()
        Task { for task in tasks { _ = await task.result }; done.finish() }
        Task { try? await Task.sleep(for: limit); done.finish() }
        for await _ in stream {}
    }

    // MARK: Live

    /// Enough for the zoomed loupe, plus room for the cursor to move until the next sample.
    private static let sampleSide: CGFloat = 64

    /// One capture at a time. Positions in between are skipped.
    func sample(_ display: Display, around pixel: CGPoint) {
        nextSample = (display, pixel)
        guard !isSampling, handler != nil else { return }
        isSampling = true
        Task { [weak self] in
            while let self, let next = nextSample, handler != nil {
                nextSample = nil
                await take(next.display, around: next.pixel)
            }
            self?.isSampling = false
        }
    }

    private func take(_ display: Display, around pixel: CGPoint) async {
        guard let content, let loaded = try? await content.value else { nextSample = nil; return }
        let geometry = display.geometry
        do {
            let filter = try filters[display.id] ?? loaded.filter(display: display.id, hidesDesktopIcons: hidesDesktopIcons)
            filters[display.id] = filter
            let side = Self.sampleSide
            // Even origins stay on whole points at 2x.
            let origin = CGPoint(x: ((pixel.x - side / 2) / 2).rounded(.down) * 2, y: ((pixel.y - side / 2) / 2).rounded(.down) * 2)
            let part = CGRect(x: origin.x, y: origin.y, width: side, height: side).intersection(CGRect(origin: .zero, size: geometry.pixelSize))
            guard !part.isNull, !part.isEmpty else { return }
            let image = try await ScreenGrabber.picture(filter, rect: geometry.points(part), scale: geometry.scale, showsCursor: false)
            handler?(display, PixelPicture(image: image, origin: part.origin), false)
        } catch { nextSample = nil }
    }
}
