import AppKit
import KarecikKit
import SwiftUI

/// The moving parts under the badges, as plain layers: only frames change while the mouse
/// moves, so nothing is redrawn at full-screen size.
final class OverlayCanvas: NSView {
    private let frozen = CALayer()
    private let dims = (0..<4).map { _ in CALayer() }
    private let highlight = CALayer()
    private let edge = CALayer(), edgeShade = CALayer()
    private let corners = CAShapeLayer()
    private let lines = (0..<4).map { _ in CALayer() }
    private let scale: CGFloat
    private var lastHole: CGRect?

    override var isFlipped: Bool { true }

    init(frame: CGRect, scale: CGFloat) {
        self.scale = scale
        super.init(frame: frame)
        wantsLayer = true
        guard let root = layer else { return }
        frozen.frame = bounds
        frozen.contentsGravity = .resize
        frozen.isHidden = true
        highlight.borderColor = Theme.emberNS.cgColor
        highlight.borderWidth = 2
        highlight.cornerRadius = 3
        edge.borderColor = CGColor(gray: 1, alpha: 0.95)
        edge.borderWidth = 1 / scale
        edgeShade.borderColor = CGColor(gray: 0, alpha: 0.45)
        edgeShade.borderWidth = 1 / scale
        corners.fillColor = nil
        corners.strokeColor = Theme.emberNS.cgColor
        corners.lineWidth = 2
        for (i, line) in lines.enumerated() {
            // A dark companion keeps the white line visible on white pages.
            line.backgroundColor = i % 2 == 0 ? CGColor(gray: 0, alpha: 0.35) : CGColor(gray: 1, alpha: 0.85)
        }
        dims.forEach { $0.backgroundColor = CGColor(gray: 0, alpha: 1) }
        ([frozen] + dims + [highlight, edgeShade, edge] + lines + [corners]).forEach { $0.contentsScale = scale; root.addSublayer($0) }
    }
    required init?(coder: NSCoder) { nil }

    func freeze(_ image: CGImage) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        frozen.contents = image
        frozen.isHidden = false
        CATransaction.commit()
    }

    func render(_ state: OverlayState) {
        let hole = state.selection ?? state.hover?.rect
        // The highlight glides between windows. A selection must never lag behind the cursor.
        let glides = state.selection == nil && lastHole != nil && hole != nil && hole != lastHole
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        CATransaction.begin()
        if glides { CATransaction.setAnimationDuration(0.14) } else { CATransaction.setDisableActions(true) }
        placeDims(around: hole, opacity: state.mode == .color ? 0 : hole == nil ? 0.3 : 0.45)
        highlight.isHidden = state.hover == nil || state.selection != nil
        if let rect = state.hover?.rect { highlight.frame = rect }
        CATransaction.commit()
        lastHole = state.selection == nil ? hole : nil

        CATransaction.begin(); CATransaction.setDisableActions(true)
        placeSelection(state.selection)
        placeCrosshair(at: state.mode == .window ? nil : state.cursor, reach: state.mode == .color ? 10 : nil, quiet: state.selection != nil)
        CATransaction.commit()
    }

    private func placeDims(around hole: CGRect?, opacity: Float) {
        let h = hole ?? .zero, w = bounds.width
        dims[0].frame = CGRect(x: 0, y: 0, width: w, height: h.minY)
        dims[1].frame = CGRect(x: 0, y: h.maxY, width: w, height: bounds.height - h.maxY)
        dims[2].frame = CGRect(x: 0, y: h.minY, width: h.minX, height: h.height)
        dims[3].frame = CGRect(x: h.maxX, y: h.minY, width: w - h.maxX, height: h.height)
        dims.forEach { $0.opacity = opacity }
    }

    private func placeSelection(_ rect: CGRect?) {
        [edge, edgeShade, corners].forEach { $0.isHidden = rect == nil }
        guard let rect else { return }
        // Outside the area: what you see inside is exactly what you get.
        let px = 1 / scale
        edge.frame = rect.insetBy(dx: -px, dy: -px)
        edgeShade.frame = rect.insetBy(dx: -2 * px, dy: -2 * px)
        corners.frame = bounds
        corners.path = Self.cornerMarks(rect.insetBy(dx: -1, dy: -1))
    }

    private static func cornerMarks(_ r: CGRect) -> CGPath {
        let arm = min(10, r.width / 3, r.height / 3), path = CGMutablePath()
        for (corner, dx, dy) in [(CGPoint(x: r.minX, y: r.minY), 1.0, 1.0), (CGPoint(x: r.maxX, y: r.minY), -1, 1),
                                 (CGPoint(x: r.maxX, y: r.maxY), -1, -1), (CGPoint(x: r.minX, y: r.maxY), 1, -1)] {
            path.move(to: CGPoint(x: corner.x + arm * dx, y: corner.y))
            path.addLine(to: corner)
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + arm * dy))
        }
        return path
    }

    /// Edge to edge, or only `reach` points around the pixel so it does not cross the colors being picked.
    private func placeCrosshair(at pixel: CGPoint?, reach: CGFloat?, quiet: Bool) {
        lines.forEach { $0.isHidden = pixel == nil; $0.opacity = quiet ? 0.45 : 1 }
        guard let pixel else { return }
        let px = 1 / scale, x = pixel.x * px, y = pixel.y * px
        let across = reach.map { CGRect(x: x - $0, y: y - $0, width: 2 * $0 + px, height: 2 * $0 + px) } ?? bounds
        lines[0].frame = CGRect(x: x + px, y: across.minY, width: px, height: across.height)
        lines[1].frame = CGRect(x: x, y: across.minY, width: px, height: across.height)
        lines[2].frame = CGRect(x: across.minX, y: y + px, width: across.width, height: px)
        lines[3].frame = CGRect(x: across.minX, y: y, width: across.width, height: px)
    }
}
