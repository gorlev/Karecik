import AppKit
import KarecikKit

/// One connected display.
struct Display: Equatable {
    let id: CGDirectDisplayID
    let geometry: DisplayGeometry

    init(id: CGDirectDisplayID, geometry: DisplayGeometry) { self.id = id; self.geometry = geometry }

    init?(_ screen: NSScreen) {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        self.init(id: number.uint32Value, geometry: DisplayGeometry(frame: screen.frame, scale: screen.backingScaleFactor))
    }

    static var all: [Display] { NSScreen.screens.compactMap(Display.init) }
    static func with(id: CGDirectDisplayID) -> Display? { all.first { $0.id == id } }

    static func under(_ point: CGPoint) -> Display? {
        let displays = all
        return displays.first { $0.geometry.contains(point) } ?? displays.first
    }

    /// Height of the display that holds the origin of both global coordinate systems.
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// Stays the same across restarts and reconnects, unlike the display ID.
    var uuid: String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }

    /// Whole pixels, cut to the display.
    func area(_ rect: CGRect) -> ScreenArea {
        let aligned = geometry.aligned(rect)
        return ScreenArea(displayID: id, rect: aligned, scale: geometry.scale, appKitRect: geometry.global(aligned))
    }

    var fullArea: ScreenArea { area(geometry.bounds) }
}
