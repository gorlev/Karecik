import AppKit
import Observation

/// Global shortcuts through Carbon, which needs no permission.
@Observable
final class HotkeyCenter {
    static let shared = HotkeyCenter()
    /// Actions whose shortcut another app or the system already owns.
    private(set) var failed: Set<AppAction> = []
    func reload() {}
    /// While the user records a new shortcut in Settings.
    func suspend(_ on: Bool) {}
}
