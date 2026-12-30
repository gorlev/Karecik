import AppKit
import KarecikKit
import ScreenCaptureKit

/// Still captures. Every call returns nil when the user cancels.
final class CaptureService {
    static let shared = CaptureService()
    static var snapshots: [Snapshot] { captureSnapshots }

    private var settings: AppSettings { .shared }
    private var session: OverlaySession?
    private let lastAreas = LastAreas()
    private var filters: [FilterKey: (filter: SCContentFilter, date: Date)] = [:]

    private struct FilterKey: Hashable { var display: CGDirectDisplayID; var hidesDesktopIcons: Bool }

    // MARK: Areas and displays

    func area() async throws -> Capture? {
        let (result, feed, windows) = await choose(.capture, freezes: settings.freezeScreen)
        switch result {
        case .area(let area): return try await capture(area, feed: feed, windows: windows)
        case .window(let window, let area): return try await capture(window, area: area, feed: feed)
        case .colors, nil: return nil
        }
    }

    func screen() async throws -> Capture? {
        guard let display = Display.under(NSEvent.mouseLocation) else { throw CaptureError.displayGone }
        let windows = WindowList.onScreen()
        let image = try await grab(display.fullArea, showsCursor: settings.includeCursor)
        return Capture(image: image, scale: display.geometry.scale, appName: frontAppName(windows), screenRect: display.geometry.frame)
    }

    func repeatArea() async throws -> Capture? {
        guard let area = lastAreas.recall(at: NSEvent.mouseLocation) else { return try await self.area() }
        return try await capture(area, feed: nil, windows: WindowList.onScreen())
    }

    func delayed() async throws -> Capture? {
        let seconds = max(settings.delaySeconds, 1)
        let prompt = String(localized: "Choose an area. The picture is taken after \(seconds) s.")
        guard let area = try await selectArea(prompt: prompt), let display = Display.with(id: area.displayID),
              await Countdown().run(seconds: seconds, near: area, on: display) else { return nil }
        return try await capture(area, feed: nil, windows: WindowList.onScreen())
    }

    /// Area selection only, for scrolling capture and recording.
    func selectArea(prompt: String) async throws -> ScreenArea? {
        guard case .area(let area) = await choose(.area(prompt: prompt), freezes: false).0 else { return nil }
        return area
    }

    /// One picture of an area, without Karecik's own windows.
    func grab(_ area: ScreenArea, showsCursor: Bool = false) async throws -> CGImage {
        let filter = try await filter(for: area.displayID)
        return try await ScreenGrabber.picture(filter, rect: area.rect, scale: area.scale, showsCursor: showsCursor)
    }

    // MARK: Windows

    func window() async throws -> Capture? {
        let (result, feed, windows) = await choose(.window, freezes: settings.freezeScreen)
        switch result {
        case .window(let window, let area): return try await capture(window, area: area, feed: feed)
        case .area(let area): return try await capture(area, feed: feed, windows: windows)
        case .colors, nil: return nil
        }
    }

    func activeWindow() async throws -> Capture? {
        let windows = WindowList.onScreen()
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard let window = windows.first(where: { $0.pid == front }) ?? windows.first,
              let display = Display.under(CGPoint(x: window.frame.midX, y: window.frame.midY)) else { throw CaptureError.windowGone }
        return try await capture(window, area: display.area(display.geometry.local(window.frame)), feed: nil)
    }

    // MARK: Color

    /// Full-screen loupe; copies the color under the cursor in the user's format.
    func pickColor() async throws {
        let feed = OverlayFeed(freezes: true, showsCursor: false, hidesDesktopIcons: false)
        guard case .colors(let colors) = await choose(.color, feed: feed).0, let last = colors.last else {
            return
        }
        let texts = colors.map { ColorText.string($0, settings.colorFormat) }
        ColorText.copy(texts.joined(separator: "\n"))
        if texts.count == 1 { Toast.show(texts[0], detail: LocalizedName.color(ColorNames.name(for: last)), symbol: "eyedropper", color: last.nsColor) }
        else { Toast.show(String(localized: "\(texts.count) colors copied"), detail: texts.joined(separator: "  "), symbol: "eyedropper", color: last.nsColor) }
    }

    // MARK: Parts

    private func choose(_ mode: OverlayMode, freezes: Bool) async -> (OverlayResult?, OverlayFeed, [WindowInfo]) {
        await choose(mode, feed: OverlayFeed(freezes: freezes, showsCursor: settings.includeCursor, hidesDesktopIcons: settings.hideDesktopIcons))
    }

    private func choose(_ mode: OverlayMode, feed: OverlayFeed) async -> (OverlayResult?, OverlayFeed, [WindowInfo]) {
        // Recording can ask for an area while a capture is open. The newer request wins.
        session?.cancel()
        let session = OverlaySession(mode: mode, feed: feed)
        self.session = session
        let result = await session.run()
        if self.session === session { self.session = nil }
        return (result, feed, session.windows)
    }

    private func capture(_ area: ScreenArea, feed: OverlayFeed?, windows: [WindowInfo]) async throws -> Capture {
        lastAreas.remember(area)
        let image: CGImage
        if let picture = try? await feed?.frozenPicture(of: area.displayID) {
            let geometry = DisplayGeometry(frame: CGRect(origin: .zero, size: CGSize(width: picture.rect.width / area.scale, height: picture.rect.height / area.scale)), scale: area.scale)
            let pixels = geometry.pixels(area.rect)
            guard let copy = await Task.detached(operation: { picture.copy(pixels) }).value else { throw CaptureError.displayGone }
            image = copy
        } else {
            image = try await grab(area, showsCursor: settings.includeCursor)
        }
        let source = WindowList.topmost(at: CGPoint(x: area.appKitRect.midX, y: area.appKitRect.midY), in: windows)
        return Capture(image: image, scale: area.scale, appName: source?.appName, windowTitle: source?.title, screenRect: area.appKitRect)
    }

    private func capture(_ window: WindowInfo, area: ScreenArea, feed: OverlayFeed?) async throws -> Capture {
        // The window's app gets the keyboard back when the overlay leaves. Let it redraw its title bar.
        if feed != nil { try await Task.sleep(for: .milliseconds(80)) }
        let content = try await ScreenContent.load()
        guard let target = content.window(window.id) else {
            // A menu or popover that closed meanwhile is still in the frozen picture.
            guard let feed else { throw CaptureError.windowGone }
            return try await capture(area, feed: feed, windows: [window])
        }
        let (image, scale) = try await ScreenGrabber.window(target)
        let background = Self.fillsDisplay(window, area.displayID) ? .none : await background(content, area: area)
        let result = await Task.detached { WindowComposer.compose(image, scale: scale, background: background) }.value
        return Capture(image: result.image, scale: scale, appName: window.appName, windowTitle: window.title,
                       screenRect: window.frame.insetBy(dx: -result.margin, dy: -result.margin))
    }

    /// A full-screen window has no shadow and no desktop around it. Beside a notch it starts below the camera.
    private static func fillsDisplay(_ window: WindowInfo, _ id: CGDirectDisplayID) -> Bool {
        guard let screen = NSScreen.screens.first(where: { Display($0)?.id == id }) else { return false }
        return window.frame.width >= screen.frame.width && window.frame.height >= screen.frame.height - screen.safeAreaInsets.top
    }

    private func background(_ content: ScreenContent, area: ScreenArea) async -> WindowComposer.Background {
        switch settings.windowBackground {
        case .transparentShadow: return .shadow
        case .transparent: return .none
        case .solid: return .solid(RGBA(hex: 0xECEEF1))
        case .wallpaper:
            if let picture = try? await ScreenGrabber.wallpaper(content, display: area.displayID, scale: area.scale) { return .picture(picture) }
            if let screen = NSScreen.screens.first(where: { Display($0)?.id == area.displayID }),
               let url = NSWorkspace.shared.desktopImageURL(for: screen),
               let picture = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) { return .picture(picture) }
            return .solid(RGBA(hex: 0xECEEF1))
        }
    }

    /// Scrolling capture grabs many times a second, and listing all windows is the slow part.
    /// Excluding the whole app also covers windows opened since.
    private func filter(for display: CGDirectDisplayID) async throws -> SCContentFilter {
        let key = FilterKey(display: display, hidesDesktopIcons: settings.hideDesktopIcons)
        if let known = filters[key], known.date.timeIntervalSinceNow > -2 { return known.filter }
        let content = try await ScreenContent.load()
        let filter = try content.filter(display: display, hidesDesktopIcons: key.hidesDesktopIcons)
        filters[key] = content.knowsOwnApp ? (filter, Date()) : nil
        return filter
    }

    private func frontAppName(_ windows: [WindowInfo]) -> String? {
        let front = NSWorkspace.shared.frontmostApplication
        return windows.first { $0.pid == front?.processIdentifier }?.appName ?? front?.localizedName
    }
}

struct ScreenArea {
    var displayID: CGDirectDisplayID
    /// Points inside the display, origin top left, whole pixels.
    var rect: CGRect
    var scale: CGFloat
    /// The same area in AppKit global coordinates (origin bottom left).
    var appKitRect: CGRect
}
