import AppKit
import Carbon.HIToolbox
import KarecikKit

extension CanvasView {
    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let shift = flags.contains(.shift)
        switch Int(event.keyCode) {
        case kVK_Space: if !event.isARepeat { spaceDown = true }; return
        case kVK_Escape: escape(); return
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if model.marquee != nil { model.cropToMarquee() }
            else if let one = model.selected.first, model.selection.count == 1, one.kind == .text { startTextEditing(one.id) }
            return
        case kVK_Delete, kVK_ForwardDelete:
            if model.marquee != nil { model.eraseMarquee() } else { model.deleteSelection() }
            return
        case kVK_Tab:
            if model.tool == .color { copyProbedColor() } else { model.selectNext(backward: shift) }
            return
        case kVK_LeftArrow: arrow(-1, 0, flags); return
        case kVK_RightArrow: arrow(1, 0, flags); return
        case kVK_UpArrow: arrow(0, -1, flags); return
        case kVK_DownArrow: arrow(0, 1, flags); return
        default: break
        }
        guard flags.isSubset(of: [.shift, .option]) else { super.keyDown(with: event); return }
        // Brackets need Option on many keyboards, so the typed character counts, then the key's place.
        let typed = event.characters ?? "", plain = event.charactersIgnoringModifiers ?? ""
        if model.marquee != nil {
            if typed == "[" || event.keyCode == kVK_ANSI_LeftBracket { grow(by: shift ? -10 : -1); return }
            if typed == "]" || event.keyCode == kVK_ANSI_RightBracket { grow(by: shift ? 10 : 1); return }
            if plain.lowercased() == "a" { model.fitMarqueeToContent(); return }
        }
        if typed == "+" || typed == "=" { bump(1); return }
        if typed == "-" { bump(-1); return }
        if let digit = Int(plain), (1...RGBA.palette.count).contains(digit), model.usesColor { model.setStyle(\.color, RGBA.palette[digit - 1]); return }
        if flags.subtracting(.shift).isEmpty, let tool = Tool.forKey(plain) { model.choose(tool); return }
        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == kVK_Space { spaceDown = false } else { super.keyUp(with: event) }
    }

    override func resignFirstResponder() -> Bool { spaceDown = false; return super.resignFirstResponder() }

    private func arrow(_ x: CGFloat, _ y: CGFloat, _ flags: NSEvent.ModifierFlags) {
        let step: CGFloat = flags.contains(.shift) ? 10 : 1
        let d = CGVector(dx: x * step, dy: y * step)
        if let marquee = model.marquee {
            let frame = model.shot.frame
            model.setMarquee(flags.contains(.command) ? Marquee.resized(marquee, by: d, in: frame) : Marquee.moved(marquee, by: d, in: frame))
        } else if !model.selection.isEmpty {
            model.nudgeSelection(by: d)
        } else {
            pan(to: viewport.panned(by: CGVector(dx: -d.dx * 40, dy: -d.dy * 40)))
        }
    }

    private func grow(by amount: CGFloat) {
        if let marquee = model.marquee { model.setMarquee(Marquee.grown(marquee, by: amount, in: model.shot.frame)) }
    }

    /// Plus and minus: edge tolerance for the ruler, thickness or size for everything else.
    private func bump(_ direction: Double) {
        if model.tool == .ruler { model.tolerance = min(0.6, max(0.01, model.tolerance + direction * 0.02)); return }
        guard let kind = model.inspectedKind else { return }
        let style = model.inspectedStyle
        switch kind {
        case .text, .counter: model.setStyle(\.fontSize, min(400, max(8, (style.fontSize * (direction > 0 ? 1.15 : 1 / 1.15)).rounded())))
        case .redact: model.setStyle(\.redactionStrength, min(1, max(0.05, style.redactionStrength + direction * 0.1)))
        case .spotlight: model.setStyle(\.dim, min(0.95, max(0.1, style.dim + direction * 0.05)))
        case .magnifier: model.setStyle(\.magnification, min(8, max(1.25, style.magnification + direction * 0.25)))
        case .image: model.setStyle(\.opacity, min(1, max(0.1, style.opacity + direction * 0.1)))
        case .guide, .ruler: break
        default: model.setStyle(\.lineWidth, min(120, max(1, style.lineWidth + direction * max(1, (style.lineWidth * 0.2).rounded()))))
        }
    }

    /// Steps back one level at a time, then leaves the way the user chose in Settings.
    private func escape() {
        if case .none = drag {} else { cancelDrag(); return }
        if model.marquee != nil { model.setMarquee(nil); return }
        if !model.selection.isEmpty { model.selection = []; return }
        if model.tool != .select { model.tool = .select; return }
        (window?.windowController as? EditorWindowController)?.finish()
    }

    private func cancelDrag() {
        drag = .none
        guides = []
        band = nil
        model.isDragging = false
        model.cancel()
        overlay.needsDisplay = true
    }
}
