import AppKit
import KarecikKit

/// A window on screen, as the window server reports it.
struct WindowInfo: Equatable {
    var id: CGWindowID
    var pid: pid_t
    var appName: String
    var title: String?
    /// AppKit global coordinates.
    var frame: CGRect
}

enum WindowList {
    /// Front to back, without Karecik, the Dock, and the menu bar. ScreenCaptureKit does not
    /// promise an order and is slower, so hovering uses this list.
    static func onScreen() -> [WindowInfo] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let height = Display.primaryHeight, own = getpid()
        return list.compactMap { entry in
            guard let id = entry[kCGWindowNumber as String] as? CGWindowID,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != own,
                  let layer = entry[kCGWindowLayer as String] as? Int, isCapturable(layer: layer),
                  (entry[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let dictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary),
                  bounds.width >= 24, bounds.height >= 24 else { return nil }
            let title = entry[kCGWindowName as String] as? String
            return WindowInfo(id: id, pid: pid, appName: entry[kCGWindowOwnerName as String] as? String ?? "",
                              title: title?.isEmpty == true ? nil : title,
                              frame: DisplayGeometry.flip(bounds, primaryHeight: height))
        }
    }

    static func topmost(at point: CGPoint, in windows: [WindowInfo]) -> WindowInfo? {
        windows.first { $0.frame.contains(point) }
    }

    /// Normal and floating windows, dialogs, and open menus. The Dock starts at 20, the menu bar at 24.
    private static func isCapturable(layer: Int) -> Bool {
        (0..<Int(CGWindowLevelForKey(.dockWindow))).contains(layer) || layer == Int(CGWindowLevelForKey(.popUpMenuWindow))
    }
}
