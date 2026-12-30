import AppKit
import KarecikKit
import SwiftUI

/// Receives the events of one display's overlay.
protocol OverlayInput: AnyObject {
    func mouseMoved(_ event: NSEvent)
    func mouseDown(_ event: NSEvent)
    func mouseUp(_ event: NSEvent)
    func modifiersChanged(_ event: NSEvent)
    func keyDown(_ event: NSEvent)
    func keyUp(_ event: NSEvent)
    func cancel()
}

/// One display's overlay. Shows an `OverlayState` and passes events on.
final class OverlayView: NSView {
    weak var input: OverlayInput?
    let geometry: DisplayGeometry
    /// Kept apart from the frozen picture: without freezing, only the pixels near the cursor are known.
    private(set) var picture: PixelPicture?
    private let canvas: OverlayCanvas
    private let loupe = LoupeView(frame: .zero)
    private let sizeLabel = HUDLabel(frame: .zero)
    private let badge = PassiveHost(), hintBar = PassiveHost(), prompt = PassiveHost(), tray = PassiveHost()
    private var shownHover: OverlayState.Hover?
    private var shownHints: String?
    private var shownColors: [RGBA] = []
    private var state = OverlayState()

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

    init(geometry: DisplayGeometry) {
        self.geometry = geometry
        canvas = OverlayCanvas(frame: geometry.bounds, scale: geometry.scale)
        super.init(frame: geometry.bounds)
        wantsLayer = true
        for view in [canvas, badge, sizeLabel, prompt, tray, hintBar, loupe] as [NSView] {
            view.isHidden = view !== canvas
            addSubview(view)
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { nil }

    func freeze(_ image: CGImage) {
        canvas.freeze(image)
        show(PixelPicture(image: image))
    }

    func show(_ picture: PixelPicture) { self.picture = picture }

    func render(_ state: OverlayState) {
        self.state = state
        canvas.render(state)
        placeSizeLabel()
        placeLoupe()
        placeBadge()
        placeBars()
    }

    private func placeSizeLabel() {
        sizeLabel.isHidden = state.selection == nil
        guard let selection = state.selection, let cursor = state.cursor else { return }
        sizeLabel.text = state.sizeText
        sizeLabel.frame = Placement.sizeLabel(size: sizeLabel.fittingSize, selection: selection, cursor: points(cursor), bounds: bounds)
    }

    private func placeLoupe() {
        guard let size = state.loupe, let cursor = state.cursor, let picture, picture.rect.contains(cursor) else { loupe.isHidden = true; return }
        loupe.isHidden = false
        let frame = Placement.loupe(size: LoupeView.size(size), cursor: points(cursor), anchor: state.anchor, bounds: bounds)
        // Whole pixels keep the grid sharp.
        loupe.frame = backingAlignedRect(frame, options: .alignAllEdgesNearest)
        loupe.update(size: size, picture: picture, pixel: cursor, readout: state.readout)
    }

    private func placeBadge() {
        guard let hover = state.hover, state.selection == nil else { badge.isHidden = true; return }
        if hover != shownHover { badge.show(WindowBadge(hover: hover)); shownHover = hover }
        badge.isHidden = false
        let size = badge.fittingSize
        let frame = CGRect(x: hover.rect.midX - size.width / 2, y: hover.rect.midY - size.height / 2, width: size.width, height: size.height)
        badge.frame = Placement.clamp(frame.integral, to: bounds.insetBy(dx: 8, dy: 8))
        // Never between the user and the pixels they aim at.
        badge.alphaValue = state.cursor.map { badge.frame.insetBy(dx: -24, dy: -24).contains(points($0)) } == true && state.mode != .window ? 0 : 1
    }

    private func placeBars() {
        let cursor = state.cursor.map(points)
        let taken = loupe.isHidden ? cursor.map { CGRect(origin: $0, size: CGSize(width: 1, height: 1)) } : loupe.frame
        if case .area(let text) = state.mode, cursor != nil, state.selection == nil {
            if prompt.isHidden { prompt.show(PromptLabel(text: text)); prompt.isHidden = false }
            // Clear of the menu bar and the notch.
            place(prompt, y: 64, avoiding: taken)
        } else { prompt.isHidden = true }

        hintBar.isHidden = !state.showsHints || cursor == nil
        if !hintBar.isHidden {
            let key = "\(state.mode)\(state.selection != nil)"
            if key != shownHints { hintBar.show(HintBar(hints: HintBar.hints(for: state.mode, dragging: state.selection != nil))); shownHints = key }
            place(hintBar, y: bounds.height - 96 - hintBar.fittingSize.height, avoiding: taken)
        }

        tray.isHidden = state.collected.isEmpty || cursor == nil
        if !tray.isHidden {
            if state.collected != shownColors { tray.show(SwatchTray(colors: state.collected)); shownColors = state.collected }
            place(tray, y: 64, avoiding: taken)
        }
    }

    private func place(_ view: NSView, y: CGFloat, avoiding taken: CGRect?) {
        let size = view.fittingSize
        view.frame = CGRect(x: ((bounds.width - size.width) / 2).rounded(), y: y.rounded(), width: size.width, height: size.height)
        view.alphaValue = taken.map { view.frame.insetBy(dx: -12, dy: -12).intersects($0) } == true ? 0 : 1
    }

    private func points(_ pixel: CGPoint) -> CGPoint { CGPoint(x: pixel.x / geometry.scale, y: pixel.y / geometry.scale) }

    // MARK: Events

    override func mouseMoved(with event: NSEvent) { pointer.set(); input?.mouseMoved(event) }
    override func mouseEntered(with event: NSEvent) { pointer.set(); input?.mouseMoved(event) }
    override func mouseDragged(with event: NSEvent) { input?.mouseMoved(event) }
    override func mouseDown(with event: NSEvent) { input?.mouseDown(event) }
    override func mouseUp(with event: NSEvent) { input?.mouseUp(event) }
    override func rightMouseDown(with event: NSEvent) { input?.cancel() }
    override func flagsChanged(with event: NSEvent) { input?.modifiersChanged(event) }
    override func keyDown(with event: NSEvent) { input?.keyDown(event) }
    override func keyUp(with event: NSEvent) { input?.keyUp(event) }
    /// Command keys would otherwise reach the app's main menu.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command) else { return false }
        input?.keyDown(event)
        return true
    }
    // Cursor updates only reach the panel with the keyboard. The other displays set it on movement.
    override func cursorUpdate(with event: NSEvent) { pointer.set() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: pointer) }

    private var pointer: NSCursor { state.mode == .window ? .arrow : Self.blankCursor }

    /// The crosshair and the loupe show the position. In slow mode the real cursor runs ahead of it.
    private static let blankCursor = NSCursor(image: NSImage(size: CGSize(width: 16, height: 16), flipped: false) { _ in true }, hotSpot: CGPoint(x: 8, y: 8))
}

/// SwiftUI content that never takes part in event handling.
private final class PassiveHost: NSView {
    private var host: NSHostingView<AnyView>?
    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
    convenience init() { self.init(frame: .zero) }
    required init?(coder: NSCoder) { nil }
    override var fittingSize: NSSize { host?.fittingSize ?? .zero }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    func show(_ view: some View) {
        host?.removeFromSuperview()
        let new = NSHostingView(rootView: AnyView(view))
        new.safeAreaRegions = []
        new.frame = bounds
        new.autoresizingMask = [.width, .height]
        addSubview(new)
        host = new
    }
}
