import AppKit
import SwiftUI

/// A borderless panel that floats over other apps without activating Karecik.
final class FloatingPanel: NSPanel {
    var takesKeys = false
    override var canBecomeKey: Bool { takesKeys }

    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        becomesKeyOnlyIfNeeded = false
    }

    /// AppKit would otherwise push a moved or stacked panel back under the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Controls that react to the first click while another app is in front.
/// Not generic: Swift 6.3 crashes on the deinit of a generic hosting view in release builds.
final class FirstMouseHostingView: NSHostingView<AnyView> {
    convenience init(_ content: some View) { self.init(rootView: AnyView(content)) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
