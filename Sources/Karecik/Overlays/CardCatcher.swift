import AppKit
import SwiftUI

/// Pointer handling for the preview card: click opens, a leftward swipe dismisses, any other
/// drag takes the picture along as a file.
struct CardCatcher: NSViewRepresentable {
    var click: () -> Void
    var hover: (Bool) -> Void
    var swipe: (_ offset: CGFloat, _ ended: Bool) -> Void
    var file: () -> URL?
    var dropped: () -> Void

    func makeNSView(context: Context) -> View { View() }
    func updateNSView(_ view: View, context: Context) { view.handlers = self }

    final class View: NSView, NSDraggingSource {
        var handlers: CardCatcher?
        private var start: CGPoint?
        private var swiping = false
        private var dragging = false
        private var scrolled: CGFloat = 0

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        override func mouseEntered(with event: NSEvent) { handlers?.hover(true) }
        override func mouseExited(with event: NSEvent) { handlers?.hover(false) }

        override func mouseDown(with event: NSEvent) {
            start = event.locationInWindow
            swiping = false
            dragging = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start, !dragging else { return }
            let dx = event.locationInWindow.x - start.x, dy = event.locationInWindow.y - start.y
            if !swiping {
                guard hypot(dx, dy) > 5 else { return }
                if dx < 0, -dx > abs(dy) * 2 { swiping = true } else { beginDrag(event); return }
            }
            handlers?.swipe(min(dx, 0), false)
        }

        override func mouseUp(with event: NSEvent) {
            defer { start = nil }
            guard let start, !dragging else { return }
            if swiping { handlers?.swipe(min(event.locationInWindow.x - start.x, 0), true) } else { handlers?.click() }
        }

        override func scrollWheel(with event: NSEvent) {
            guard event.momentumPhase == [] else { return }
            if event.phase == .began { scrolled = 0 }
            scrolled = min(scrolled + event.scrollingDeltaX, 0)
            let ended = event.phase == .ended || event.phase == .cancelled || event.phase == []
            handlers?.swipe(scrolled, ended)
            if ended { scrolled = 0 }
        }

        private func beginDrag(_ event: NSEvent) {
            guard let url = handlers?.file() else { return }
            dragging = true
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let picture = ImageCoding.thumbnail(at: url, maxSide: 320)
                .map { NSImage(cgImage: $0, size: NSSize(width: $0.width / 2, height: $0.height / 2)) }
                ?? NSWorkspace.shared.icon(forFile: url.path)
            let at = convert(event.locationInWindow, from: nil)
            item.setDraggingFrame(CGRect(x: at.x - picture.size.width / 2, y: at.y - picture.size.height / 2,
                                         width: picture.size.width, height: picture.size.height), contents: picture)
            beginDraggingSession(with: [item], event: event, source: self)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            dragging = false
            if operation != [] { handlers?.dropped() }
        }
    }
}
