import AppKit

/// Draws a soft ring wherever the user clicks. This window is part of the recording on purpose.
final class ClickRings: NSWindow {
    private var monitor: Any?

    init(over area: ScreenArea) {
        super.init(contentRect: area.appKitRect, styleMask: .borderless, backing: .buffered, defer: false)
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        contentView = view
        orderFrontRegardless()
        // Only clicks in other apps arrive here, so the recording controls make no rings.
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            let isRight = event.type == .rightMouseDown
            MainActor.assumeIsolated { self?.ring(at: NSEvent.mouseLocation, isRight: isRight) }
        }
    }

    override func close() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        super.close()
    }

    private func ring(at point: CGPoint, isRight: Bool) {
        guard frame.contains(point), let host = contentView?.layer else { return }
        let ring = Self.makeRing(isRight: isRight)
        ring.position = CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
        host.addSublayer(ring)

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 0.9, 0]
        fade.keyTimes = [0, 0.12, 0.45, 1]
        var animations: [CAAnimation] = [fade]
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.45
            grow.toValue = 1.1
            grow.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
            animations.append(grow)
        }
        let group = CAAnimationGroup()
        group.animations = animations
        group.duration = 0.55
        CATransaction.begin()
        CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
        ring.add(group, forKey: "click")
        CATransaction.commit()
    }

    /// A second, thinner circle marks a right click.
    static func makeRing(isRight: Bool) -> CAShapeLayer {
        let size: CGFloat = 44
        let ring = CAShapeLayer()
        ring.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        ring.path = CGPath(ellipseIn: ring.bounds.insetBy(dx: 2, dy: 2), transform: nil)
        ring.fillColor = Theme.emberNS.withAlphaComponent(0.18).cgColor
        ring.strokeColor = Theme.emberNS.cgColor
        ring.lineWidth = 2.5
        ring.opacity = 0
        if isRight {
            let inner = CAShapeLayer()
            inner.frame = ring.bounds
            inner.path = CGPath(ellipseIn: ring.bounds.insetBy(dx: 9, dy: 9), transform: nil)
            inner.fillColor = nil
            inner.strokeColor = Theme.emberNS.cgColor
            inner.lineWidth = 1.5
            ring.addSublayer(inner)
        }
        return ring
    }
}
