import AppKit
import KarecikKit
import ScreenCaptureKit

enum CaptureError: LocalizedError {
    case displayGone, windowGone
    var errorDescription: String? {
        switch self {
        case .displayGone: String(localized: "The display is no longer connected.")
        case .windowGone: String(localized: "The window is no longer on screen.")
        }
    }
}

/// A snapshot of what ScreenCaptureKit can see. The objects in it are immutable.
nonisolated struct ScreenContent: @unchecked Sendable {
    let content: SCShareableContent

    /// False while Karecik has no window at all. Then there is nothing to leave out of a picture yet.
    var knowsOwnApp: Bool { content.applications.contains { $0.processID == getpid() } }

    static func load() async throws -> ScreenContent {
        let visible = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        if ScreenContent(content: visible).knowsOwnApp { return ScreenContent(content: visible) }
        // An overlay that was just put up may not be listed yet. The full list still names this app,
        // and excluding the app covers windows that appear later.
        return ScreenContent(content: try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false))
    }

    /// Everything on a display but Karecik, and without the desktop icons if asked.
    func filter(display id: CGDirectDisplayID, hidesDesktopIcons: Bool) throws -> SCContentFilter {
        guard let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.displayGone }
        let own = content.applications.filter { $0.processID == getpid() }
        // For apps that are not excluded, "excepting" a window hides it.
        let hidden = hidesDesktopIcons ? content.windows.filter(Self.isDesktopIcons) : []
        return SCContentFilter(display: display, excludingApplications: own, exceptingWindows: hidden)
    }

    func window(_ id: CGWindowID) -> SCWindow? { content.windows.first { $0.windowID == id } }

    func wallpaperWindows(on frame: CGRect) -> [SCWindow] {
        content.windows.filter { $0.windowLayer < Int(CGWindowLevelForKey(.desktopIconWindow)) && $0.frame.intersects(frame) }
    }

    private static func isDesktopIcons(_ window: SCWindow) -> Bool {
        window.windowLayer == Int(CGWindowLevelForKey(.desktopIconWindow))
            && window.owningApplication?.bundleIdentifier == "com.apple.finder"
    }
}

/// Thin layer over SCScreenshotManager. All sizes are whole pixels.
nonisolated enum ScreenGrabber {
    /// `rect` in display-local points.
    static func picture(_ filter: SCContentFilter, rect: CGRect, scale: CGFloat, showsCursor: Bool) async throws -> CGImage {
        let config = configuration(width: rect.width * scale, height: rect.height * scale)
        config.sourceRect = rect
        config.showsCursor = showsCursor
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    /// One window with transparent corners and no shadow, even if others cover it.
    static func window(_ window: SCWindow) async throws -> (image: CGImage, scale: CGFloat) {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = CGFloat(filter.pointPixelScale)
        let config = configuration(width: filter.contentRect.width * scale, height: filter.contentRect.height * scale)
        config.ignoreShadowsSingleWindow = true
        config.ignoreGlobalClipSingleWindow = true
        config.showsCursor = false
        return (try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config), scale)
    }

    /// The desktop picture as it looks now, dynamic and video wallpapers included.
    static func wallpaper(_ content: ScreenContent, display id: CGDirectDisplayID, scale: CGFloat) async throws -> CGImage? {
        guard let display = content.content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.displayGone }
        let windows = content.wallpaperWindows(on: display.frame)
        guard !windows.isEmpty else { return nil }
        let filter = SCContentFilter(display: display, including: windows)
        let image = try await picture(filter, rect: CGRect(origin: .zero, size: display.frame.size), scale: scale, showsCursor: false)
        let middle = CGPoint(x: image.width / 2, y: image.height / 2)
        return PixelPicture(image: image).color(at: middle).map { $0.a > 0.99 } == true ? image : nil
    }

    private static func configuration(width: CGFloat, height: CGFloat) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        config.width = max(1, Int(width.rounded()))
        config.height = max(1, Int(height.rounded()))
        config.captureResolution = .best
        return config
    }
}
