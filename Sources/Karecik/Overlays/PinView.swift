import AppKit

/// The pinned picture itself: all pointer and keyboard handling.
final class PinView: NSView {
    weak var pin: PinController?
    /// Views shown only while hovering.
    var controls: [NSView] = []

    private let image: CGImage

    init(image: CGImage) {
        self.image = image
        super.init(frame: .zero)
        wantsLayer = true
        layer?.contentsGravity = .resize
        layer?.minificationFilter = .trilinear
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.black.withAlphaComponent(0.18).cgColor
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(String(localized: "Pinned screenshot"))
    }

    required init?(coder: NSCoder) { nil }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.contents = image }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { showControls(true) }
    override func mouseExited(with event: NSEvent) { showControls(false) }

    func showControls(_ show: Bool) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            controls.forEach { $0.animator().alphaValue = show ? 1 : 0 }
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        if event.clickCount == 2 { pin?.close() } else { window?.performDrag(with: event) }
    }

    override func scrollWheel(with event: NSEvent) {
        let step = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 8)
        if event.modifierFlags.contains(.option) {
            pin?.fade(by: step * 0.004)
        } else {
            pin?.resize(by: exp(step * 0.004))
        }
    }

    override func magnify(with event: NSEvent) { pin?.resize(by: 1 + event.magnification) }

    override func keyDown(with event: NSEvent) {
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        switch event.specialKey {
        case .leftArrow: pin?.nudge(dx: -step, dy: 0)
        case .rightArrow: pin?.nudge(dx: step, dy: 0)
        case .upArrow: pin?.nudge(dx: 0, dy: step)
        case .downArrow: pin?.nudge(dx: 0, dy: -step)
        case .carriageReturn, .enter: pin?.edit()
        default:
            if event.keyCode == 53 { pin?.close() }
            else if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "c" { pin?.copyImage() }
            else if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "w" { pin?.close() }
            else { super.keyDown(with: event) }
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, _ key: String = "", on: Bool = false) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            item.state = on ? .on : .off
        }
        add(String(localized: "Copy"), #selector(copyPin), "c")
        add(String(localized: "Open in editor"), #selector(editPin))
        add(String(localized: "Save"), #selector(savePin))
        menu.addItem(.separator())
        add(String(localized: "Actual size"), #selector(actualSize))
        add(String(localized: "Click through"), #selector(clickThrough))
        menu.addItem(.separator())
        add(String(localized: "Close"), #selector(closePin), "w")
        add(String(localized: "Close all pins"), #selector(closeAllPins))
        return menu
    }

    @objc private func copyPin() { pin?.copyImage() }
    @objc private func editPin() { pin?.edit() }
    @objc private func savePin() { pin?.save() }
    @objc private func actualSize() { pin?.actualSize() }
    @objc private func clickThrough() {
        pin?.setClickThrough(true)
        Toast.show(String(localized: "Clicks pass through this pin"), detail: String(localized: "Turn it off from the menu bar."), symbol: "cursorarrow.rays")
    }
    @objc private func closePin() { pin?.close() }
    @objc private func closeAllPins() { PinController.closeAll() }
}
