import AppKit

/// Turns the scroll wheel over a point. Needs Accessibility.
///
/// The pointer moves to the point once, so that hover-dependent apps scroll the right view, and
/// returns to its old place with `restorePointer`.
final class ScrollWheel {
    private let point: CGPoint
    private let pointer = CGEvent(source: nil)?.location
    private var hasMovedPointer = false

    init(over area: ScreenArea) {
        let display = CGDisplayBounds(area.displayID)
        point = CGPoint(x: display.minX + area.rect.midX, y: display.minY + area.rect.midY)
    }

    /// Positive points move down the page. Small bites, like a hand on a trackpad.
    func scroll(_ points: Int) async throws {
        if !hasMovedPointer {
            hasMovedPointer = true
            movePointer(to: point)
            try await Task.sleep(for: .milliseconds(30))
        }
        var rest = points
        while rest != 0 {
            let bite = min(max(rest, -40), 40)
            rest -= bite
            let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(-bite), wheel2: 0, wheel3: 0)
            event?.location = point
            event?.post(tap: .cghidEventTap)
            try await Task.sleep(for: .milliseconds(8))
        }
    }

    func restorePointer() {
        guard hasMovedPointer, let pointer else { return }
        hasMovedPointer = false
        movePointer(to: pointer)
    }

    private func movePointer(to point: CGPoint) {
        CGWarpMouseCursorPosition(point)
        // Without this the mouse is stuck for a quarter of a second after a jump.
        CGAssociateMouseAndMouseCursorPosition(1)
    }
}
