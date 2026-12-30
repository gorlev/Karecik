import AppKit
final class OnboardingController {
    static var snapshots: [Snapshot] { [] }
    static func show() {}
    /// Only the Screen Recording step, when a capture was asked for without permission.
    static func showPermission() {}
}
