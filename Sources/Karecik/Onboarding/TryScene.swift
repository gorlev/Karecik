import SwiftUI

/// A drawn desktop to practise on: drag a frame, and the piece lifts off as a card with an arrow on it.
struct TryScene: View {
    static let size = CGSize(width: 728, height: 328)
    var model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: CGRect?
    @State private var card: CGRect?
    @State private var lifted = false
    @State private var arrow: CGFloat = 0
    @State private var flash = 0.0
    @State private var touched = false

    private static let demo = CGRect(x: 432, y: 62, width: 224, height: 178)

    var body: some View {
        ZStack(alignment: .topLeading) {
            DesktopScene()
            if let selection {
                Veil(hole: selection)
                Marquee(rect: selection)
            } else if card == nil, !touched {
                Playhead(frozen: model.frozen ?? (reduceMotion ? 1.9 : nil)) { hint(at: $0) }
            }
            if let card {
                Color.black.opacity(lifted ? 0.42 : 0)
                CaptureCard(rect: card, lifted: lifted, arrow: arrow, still: reduceMotion)
            }
            Color.white.opacity(flash)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(drag)
        .pointerStyleCrosshair()
        .onAppear { if model.showsDemoCapture { model.didPractise = true; card = Self.demo; lifted = true; arrow = 1 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Practice picture. Drag to take a pretend screenshot.")
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                touched = true
                if card != nil { withAnimation(.easeOut(duration: 0.15)) { card = nil; lifted = false }; arrow = 0 }
                let bounds = CGRect(origin: .zero, size: Self.size)
                let a = value.startLocation, b = value.location
                selection = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
                    .intersection(bounds).integral
            }
            .onEnded { _ in
                guard let rect = selection, rect.width >= 24, rect.height >= 24 else { selection = nil; return }
                take(rect)
            }
    }

    private func take(_ rect: CGRect) {
        selection = nil
        card = rect
        lifted = false
        arrow = 0
        model.didPractise = true
        flash = reduceMotion ? 0 : 0.7
        withAnimation(.easeOut(duration: 0.35)) { flash = 0 }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.62).delay(0.05)) { lifted = true }
        withAnimation(.easeInOut(duration: reduceMotion ? 0.01 : 0.45).delay(0.5)) { arrow = 1 }
    }

    /// A ghost pointer shows the gesture until the person tries it.
    private func hint(at time: Double) -> some View {
        let t = time.truncatingRemainder(dividingBy: 3.6)
        let grow = Motion.smooth(Motion.ramp(t, 0.6, 1.8))
        let visible = Motion.ramp(t, 0.1, 0.4) * (1 - Motion.ramp(t, 2.4, 2.8))
        let rect = CGRect(origin: Self.demo.origin, size: CGSize(width: max(1, Self.demo.width * grow), height: max(1, Self.demo.height * grow)))
        return ZStack(alignment: .topLeading) {
            if grow > 0 { Veil(hole: rect).opacity(0.6); Marquee(rect: rect) }
            PointerMark(pressed: grow > 0 && t < 2.2).offset(x: rect.maxX, y: rect.maxY)
        }
        .opacity(visible)
        .allowsHitTesting(false)
    }
}

/// Darkens everything outside the selection.
private struct Veil: View {
    var hole: CGRect
    var body: some View {
        Path { p in
            p.addRect(CGRect(origin: .zero, size: TryScene.size))
            p.addRect(hole)
        }
        .fill(Theme.ink.opacity(0.42), style: FillStyle(eoFill: true))
    }
}

private struct Marquee: View {
    var rect: CGRect
    var body: some View {
        let below = rect.maxY + 34 < TryScene.size.height
        ZStack(alignment: .topLeading) {
            Rectangle().strokeBorder(.white.opacity(0.55), lineWidth: 1)
                .frame(width: rect.width, height: rect.height)
            CornerBrackets(arm: 16, radius: 5)
                .stroke(.white, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .frame(width: rect.width, height: rect.height)
            Text(verbatim: "\(Int(rect.width)) × \(Int(rect.height))")
                .hud().fixedSize()
                .frame(width: rect.width)
                .offset(y: below ? rect.height + 10 : rect.height - 34)
        }
        .offset(x: rect.minX, y: rect.minY)
    }
}

/// The captured piece: starts exactly where it was cut out, then lifts, grows a border, and tilts.
private struct CaptureCard: View {
    var rect: CGRect
    var lifted: Bool
    var arrow: CGFloat
    var still: Bool

    var body: some View {
        let stage = TryScene.size
        let fit = min(1.25, 400 / rect.width, 220 / rect.height)
        let shape = RoundedRectangle(cornerRadius: lifted ? 6 : 0, style: .continuous)
        DesktopScene()
            .offset(x: -rect.minX, y: -rect.minY)
            .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .clipShape(shape)
            .overlay {
                let target = DesktopScene.interest(in: rect)
                SwoopArrow(tip: CGPoint(x: target.x - rect.minX, y: target.y - rect.minY), progress: arrow)
                    .fill(Theme.ember)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .opacity(arrow > 0 ? 1 : 0)
            }
            .padding(6)
            .background(.white.opacity(lifted ? 1 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .compositingGroup()
            .shadow(color: .black.opacity(lifted ? 0.45 : 0), radius: 28, y: 18)
            .scaleEffect(lifted ? fit : 1)
            .rotationEffect(.degrees(lifted && !still ? (rect.midX < stage.width / 2 ? 4 : -4) : 0))
            .position(x: lifted ? rect.midX + (stage.width / 2 - rect.midX) * 0.75 : rect.midX,
                      y: lifted ? stage.height / 2 - 4 : rect.midY)
    }
}

/// Tapered arrow that draws itself toward `tip`, coming from the roomier side.
private struct SwoopArrow: Shape {
    var tip: CGPoint
    var progress: CGFloat
    var animatableData: CGFloat { get { progress } set { progress = newValue } }

    nonisolated func path(in r: CGRect) -> Path {
        guard progress > 0 else { return Path() }
        let reach = min(110, max(40, min(r.width, r.height) * 0.55))
        let side: CGFloat = tip.x > r.midX ? -1 : 1, up: CGFloat = tip.y > r.midY ? -1 : 1
        let end = CGPoint(x: tip.x + side * reach * 0.16, y: tip.y + up * reach * 0.14)
        let start = CGPoint(x: end.x + side * reach, y: end.y + up * reach * 0.5)
        let control = CGPoint(x: end.x + side * reach * 0.35, y: end.y + up * reach * 0.72)
        func point(_ t: CGFloat) -> CGPoint {
            let u = 1 - t
            return CGPoint(x: u * u * start.x + 2 * u * t * control.x + t * t * end.x, y: u * u * start.y + 2 * u * t * control.y + t * t * end.y)
        }
        func normal(_ t: CGFloat) -> CGVector {
            let d = CGVector(dx: (1 - t) * (control.x - start.x) + t * (end.x - control.x), dy: (1 - t) * (control.y - start.y) + t * (end.y - control.y))
            let length = max(0.001, hypot(d.dx, d.dy))
            return CGVector(dx: -d.dy / length, dy: d.dx / length)
        }
        let head = reach * 0.24, width = reach * 0.065
        let last = max(0.02, progress)
        let neck = max(0, last - head / reach * 0.85)
        let samples = (0...20).map { CGFloat($0) / 20 * neck }
        let left = samples.map { t -> CGPoint in let p = point(t), n = normal(t), w = width * (0.35 + 0.65 * t); return CGPoint(x: p.x + n.dx * w, y: p.y + n.dy * w) }
        let right = samples.map { t -> CGPoint in let p = point(t), n = normal(t), w = width * (0.35 + 0.65 * t); return CGPoint(x: p.x - n.dx * w, y: p.y - n.dy * w) }
        let base = point(neck), n = normal(neck), point = point(last)
        return Path { p in
            p.addLines(left)
            p.addLine(to: CGPoint(x: base.x + n.dx * head * 0.55, y: base.y + n.dy * head * 0.55))
            p.addLine(to: point)
            p.addLine(to: CGPoint(x: base.x - n.dx * head * 0.55, y: base.y - n.dy * head * 0.55))
            right.reversed().forEach { p.addLine(to: $0) }
            p.closeSubpath()
        }
    }
}

private extension View {
    @ViewBuilder func pointerStyleCrosshair() -> some View {
        if #available(macOS 15, *) { pointerStyle(.rectSelection) } else { self }
    }
}
