import AppKit
import KarecikKit
import SwiftUI

/// Small floating control that takes keys without activating Karecik, so the app being captured
/// stays in front. It sizes itself to its content.
final class FloatingPanel: NSPanel {
    /// Room for the shadow around the visible surface.
    static let margin: CGFloat = 28
    private var place: (CGSize) -> CGRect = { CGRect(origin: .zero, size: $0) }

    private var placed: CGRect?

    /// `place` gets the size of the visible surface and returns its frame on screen.
    init(level: NSWindow.Level = .statusBar, cornerRadius: CGFloat = 16, place: @escaping (CGSize) -> CGRect, @ViewBuilder content: () -> some View) {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.place = place
        self.level = level
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        animationBehavior = .utilityWindow
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let root = content().fixedSize()
            .floatingSurface(cornerRadius: cornerRadius)
            .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { [weak self] in self?.fit($0) })
            .padding(Self.margin)
        let host = FirstClickHostingView(rootView: root)
        host.sizingOptions = []
        contentView = host
        fit(CGSize(width: host.fittingSize.width - 2 * Self.margin, height: host.fittingSize.height - 2 * Self.margin))
    }

    override var canBecomeKey: Bool { true }

    private func fit(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        var target = place(size).insetBy(dx: -Self.margin, dy: -Self.margin)
        // Stay where the user dragged it.
        if let placed, frame.origin != placed.origin {
            target.origin = CGPoint(x: frame.midX - target.width / 2, y: frame.midY - target.height / 2)
        }
        setFrame(target, display: true)
        placed = frame
    }

    func present() { makeKeyAndOrderFront(nil) }
}

/// Buttons react to the first click even while another app has the keyboard.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension ScreenArea {
    var screen: NSScreen? {
        NSScreen.screens.first { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == displayID }
    }

    /// The whole display the area is on.
    var wholeDisplay: ScreenArea {
        let bounds = CGDisplayBounds(displayID)
        return ScreenArea(displayID: displayID, rect: CGRect(origin: .zero, size: bounds.size), scale: scale, appKitRect: screen?.frame ?? appKitRect)
    }

    func panelFrame(_ size: CGSize, order: [PanelPlacement.Side]) -> CGRect {
        PanelPlacement.frame(size: size, beside: appKitRect, in: screen?.visibleFrame ?? appKitRect, order: order)
    }
}

/// Thin ember line just outside an area. Clicks go through it.
final class AreaFrameWindow: NSWindow {
    init(_ area: ScreenArea) {
        let outer = area.appKitRect.insetBy(dx: -3, dy: -3)
        let frame = area.screen.map { outer.intersection($0.frame) } ?? outer
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = NSHostingView(rootView: AreaFrameLine())
        orderFrontRegardless()
    }
}

struct AreaFrameLine: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .strokeBorder(Theme.ember, lineWidth: 2)
            .accessibilityHidden(true)
    }
}
