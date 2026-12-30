import AppKit

final class PinController {
    static var snapshots: [Snapshot] { [] }
    /// Floating picture above all windows. `rect` in AppKit screen coordinates, nil centers it.
    static func pin(_ image: CGImage, scale: CGFloat, at rect: CGRect?) {}
}
