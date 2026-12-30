import AppKit
import KarecikKit
import SwiftUI

/// A tiny copy of the picture that can be dragged into other apps as a finished file.
struct DragOutHandle: NSViewRepresentable {
    let model: EditorModel

    func makeNSView(context: Context) -> DragOutView { DragOutView(model: model) }
    func updateNSView(_ view: DragOutView, context: Context) { view.show(model.shot) }
}

final class DragOutView: NSView, NSDraggingSource {
    private let model: EditorModel
    private var shown: (base: CGImage, crop: CGRect?)?
    private var thumbnail: CGImage?
    private var pressed: NSPoint?

    init(model: EditorModel) {
        self.model = model
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(String(localized: "Drag the finished picture into any app"))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    func show(_ shot: Shot) {
        guard shown?.base !== shot.base || shown?.crop != shot.crop else { return }
        shown = (shot.base, shot.crop)
        Task {
            let small = await Task.detached { () -> CGImage? in
                guard let visible = ImageOps.crop(shot.base, to: shot.frame) else { return nil }
                let k = min(1, 160 / max(CGFloat(visible.width), CGFloat(visible.height)))
                return ImageOps.resize(visible, to: CGSize(width: max(1, CGFloat(visible.width) * k), height: max(1, CGFloat(visible.height) * k)))
            }.value
            thumbnail = small
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 1, dy: 1), shape = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        NSColor.quaternaryLabelColor.setFill(); r.fill()
        if let thumbnail, let ctx = NSGraphicsContext.current?.cgContext {
            let w = CGFloat(thumbnail.width), h = CGFloat(thumbnail.height), k = max(r.width / w, r.height / h)
            // Top of the picture, which tells more than its middle.
            ctx.interpolationQuality = .high
            ctx.draw(thumbnail, in: CGRect(x: r.midX - w * k / 2, y: r.maxY - h * k, width: w * k, height: h * k))
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.labelColor.withAlphaComponent(0.3).setStroke()
        shape.lineWidth = 1
        shape.stroke()
    }

    override func mouseDown(with event: NSEvent) { pressed = event.locationInWindow }
    override func mouseUp(with event: NSEvent) { pressed = nil }
    override func mouseDragged(with event: NSEvent) {
        guard let start = pressed, hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3 else { return }
        pressed = nil
        model.canvas?.endTextEditing()
        guard let url = Exporter.temporaryFile(model.shot) else { return }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let picture = NSImage(cgImage: thumbnail ?? model.shot.base, size: .zero)
        let k = min(1, 120 / max(picture.size.width, picture.size.height)), size = CGSize(width: picture.size.width * k, height: picture.size.height * k)
        let p = convert(event.locationInWindow, from: nil)
        item.setDraggingFrame(CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height), contents: picture)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // Dropping the picture on its own canvas would only paste it onto itself.
        context == .outsideApplication ? .copy : []
    }
}

extension CanvasView {
    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { sender.draggingSource is DragOutView ? [] : .copy }
    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let board = sender.draggingPasteboard
        if let url = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first,
           let image = Exporter.loadImage(url)?.image {
            model.addOverlay(image)
            return true
        }
        guard let data = board.data(forType: .png) ?? board.data(forType: .tiff), let image = NSBitmapImageRep(data: data)?.cgImage else { return false }
        model.addOverlay(image)
        return true
    }
}
