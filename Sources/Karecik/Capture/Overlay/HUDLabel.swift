import AppKit
import SwiftUI

/// The size readout. Drawn directly, since it changes with every mouse move.
final class HUDLabel: NSView {
    var text = "" { didSet { if text != oldValue { needsDisplay = true } } }
    private var string: NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white])
    }
    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
    required init?(coder: NSCoder) { nil }
    override var fittingSize: NSSize {
        let size = string.size()
        return CGSize(width: ceil(size.width) + 16, height: 24)
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor(Theme.ink).withAlphaComponent(0.88).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        let size = string.size()
        string.draw(at: CGPoint(x: 8, y: ((bounds.height - size.height) / 2).rounded()))
    }
}
