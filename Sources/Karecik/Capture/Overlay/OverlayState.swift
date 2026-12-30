import AppKit
import KarecikKit

/// What the user is choosing.
enum OverlayMode: Equatable {
    /// Click a window or drag an area.
    case capture
    case window
    /// Like `capture`, but a window only lends its frame. The prompt says what the area is for.
    case area(prompt: String)
    case color
}

enum OverlayResult {
    case area(ScreenArea)
    case window(WindowInfo, ScreenArea)
    case colors([RGBA])
}

/// Everything one display's overlay shows. Rects are display-local points, origin top left.
struct OverlayState {
    struct Hover: Equatable {
        var rect: CGRect
        var appName: String
        var title: String?
        var pid: pid_t
        var icon: NSImage?
    }
    struct Readout: Equatable {
        var color: RGBA
        var text: String
        var name: String?
        /// Shown for a moment after the color was copied.
        var copied = false
    }
    enum LoupeSize { case normal, zoomed, picker, pickerZoomed }

    var mode = OverlayMode.capture
    /// Pixel under the cursor, nil when the cursor is on another display.
    var cursor: CGPoint?
    var selection: CGRect?
    /// Where the drag began, in points.
    var anchor: CGPoint?
    var sizeText = ""
    var hover: Hover?
    var loupe: LoupeSize?
    var readout: Readout?
    var showsHints = false
    var collected: [RGBA] = []
}
