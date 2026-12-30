import AppKit
import KarecikKit

/// Still captures. Every call returns nil when the user cancels.
final class CaptureService {
    static let shared = CaptureService()
    static var snapshots: [Snapshot] { [] }
    func area() async throws -> Capture? { nil }
    func screen() async throws -> Capture? { nil }
    func window() async throws -> Capture? { nil }
    func activeWindow() async throws -> Capture? { nil }
    func repeatArea() async throws -> Capture? { nil }
    func delayed() async throws -> Capture? { nil }
    /// Full-screen loupe; copies the color under the cursor in the user's format.
    func pickColor() async throws {}
    /// Area selection only, for scrolling capture and recording.
    func selectArea(prompt: String) async throws -> ScreenArea? { nil }
    /// One picture of an area, without Karecik's own windows.
    func grab(_ area: ScreenArea, showsCursor: Bool = false) async throws -> CGImage { throw CancellationError() }
}

struct ScreenArea {
    var displayID: CGDirectDisplayID
    /// Points inside the display, origin top left, whole pixels.
    var rect: CGRect
    var scale: CGFloat
    /// The same area in AppKit global coordinates (origin bottom left).
    var appKitRect: CGRect
}
