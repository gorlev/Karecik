import AppKit

/// Covers one display, full-screen Spaces included, and takes keys without activating Karecik,
/// so the app being captured stays in front.
final class OverlayPanel: NSPanel {
    init(frame: CGRect, content: NSView) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // Set, not left to the default: the window server would pass clicks through clear pixels.
        ignoresMouseEvents = false
        contentView = content
        setFrame(frame, display: false)
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// AppKit moves windows out from under the menu bar otherwise.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
