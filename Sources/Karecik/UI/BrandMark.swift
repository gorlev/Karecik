import AppKit
import SwiftUI

/// One moment of the brand mark: four viewfinder brackets and the little square nested into
/// the bottom right one. The default pose is the logo at rest.
struct BrandPose: Equatable {
    /// 0: brackets closed around the little square in the centre. 1: at rest.
    var open: CGFloat = 1
    /// 0: little square in the top left. 1: home. Slightly above 1 overshoots.
    var slide: CGFloat = 1
    /// 1: brackets snapped shut like a shutter.
    var blink: CGFloat = 0
    /// Shift toward the pointer, -1...1 on each axis.
    var lean = CGVector.zero
    /// Push of the frame toward its bottom right corner, in grid units.
    var bump: CGFloat = 0
    /// How far each bracket is from its place, in grid units: top left, top right, bottom right, bottom left.
    var scatter: [CGFloat] = [0, 0, 0, 0]
    var squareScale: CGFloat = 1
}

/// Geometry on a 240-unit grid. tools/make_brand.py draws the icon and the logo from the same numbers.
nonisolated enum BrandGeometry {
    private static let middle: CGFloat = 120, thickness: CGFloat = 26
    // Along the middle of the stroke: the frame spans 20...220, the arms end 71 from its edge.
    private static let half: CGFloat = 87, radius: CGFloat = 37, arm: CGFloat = 58
    private static let squareSize: CGFloat = 80, squareRadius: CGFloat = 11
    private static let squareStart: CGFloat = 99, squareHome: CGFloat = 141
    /// How far the brackets travel inward to close.
    private static let travel: CGFloat = 26

    static func paths(_ pose: BrandPose, in rect: CGRect) -> (brackets: CGPath, square: CGPath) {
        let openness = pose.open * (1 - pose.blink)
        let reachIn = half - travel * (1 - openness)
        let lines = CGMutablePath()
        for (i, sign) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)].enumerated() {
            let sx = CGFloat(sign.0), sy = CGFloat(sign.1)
            // The bracket nearest to the pointer reaches out a little further than the rest.
            let reach = 7 + 4 * max(0, (sx * pose.lean.dx + sy * pose.lean.dy) / 2)
            let x = middle + sx * (reachIn + pose.scatter[i]) + pose.lean.dx * reach + pose.bump
            let y = middle + sy * (reachIn + pose.scatter[i]) + pose.lean.dy * reach + pose.bump
            lines.move(to: CGPoint(x: x, y: y - sy * arm))
            lines.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x - sx * arm, y: y), radius: radius)
            lines.addLine(to: CGPoint(x: x - sx * arm, y: y))
        }
        let brackets = lines.copy(strokingWithWidth: thickness, lineCap: .round, lineJoin: .round, miterLimit: 4)

        let spot = track(pose.slide)
        let size = squareSize * pose.squareScale, corner = squareRadius * pose.squareScale
        let square = CGPath(roundedRect: CGRect(x: middle + (spot.x - middle) * openness + pose.lean.dx * 11 - size / 2,
                                                y: middle + (spot.y - middle) * openness + pose.lean.dy * 11 - size / 2,
                                                width: size, height: size),
                            cornerWidth: corner, cornerHeight: corner, transform: nil)

        let scale = min(rect.width, rect.height) / (middle * 2)
        var toRect = CGAffineTransform(translationX: rect.midX - middle * scale, y: rect.midY - middle * scale).scaledBy(x: scale, y: scale)
        return (brackets.copy(using: &toRect) ?? brackets, square.copy(using: &toRect) ?? square)
    }

    /// The little square travels along the top, rounds the corner, and drops into place.
    private static func track(_ t: CGFloat) -> CGPoint {
        let bend: CGFloat = 18
        let straight = squareHome - squareStart - bend, arc = bend * .pi / 2
        let d = t * (2 * straight + arc)
        if d < straight { return CGPoint(x: squareStart + d, y: squareStart) }
        if d < straight + arc {
            let a = (d - straight) / bend
            return CGPoint(x: squareStart + straight + sin(a) * bend, y: squareStart + bend - cos(a) * bend)
        }
        return CGPoint(x: squareHome, y: squareStart + bend + d - straight - arc)
    }
}

/// The brand mark in the foreground style. `squareColor` tints only the little square.
struct BrandMark: View {
    var pose: BrandPose
    var squareColor: Color?

    init(_ pose: BrandPose = BrandPose(), squareColor: Color? = nil) { self.pose = pose; self.squareColor = squareColor }
    init(open: CGFloat = 1, slide: CGFloat = 1, blink: CGFloat = 0, squareColor: Color? = nil) {
        self.init(BrandPose(open: open, slide: slide, blink: blink), squareColor: squareColor)
    }

    var body: some View {
        ZStack {
            Part(pose: pose, square: false)
            if let squareColor { Part(pose: pose, square: true).fill(squareColor) } else { Part(pose: pose, square: true) }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private struct Part: Shape {
        var pose: BrandPose
        var square: Bool
        typealias Pair = AnimatablePair
        var animatableData: Pair<Pair<CGFloat, CGFloat>, Pair<CGFloat, Pair<CGFloat, CGFloat>>> {
            get { Pair(Pair(pose.open, pose.slide), Pair(pose.blink, Pair(pose.lean.dx, pose.lean.dy))) }
            set {
                pose.open = newValue.first.first; pose.slide = newValue.first.second
                pose.blink = newValue.second.first
                pose.lean = CGVector(dx: newValue.second.second.first, dy: newValue.second.second.second)
            }
        }
        nonisolated func path(in rect: CGRect) -> Path {
            let parts = BrandGeometry.paths(pose, in: rect)
            return Path(square ? parts.square : parts.brackets)
        }
    }

    /// Template picture for the menu bar.
    static func image(size: CGFloat = 18, pose: BrandPose = BrandPose()) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let parts = BrandGeometry.paths(pose, in: rect)
            ctx.setFillColor(.black)
            ctx.addPath(parts.brackets); ctx.fillPath()
            ctx.addPath(parts.square); ctx.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Karecik"
        return image
    }
}

/// White mark on an ember tile, proportioned like the app icon.
struct BrandTile: View {
    var pose = BrandPose()
    var size: CGFloat = 44
    var body: some View {
        BrandMark(pose)
            .foregroundStyle(.white)
            .padding(size * 0.15)
            .frame(width: size, height: size)
            .background(Theme.ember, in: RoundedRectangle(cornerRadius: size * 0.235, style: .continuous))
    }
}
