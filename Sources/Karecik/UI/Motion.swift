import SwiftUI

/// Pure functions of time for the drawn animations, so any moment can be rendered for review.
enum Motion {
    /// 0 before `start`, 1 after `end`, linear between.
    static func ramp(_ t: Double, _ start: Double, _ end: Double) -> Double { min(max((t - start) / (end - start), 0), 1) }
    static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
    static func easeIn(_ x: Double) -> Double { x * x }
    static func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    /// Passes the target a little and comes back.
    static func overshoot(_ x: Double, by amount: Double = 1.4) -> Double { 1 + (amount + 1) * pow(x - 1, 3) + amount * pow(x - 1, 2) }
    /// 0, 1, 0.
    static func pulse(_ t: Double, _ start: Double, _ end: Double) -> Double { sin(ramp(t, start, end) * .pi) }
}

/// Runs `content` with the seconds since it appeared. `frozen` holds one moment for snapshots and
/// Reduce Motion; `until` stops the clock.
struct Playhead<Content: View>: View {
    var frozen: Double?
    var until: Double = .infinity
    @ViewBuilder var content: (Double) -> Content
    @State private var start = Date()
    @State private var done = false

    var body: some View {
        TimelineView(.animation(paused: frozen != nil || done)) { context in
            content(frozen ?? (done ? until : min(context.date.timeIntervalSince(start), until)))
        }
        .task {
            guard frozen == nil, until.isFinite else { return }
            try? await Task.sleep(for: .seconds(until - Date().timeIntervalSince(start)))
            if !Task.isCancelled { done = true }
        }
    }
}

/// The arrow pointer, for drawn demonstrations.
struct PointerMark: View {
    var pressed = false
    var body: some View {
        Outline().fill(Color.black)
            .overlay(Outline().stroke(.white, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)))
            .frame(width: 14, height: 21)
            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            .scaleEffect(pressed ? 0.86 : 1, anchor: .topLeading)
            .accessibilityHidden(true)
    }
    private struct Outline: Shape {
        nonisolated func path(in r: CGRect) -> Path {
            let points: [(CGFloat, CGFloat)] = [(0, 0), (0, 0.8), (0.27, 0.64), (0.46, 0.99), (0.68, 0.89), (0.5, 0.56), (0.9, 0.55)]
            return Path { p in
                p.addLines(points.map { CGPoint(x: r.minX + $0.0 * r.width, y: r.minY + $0.1 * r.height) })
                p.closeSubpath()
            }
        }
    }
}
