import AppKit

/// Scrolls the chosen area and stitches one tall picture.
final class ScrollCapture {
    static let shared = ScrollCapture()
    static var snapshots: [Snapshot] { [] }
    func run() async throws -> Capture? { nil }
}
