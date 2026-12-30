import SwiftUI

/// The mark puts itself together, blinks like a shutter, and then watches the pointer.
struct WelcomeStep: View {
    var frozen: Double?
    var start: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lean = CGVector.zero
    @State private var idleBlink: CGFloat = 0

    private let end = 3.2
    private let markCenter = CGPoint(x: OnboardingController.size.width / 2, y: 178)

    var body: some View {
        Playhead(frozen: frozen ?? (reduceMotion ? end : nil), until: end) { t in
            ZStack {
                Color.clear
                BrandMark(pose(at: t))
                    .foregroundStyle(.white)
                    .frame(width: 176, height: 176)
                    .position(markCenter)
                VStack(spacing: Theme.s2) {
                    Text(verbatim: "Karecik")
                        .font(.system(size: 52, weight: .bold)).tracking(-1)
                        .rise(t, from: 2.05)
                        .accessibilityAddTraits(.isHeader)
                    Text("A little frame for everything on your screen.")
                        .font(.system(size: 19, weight: .semibold))
                        .rise(t, from: 2.2)
                    Button("Get started", action: start)
                        .buttonStyle(.pill(.onEmber))
                        .keyboardShortcut(.defaultAction)
                        .padding(.top, 28)
                        .rise(t, from: 2.4)
                }
                .foregroundStyle(.white)
                .position(x: markCenter.x, y: 378)
                Color.white.opacity(flash(at: t)).allowsHitTesting(false)
            }
        }
        .onContinuousHover(coordinateSpace: .local) { phase in
            guard !reduceMotion else { return }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) {
                if case .active(let p) = phase {
                    lean = CGVector(dx: tanh((p.x - markCenter.x) / 220), dy: tanh((p.y - markCenter.y) / 220))
                } else { lean = .zero }
            }
        }
        .task {
            guard frozen == nil, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(.random(in: 5...8)))
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.09)) { idleBlink = 1 }
                try? await Task.sleep(for: .seconds(0.12))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { idleBlink = 0 }
            }
        }
    }

    private func pose(at t: Double) -> BrandPose {
        guard t < end else { return BrandPose(blink: idleBlink, lean: lean) }
        var pose = BrandPose()
        pose.scatter = (0..<4).map { i in
            let from = 0.08 + Double(i) * 0.07
            return CGFloat(1 - Motion.overshoot(Motion.ramp(t, from, from + 0.6), by: 0.7)) * 420
        }
        pose.squareScale = max(0.001, Motion.overshoot(Motion.ramp(t, 0.68, 0.98)))
        // Speeds up into the corner, so the bump has a cause.
        let travel = Motion.ramp(t, 1.0, 1.42)
        pose.slide = travel * travel * (1.7 - 0.7 * travel)
        if t > 1.42 {
            let after = t - 1.42
            pose.bump = CGFloat(9 * exp(-after * 9) * sin(after * 22))
            pose.slide += CGFloat(0.09 * exp(-after * 9) * sin(after * 22))
        }
        pose.blink = CGFloat(t < 1.88 ? Motion.easeIn(Motion.ramp(t, 1.78, 1.88)) : 1 - Motion.overshoot(Motion.ramp(t, 1.9, 2.2)))
        return pose
    }

    private func flash(at t: Double) -> Double {
        t < 1.86 ? 0 : 0.6 * pow(1 - Motion.ramp(t, 1.86, 2.4), 2)
    }
}

private extension View {
    func rise(_ t: Double, from start: Double) -> some View {
        let x = Motion.easeOut(Motion.ramp(t, start, start + 0.5))
        return opacity(x).offset(y: (1 - x) * 14)
    }
}
