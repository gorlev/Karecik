import AppKit
import KarecikKit

/// Typing directly on the picture. The renderer draws the letters live, plate and all; this view
/// only adds the caret and the selection. It works in base pixels and is scaled as a whole, so its
/// letters sit exactly on the drawn ones at any zoom.
final class TextEditor: NSObject, NSTextViewDelegate {
    private final class Host: NSView {
        override var isFlipped: Bool { true }
    }

    let id: UUID
    private let model: EditorModel
    private unowned let canvas: CanvasView
    private let host = Host()
    private let view: NSTextView
    private let rotation: CGFloat

    init?(_ id: UUID, model: EditorModel, canvas: CanvasView) {
        guard let a = model.annotation(id) else { return nil }
        self.id = id
        self.model = model
        self.canvas = canvas
        rotation = a.rotation
        view = NSTextView(frame: .zero)
        super.init()
        view.delegate = self
        view.drawsBackground = false
        view.isRichText = false
        view.allowsUndo = true
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = false
        view.textContainer?.size = CGSize(width: 1e6, height: 1e6)
        view.isHorizontallyResizable = true
        view.isVerticallyResizable = true
        view.maxSize = CGSize(width: 1e6, height: 1e6)
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.string = a.text
        host.addSubview(view)
        canvas.addSubview(host)
        // Letters are typed upright, then turned back.
        if rotation != 0 { var flat = a; flat.rotation = 0; model.replace([flat]) }
        styleChanged()
        canvas.window?.makeFirstResponder(view)
        view.setSelectedRange(NSRange(location: 0, length: (a.text as NSString).length))
    }

    func contains(_ p: CGPoint) -> Bool { host.frame.contains(p) }

    func styleChanged() {
        guard let a = model.annotation(id) else { return }
        let font = TextLayout.font(a.style), paragraph = NSMutableParagraphStyle()
        let lineHeight = max(font.ascender - font.descender, font.pointSize * 1.2)
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.clear, .paragraphStyle: paragraph]
        view.typingAttributes = attributes
        view.textStorage?.setAttributes(attributes, range: NSRange(location: 0, length: view.textStorage?.length ?? 0))
        let ink = TextLayout.textColor(a.style).nsColor
        view.insertionPointColor = ink
        view.selectedTextAttributes = [.backgroundColor: ink.withAlphaComponent(0.3)]
        place()
    }

    func place() {
        guard let a = model.annotation(id) else { return }
        let size = TextLayout.textSize(a), em = a.style.fontSize
        let area = CGRect(origin: a.rect.origin, size: CGSize(width: size.width + em, height: size.height))
        host.frame = canvas.viewport.toView(area)
        host.bounds = CGRect(origin: .zero, size: area.size)
        view.frame = host.bounds
    }

    func textDidChange(_ notification: Notification) {
        guard var a = model.annotation(id) else { return }
        a.text = view.string
        model.replace([a])
        place()
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        // Command-Return has no text command of its own, so the key itself is checked.
        let event = NSApp.currentEvent
        let commandReturn = event?.type == .keyDown && event?.keyCode == 36 && event?.modifierFlags.contains(.command) == true
        guard selector == #selector(NSResponder.cancelOperation(_:)) || commandReturn else { return false }
        canvas.endTextEditing()
        return true
    }

    func end() {
        host.removeFromSuperview()
        if rotation != 0, var a = model.annotation(id) { a.rotation = rotation; model.replace([a]) }
    }
}

extension CanvasView {
    func createText(at p: CGPoint) {
        var a = model.make(.text)
        // The click lands in the middle of the first line.
        a.rect.origin = CGPoint(x: p.x.rounded(), y: (p.y - TextLayout.textSize(a).height / 2).rounded())
        model.begin()
        model.live { $0.annotations.append(a) }
        model.selection = [a.id]
        startTextEditing(a.id)
    }

    func startTextEditing(_ id: UUID) {
        endTextEditing()
        model.begin()
        model.setMarquee(nil)
        textEditor = TextEditor(id, model: model, canvas: self)
        model.editingText = textEditor?.id
        overlay.needsDisplay = true
    }

    /// Keeps the text, or removes the object when nothing was typed.
    func endTextEditing() {
        guard let editor = textEditor else { return }
        textEditor = nil
        model.editingText = nil
        editor.end()
        let blank = model.annotation(editor.id)?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
        if blank {
            model.live { $0.annotations.removeAll { $0.id == editor.id } }
            model.selection.remove(editor.id)
        }
        model.commit(String(localized: "Text"))
        if window?.firstResponder !== self { window?.makeFirstResponder(self) }
        settle()
    }
}
