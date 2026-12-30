import AppKit

/// Short confirmation near the bottom of the active screen.
enum Toast {
    static var snapshots: [Snapshot] { [] }
    static func show(_ title: String, detail: String? = nil, symbol: String? = nil, color: NSColor? = nil) {}
}
